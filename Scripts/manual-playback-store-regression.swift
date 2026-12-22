// Actual AppStore integration with inert Conductor and isolated preferences.
@MainActor func runManualPlaybackStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    test("manual playback speed clamps to supported limits and ignores nonfinite requests") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo()), original = store.project
            store.setPlaybackSpeed(0); store.setPlaybackSpeed(99); store.setPlaybackSpeed(1.25)
            store.setPlaybackSpeed(.nan); store.setPlaybackSpeed(.infinity); store.setPlaybackSpeed(-.infinity)
            try require(store.fake.speedRequests == [0.25, 8, 1.25], "Playback accepted an unsafe speed or failed to clamp its limits")
            try require(store.project == original && !store.dirty, "Playback speed edited show data")
        }
    }
    test("LTC following and rehearsal REC block manual speed and nudges while LTC monitoring permits them") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.ltcActive = true; store.setPlaybackSpeed(1.2); store.beginSpeedNudge(faster: true, token: UUID())
            store.ltcActive = false; store.recording = true; store.setPlaybackSpeed(0.8); store.beginSpeedNudge(faster: false, token: UUID())
            try require(store.fake.speedRequests.isEmpty && store.fake.nudges.isEmpty, "Manual speed changed while LTC or rehearsal recording owned the clock")
            store.recording = false; store.ltcMonitoring = true
            store.setPlaybackSpeed(1.2); store.beginSpeedNudge(faster: true, token: UUID())
            try require(store.fake.speedRequests == [1.2] && store.fake.nudges.count == 1, "Monitor-only LTC incorrectly locked manual clock control")
        }
    }
    test("temporary speed nudges use the operator percentage base speed tokens and current project identity") {
        try withPreferencesFixture { preferences, _, _ in
            preferences.update { $0.speedNudgePercent = 12.5 }
            let store = AppStore(preferences: preferences, initialProject: .demo())
            var reading = store.reading; reading.playbackSpeed = 1.35; reading.basePlaybackSpeed = 1.2; store.apply(reading)
            let faster = UUID(), slower = UUID(), projectID = store.project.id
            store.beginSpeedNudge(faster: true, token: faster); store.beginSpeedNudge(faster: false, token: slower)
            let requests = store.fake.nudges
            try require(requests.count == 2 && abs(requests[0].0 - 1.35) < 0.0001 && abs(requests[1].0 - 1.05) < 0.0001, "Nudges compounded the effective speed or ignored the operator percentage")
            try require(requests[0].1 == faster && requests[1].1 == slower && requests.allSatisfy { $0.2 == projectID }, "Nudge token or project scope was not forwarded")
            store.ltcActive = true
            store.endSpeedNudge(token: faster); store.endSpeedNudge(token: slower)
            try require(store.fake.endedNudges == [faster, slower], "LTC prevented held nudge buttons from releasing their tokens")
        }
    }
    test("temporary speed nudges stay within limits at both extremes") {
        try withPreferencesFixture { preferences, _, _ in
            preferences.update { $0.speedNudgePercent = 50 }
            let store = AppStore(preferences: preferences, initialProject: .demo())
            var reading = store.reading; reading.playbackSpeed = 1.9; reading.basePlaybackSpeed = 1.9; store.apply(reading)
            store.beginSpeedNudge(faster: true, token: UUID())
            reading.playbackSpeed = 0.25; reading.basePlaybackSpeed = 0.25; store.apply(reading)
            store.beginSpeedNudge(faster: false, token: UUID())
            try require(store.fake.nudges.count == 2 && abs(store.fake.nudges[0].0 - 2.85) < 0.000_001 && store.fake.nudges[1].0 == 0.25, "Temporary nudge exceeded a safe manual playback speed")
        }
    }
    test("received effective and base speed reach the interface and native clock interpolation independently") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo()), original = store.project
            var reading = store.reading
            reading.frame = 120; reading.running = true; reading.playbackSpeed = 1.32; reading.basePlaybackSpeed = 1.2
            reading.sampledAt = ProcessInfo.processInfo.systemUptime; store.apply(reading)
            try require(store.playbackSpeed == 1.32 && store.basePlaybackSpeed == 1.2 && store.playback.sample.playbackSpeed == 1.32, "Base/effective speed did not propagate to the UI and native clock")
            let expected = 120 + store.project.frameRate.actual * 0.04 * 1.32
            try require(abs(store.playback.sample.visualFrame(at: reading.sampledAt + 0.04) - expected) < 0.01, "Native timecode interpolation kept its normal speed during a nudge")
            reading.running = false; reading.playbackSpeed = 0.5; reading.basePlaybackSpeed = 0.5; store.apply(reading)
            try require(store.playback.sample.visualFrame(at: reading.sampledAt + 1) == 120 && !store.playing, "Stopped playback continued visual movement")
            try require(store.project == original && !store.dirty, "Clock feedback dirtied the project")
        }
    }
    test("new-shot duration uses the operator preference and fractional actual FPS while explicit shots keep their duration") {
        try withPreferencesFixture { preferences, _, _ in
            preferences.update { $0.newShotSeconds = 60 }
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.project = .init(frameRate: .fps2997DF, sources: [.init(id: 1, inputID: 1, name: "Camera")], scenes: [.init(name: "Song", startFrame: 100, durationFrames: 10_000)])
            store.sceneID = store.project.scenes[0].id; store.frame = 500; store.selectedSourceID = 1
            store.addShot()
            let added = try requireValue(store.selectedShot, "Configured shot was not created")
            try require(added.startFrame == 500 && added.durationFrames == 1798, "New shot used nominal30FPS or ignored the configured60seconds")
            let supplied = Shot(sourceID: 1, startFrame: 5000, durationFrames: 42, title: "Explicit")
            store.addShot(supplied)
            try require(store.selectedShot?.id == supplied.id && store.selectedShot?.durationFrames == 42, "Configured default replaced an explicitly supplied duration")
            preferences.update { $0.newShotSeconds = 0 }
            store.project.frameRate = .fps24; store.frame = 6000; store.addShot()
            try require(store.selectedShot?.durationFrames == 1, "Minimum configured duration created a zero-frame shot")
        }
    }
    test("locked shot creation and deletion preserve the existing selection and project") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.project = preferencesProject(); store.sceneID = store.project.scenes[0].id
            let selected = store.project.scenes[0].shots[0].id; store.selectedShotID = selected
            store.automationState = "Armed"; store.project.settings.editWhileArmed = false
            store.frame = 150; let original = store.project
            store.addShot()
            try require(store.project == original && store.selectedShotID == selected && !store.dirty, "Rejected shot creation left a phantom selected cue or changed the show")
            store.deleteShot()
            try require(store.project == original && store.selectedShotID == selected && !store.dirty, "Rejected shot deletion cleared the existing selection or changed the show")
        }
    }
}
