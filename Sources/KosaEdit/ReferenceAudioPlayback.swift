import AVFoundation
import Combine

/// Camera files can contain several independent mono tracks. Keep each track
/// in the proxy and combine them explicitly for reference listening, leaving
/// headroom when several tracks contain the same signal.
@MainActor enum ReferenceAudioPlayback {
    /// Ready notifications can be delivered more than once or be queued before
    /// cancellation. Configure presentation once, before invoking the handler.
    @MainActor final class ReadinessObserver {
        private weak var item: AVPlayerItem?
        private var observation: NSKeyValueObservation?
        private var prepared = false
        private var cancelled = false
        private let onReady: @MainActor () -> Void

        init(item: AVPlayerItem, onReady: @escaping @MainActor () -> Void) {
            self.item = item; self.onReady = onReady
            observation = item.observe(\.status, options: [.initial, .new]) { [weak self] observed, _ in
                guard observed.status == .readyToPlay else { return }
                Task { @MainActor [weak self, weak observed] in
                    guard let self, let observed, !self.cancelled, !self.prepared, self.item === observed,
                          observed.status == .readyToPlay else { return }
                    self.prepared = true
                    self.observation?.invalidate(); self.observation = nil
                    await ReferenceAudioPlayback.enableTracks(in: observed)
                    guard !self.cancelled else { return }
                    self.onReady()
                }
            }
        }
        func cancel() {
            cancelled = true; observation?.invalidate(); observation = nil
        }
        deinit { observation?.invalidate() }
    }

    static func configure(_ item: AVPlayerItem, tracks: [AVAssetTrack]) {
        item.audioMix = mix(for: tracks)
        // The realtime time-domain algorithm preserves pitch throughout the
        // supported shuttle range without spectral processing's higher CPU cost.
        // Configure it once per item, before playback begins.
        item.audioTimePitchAlgorithm = .timeDomain
    }

    static func mix(for tracks: [AVAssetTrack]) -> AVAudioMix? {
        guard !tracks.isEmpty else { return nil }
        let gain = Float(1.0 / Double(tracks.count))
        let parameters = tracks.map { track in
            let input = AVMutableAudioMixInputParameters(track: track)
            input.setVolume(gain, at: .zero)
            return input
        }
        let mix = AVMutableAudioMix(); mix.inputParameters = parameters
        return mix
    }

    /// Run after the player's item becomes ready. The MOV default-track flag
    /// must not make the second camera channel inaudible in reference playback.
    static func enableTracks(in item: AVPlayerItem) async {
        for presentation in item.tracks {
            if presentation.assetTrack?.mediaType == .audio && !presentation.isEnabled {
                presentation.isEnabled = true
            }
        }
    }
}

/// Only reference-audio controls observe these diagnostics; decoder jitter
/// must not invalidate the whole workspace or become another show clock.
@MainActor final class ReferenceAudioSynchronizationState: ObservableObject {
    @Published private(set) var buffering = false
    @Published private(set) var offsetSeconds: Double?
    @Published private(set) var canResync = false
    var needsResync: Bool { offsetSeconds.map { abs($0) >= 0.5 } ?? false }

    func update(buffering: Bool, desired: Double?, current: Double, canResync: Bool) {
        let offset = desired.flatMap { value -> Double? in
            guard value.isFinite, current.isFinite else { return nil }
            return ((value - current) * 10).rounded() / 10
        }
        if self.buffering != buffering { self.buffering = buffering }
        if offsetSeconds != offset { offsetSeconds = offset }
        if self.canResync != canResync { self.canResync = canResync }
    }
    func reset() { update(buffering: false, desired: nil, current: 0, canResync: false) }
}
