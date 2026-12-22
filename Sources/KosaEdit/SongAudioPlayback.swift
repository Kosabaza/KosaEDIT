import AVFoundation
import Combine
import KosaCore

struct SongAudioFileInspection: Sendable {
    let playable: Bool
    let duration: Double
    let audioTrackCount: Int
    static func inspect(_ url: URL) async throws -> Self {
        let asset = AVURLAsset(url: url)
        let playable = try await asset.load(.isPlayable)
        let duration = try await asset.load(.duration).seconds
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        return .init(playable: playable, duration: duration, audioTrackCount: tracks.count)
    }
}

/// A song recording is an independent, continuous audio stream. It must not
/// replace the video-preview item or cause its decoder to reload.
@MainActor final class SongAudioPlayback: ObservableObject {
    @Published private(set) var player: AVPlayer?
    @Published private(set) var duration = 0.0
    @Published private(set) var message = ""
    @Published private(set) var hasAudio: Bool?
    let synchronization = ReferenceAudioSynchronizationState()
    var onPrepared: (() -> Void)?
    private var path: String?
    private var loadToken = UUID()
    private var observer: ReferenceAudioPlayback.ReadinessObserver?
    private var failureObserver: NSKeyValueObservation?
    private var engine = ReferenceMediaSynchronization()
    private var seekActive = false
    private var pendingSeek: Double?
    private var lastCheck = -Double.infinity
    private var lastRate: Double?
    private var lastRunning: Bool?
    private var lastSelected: Bool?
    private var lastMapping: ReferenceAudioClip?
    private var commandedRate: Float?

    func load(path proposed: String?, force: Bool = false) {
        guard force || proposed != path else { return }
        observer?.cancel(); observer = nil; failureObserver?.invalidate(); failureObserver = nil
        player?.pause(); player = nil
        path = proposed; loadToken = UUID(); duration = 0; hasAudio = nil; message = ""
        resetTransport()
        guard let proposed else { return }
        guard FileManager.default.fileExists(atPath: proposed) else {
            message = "Song audio file is missing. Relink the recording."; return
        }
        message = "Loading song audio…"
        let token = loadToken
        Task { [weak self] in
            let asset = AVURLAsset(url: URL(fileURLWithPath: proposed))
            do {
                let playable = try await asset.load(.isPlayable)
                let duration = try await asset.load(.duration).seconds
                let tracks = try await asset.loadTracks(withMediaType: .audio)
                guard let self, self.loadToken == token, self.path == proposed else { return }
                guard playable, duration.isFinite, duration > 0, !tracks.isEmpty else {
                    self.hasAudio = false; self.message = "Song audio file is not playable. Relink the recording."; return
                }
                let item = AVPlayerItem(asset: asset)
                ReferenceAudioPlayback.configure(item, tracks: tracks)
                let player = AVPlayer(playerItem: item); player.isMuted = true
                self.player = player; self.duration = duration; self.hasAudio = true; self.message = ""
                self.observePlayer(player, token: token)
                self.onPrepared?()
            } catch {
                guard let self, self.loadToken == token else { return }
                self.message = "Song audio file could not be read. Relink the recording."
            }
        }
    }

    private func observePlayer(_ player: AVPlayer, token: UUID) {
        guard let item = player.currentItem else { return }
        observer = ReferenceAudioPlayback.ReadinessObserver(item: item) { [weak self, weak player] in
            guard let self, let player, self.loadToken == token, self.player === player else { return }
            self.lastCheck = -Double.infinity; self.onPrepared?()
        }
        failureObserver = item.observe(\.status, options: [.initial, .new]) { [weak self, weak player] item, _ in
            guard item.status == .failed else { return }
            Task { @MainActor [weak self, weak player] in
                guard let self, let player, self.loadToken == token, self.player === player else { return }
                self.message = "Song audio file is not playable. Relink the recording."
                self.pendingSeek = nil; self.applyRate(0); self.synchronization.reset()
            }
        }
    }
    private func resetTransport() {
        engine.reset(); seekActive = false; pendingSeek = nil
        commandedRate = nil; lastCheck = -Double.infinity; lastRate = nil; lastRunning = nil; lastSelected = nil; lastMapping = nil
        synchronization.reset()
    }
    func stop() { pendingSeek = nil; applyRate(0); lastRunning = false }
    var usesFramePreview: Bool {
        guard let item = player?.currentItem, let rate = lastRate else { return false }
        return rate > 2 && !item.canPlayFastForward
    }
    func applyOutput(uid: String?, unavailable: Bool, volume: Double, muted: Bool, selected: Bool, speed: Double, running: Bool) {
        guard let player else { return }
        if player.audioOutputDeviceUniqueID != uid { player.audioOutputDeviceUniqueID = uid; commandedRate = nil }
        let gain = Float(volume.isFinite ? min(1, max(0, volume)) : 1)
        if player.volume != gain { player.volume = gain }
        let framePreview = running && speed > 2 && player.currentItem?.canPlayFastForward != true
        let silence = muted || !selected || unavailable || speed < 0 || framePreview
        if player.isMuted != silence { player.isMuted = silence }
    }
    /// The only clock is supplied by AppStore. Decoder lag is diagnostic;
    /// it never creates a timer-based seek or an audio-rate correction.
    func synchronize(position: Double, scene: ShowScene, frameRate: FrameRate, running: Bool, speed: Double,
                     selected: Bool, forceSeek: Bool, now: Double) {
        guard let player else { return }
        let item = player.currentItem, magnitude = abs(speed)
        let native = speed < 0
            ? (magnitude < 1 ? item?.canPlaySlowReverse == true : magnitude == 1 ? item?.canPlayReverse == true : item?.canPlayFastReverse == true)
            : (magnitude <= 2 || item?.canPlayFastForward == true)
        let ready = item == nil || item?.status == .readyToPlay
        let mapping = scene.effectiveAudioClip
        let changed = lastRate != speed || lastRunning != running || lastSelected != selected || lastMapping != mapping
        let prepared = ready && !seekActive && pendingSeek != nil
        let interval = running && !native ? 1.0 / 30 : 0.1
        if !forceSeek && !changed && !prepared && now - lastCheck < interval { return }
        lastCheck = now; lastRate = speed; lastRunning = running; lastSelected = selected; lastMapping = mapping
        var desired: Double?
        if let mapping {
            desired = selected ? mapping.sourceSeconds(atPosition: position, in: scene, rate: frameRate,
                assetDurationSeconds: duration > 0 ? duration : nil) : nil
        } else {
            let seconds = (position - Double(scene.startFrame)) / frameRate.actual
            desired = selected && position >= Double(scene.startFrame) && position < Double(scene.startFrame + scene.durationFrames)
                && seconds >= 0 && (duration <= 0 || seconds < duration) ? seconds : nil
        }
        let current = player.currentTime().seconds
        synchronization.update(buffering: selected && running && player.timeControlStatus == .waitingToPlayAtSpecifiedRate,
            desired: desired, current: current, canResync: ready && desired != nil && item?.status != .failed)
        guard let target = desired else {
            pendingSeek = nil
            _ = engine.plan(desired: nil, current: current, running: running, rate: speed, nativePlayback: native,
                frameRate: frameRate.actual, ready: ready, seekPending: seekActive, forceSeek: false, now: now)
            applyRate(0); return
        }
        guard ready else {
            if item?.status == .failed { pendingSeek = nil; message = "Song audio file is not playable. Relink the recording."; applyRate(0) }
            else if forceSeek { pendingSeek = target }
            return
        }
        var explicit = forceSeek
        if !seekActive, let queued = pendingSeek {
            pendingSeek = nil
            if !forceSeek { if !running { desired = queued }; explicit = true }
        }
        if seekActive, pendingSeek != nil, running { pendingSeek = desired }
        let decision = engine.plan(desired: desired, current: current, running: running, rate: speed, nativePlayback: native,
            frameRate: frameRate.actual, ready: true, seekPending: seekActive, forceSeek: explicit, now: now)
        if let target = decision.seek {
            if seekActive { pendingSeek = target }
            else { seek(target, now: now) }
        }
        if let rate = decision.rate { applyRate(rate, force: changed || decision.seek != nil) }
    }
    private func applyRate(_ rate: Double, force: Bool = false) {
        guard let player else { return }
        let requested = Float(rate)
        guard force || commandedRate != requested else { return }
        commandedRate = requested
        if requested == 0 {
            if player.rate != 0 || player.timeControlStatus != .paused { player.pause() }
        } else if player.rate != requested { player.rate = requested }
    }
    private func seek(_ seconds: Double, now: Double) {
        guard let player else { return }
        seekActive = true; engine.seekStarted(at: now)
        let token = loadToken
        player.seek(to: .init(seconds: seconds, preferredTimescale: 60_000), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self, weak player] finished in
            DispatchQueue.main.async {
                guard let self, let player, self.loadToken == token, self.player === player else { return }
                self.seekActive = false; self.engine.seekFinished(at: now)
                if self.pendingSeek != nil || (finished && self.lastRunning == true) { self.lastCheck = -Double.infinity; self.onPrepared?() }
            }
        }
    }
}
