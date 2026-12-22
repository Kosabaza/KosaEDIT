import AVFoundation

@MainActor private extension AppStore {
    func retainRecordedAudioTestPath(_ path: String, sceneID: UUID) { mediaPath = path; mediaSceneID = sceneID }
}

@MainActor func runRecordedAudioPlaybackStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    func setup(video: Bool) -> (AppStore, AudioContinuityPlayer, AudioContinuityPlayer, AudioContinuityInstant) {
        let value = recordingStore(), primary = AudioContinuityPlayer(), audio = AudioContinuityPlayer(), clock = AudioContinuityInstant()
        let clip = ReferenceAudioClip(path: "/private/inert-recorded.wav", sourceInSeconds: 4, sourceOutSeconds: 6, timelineStartFrame: 125)
        let reference = ReferenceVideoClip(path: "/private/inert-reference.mov", sourceInSeconds: 0, sourceOutSeconds: 80, timelineStartFrame: 100)
        value.project.scenes = [.init(name: "Recorded section", startFrame: 100, durationFrames: 200,
            audioPath: clip.path, videoPath: video ? reference.path : nil, videoClip: video ? reference : nil, audioClip: clip)]
        value.sceneID = value.project.scenes[0].id; value.mediaDuration = 80; value.useAudioTestClock(clock)
        primary.testItem.setPreparationStatus(.readyToPlay); audio.testItem.setPreparationStatus(.readyToPlay)
        value.mediaPlayer = primary
        if video { value.songAudioPlayback.useSongAudioTestPlayer(audio, duration: 80) }
        value.mediaMuted = false
        return (value, primary, audio, clock)
    }
    test("recorded audio with video honors delayed start source In and exact source Out") {
        let (value, primary, audio, clock) = setup(video: true)
        value.audioTestSample(position: 110.0 / 25, at: 0); primary.position = 0.4; audio.position = 4
        value.syncMedia(); try require(audio.rate == 0 && primary.rate == 1 && primary.isMuted, "Audio played before its timeline start or fell back to video audio")
        clock.now = 0.2; value.audioTestSample(position: 125.0 / 25, at: clock.now); primary.position = 1; audio.position = 4
        value.syncMedia(); try require(audio.rate == 1 && audio.seeks.isEmpty, "Recorded source In did not start the existing audio decoder")
        clock.now = 2.2; value.audioTestSample(position: 175.0 / 25, at: clock.now); primary.position = 3; audio.position = 6
        value.syncMedia(); try require(audio.rate == 0 && primary.rate == 1 && primary.isMuted, "Audio crossed source Out or changed video listening policy")
        value.stop(); value.mediaPlayer = nil; value.songAudioPlayback.load(path: nil)
    }
    test("audio-only recorded clip seeks source In plus its timeline offset") {
        let (value, primary, _, clock) = setup(video: false)
        clock.now = 0.1; value.audioTestSample(position: 150.0 / 25, at: clock.now); primary.position = 0
        value.syncMedia(forceSeek: true)
        try require(primary.seeks == [5], "Audio-only recorded clip ignored source In or delayed timeline placement")
        clock.now = 0.2; value.audioTestSample(position: 180.0 / 25, at: clock.now); value.syncMedia()
        try require(primary.rate == 0 && value.mediaInRange == false, "Audio-only recording played past source Out")
        value.stop(); value.mediaPlayer = nil
    }
    test("one recording remains continuous across adjacent songs without replacing or seeking its player") {
        let value = recordingStore(), player = AudioContinuityPlayer(), clock = AudioContinuityInstant(), path = "/private/inert-continuous.wav"
        value.project.scenes = [
            .init(name: "A", startFrame: 100, durationFrames: 100, audioPath: path, audioClip: .init(path: path, sourceInSeconds: 0, sourceOutSeconds: 4, timelineStartFrame: 100)),
            .init(name: "B", startFrame: 200, durationFrames: 100, audioPath: path, audioClip: .init(path: path, sourceInSeconds: 4, sourceOutSeconds: 8, timelineStartFrame: 200))
        ]
        value.sceneID = value.project.scenes[0].id; value.mediaDuration = 10; value.useAudioTestClock(clock)
        player.testItem.setPreparationStatus(.readyToPlay); player.position = 3.999; value.mediaPlayer = player; value.mediaMuted = false
        value.retainRecordedAudioTestPath(path, sceneID: value.sceneID!)
        value.audioTestSample(position: (100.0 / 25) + 3.999, at: 0); value.syncMedia()
        clock.now = 0.011; player.position = 4.01
        value.audioTestSample(position: (100.0 / 25) + 4.01, at: clock.now)
        value.selectScene(value.project.scenes[1].id, seekToStart: false)
        try require(value.mediaPlayer === player && player.seeks.isEmpty && player.writes == [1], "Adjacent song caused a periodic cut in continuous recorded audio")
        try require(player.underlyingMuted, "Inert recorded-audio player reached a physical audio output")
        value.stop(); value.mediaPlayer = nil
    }
    test("recorded audio offset stays continuous through repeated decoder jitter") {
        let (value, primary, audio, clock) = setup(video: true)
        value.project.scenes[0].durationFrames = 10_000
        value.project.scenes[0].audioClip?.sourceOutSeconds = 400
        value.mediaDuration = 400; value.songAudioPlayback.useSongAudioTestPlayer(audio, duration: 400)
        value.audioTestSample(position: 125.0 / 25, at: 0); primary.position = 1; audio.position = 4; value.syncMedia()
        for index in 1...9_000 {
            clock.now = Double(index) / 50
            value.audioTestSample(position: 125.0 / 25 + clock.now, at: clock.now)
            audio.position = 4 + clock.now - 0.6 * sin(2 * .pi * clock.now / 5)
            primary.position = 1 + clock.now
            audio.control = index % 250 < 25 ? .waitingToPlayAtSpecifiedRate : .playing
            audio.testRate = index % 250 < 25 ? 0 : 1
            value.syncMedia()
        }
        try require(audio.seeks.isEmpty && audio.writes == [1], "Source In mapping reintroduced repeating hard seeks or native rate writes")
        value.stop(); value.mediaPlayer = nil; value.songAudioPlayback.load(path: nil)
    }
}
