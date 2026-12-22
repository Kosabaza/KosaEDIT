// Appended to the isolated, inert AppStore regression binary. Every document
// and preferences suite below is private to the test; no live I/O is started.
@MainActor private func withProjectContextV095Fixture(
    _ body: (UserPreferencesStore, URL) async throws -> Void
) async throws {
    let suite = "pl.kosa.KosaEdit.tests.ProjectContext095." + UUID().uuidString
    guard let defaults = UserDefaults(suiteName: suite) else { throw AppStoreTestFailure("Cannot isolate project context preferences") }
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: folder) }
    try await body(UserPreferencesStore(defaults: defaults), folder)
}

private func projectContextV095Fixture() -> ShowProject {
    .init(name: "Production A", sources: [
        .init(id: 1, inputID: 1, name: "A wide", defaultShotTitle: "Recorded wide"),
        .init(id: 2, inputID: 2, name: "A vocal", defaultShotTitle: "Recorded vocal")
    ], scenes: [.init(name: "Song A", startFrame: 100, durationFrames: 300,
                     shots: [.init(sourceID: 1, startFrame: 125, durationFrames: 75, title: "A first", notes: "A instructions")],
                     markers: [.init(frame: 150, title: "A marker")],
                     songDescription: "A operator notes", colorLabel: .blue)])
}

private func projectContextV095Second(_ original: ShowProject) -> ShowProject {
    var second = original
    second.name = "Production B"
    second.sources[0].name = "B stage"; second.sources[1].name = "B drums"
    second.scenes[0].name = "Song B"; second.scenes[0].startFrame = 500
    second.scenes[0].songDescription = "B operator notes"; second.scenes[0].colorLabel = .orange
    second.scenes[0].shots[0].sourceID = 2; second.scenes[0].shots[0].startFrame = 525
    second.scenes[0].shots[0].title = "B first"; second.scenes[0].shots[0].notes = "B instructions"
    second.scenes[0].markers[0].frame = 550; second.scenes[0].markers[0].title = "B marker"
    return second
}

private func projectContextV095Saved(_ project: ShowProject, frame: Int64, host: String) throws -> ShowProject {
    var saved = project, config = ProjectApplicationConfiguration()
    config.selectedSceneID = project.scenes.first?.id; config.selectedSourceID = 2
    config.playheadFrame = frame; config.switcherHost = host
    config.audioRecording = .init(deviceUID: "offline-input-\(host)", deviceName: "Private interface", channel: 1,
                                  channelCount: 1, directoryPath: "/private/test-recordings")
    saved.applicationSettings = try config.encoded()
    return saved
}

@MainActor private func projectContextV095Drain() async {
    await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
    await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
}

@MainActor func runProjectContextV095StoreRegressions(
    test: (String, @MainActor () throws -> Void) -> Void,
    testAsync: (String, @MainActor () async throws -> Void) async -> Void
) async {
    test("fresh startup uses ten cameras an empty timeline and a disarmed virtual mixer") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences)
            try require(store.project.sources.count == 10 && store.project.scenes.isEmpty && store.allShots.isEmpty,
                        "Startup still installs demo songs or incomplete camera mappings")
            try require(store.project.sources.map(\.inputID) == (1...10).map(UInt64.init), "Starter camera input mapping is not sequential")
            try require(store.simulation && !store.isArmed && !store.playing && !store.recording && !store.ltcActive,
                        "Fresh startup unexpectedly starts live control")
            try require(store.sceneID == nil && store.selectedShotID == nil && store.frame == 0 && store.documentURL == nil,
                        "Fresh startup retained a demo selection or playhead")
        }
    }
    test("new project clears the prior timeline selection transport and document epoch") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: projectContextV095Fixture())
            store.sceneID = store.project.scenes[0].id; store.selectedShotID = store.project.scenes[0].shots[0].id
            store.selectedSourceID = 2; store.frame = 175; store.playing = true; store.automationState = "Armed"
            var transport = store.reading; transport.playbackSpeed = -2; transport.basePlaybackSpeed = -2
            store.apply(transport)
            store.setSimulation(false); store.audioRecording.configuration = .init(deviceUID: "old-device", channel: 1)
            store.persistProjectConfiguration(markDirty: false); store.dirty = false
            let oldID = store.project.id, oldSession = store.documentSessionID
            store.newProject()
            try require(store.project.id != oldID && store.documentSessionID != oldSession, "New project reused its preceding document identity")
            try require(store.project.sources.count == 10 && store.source(1)?.name == "Camera 1" && store.project.scenes.isEmpty && store.allShots.isEmpty,
                        "New project retained old cameras or timeline contents")
            try require(store.sceneID == nil && store.selectedShotID == nil && store.selectedSourceID == 1 && store.frame == 0,
                        "New project retained a selected song shot camera or playhead")
            try require(store.simulation && !store.isArmed && !store.playing && !store.recording && store.playbackSpeed == 1 && store.basePlaybackSpeed == 1 && !store.dirty,
                        "New project did not stop and reset transport to rehearsal mode")
            try require(store.audioRecording.configuration == AudioRecordingOptions(), "New project retained the preceding input recording configuration")
            store.flushRecovery()
        }
    }
    test("switching equal UUID documents replaces cached timeline metadata mappings and absolute time") {
        try withPreferencesFixture { preferences, _, folder in
            let first = projectContextV095Fixture(), second = projectContextV095Second(first)
            let a = folder.appendingPathComponent("A.kosaedit"), b = folder.appendingPathComponent("B.kosaedit")
            try ProjectIO.save(projectContextV095Saved(first, frame: 160, host: "192.0.2.10"), to: a)
            try ProjectIO.save(projectContextV095Saved(second, frame: 560, host: "192.0.2.11"), to: b)
            let store = AppStore(preferences: preferences)
            store.testLoadAndWait(a); let sessionA = store.documentSessionID
            _ = store.allShots; _ = store.sortedMarkers; _ = store.source(2)
            store.selectedShotID = first.scenes[0].shots[0].id; store.testLoadAndWait(b)
            try require(store.project.id == first.id && store.sceneID == first.scenes[0].id && store.documentSessionID != sessionA,
                        "Reopened same UUID document did not refresh its document epoch")
            try require(store.allShots == second.scenes[0].shots && store.shots.first?.title == "B first" && store.shots.first?.sourceID == 2 && store.shots.first?.startFrame == 525,
                        "Timeline presentation cache still shows the previous document")
            try require(store.sortedMarkers == second.scenes[0].markers && store.source(2)?.name == "B drums" && store.scene?.songDescription == "B operator notes" && store.scene?.colorLabel == .orange,
                        "Marker camera or song metadata presentation remained stale")
            try require(store.frame == 560 && store.selectedShotID == nil && store.host == "192.0.2.11" && store.documentURL == b && !store.dirty,
                        "Second project selection or configuration was not installed")
            try require(store.audioRecording.configuration.deviceUID == "offline-input-192.0.2.11" && store.audioRecording.configuration.channel == 1,
                        "Second project retained the preceding audio recording device or channel")
            store.flushRecovery()
        }
    }
    test("saved project retains song metadata media segments and independent audio recording settings") {
        try withPreferencesFixture { preferences, _, folder in
            var project = projectContextV095Fixture()
            project.scenes[0].audioPath = folder.appendingPathComponent("linked music.wav").path
            project.scenes[0].audioPlaybackSource = .songAudio
            project.scenes[0].videoClip = .init(path: folder.appendingPathComponent("camera.MXF").path,
                                                sourceInSeconds: 12.25, sourceOutSeconds: 19.75, timelineStartFrame: 110,
                                                proxyPath: folder.appendingPathComponent("proxy.mov").path)
            project.scenes[0].videoPath = project.scenes[0].videoClip?.path
            let store = AppStore(preferences: preferences, initialProject: project)
            let recording = AudioRecordingOptions(deviceUID: "test-scarlett-uid", deviceName: "Test Scarlett 4th generation",
                                                   channel: 1, channelCount: 1, directoryPath: folder.appendingPathComponent("takes").path)
            store.audioRecording.configuration = recording
            store.host = "192.0.2.25"; store.remoteToken = "private-fixture-token-last-character-Z"
            store.documentURL = folder.appendingPathComponent("Saved.kosaedit"); store.save(synchronously: true)
            let saved = try ProjectIO.load(from: store.documentURL!)
            let settings = try ProjectApplicationConfiguration.decode(try requireValue(saved.applicationSettings, "Missing recording preferences"))
            try require(saved.scenes == project.scenes && saved.sources == project.sources, "Saving changed shot times media segments song notes or labels")
            try require(settings.audioRecording == recording && settings.switcherHost == "192.0.2.25" && settings.accessToken.hasSuffix("Z"),
                        "Input recording selection or last network edit was omitted from saved configuration")
            try require(store.projectDocumentActivity == .saved && !store.dirty, "Synchronous save did not confirm the saved document")
            store.flushRecovery()
        }
    }
    test("old document clock sample is rejected despite matching project UUID and frame rate") {
        try withPreferencesFixture { preferences, _, folder in
            let first = projectContextV095Fixture(), store = AppStore(preferences: preferences, initialProject: first)
            var delayed = store.reading
            delayed.documentSessionID = store.documentSessionID; delayed.projectID = first.id; delayed.frameRate = first.frameRate
            delayed.frame = 399; delayed.state = "Armed"; delayed.clock = "LTC locked"; delayed.running = true
            delayed.recording = true; delayed.ltcActive = true; delayed.activeShotIDs = [first.scenes[0].shots[0].id]
            let url = folder.appendingPathComponent("Reopened.kosaedit")
            try ProjectIO.save(projectContextV095Saved(first, frame: 150, host: "192.0.2.30"), to: url)
            store.testLoadAndWait(url); let currentSession = store.documentSessionID
            store.apply(delayed)
            try require(store.frame == 150 && !store.isArmed && !store.playing && !store.recording && !store.ltcActive && store.activeShotIDs.isEmpty,
                        "Late same-UUID clock sample revived preceding document transport")
            var current = store.reading; current.documentSessionID = currentSession; current.projectID = first.id; current.frameRate = first.frameRate
            current.frame = 170; current.state = "Disarmed"; current.transportCommandID = store.fake.seekCommandRequests.last?.2
            store.apply(current)
            try require(store.frame == 170, "Current document sample was incorrectly rejected")
            store.flushRecovery()
        }
    }
    test("old microphone permission replies cannot start LTC after reopening the same project UUID") {
        try withPreferencesFixture { preferences, _, folder in
            let project = projectContextV095Fixture(), store = AppStore(preferences: preferences, initialProject: project)
            store.audioDevices = [.init(id: 71, name: "Private LTC input", channels: 2, uid: "private-ltc-input")]
            store.audioDeviceID = 71; store.audioChannel = 1
            let oldSession = store.documentSessionID
            var reopened = try projectContextV095Saved(project, frame: 150, host: "192.0.2.60")
            var configuration = try ProjectApplicationConfiguration.decode(try requireValue(reopened.applicationSettings, "Missing saved microphone fixture"))
            configuration.audioDeviceID = 71; configuration.audioDeviceUID = "private-ltc-input"
            configuration.audioDeviceName = "Private LTC input"; configuration.audioChannel = 1
            reopened.applicationSettings = try configuration.encoded()
            let url = folder.appendingPathComponent("ReopenedPermission.kosaedit")
            try ProjectIO.save(reopened, to: url); store.testLoadAndWait(url)
            store.errorMessage = "Current document operation message"
            let before = store.project, beforeFrame = store.frame
            let followStarts = store.fake.ltcStarts.count, monitorStarts = store.fake.ltcMonitorStarts.count
            for follow in [true, false] {
                for granted in [true, false] {
                    let accepted = store.completeLTCAuthorization(granted: granted, follow: follow, projectID: project.id,
                        frameRate: project.frameRate, deviceID: 71, channel: 1, documentSessionID: oldSession)
                    try require(!accepted && store.fake.ltcStarts.count == followStarts && store.fake.ltcMonitorStarts.count == monitorStarts,
                                "An earlier document permission completion started Follow LTC or monitoring")
                    try require(store.project == before && store.frame == beforeFrame && store.errorMessage == "Current document operation message" && !store.ltcActive && !store.ltcMonitoring,
                                "An old granted or denied permission result changed the replacement show or its message")
                }
            }
            let followAccepted = store.completeLTCAuthorization(granted: true, follow: true, projectID: project.id,
                frameRate: project.frameRate, deviceID: 71, channel: 1, documentSessionID: store.documentSessionID)
            let monitorAccepted = store.completeLTCAuthorization(granted: true, follow: false, projectID: project.id,
                frameRate: project.frameRate, deviceID: 71, channel: 1, documentSessionID: store.documentSessionID)
            try require(followAccepted && monitorAccepted && store.fake.ltcStarts.count == followStarts + 1 && store.fake.ltcMonitorStarts.count == monitorStarts + 1,
                        "A permission reply for the current document did not launch its selected LTC mode")
            store.flushRecovery()
        }
    }
    await testAsync("queued display callback cannot overwrite a newly reopened same UUID timeline") {
        try await withProjectContextV095Fixture { preferences, folder in
            let first = projectContextV095Fixture(), store = AppStore(preferences: preferences, initialProject: first)
            var queued = store.reading
            queued.documentSessionID = store.documentSessionID; queued.projectID = first.id; queued.frameRate = first.frameRate
            queued.frame = 380; queued.state = "Armed"; queued.clock = "LTC locked"; queued.running = true; queued.ltcActive = true
            store.fake.onUpdate?(queued)
            let second = projectContextV095Second(first), url = folder.appendingPathComponent("Replacement.kosaedit")
            try ProjectIO.save(projectContextV095Saved(second, frame: 550, host: "192.0.2.40"), to: url)
            store.testLoadAndWait(url)
            await projectContextV095Drain()
            try require(store.frame == 550 && store.scene?.name == "Song B" && !store.isArmed && !store.playing && !store.ltcActive,
                        "Main queue delivered a preceding document sample into the newly loaded timeline")
            store.flushRecovery()
        }
    }
    await testAsync("queued rehearsal interval from the old document cannot insert into reopened same UUID song") {
        try await withProjectContextV095Fixture { preferences, folder in
            var project = projectContextV095Fixture(); project.scenes[0].shots = []
            let store = AppStore(preferences: preferences, initialProject: project), oldSession = store.documentSessionID
            let songID = project.scenes[0].id, url = folder.appendingPathComponent("ReopenedREC.kosaedit")
            try ProjectIO.save(projectContextV095Saved(project, frame: 125, host: "192.0.2.50"), to: url)
            store.fake.onSessionRecord?(oldSession, project.id, songID, .init(), 1, 110, 20)
            store.testLoadAndWait(url)
            await projectContextV095Drain()
            try require(store.allShots.isEmpty && !store.dirty, "An old queued rehearsal interval changed the reopened timeline")
            store.fake.onSessionRecord?(store.documentSessionID, project.id, songID, .init(kind: .aux, index: 1), 2, 120, 30)
            await projectContextV095Drain()
            try require(store.shots.count == 1 && store.shots[0].sourceID == 2 && store.shots[0].startFrame == 120 && store.shots[0].durationFrames == 30 && store.shots[0].route == .init(kind: .aux, index: 1),
                        "A recording interval belonging to the current document was lost")
            try require(store.shots[0].title == "Recorded vocal", "Current document recording did not apply the camera default shot title")
            store.flushRecovery()
        }
    }
    await testAsync("failed project replacement preserves the document epoch and currently cached timeline") {
        try await withProjectContextV095Fixture { preferences, folder in
            let project = projectContextV095Fixture(), store = AppStore(preferences: preferences, initialProject: project)
            let oldSession = store.documentSessionID, oldShots = store.allShots
            let url = folder.appendingPathComponent("Invalid.kosaedit")
            try Data("{\"schemaVersion\":999}".utf8).write(to: url)
            store.openProjectFile(url)
            for _ in 0..<300 where store.projectDocumentActivity.isBusy { try await Task.sleep(nanoseconds: 10_000_000) }
            try require(store.projectDocumentActivity == .failed && store.documentSessionID == oldSession && store.project == project && store.allShots == oldShots,
                        "Invalid replacement destroyed the active timeline or changed its epoch")
            store.flushRecovery()
        }
    }
}
