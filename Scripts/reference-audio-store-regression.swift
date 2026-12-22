import AVFoundation
import Combine

/// A real KVO AVPlayerItem surface with an inert composition. No player owns
/// the item for playback, and its status/track events are deterministic.
private final class AudioPreparationItem: AVPlayerItem {
    private var testStatus: AVPlayerItem.Status = .unknown
    override var status: AVPlayerItem.Status { testStatus }
    override var tracks: [AVPlayerItemTrack] { [] }
    override var canPlayFastForward: Bool { true }
    override var canPlayReverse: Bool { true }
    override var canPlayFastReverse: Bool { true }
    func setPreparationStatus(_ value: AVPlayerItem.Status) {
        willChangeValue(forKey: "status"); testStatus = value; didChangeValue(forKey: "status")
    }
    convenience init() { self.init(asset: AVMutableComposition()) }
}

/// The actual superclass remains muted and has no media item. All transport
/// operations are intercepted, so test preferences cannot reach a device.
private final class AudioContinuityPlayer: AVPlayer {
    let testItem = AudioPreparationItem()
    var position = 0.0
    var testRate: Float = 0
    var simulatedMuted = true
    var control: AVPlayer.TimeControlStatus = .playing
    var writes: [Float] = []
    var seeks: [Double] = []
    var completions: [(Bool) -> Void] = []
    var pauses = 0
    var outputUID: String?
    override var audioOutputDeviceUniqueID: String? {
        get { outputUID }
        set { outputUID = newValue }
    }
    override var currentItem: AVPlayerItem? { testItem }
    override var timeControlStatus: AVPlayer.TimeControlStatus { control }
    override var rate: Float {
        get { testRate }
        set {
            testRate = newValue; writes.append(newValue)
            if newValue != 0 && control != .waitingToPlayAtSpecifiedRate { control = .playing }
        }
    }
    override var isMuted: Bool {
        get { simulatedMuted }
        set { simulatedMuted = newValue }
    }
    var underlyingMuted: Bool { super.isMuted }
    override init() { super.init(); super.isMuted = true }
    override func currentTime() -> CMTime { .init(seconds: position, preferredTimescale: 60_000) }
    override func pause() { testRate = 0; control = .paused; pauses += 1 }
    override func seek(to time: CMTime, toleranceBefore: CMTime, toleranceAfter: CMTime,
                       completionHandler: @escaping (Bool) -> Void) {
        seeks.append(time.seconds); completions.append(completionHandler)
    }
    func finishNextSeek() {
        guard !completions.isEmpty else { return }
        position = seeks[seeks.count - completions.count]
        completions.removeFirst()(true)
    }
}

@MainActor private final class AudioContinuityInstant { var now = 0.0 }

@MainActor private extension AppStore {
    func useAudioTestClock(_ instant: AudioContinuityInstant) { mediaUptime = { instant.now } }
    func audioTestSample(position: Double, at timestamp: Double, running: Bool = true, speed: Double = 1) {
        playback.apply(.init(frame: Int64((position * project.frameRate.actual).rounded(.down)),
            receivedLTCFrame: nil, sampledAt: timestamp, receivedLTCSampledAt: nil, running: running,
            rate: project.frameRate, playbackSpeed: speed, visualPosition: position * project.frameRate.actual))
        if playing != running { playing = running }
        if playbackSpeed != speed { playbackSpeed = speed }
        if basePlaybackSpeed != speed { basePlaybackSpeed = speed }
    }
}

@MainActor func runReferenceAudioStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void,
    testAsync: (String, @MainActor () async throws -> Void) async -> Void) async {
    func drain() async { for _ in 0..<5 { await Task.yield() } }
    func setup(_ store: AppStore, _ player: AudioContinuityPlayer, _ instant: AudioContinuityInstant) {
        store.project = .init(scenes: [.init(name: "Continuous reference", startFrame: 0, durationFrames: 250_000)])
        store.sceneID = store.project.scenes[0].id; store.mediaDuration = 10_000
        store.useAudioTestClock(instant); store.audioTestSample(position: 10, at: 0)
        player.position = 10; store.mediaPlayer = player
    }
    test("native reference audio never periodically seeks for sustained decoder lag") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo()), player = AudioContinuityPlayer(), instant = AudioContinuityInstant()
            player.testItem.setPreparationStatus(.readyToPlay); setup(store, player, instant)
            store.syncMedia()
            for tick in 1...1800 {
                instant.now = Double(tick) / 10
                store.audioTestSample(position: 10 + instant.now, at: instant.now)
                player.position = 10 + instant.now - (tick % 20 < 4 ? 1.2 : 0.65)
                store.syncMedia()
            }
            try require(player.seeks.isEmpty, "Persistent lag still restarted reference audio on a repeating timer")
            try require(player.writes == [1], "Continuous audio changed its requested native rate")
            print("MEASURE native reference continuity: 180 simulated seconds, \(player.seeks.count) seeks, \(player.writes.count) rate writes")
            try require(player.underlyingMuted && player.isMuted && store.referenceAudioSynchronization.needsResync, "Inert audio output or meaningful offset diagnostics were lost")
            store.mediaPlayer = nil
        }
    }
    await testAsync("production readiness observer applies only the last preparing scrub once") {
        let store = AppStore(initialProject: .demo()), player = AudioContinuityPlayer(), instant = AudioContinuityInstant()
        setup(store, player, instant); store.audioTestSample(position: 10, at: 0, running: false)
        for second in 11...25 { store.syncMedia(frame: Int64(second * 25), forceSeek: true) }
        try require(player.seeks.isEmpty && store.mediaSeekInFlight && store.queuedMediaSeek == 25, "Preparation started decoding or lost the latest explicit target")
        player.testItem.setPreparationStatus(.readyToPlay)
        player.testItem.setPreparationStatus(.readyToPlay)
        await drain()
        try require(player.seeks == [25], "Repeated production readiness notifications changed or replayed the initial scrub")
        player.finishNextSeek(); await drain()
        for _ in 0..<10 { player.testItem.setPreparationStatus(.readyToPlay) }
        await drain()
        try require(player.seeks == [25] && !store.mediaSeekInFlight && store.queuedMediaSeek == nil, "Ready item repeatedly rebuilt its presentation or restarted media")
        try require(player.underlyingMuted && player.rate == 0, "Preparing a paused reference started actual output")
        store.mediaPlayer = nil
    }
    await testAsync("waiting and recovery preserve continuous media until the operator requests one resync") {
        let store = AppStore(initialProject: .demo()), player = AudioContinuityPlayer(), instant = AudioContinuityInstant()
        player.testItem.setPreparationStatus(.readyToPlay); setup(store, player, instant); store.syncMedia(); await drain()
        let project = store.project, seeks = store.fake.seekRequests
        for tick in 1...600 {
            instant.now = Double(tick) / 10
            store.audioTestSample(position: 10 + instant.now, at: instant.now)
            player.position = 8 + instant.now
            let waiting = tick % 20 < 5
            player.control = waiting ? .waitingToPlayAtSpecifiedRate : .playing
            player.testRate = waiting ? 0 : 1
            store.syncMedia()
        }
        try require(player.seeks.isEmpty && store.referenceAudioSynchronization.needsResync, "Buffer recovery recreated periodic hard seeks")
        try require(player.writes == [1], "Repeated buffering reset the requested playback rate while its effective rate was zero")
        print("MEASURE reference buffer recovery: 60 simulated seconds, \(player.seeks.count) seeks, \(player.writes.count) rate writes")
        instant.now = 60.2; store.audioTestSample(position: 70.2, at: instant.now); player.control = .playing
        store.resynchronizeReferenceMedia()
        try require(player.seeks == [70.2], "Explicit reference resync did not align exactly once to the current show clock")
        player.finishNextSeek(); await drain()
        try require(player.seeks.count == 1 && store.project == project && store.fake.seekRequests == seeks && store.playing, "Reference resync changed the timeline/mixer or retriggered itself")
        store.mediaPlayer = nil
    }
    test("native audible-mode playback integrates one fixed rate despite two and five second timestamp jitter") {
        for period in [2.0, 5.0] {
            try withPreferencesFixture { preferences, _, _ in
                let store = AppStore(preferences: preferences, initialProject: .demo()), player = AudioContinuityPlayer(), instant = AudioContinuityInstant()
                player.testItem.setPreparationStatus(.readyToPlay); setup(store, player, instant)
                store.mediaMuted = false; store.syncMedia()
                var renderedPosition = 10.0
                let step = 0.02
                for tick in 1...9000 {
                    renderedPosition += step * Double(player.testRate) * 0.99975
                    instant.now = Double(tick) * step
                    store.audioTestSample(position: 10 + instant.now, at: instant.now)
                    player.position = renderedPosition - 0.15 - 0.12 * sin(2 * .pi * instant.now / period)
                    store.syncMedia()
                }
                try require(player.writes == [1] && player.seeks.isEmpty, "Integrated decoder jitter reconfigured native playback")
                try require(!player.isMuted && player.underlyingMuted, "Audible-mode simulation reached physical output or lost its app mute gate")
                print("MEASURE integrated reference: 180 simulated seconds, jitter period \(period)s, \(player.seeks.count) seeks, \(player.writes.count) rate writes")
                store.mediaPlayer = nil
            }
        }
    }
    test("K cancels a buffering player's requested resume even when its effective rate is zero") {
        let store = recordingStore(), player = AudioContinuityPlayer(), instant = AudioContinuityInstant()
        player.testItem.setPreparationStatus(.readyToPlay); setup(store, player, instant); store.syncMedia()
        player.control = .waitingToPlayAtSpecifiedRate; player.testRate = 0
        let before = player.pauses
        store.shuttleTimeline(.pause)
        try require(!store.playing && player.control == .paused && player.pauses == before + 1, "K left a buffered resume request active")
        store.shuttleTimeline(.forward)
        try require(store.playing && player.rate == 1 && player.writes == [1, 1], "L did not issue exactly one resume after buffering was canceled")
        store.mediaPlayer = nil
    }
    test("replacing a native decoder clears the playback request cache") {
        let store = recordingStore(), first = AudioContinuityPlayer(), second = AudioContinuityPlayer(), instant = AudioContinuityInstant()
        first.testItem.setPreparationStatus(.readyToPlay); second.testItem.setPreparationStatus(.readyToPlay)
        setup(store, first, instant); store.syncMedia()
        second.position = 10; store.mediaPlayer = second; store.syncMedia()
        try require(first.writes == [1] && second.writes == [1], "New decoder inherited the previous player's command cache")
        store.mediaPlayer = nil
    }
    test("a selected output change reissues playback once without repeatedly restarting its new buffer") {
        let store = recordingStore(), player = AudioContinuityPlayer(), instant = AudioContinuityInstant()
        player.testItem.setPreparationStatus(.readyToPlay); setup(store, player, instant); store.syncMedia()
        store.audioOutputs = [.init(id: "inert-SSL", name: "SSL 2+ test output")]
        store.referenceAudioOutputUID = "inert-SSL"
        player.control = .waitingToPlayAtSpecifiedRate; player.testRate = 0
        for tick in 1...30 {
            instant.now = Double(tick) / 10; store.audioTestSample(position: 10 + instant.now, at: instant.now)
            store.syncMedia(); player.testRate = 0
        }
        try require(player.outputUID == "inert-SSL" && player.writes == [1, 1] && player.seeks.isEmpty,
                    "Output change was ignored or repeatedly restarted buffering audio")
        try require(player.underlyingMuted, "Device-route simulation opened audible output")
        store.mediaPlayer = nil
    }
    await testAsync("replaced reference players reject stale ready and seek completion callbacks") {
        let store = AppStore(initialProject: .demo()), old = AudioContinuityPlayer(), new = AudioContinuityPlayer(), instant = AudioContinuityInstant()
        setup(store, old, instant); store.syncMedia(frame: 500, forceSeek: true)
        old.testItem.setPreparationStatus(.readyToPlay)
        new.testItem.setPreparationStatus(.readyToPlay); new.position = 30; store.mediaPlayer = new
        store.audioTestSample(position: 30, at: 0, running: false); store.syncMedia()
        let ownInitialSeeks = new.seeks
        await drain()
        try require(old.seeks.isEmpty && new.seeks == ownInitialSeeks && !new.seeks.contains(20), "Old readiness callback installed an obsolete target on the replacement")
        if !new.completions.isEmpty { new.finishNextSeek(); await drain() }
        store.syncMedia(frame: 775, forceSeek: true)
        try require(new.seeks.last == 31 && new.seeks.count == ownInitialSeeks.count + 1, "Replacement fixture did not start its own seek")
        let replacement = AudioContinuityPlayer(); replacement.testItem.setPreparationStatus(.readyToPlay); replacement.position = 40
        store.mediaPlayer = replacement; store.audioTestSample(position: 40, at: 0, running: false); store.syncMedia()
        if !replacement.completions.isEmpty { replacement.finishNextSeek() }
        await drain()
        let replacementBaseline = replacement.seeks, replacementPhase = store.playback.sample
        new.finishNextSeek(); await drain()
        try require(replacement.seeks == replacementBaseline && !store.mediaSeekInFlight && replacement.rate == 0 && store.playback.sample == replacementPhase, "Obsolete decoder completion changed the replacement's transport")
        store.mediaPlayer = nil
    }
    test("ready reference media retains immediate clock jumps rate commands and K during outstanding seeks") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo()), player = AudioContinuityPlayer(), instant = AudioContinuityInstant()
            player.testItem.setPreparationStatus(.readyToPlay); setup(store, player, instant); store.syncMedia()
            instant.now = 0.1; store.audioTestSample(position: 100, at: instant.now); store.syncMedia()
            try require(player.seeks == [100], "A real show-clock jump did not align reference media immediately")
            store.shuttleTimeline(.pause)
            try require(player.rate == 0 && !store.playing, "K waited for decoder completion before pausing")
            store.shuttleTimeline(.forward); store.shuttleTimeline(.forward)
            try require(player.rate == 1.25 && store.playing, "L rate change waited for an outstanding seek")
            store.mediaPlayer = nil
        }
    }
    test("reference synchronization diagnostics do not publish the entire workspace") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo()), player = AudioContinuityPlayer(), instant = AudioContinuityInstant()
            player.testItem.setPreparationStatus(.readyToPlay); setup(store, player, instant); store.syncMedia()
            var workspaceNotifications = 0
            let token = store.objectWillChange.sink { workspaceNotifications += 1 }
            for tick in 1...100 {
                instant.now = Double(tick) / 10
                store.audioTestSample(position: 10 + instant.now, at: instant.now)
                player.position = 8 + instant.now; store.syncMedia()
            }
            try require(workspaceNotifications == 0, "Reference offset repaint propagated into global workspace observation")
            withExtendedLifetime(token) {}
            store.mediaPlayer = nil
        }
    }
    test("failed reference preparation stops transport clears its queue and reports a stable actionable error") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo()), player = AudioContinuityPlayer(), instant = AudioContinuityInstant()
            setup(store, player, instant); store.syncMedia(frame: 275, forceSeek: true)
            player.testItem.setPreparationStatus(.failed); instant.now = 0.1; store.syncMedia()
            try require(player.seeks.isEmpty && player.rate == 0 && !store.mediaSeekInFlight && store.queuedMediaSeek == nil,
                        "Failed decoder retained a pending seek or attempted playback")
            try require(store.mediaMessage == "Reference media is not playable. Create a playback proxy." && !store.referenceAudioSynchronization.canResync,
                        "Failed decoder remained a blank preview without an actionable error")
            var repeatedChanges = 0
            let token = store.objectWillChange.sink { repeatedChanges += 1 }
            for _ in 0..<10 { instant.now += 0.2; store.syncMedia() }
            try require(repeatedChanges == 0, "Failed decoder repeatedly republished the same error")
            withExtendedLifetime(token) {}; store.mediaPlayer = nil
        }
    }
}
