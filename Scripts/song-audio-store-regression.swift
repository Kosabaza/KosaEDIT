import AVFoundation

@MainActor private extension SongAudioPlayback {
    func useSongAudioTestPlayer(_ value: AudioContinuityPlayer, duration: Double = 1000) {
        observer?.cancel(); observer = nil; failureObserver?.invalidate(); failureObserver = nil; player?.pause(); player = value
        self.duration = duration; hasAudio = true; message = ""; resetTransport()
    }
    func observeSongAudioTestPlayer() { if let player { observePlayer(player, token: loadToken) } }
}
@MainActor private extension AppStore {
    func songAudioInspection(_ operation: @escaping (URL) async throws -> SongAudioFileInspection) { songAudioInspector = operation }
}
@MainActor private final class SongAudioInspectionGate {
    private var continuation: CheckedContinuation<SongAudioFileInspection, Error>?
    var waiting: Bool { continuation != nil }
    func inspect(_ url: URL) async throws -> SongAudioFileInspection {
        try await withCheckedThrowingContinuation { continuation = $0 }
    }
    func finish() { continuation?.resume(returning: .init(playable: true, duration: 30, audioTrackCount: 2)); continuation = nil }
}

@MainActor func runSongAudioStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void,
    testAsync: (String, @MainActor () async throws -> Void) async -> Void) async {
    func drain() async { for _ in 0..<8 { await Task.yield() } }
    func setup() -> (AppStore, AudioContinuityPlayer, AudioContinuityPlayer, AudioContinuityInstant) {
        let store = recordingStore(), video = AudioContinuityPlayer(), audio = AudioContinuityPlayer(), clock = AudioContinuityInstant()
        let clip = ReferenceVideoClip(path: "/private/inert-reference.mov", sourceInSeconds: 2, sourceOutSeconds: 999, timelineStartFrame: 0)
        store.project = .init(sources: [.init(id: 1, inputID: 1, name: "Camera")], scenes: [.init(name: "Song with video and recording", startFrame: 0, durationFrames: 25_000,
            audioPath: "/private/inert-recording.wav", videoPath: clip.path, videoClip: clip)])
        store.sceneID = store.project.scenes[0].id; store.mediaDuration = 1000; store.useAudioTestClock(clock)
        video.testItem.setPreparationStatus(.readyToPlay); audio.testItem.setPreparationStatus(.readyToPlay)
        video.position = 12; audio.position = 10
        store.mediaPlayer = video; store.songAudioPlayback.useSongAudioTestPlayer(audio)
        store.audioTestSample(position: 10, at: 0); store.mediaMuted = false
        return (store, video, audio, clock)
    }
    test("song audio automatic source mutes video and preserves both native decoders") {
        let (store, video, audio, _) = setup(); store.syncMedia()
        try require(store.referenceSelectedAudioPlayer === audio && !audio.isMuted && video.isMuted, "Automatic did not exclusively choose song audio")
        try require(audio.rate == 1 && video.rate == 1 && store.mediaPlayer === video, "Recording replaced or paused the video preview decoder")
        try require(video.underlyingMuted && audio.underlyingMuted, "Inert fixture reached physical audio output")
        store.stop(); store.mediaPlayer = nil; store.songAudioPlayback.load(path: nil)
    }
    test("song audio remains continuous for three minutes of buffering and five second timestamp jitter") {
        let (store, video, audio, clock) = setup(); store.syncMedia()
        for tick in 1...9000 {
            clock.now = Double(tick) / 50
            store.audioTestSample(position: 10 + clock.now, at: clock.now)
            audio.position = 9.8 + clock.now - 0.7 * sin(2 * .pi * clock.now / 5)
            video.position = 12 + clock.now
            let buffering = tick % 250 < 25
            audio.control = buffering ? .waitingToPlayAtSpecifiedRate : .playing
            audio.testRate = buffering ? 0 : 1
            store.syncMedia()
        }
        try require(audio.seeks.isEmpty && audio.writes == [1], "Attached recording introduced repeating drift seeks or rate writes")
        try require(video.seeks.isEmpty && video.writes == [1] && video.isMuted, "Second stream disrupted existing video continuity")
        print("MEASURE song audio continuity: 180 simulated seconds, jitter period 5 s, \(audio.seeks.count) seeks, \(audio.writes.count) rate writes")
        store.stop(); store.mediaPlayer = nil; store.songAudioPlayback.load(path: nil)
    }
    await testAsync("listening source switches are stored and never double the audible streams") {
        let (store, video, audio, _) = setup(); store.syncMedia()
        let original = store.project, sceneID = store.sceneID!
        store.setSongAudioSource(.videoAudio, sceneID: sceneID)
        try require(store.scene?.audioPlaybackSource == .videoAudio && store.referenceSelectedAudioPlayer === video && !video.isMuted && audio.isMuted && audio.rate == 0, "Video listening did not stop and mute recording")
        store.setSongAudioSource(.songAudio, sceneID: sceneID)
        try require(store.referenceSelectedAudioPlayer === audio && video.isMuted && !audio.isMuted, "Song listening doubled both streams")
        audio.finishNextSeek(); video.finishNextSeek(); await drain()
        try require(audio.rate == 1 && store.mediaPlayer === video, "Returning to recording lost current playback")
        let encoded = try JSONEncoder().encode(store.project), decoded = try JSONDecoder().decode(ShowProject.self, from: encoded)
        try require(decoded.scenes[0].audioPlaybackSource == .songAudio && decoded.scenes[0].audioPath == original.scenes[0].audioPath, "Song listening choice did not survive serialization")
        store.stop(); store.mediaPlayer = nil; store.songAudioPlayback.load(path: nil)
    }
    test("armed JKL controls recording through every forward speed up to eight times") {
        let (store, video, audio, clock) = setup()
        clock.now = ProcessInfo.processInfo.systemUptime; store.audioTestSample(position: 10, at: clock.now)
        store.automationState = "Armed"; store.project.settings.editWhileArmed = false
        store.shuttleTimeline(.pause)
        for expected in TimelineShuttle.speeds {
            store.shuttleTimeline(.forward)
            try require(abs(store.playbackSpeed - expected) < 0.001 && abs(Double(audio.rate) - expected) < 0.001, "Armed L lost recording speed \(expected)")
            try require(video.isMuted && !audio.isMuted, "Fast selected recording doubled or muted an available stream")
        }
        store.shuttleTimeline(.reverse)
        try require(store.playbackSpeed == 6 && audio.rate == 6, "J failed to brake accelerated forward recording")
        store.shuttleTimeline(.pause)
        try require(!store.playing && audio.rate == 0 && video.rate == 0, "K failed to pause both reference streams")
        store.mediaPlayer = nil; store.songAudioPlayback.load(path: nil)
    }
    test("missing selected song audio stays silent instead of falling back to video LTC") {
        let (store, video, _, _) = setup(); store.songAudioPlayback.load(path: "/private/absent-recording-\(UUID()).wav")
        store.syncMedia()
        try require(store.referenceSelectedAudioPlayer == nil && video.isMuted && store.referenceAudioEffectiveMuted, "Unavailable recording audibly fell back to video audio")
        try require(store.referenceSelectedAudioMessage.contains("missing"), "Missing recording lacks a relink message")
        store.stop(); store.mediaPlayer = nil
    }
    test("reverse song playback and unavailable private output retain mute gates") {
        let (store, video, audio, clock) = setup(); store.syncMedia()
        clock.now = 1; store.audioTestSample(position: 11, at: 1, speed: -2); store.syncMedia()
        try require(audio.isMuted && video.isMuted && audio.rate == -2, "Reverse recording became audible or lost shuttle rate")
        store.audioTestSample(position: 11, at: 1, speed: 1); store.referenceAudioOutputUID = "private-absent-ssl"; store.syncMedia()
        try require(audio.isMuted && video.isMuted && store.referenceAudioOutputUnavailable && audio.audioOutputDeviceUniqueID == nil, "Unavailable output redirected audible recording to system speakers")
        store.referenceAudioOutputUID = ""; store.syncMedia()
        try require(!audio.isMuted && video.isMuted, "Restoring automatic output lost exclusive source gate")
        store.stop(); store.mediaPlayer = nil; store.songAudioPlayback.load(path: nil)
    }
    test("song recording ends independently of video In Out and never stretches the song") {
        let (store, video, audio, clock) = setup(); store.songAudioPlayback.useSongAudioTestPlayer(audio, duration: 20)
        let original = store.project; store.syncMedia()
        clock.now = 11; store.audioTestSample(position: 21, at: 11); video.position = 23; audio.position = 20; store.syncMedia()
        try require(audio.rate == 0 && video.rate == 1 && store.project == original, "Audio end stopped reference video or stretched song")
        clock.now = 1000; store.audioTestSample(position: 1000, at: 1000); store.syncMedia()
        try require(audio.rate == 0 && video.rate == 0, "Song exit left a reference stream running")
        store.stop(); store.mediaPlayer = nil; store.songAudioPlayback.load(path: nil)
    }
    await testAsync("queued song audio seek cannot resume after K or after source deselection") {
        let (store, video, audio, clock) = setup(); store.syncMedia(frame: 500, forceSeek: true)
        try require(audio.seeks == [20], "Explicit recording seek did not use song start")
        store.shuttleTimeline(.pause); audio.finishNextSeek(); await drain()
        try require(!store.playing && audio.rate == 0, "Seek completion revived paused recording")
        clock.now = 2; store.audioTestSample(position: 22, at: 2); store.syncMedia(frame: 550, forceSeek: true)
        store.setSongAudioSource(.videoAudio, sceneID: store.sceneID!); audio.finishNextSeek(); await drain()
        try require(audio.rate == 0 && audio.isMuted && !video.isMuted, "Deselected recording revived after delayed seek")
        store.stop(); store.mediaPlayer = nil; store.songAudioPlayback.load(path: nil)
    }
    await testAsync("song recording readiness retains the latest paused scrub and prepares tracks once") {
        let (store, video, audio, clock) = setup()
        store.audioTestSample(position: 10, at: clock.now, running: false)
        audio.testItem.setPreparationStatus(.unknown); store.songAudioPlayback.observeSongAudioTestPlayer()
        for second in 11...25 { store.syncMedia(frame: Int64(second * 25), forceSeek: true) }
        try require(audio.seeks.isEmpty && audio.rate == 0, "Preparing recording started decoding before readiness")
        audio.testItem.setPreparationStatus(.readyToPlay); audio.testItem.setPreparationStatus(.readyToPlay); await drain()
        try require(audio.seeks == [25], "Readiness lost or duplicated the latest explicit song recording scrub")
        audio.finishNextSeek(); await drain()
        for _ in 0..<10 { audio.testItem.setPreparationStatus(.readyToPlay) }
        await drain()
        try require(audio.seeks == [25] && audio.rate == 0 && video.isMuted, "Repeated readiness rebuilt recording or resumed paused output")
        store.mediaPlayer = nil; store.songAudioPlayback.load(path: nil, force: true)
    }
    await testAsync("song recording decoder failure is visible even while the clock is stopped") {
        let (store, _, audio, clock) = setup()
        store.audioTestSample(position: 10, at: clock.now, running: false)
        store.songAudioPlayback.observeSongAudioTestPlayer()
        audio.testItem.setPreparationStatus(.failed); await drain()
        try require(store.referenceSelectedAudioMessage.contains("not playable") && audio.rate == 0, "Stopped failed recording lacks visible relink status")
        store.mediaPlayer = nil; store.songAudioPlayback.load(path: nil, force: true)
    }
    test("song audio source edits obey password ARM and rehearsal recording guards") {
        for mode in ["password", "arm", "recording", "opening"] {
            let (store, _, _, _) = setup(); let original = store.project
            switch mode { case "password": store.isProjectLocked = true; case "arm": store.automationState = "Armed"; case "recording": store.recording = true; default: store.projectDocumentActivity = .opening }
            store.setSongAudioSource(.videoAudio, sceneID: store.sceneID!); store.removeSongAudio(sceneID: store.sceneID!)
            try require(store.project == original, "\(mode) allowed recording attachment/source removal")
            store.stop(); store.mediaPlayer = nil; store.songAudioPlayback.load(path: nil)
        }
    }
    await testAsync("late audio inspection cannot edit a different project or a changed song") {
        for replacement in [true, false] {
            let (store, video, _, _) = setup(); store.stop()
            let gate = SongAudioInspectionGate(); store.songAudioInspection { try await gate.inspect($0) }
            let originalScene = store.sceneID!
            let task = Task { await store.attachSongAudio(url: URL(fileURLWithPath: "/private/new-recording.wav"), sceneID: originalScene) }
            for _ in 0..<30 where !gate.waiting { await Task.yield() }
            try require(gate.waiting, "Delayed inspection fixture did not reach validation")
            if replacement { store.project.id = UUID() } else { store.project.scenes[0].startFrame += 10 }
            let before = store.project; gate.finish(); let accepted = await task.value
            try require(!accepted && store.project == before && store.songAudioImportingID == nil, "Stale inspection applied recording to replacement context")
            try require(store.mediaPlayer === video, "Discarded inspection rebuilt video preview")
            store.mediaPlayer = nil; store.songAudioPlayback.load(path: nil)
        }
    }
    await testAsync("invalid audio inspection changes neither song media nor Undo history") {
        for inspection in [SongAudioFileInspection(playable: false, duration: 10, audioTrackCount: 2),
                           .init(playable: true, duration: .nan, audioTrackCount: 2),
                           .init(playable: true, duration: 10, audioTrackCount: 0)] {
            let (store, video, _, _) = setup(); store.stop()
            store.songAudioInspection { _ in inspection }
            let original = store.project
            let accepted = await store.attachSongAudio(url: URL(fileURLWithPath: "/private/not-a-recording.wav"), sceneID: store.sceneID!)
            try require(!accepted && store.project == original && store.mediaPlayer === video && store.errorMessage != nil, "Invalid recording inspection committed media")
            store.undo(); try require(store.project == original, "Rejected recording added Undo entry")
            store.mediaPlayer = nil; store.songAudioPlayback.load(path: nil)
        }
    }
    await testAsync("an imported LTC-only WAV cannot become the song's listening recording") {
        let (store, _, _, _) = setup(); store.stop()
        let url = URL(fileURLWithPath: "/private/song-ltc-only.wav")
        store.project.scenes[0].ltcReference = .init(path: url.path, channel: 0, frameRate: .fps25,
            sampleRate: 48_000, sampleCount: 480_000, firstDecodedFrame: 0, firstSampleIndex: 0, detectedStartFrame: 0)
        var inspections = 0
        store.songAudioInspection { _ in inspections += 1; return .init(playable: true, duration: 10, audioTrackCount: 1) }
        let original = store.project
        let accepted = await store.attachSongAudio(url: url, sceneID: store.sceneID!)
        try require(!accepted && store.project == original && inspections == 0 && store.errorMessage?.contains("LTC-only") == true, "LTC source was inspected or attached for listening")
        store.mediaPlayer = nil; store.songAudioPlayback.load(path: nil)
    }
    await testAsync("attaching a real PCM recording preserves song video clip timing and gives one Undo") {
        let (store, video, _, _) = setup(); store.stop(); store.mediaMuted = true
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("KosaSongAudio-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Performance recording.wav")
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48_000)!
        buffer.frameLength = 48_000
        for channel in 0..<2 { for sample in 0..<48_000 { buffer.floatChannelData![channel][sample] = Float(sin(2 * .pi * 440 * Double(sample) / 48_000) * 0.1) } }
        do { let file = try AVAudioFile(forWriting: url, settings: format.settings); try file.write(from: buffer) }
        let original = store.project, identity = store.referenceMediaLoadIdentity
        let accepted = await store.attachSongAudio(url: url, sceneID: store.sceneID!)
        try require(accepted && store.scene?.audioPath == url.path, "Playable recording was rejected: \(store.errorMessage ?? "no error")")
        var expected = original; expected.scenes[0].audioPath = url.path
        try require(store.project == expected && store.mediaPlayer === video && store.referenceMediaLoadIdentity == identity, "Attachment changed song/video mapping or decoder identity")
        for _ in 0..<60 where store.songAudioPlayback.player?.currentItem?.status != .readyToPlay { try await Task.sleep(nanoseconds: 10_000_000) }
        let attachedPlayer = store.songAudioPlayback.player
        try require(attachedPlayer?.currentItem?.status == .readyToPlay && attachedPlayer?.currentItem?.audioTimePitchAlgorithm == .timeDomain && attachedPlayer?.isMuted == true && attachedPlayer?.rate == 0, "Video plus recording failed to prepare a physically muted continuous audio player")
        let relinked = await store.attachSongAudio(url: url, sceneID: store.sceneID!)
        for _ in 0..<60 where store.songAudioPlayback.player == nil { try await Task.sleep(nanoseconds: 10_000_000) }
        try require(relinked && store.project == expected && store.mediaPlayer === video && store.songAudioPlayback.player !== attachedPlayer, "Relinking the same recording failed to retry only its audio decoder")
        store.undo(); try require(store.project == original, "One Undo failed to restore prior recording path")
        store.redo(); try require(store.project == expected, "Redo lost recording link")
        store.stop(); store.mediaPlayer = nil; store.songAudioPlayback.load(path: nil)
        let audioOnly = recordingStore(); audioOnly.project.scenes[0].videoClip = nil; audioOnly.project.scenes[0].videoPath = nil
        let originalBounds = audioOnly.scene!
        let audioOnlyAccepted = await audioOnly.attachSongAudio(url: url, sceneID: audioOnly.sceneID!)
        for _ in 0..<60 where audioOnly.mediaPlayer?.currentItem?.status != .readyToPlay { try await Task.sleep(nanoseconds: 10_000_000) }
        try require(audioOnlyAccepted && audioOnly.mediaPlayer != nil && audioOnly.mediaHasAudio == true && abs(audioOnly.mediaDuration - 1) < 0.05, "Audio-only song did not prepare a real native recording")
        try require(audioOnly.mediaPlayer?.isMuted == true && audioOnly.mediaPlayer?.rate == 0 && audioOnly.songAudioPlayback.player == nil, "Audio-only fixture started sound or created duplicate decoder")
        try require(audioOnly.scene?.name == originalBounds.name && audioOnly.scene?.startFrame == originalBounds.startFrame && audioOnly.scene?.durationFrames == originalBounds.durationFrames, "Audio-only recording retimed or renamed song")
        audioOnly.stop(); audioOnly.mediaPlayer = nil
    }
}
