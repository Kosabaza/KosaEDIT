import AVFoundation

// Real AppStore transport, isolated preferences, inert clock and device adapters.
// This player never owns an output item and cannot send audio to speakers.
private final class SilentTransportPlayer: AVPlayer {
    var position = 0.0
    var requestedRate: Float = 0
    var seeks: [Double] = []
    var rateWrites = 0
    override var rate: Float {
        get { requestedRate }
        set { requestedRate = newValue; rateWrites += 1 }
    }
    override func currentTime() -> CMTime { CMTime(seconds: position, preferredTimescale: 60_000) }
    override func pause() { requestedRate = 0 }
    override func seek(to time: CMTime, toleranceBefore: CMTime, toleranceAfter: CMTime,
                       completionHandler: @escaping (Bool) -> Void) {
        seeks.append(time.seconds); position = time.seconds
        completionHandler(true)
    }
}

@MainActor private extension AppStore {
    func checkMediaWithoutThrottle() { lastMediaCheck = 0; syncMedia() }
}
@MainActor func runShuttleStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    test("armed automation accepts J K L without changing operator arm state") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.automationState = "Armed"
            store.shuttleTimeline(.reverse); store.shuttleTimeline(.reverse); store.shuttleTimeline(.pause); store.shuttleTimeline(.forward)
            try require(store.isArmed && store.fake.shuttleRequests.map { $0.0 } == [-1, -1.25, 1] && store.fake.pauseRequests.count == 1, "ARM rejected manual shuttle or was removed by a key command")
        }
    }
    test("rapid shuttle commands use the pending rate before the clock acknowledges them") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo()), original = store.project
            for _ in 0..<9 { store.shuttleTimeline(.forward) }
            try require(store.fake.shuttleRequests.map { $0.0 } == [1, 1.25, 1.5, 2, 3, 4, 6, 8, 8], "Rapid L presses lost steps or exceeded 8x")
            try require(store.playing && store.playbackSpeed == 8 && store.basePlaybackSpeed == 8 && store.playback.sample.playbackSpeed == 8, "Optimistic forward transport did not reach the display clock")
            for _ in 0..<8 { store.shuttleTimeline(.reverse) }
            try require(store.fake.shuttleRequests.suffix(8).map { $0.0 } == [6, 4, 3, 2, 1.5, 1.25, 1, -1], "J did not brake accelerated forward playback before reversing")
            for _ in 0..<8 { store.shuttleTimeline(.reverse) }
            try require(store.fake.shuttleRequests.suffix(8).map { $0.0 } == [-1.25, -1.5, -2, -3, -4, -6, -8, -8], "J lost repeated reverse steps")
            let commands = store.fake.shuttleRequests
            try require(commands.allSatisfy { $0.1 == original.id && $0.2 != nil } && Set(commands.compactMap { $0.2 }).count == commands.count, "Shuttle commands lacked a unique acknowledgement token or current project identity")
            try require(store.project == original && !store.dirty, "Shuttle commands edited the project")
        }
    }
    test("stale shuttle acknowledgements cannot replace the latest rate phase or running state") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.shuttleTimeline(.reverse)
            let first = try requireValue(store.fake.shuttleRequests.last?.2, "Missing first shuttle token")
            store.shuttleTimeline(.reverse)
            let latest = try requireValue(store.fake.shuttleRequests.last?.2, "Missing latest shuttle token")
            let sample = store.playback.sample
            var stale = store.reading
            stale.running = false; stale.frame = 42; stale.visualPosition = 42.5
            stale.playbackSpeed = -1; stale.basePlaybackSpeed = -1; stale.transportCommandID = first
            stale.ltcMonitoring = true; stale.ltcSignalPresent = true
            store.apply(stale)
            try require(store.playing && store.playbackSpeed == -1.25 && store.basePlaybackSpeed == -1.25 && store.playback.sample == sample, "Earlier command acknowledgement overwrote optimistic shuttle transport")
            try require(store.ltcMonitoring && store.ltcSignalPresent, "Transport suppression also hid independent LTC diagnostics")
            var accepted = stale
            accepted.running = true; accepted.frame = 132; accepted.visualPosition = 132.875
            accepted.playbackSpeed = -1.25; accepted.basePlaybackSpeed = -1.25
            accepted.sampledAt = ProcessInfo.processInfo.systemUptime; accepted.transportCommandID = latest
            store.apply(accepted)
            try require(store.frame == 132 && store.playback.sample.visualPosition == 132.875 && store.playbackSpeed == -1.25 && store.playing, "Latest command failed to acknowledge the exact reverse phase")
            accepted.frame = 130; accepted.visualPosition = 130.25; accepted.transportCommandID = nil
            store.apply(accepted)
            try require(store.frame == 130 && store.playback.sample.visualPosition == 130.25, "Transport remained locked after the latest acknowledgement")
        }
    }
    test("K pauses at the current phase without seeking and the next J or L restarts at 1x") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            var reading = store.reading
            reading.frame = 250; reading.visualPosition = 250.625; reading.running = true
            reading.playbackSpeed = -2; reading.basePlaybackSpeed = -2
            reading.sampledAt = ProcessInfo.processInfo.systemUptime
            store.apply(reading)
            let before = store.playback.sample.visualFrame(at: ProcessInfo.processInfo.systemUptime), seeks = store.fake.seekRequests
            store.shuttleTimeline(.pause)
            let paused = store.playback.sample, command = try requireValue(store.fake.pauseRequests.last, "K did not reach the clock")
            try require(!store.playing && !paused.running && abs((paused.visualPosition ?? -1) - before) < 0.03, "K changed or rounded the current subframe position")
            try require(paused.visualFrame(at: paused.sampledAt + 10) == paused.visualPosition && store.fake.seekRequests == seeks, "Paused clock moved or K issued a seek")
            try require(command.0 == store.project.id && command.1 != nil, "Pause command was not scoped or acknowledged")
            store.shuttleTimeline(.forward)
            try require(store.fake.shuttleRequests.last?.0 == 1, "First L after K retained the old magnitude")
            store.shuttleTimeline(.pause); store.shuttleTimeline(.reverse)
            try require(store.fake.shuttleRequests.last?.0 == -1, "First J after K retained the old magnitude")
        }
    }
    test("following LTC and rehearsal recording block J K L while input monitoring allows manual shuttle") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            for recording in [false, true] {
                store.ltcActive = !recording; store.recording = recording
                for command in [TimelineShuttleCommand.reverse, .pause, .forward] { store.shuttleTimeline(command) }
            }
            try require(store.fake.shuttleRequests.isEmpty && store.fake.pauseRequests.isEmpty && !store.playing, "JKL interrupted an external or recording clock")
            store.recording = false; store.ltcActive = false; store.ltcMonitoring = true
            store.shuttleTimeline(.reverse); store.shuttleTimeline(.pause); store.shuttleTimeline(.forward)
            try require(store.fake.shuttleRequests.map { $0.0 } == [-1, 1] && store.fake.pauseRequests.count == 1, "Monitor-only LTC incorrectly disabled local transport")
        }
    }
    test("LTC and REC takeover cancel pending shuttle acknowledgements and apply the owning clock") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            for recording in [false, true] {
                store.ltcActive = false; store.recording = false; store.shuttleTimeline(.reverse)
                var owner = store.reading
                owner.ltcActive = !recording; owner.recording = recording
                owner.running = true; owner.frame = 360; owner.visualPosition = nil
                owner.playbackSpeed = 1; owner.basePlaybackSpeed = 1; owner.transportCommandID = nil
                store.apply(owner)
                try require(store.frame == 360 && store.playbackSpeed == 1 && store.basePlaybackSpeed == 1 && store.playback.sample.visualPosition == nil, "Pending J overrode a new LTC or rehearsal REC owner")
            }
        }
    }
    test("project replacement clears a pending shuttle command and rejects the old project acknowledgement") {
        try withPreferencesFixture { preferences, _, directory in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.shuttleTimeline(.reverse); store.shuttleTimeline(.reverse)
            let previousID = store.project.id, previousToken = store.fake.shuttleRequests.last?.2
            let project = preferencesProject(), url = directory.appendingPathComponent("Replacement.kosaedit")
            try ProjectIO.save(project, to: url); store.testLoadAndWait(url)
            try require(!store.playing && store.playbackSpeed == 1 && store.basePlaybackSpeed == 1, "Opening a project retained reverse playback")
            var reading = store.reading; reading.projectID = previousID; reading.frame = 999
            reading.playbackSpeed = -1.25; reading.basePlaybackSpeed = -1.25; reading.running = true; reading.transportCommandID = previousToken
            store.apply(reading)
            try require(store.frame == project.scenes[0].startFrame && !store.playing && store.playbackSpeed == 1, "Old project acknowledgement changed the newly opened show")
            let reset = try requireValue(store.fake.seekCommandRequests.last, "Opening the replacement project did not anchor its clock")
            try require(reset.1 == project.id && reset.2 != nil && store.timelineSeekPending, "New show seek was not scoped to its own project")
            reading.projectID = project.id; reading.frame = reset.0; reading.visualPosition = Double(reset.0); reading.running = false
            reading.playbackSpeed = 1; reading.basePlaybackSpeed = 1; reading.transportCommandID = reset.2
            store.apply(reading)
            try require(store.frame == reset.0 && !store.timelineSeekPending, "New project clock remained blocked after its own reset acknowledgement")
            store.seek(120)
            reading.frame = 120; reading.visualPosition = 120; reading.transportCommandID = store.fake.seekCommandRequests.last?.2
            store.apply(reading)
            try require(store.frame == 120 && !store.timelineSeekPending, "New project could not acknowledge a subsequent seek")
            store.shuttleTimeline(.forward)
            try require(store.fake.shuttleRequests.last?.0 == 1 && store.fake.shuttleRequests.last?.1 == project.id, "New show resumed an old shuttle ladder or project identity")
        }
    }
    test("latest timeline seek alone acknowledges its optimistic phase while old and untagged updates retain diagnostics") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.project = preferencesProject(); store.sceneID = store.project.scenes[0].id; store.frame = 120
            let original = store.project
            store.seek(121)
            let first = try requireValue(store.fake.seekCommandRequests.last?.2, "Missing first seek identity")
            store.seek(123)
            let latest = try requireValue(store.fake.seekCommandRequests.last?.2, "Missing latest seek identity")
            let optimistic = store.playback.sample
            try require(store.frame == 123 && optimistic.visualPosition == 123 && store.timelineSeekPending && first != latest, "Latest seek did not immediately set an exact optimistic cursor")
            var stale = store.reading
            stale.frame = 121; stale.visualPosition = 121.875; stale.running = true
            stale.transportCommandID = first; stale.sampledAt = ProcessInfo.processInfo.systemUptime + 1
            stale.ltcMonitoring = true; stale.ltcSignalPresent = true
            store.apply(stale)
            try require(store.playback.sample == optimistic && !store.playing && store.timelineSeekPending, "An earlier seek identity overwrote the latest cursor even with a newer timestamp")
            try require(store.ltcMonitoring && store.ltcSignalPresent, "Seek suppression hid independent LTC input diagnostics")
            stale.transportCommandID = nil; stale.frame = 150; stale.visualPosition = 150
            store.apply(stale)
            try require(store.playback.sample == optimistic && store.timelineSeekPending, "An untagged clock sample bypassed latest seek acknowledgement")
            var accepted = stale
            accepted.frame = 123; accepted.visualPosition = 123; accepted.running = false
            accepted.sampledAt = ProcessInfo.processInfo.systemUptime; accepted.transportCommandID = latest
            store.apply(accepted)
            try require(store.frame == 123 && !store.timelineSeekPending && store.playback.sample.visualPosition == 123, "Latest seek identity did not release the exact cursor phase")
            try require(store.project == original, "Timeline transport changed project content")
        }
    }
    test("a new shuttle supersedes a pending seek while a stale nudge release cannot supersede a later seek") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.project = preferencesProject(); store.sceneID = store.project.scenes[0].id; store.frame = 120
            let nudge = UUID(); store.beginSpeedNudge(faster: true, token: nudge)
            store.seek(125)
            let firstSeek = try requireValue(store.fake.seekCommandRequests.last?.2, "Missing seek before J")
            store.shuttleTimeline(.reverse)
            let reverse = try requireValue(store.fake.shuttleRequests.last?.2, "Missing reverse shuttle identity")
            let reverseSample = store.playback.sample
            try require(!store.timelineSeekPending && store.playing && store.playbackSpeed == -1, "J was blocked by a pending seek")
            var reading = store.reading
            reading.frame = 125; reading.visualPosition = 125; reading.running = false
            reading.playbackSpeed = 1; reading.basePlaybackSpeed = 1; reading.transportCommandID = firstSeek
            store.apply(reading)
            try require(store.playback.sample == reverseSample && store.playing && store.playbackSpeed == -1, "Late seek acknowledgement replaced the newer J command")
            reading.frame = 124; reading.visualPosition = 124.75; reading.running = true
            reading.playbackSpeed = -1; reading.basePlaybackSpeed = -1; reading.transportCommandID = reverse
            store.apply(reading)
            try require(store.frame == 124 && store.playback.sample.visualPosition == 124.75 && store.playing, "J failed to acknowledge its exact reverse phase")
            store.seek(130)
            let latestSeek = try requireValue(store.fake.seekCommandRequests.last?.2, "Missing seek after J")
            let seekSample = store.playback.sample
            store.endSpeedNudge(token: nudge)
            try require(store.timelineSeekPending && store.playback.sample == seekSample, "An obsolete speed-nudge release cancelled a newer seek")
            reading.frame = 122; reading.visualPosition = 122.75; reading.transportCommandID = reverse
            store.apply(reading)
            try require(store.playback.sample == seekSample && store.timelineSeekPending, "An obsolete J sample overwrote the newer seek")
            reading.frame = 130; reading.visualPosition = 130; reading.transportCommandID = latestSeek
            store.apply(reading)
            try require(store.frame == 130 && store.playing && store.playbackSpeed == -1 && !store.timelineSeekPending, "Latest seek did not retain reverse playback after superseding J")
        }
    }
    test("acknowledged seek releases the cursor for natural reverse samples matching earlier arrow destinations") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.project = preferencesProject(); store.sceneID = store.project.scenes[0].id; store.frame = 120
            for frame: Int64 in [121, 122, 123] { store.seek(frame) }
            let latest = try requireValue(store.fake.seekCommandRequests.last?.2, "Missing latest arrow seek identity")
            var reading = store.reading
            reading.frame = 123; reading.visualPosition = 123.75; reading.running = true
            reading.playbackSpeed = -1; reading.basePlaybackSpeed = -1; reading.transportCommandID = latest
            reading.sampledAt = ProcessInfo.processInfo.systemUptime
            store.apply(reading)
            try require(!store.timelineSeekPending && store.frame == 123, "Latest seek did not acknowledge during reverse playback")
            reading.frame = 121; reading.visualPosition = 121.75; reading.sampledAt = ProcessInfo.processInfo.systemUptime
            store.apply(reading)
            try require(store.frame == 121 && store.playback.sample.visualPosition == 121.75 && !store.timelineSeekPending, "Natural reverse sample was mistaken for an obsolete seek acknowledgement")
            let next = store.navigateTimeline(.previousFrame, wholeSetlist: false)
            try require(next?.frame == 120 && store.fake.seekRequests.last == 120 && store.timelineSeekPending, "Frame navigation did not start from the actual reverse cursor")
        }
    }
    test("reverse speed nudges preserve direction use the base magnitude and remain within the accepted limits") {
        try withPreferencesFixture { preferences, _, _ in
            preferences.update { $0.speedNudgePercent = 25 }
            let store = AppStore(preferences: preferences, initialProject: .demo())
            var reading = store.reading
            reading.playbackSpeed = -1.8; reading.basePlaybackSpeed = -1.5; store.apply(reading)
            let faster = UUID(), slower = UUID()
            store.beginSpeedNudge(faster: true, token: faster); store.beginSpeedNudge(faster: false, token: slower)
            try require(store.fake.nudges.map { $0.0 } == [-1.875, -1.125], "Nudges flipped reverse direction or compounded the temporary magnitude")
            reading.playbackSpeed = -2; reading.basePlaybackSpeed = -2; store.apply(reading)
            store.beginSpeedNudge(faster: true, token: UUID())
            try require(store.fake.nudges.last?.0 == -2.5, "Reverse catch-up did not use the extended 8x limit")
            store.endSpeedNudge(token: faster); store.endSpeedNudge(token: slower)
            try require(store.fake.endedNudges == [faster, slower], "Reverse nudge release lost its tokens")
        }
    }
    test("reference video reverses natively or seeks safely while preserving audio preference and the shared player") {
        try withPreferencesFixture { preferences, _, _ in
            guard let path = ProcessInfo.processInfo.environment["KOSA_TEST_REFERENCE_MOVIE"] else { throw AppStoreTestFailure("Missing generated reference fixture") }
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.project = .init(sources: [], scenes: [.init(name: "Video", startFrame: 0, durationFrames: 250, videoClip: .init(path: path, timelineStartFrame: 0))])
            store.sceneID = store.project.scenes[0].id; store.frame = 100; store.mediaMuted = false
            let player = SilentTransportPlayer(); player.position = 4
            store.mediaPlayer = player; store.mediaDuration = 10
            let original = store.project, originalDirty = store.dirty
            var reading = store.reading
            reading.frame = 100; reading.running = true; reading.playbackSpeed = 1; reading.basePlaybackSpeed = 1
            store.apply(reading); store.syncMedia(forceSeek: true)
            try require(!player.isMuted && player.rate > 0, "Forward reference audio did not follow the operator preference")
            reading.frame = 75; reading.playbackSpeed = -1.5; reading.basePlaybackSpeed = -1.5
            store.apply(reading); store.syncMedia(forceSeek: true)
            let nativeReverse = player.currentItem?.canPlayFastReverse == true
            try require(player.isMuted && !store.mediaMuted && store.mediaInRange, "Reverse preview lost source range or changed the saved audio preference")
            try require(nativeReverse ? abs(player.rate + 1.5) < 0.001 : player.rate == 0, "Unsupported reverse codec continued playing forward instead of using seek fallback")
            reading.frame = 50; reading.playbackSpeed = 1.25; reading.basePlaybackSpeed = 1.25
            store.apply(reading); store.syncMedia(forceSeek: true)
            try require(!player.isMuted && abs(player.rate - 1.25) < 0.001 && store.mediaPlayer === player, "Returning to L failed to restore audio and the shared player's forward rate")
            try require(store.project == original && store.dirty == originalDirty, "Video shuttle changed project data")
            player.pause(); store.mediaPlayer = nil
        }
    }
    test("reference playback speed changes preserve continuous audio instead of issuing repeated precise seeks") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.project = .init(scenes: [.init(name: "Audio continuity", startFrame: 0, durationFrames: 25_000)])
            store.sceneID = store.project.scenes[0].id; store.frame = 250; store.playing = true; store.mediaMuted = false
            let player = SilentTransportPlayer(); player.position = 10; store.mediaPlayer = player; store.mediaDuration = 1000
            store.checkMediaWithoutThrottle()
            // Already-running playback starts at 1x, so three presses reach
            // 2x. Avoid introducing an unrelated unsupported-codec seek.
            for _ in 0..<3 { store.shuttleTimeline(.forward) }
            for _ in 0..<2 { store.shuttleTimeline(.reverse) }
            // Rates above 2 require the codec's native fast-forward capability;
            // use ordinary forward speed for the continuous sound assertion.
            store.shuttleTimeline(.pause); store.shuttleTimeline(.forward)
            player.position = store.playback.sample.visualFrame(at: ProcessInfo.processInfo.systemUptime) / 25
            store.checkMediaWithoutThrottle()
            let seekCount = player.seeks.count
            let instant = AudioContinuityInstant(); instant.now = ProcessInfo.processInfo.systemUptime
            let start = player.position
            store.useAudioTestClock(instant)
            for tick in 1...100 {
                instant.now += 0.1
                let position = start + Double(tick) / 10
                store.audioTestSample(position: position, at: instant.now)
                player.position = position - 0.25
                store.checkMediaWithoutThrottle()
            }
            try require(player.seeks.count == seekCount && !player.isMuted && player.rate == 1,
                        "Decoder drift interrupted audio or changed the exact native playback speed")
            store.mediaPlayer = nil
        }
    }
    test("K pauses reference output immediately while a precise decoder seek is still outstanding") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.project = .init(scenes: [.init(name: "Pending seek", startFrame: 0, durationFrames: 25_000)])
            store.sceneID = store.project.scenes[0].id; store.frame = 250; store.playing = true
            let player = SilentTransportPlayer(); store.mediaPlayer = player; store.mediaDuration = 1000
            store.syncMedia(forceSeek: true)
            try require(player.rate == 1 && !player.seeks.isEmpty, "Fixture did not start an outstanding reference seek")
            store.shuttleTimeline(.pause)
            try require(!store.playing && player.rate == 0, "K left reference media running until the decoder finished its seek")
            store.mediaPlayer = nil
        }
    }
}
