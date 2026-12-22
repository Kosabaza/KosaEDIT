// Real AppStore metadata and REC callback paths, with inert hardware adapters.
@MainActor func runRecordingDefaultTitleStoreRegressions(
    test: (String, @MainActor () throws -> Void) -> Void,
    testAsync: (String, @MainActor () async throws -> Void) async -> Void
) async {
    test("recording default title while ARM and REC is metadata only") {
        let store = recordingStore()
        store.automationState = "Armed"; store.recording = true; store.playing = true; store.ltcActive = true
        store.selectedShotID = store.project.scenes[0].shots[0].id
        var clock = store.playback.sample; clock.visualPosition = 120.75; store.playback.apply(clock)
        let original = store.project, updates = store.fake.updates, selection = store.selectedShotID
        let snapshot = store.snapshot, seeks = store.fake.seekRequests
        try require(store.updateSourceDefaultShotTitle(1, to: " \n Wide shot 🎥 \t ", projectID: original.id), "ARM/REC blocked safe metadata")
        var expected = original; expected.sources[0].defaultShotTitle = "Wide shot 🎥"
        try require(store.project == expected && store.dirty, "Default title changed existing cues or routing")
        try require(store.isArmed && store.recording && store.playing && store.ltcActive && store.frame == 120 && store.playback.sample.visualPosition == 120.75, "Metadata commit changed transport or LTC")
        try require(store.fake.updates == updates && store.fake.seekRequests == seeks && store.snapshot == snapshot && store.selectedShotID == selection, "Metadata commit changed live outputs or selection")
        store.flushRecovery()
        let recovered = try ProjectIO.load(from: store.testRecoveryURL)
        try require(recovered.sources[0].defaultShotTitle == "Wide shot 🎥", "Recovery did not contain the per-camera default")
    }
    test("default title metadata has one Undo Redo while armed and recording") {
        let store = recordingStore(); store.automationState = "Armed"; store.recording = true; store.playing = true
        let original = store.project, updates = store.fake.updates
        try require(store.updateSourceDefaultShotTitle(1, to: "Singer close", projectID: original.id), "Default edit failed")
        let edited = store.project
        store.undo(); try require(store.project == original, "One Undo failed to restore default")
        store.undo(); try require(store.project == original, "One commit created duplicate history")
        store.redo(); try require(store.project == edited, "Redo failed to restore default")
        try require(store.fake.updates == updates && store.isArmed && store.recording && store.playing, "Metadata history disturbed conductor")
        store.flushRecovery()
    }
    test("default title commit Undo Redo retain reference player and its pending seek") {
        let store = recordingStore(), player = AudioContinuityPlayer()
        store.mediaPlayer = player; store.mediaDuration = 40
        store.project.scenes[0].videoPath = "/private/tmp/metadata-only-reference.mov"
        store.frame = 120
        store.syncMedia(frame: 120, forceSeek: true)
        let original = store.project, pending = store.queuedMediaSeek, inFlight = store.mediaSeekInFlight
        let seeks = player.seeks, writes = player.writes, pauses = player.pauses, updates = store.fake.updates
        try require(store.updateSourceDefaultShotTitle(1, to: "Safe media metadata", projectID: original.id), "Default edit failed")
        store.undo(); try require(store.project == original, "Default Undo failed")
        store.redo()
        try require(store.mediaPlayer === player && store.queuedMediaSeek == pending && store.mediaSeekInFlight == inFlight, "Metadata history replaced player or pending command")
        try require(player.seeks == seeks && player.writes == writes && player.pauses == pauses && store.fake.updates == updates, "Metadata history restarted media or conductor")
        store.mediaPlayer = nil; store.flushRecovery()
    }
    test("default metadata Undo cannot cross an earlier input mapping edit while ARM") {
        let store = recordingStore()
        store.mutate { $0.sources[0].inputID = 1001 }
        let mapped = store.project
        store.automationState = "Armed"
        let updates = store.fake.updates
        try require(store.updateSourceDefaultShotTitle(1, to: "Safe default", projectID: mapped.id), "Metadata was blocked")
        store.undo(); try require(store.project == mapped, "Default Undo altered input mapping")
        store.undo(); try require(store.project == mapped && store.fake.updates == updates, "Metadata classification bypassed armed routing lock")
        store.redo(); try require(store.source(1)?.defaultShotTitle == "Safe default" && store.source(1)?.inputID == 1001, "Blocked mapping Undo destroyed metadata Redo")
        store.flushRecovery()
    }
    test("same normalized recording default is a clean no-op") {
        let store = recordingStore(); store.project.sources[0].defaultShotTitle = "Wide"
        let original = store.project, updates = store.fake.updates
        try require(store.updateSourceDefaultShotTitle(1, to: "  Wide  ", projectID: original.id, expectedTitle: "Wide"), "Normalized same-value edit failed")
        try require(store.project == original && !store.dirty && store.fake.updates == updates, "No-op made project dirty")
        store.undo(); try require(store.project == original, "No-op consumed Undo")
    }
    test("stale project ID rejects recording default without touching current project") {
        let store = recordingStore(), before = storeProjectForDefaultFixture()
        let current = store.project
        try require(!store.updateSourceDefaultShotTitle(1, to: "Wrong project", projectID: before.id), "Stale project ID was accepted")
        try require(store.project == current && !store.dirty && store.fake.updates == 0, "Stale editor changed current project")
    }
    test("stale expected default rejects competing draft and missing source is not recreated") {
        let store = recordingStore(); store.project.sources[0].defaultShotTitle = "New default"
        let current = store.project
        try require(!store.updateSourceDefaultShotTitle(1, to: "Stale default", projectID: current.id, expectedTitle: "Old default"), "Competing edit overwritten")
        try require(store.project == current && !store.dirty, "Stale expected title changed project")
        store.project.sources.removeAll { $0.id == 1 }
        let removed = store.project
        try require(!store.updateSourceDefaultShotTitle(1, to: "Deleted camera", projectID: removed.id), "Deleted source recreated")
        try require(store.project == removed && !store.dirty, "Missing source changed another camera")
    }
    test("recording default editor rejects opening or saving document") {
        let store = recordingStore()
        for phase in [ProjectDocumentActivity.opening, .saving] {
            store.projectDocumentActivity = phase
            let current = store.project
            try require(!store.updateSourceDefaultShotTitle(1, to: "Busy", projectID: current.id), "Busy document accepted metadata")
            try require(store.project == current && !store.dirty, "Busy guard changed document")
        }
    }
    test("password-locked project rejects recording default and metadata history") {
        let store = recordingStore()
        try require(store.updateSourceDefaultShotTitle(1, to: "Before lock", projectID: store.project.id), "Setup failed")
        store.project.editProtection = try ProjectEditProtection.make(password: "Fixture default title 092")
        store.lockProject()
        let current = store.project, updates = store.fake.updates
        try require(!store.updateSourceDefaultShotTitle(1, to: "Forbidden", projectID: current.id), "Locked project accepted default")
        store.undo(); store.redo()
        try require(store.project == current && store.isProjectLocked && store.fake.updates == updates, "Default history bypassed password")
        store.flushRecovery()
    }
    test("invalid recording defaults reject atomically without history") {
        let store = recordingStore()
        let original = store.project
        for title in ["One\nTwo", "One\tTwo", "One\u{0000}", String(repeating: "🎥", count: 1025)] {
            try require(!store.updateSourceDefaultShotTitle(1, to: title, projectID: original.id), "Invalid default accepted")
            try require(store.project == original && !store.dirty && store.fake.updates == 0, "Invalid title changed state")
        }
        store.undo(); try require(store.project == original, "Rejected edit consumed Undo")
    }
    test("REC Program Preview and AUX use current per-source default by physical input ID") {
        for route in [SwitcherRoute(), .init(kind: .program, index: 1), .init(kind: .preview, index: 1), .init(kind: .aux, index: 5)] {
            let store = recordingStore()
            store.project.sources[1].inputID = 1002
            store.project.sources[1].defaultShotTitle = "Drummer close"
            let old = store.project.scenes[0].shots
            store.recorded(projectID: store.project.id, sceneID: store.sceneID, route: route, input: 1002, start: 120, duration: 25)
            let recorded = store.shots.filter { $0.notes == "Recorded manual switch" }
            try require(recorded.count == 1 && recorded[0].sourceID == 2 && recorded[0].route == route && recorded[0].title == "Drummer close", "Route \(route.label) failed physical-input mapping or title")
            try require(recorded[0].startFrame == 120 && recorded[0].durationFrames == 25, "Default title changed timing")
            for shot in store.shots where shot.notes != "Recorded manual switch" {
                try require(old.contains { $0.title == shot.title && $0.notes == shot.notes && $0.sourceID == shot.sourceID && $0.route == shot.route }, "REC renamed existing cue fragments")
            }
            store.flushRecovery()
        }
    }
    test("REC empty default uses latest camera name while explicit custom survives renaming") {
        let store = recordingStore(), id = store.project.id
        try require(store.renameSource(2, to: "Latest camera label"), "Rename failed")
        store.recorded(projectID: id, sceneID: store.sceneID, input: 2, start: 110, duration: 10)
        try require(store.shots.first { $0.startFrame == 110 && $0.notes == "Recorded manual switch" }?.title == "Latest camera label", "Empty default was not dynamic")
        try require(store.updateSourceDefaultShotTitle(2, to: "Explicit close", projectID: id), "Custom failed")
        try require(store.renameSource(2, to: "New label"), "Second rename failed")
        store.recorded(projectID: id, sceneID: store.sceneID, input: 2, start: 130, duration: 10)
        try require(store.shots.first { $0.startFrame == 130 && $0.notes == "Recorded manual switch" }?.title == "Explicit close", "Rename replaced custom default")
        try require(store.shots.first { $0.startFrame == 110 && $0.notes == "Recorded manual switch" }?.title == "Latest camera label", "Changing default retroactively renamed existing cue")
        store.flushRecovery()
    }
    test("clearing default restores current name for next REC without altering prior blocks") {
        let store = recordingStore(), id = store.project.id
        try require(store.updateSourceDefaultShotTitle(2, to: "Custom", projectID: id), "Setup failed")
        store.recorded(projectID: id, sceneID: store.sceneID, input: 2, start: 110, duration: 10)
        try require(store.updateSourceDefaultShotTitle(2, to: " \t\n ", projectID: id), "Clear failed")
        store.recorded(projectID: id, sceneID: store.sceneID, input: 2, start: 130, duration: 10)
        try require(store.shots.first { $0.startFrame == 110 && $0.notes == "Recorded manual switch" }?.title == "Custom", "Clear rewrote prior title")
        try require(store.shots.first { $0.startFrame == 130 && $0.notes == "Recorded manual switch" }?.title == "CAM 2", "Clear did not use camera label")
        store.flushRecovery()
    }
    test("Companion camera rename and variable import preserve recording default") {
        let store = recordingStore(); store.project.sources[0].defaultShotTitle = "Keep custom one"; store.project.sources[1].defaultShotTitle = "Keep custom two"
        try require(store.performRemoteCommand(.renameCamera(sourceID: 1, name: "Remote one")) == .accepted, "Remote rename failed")
        try require(store.performRemoteCommand(.syncCameraNames([.init(sourceID: 1, name: "ATEM wide"), .init(sourceID: 2, name: "ATEM close")])) == .accepted, "Remote import failed")
        try require(store.project.sources.map(\.name) == ["ATEM wide", "ATEM close"] && store.project.sources.map(\.defaultShotTitle) == ["Keep custom one", "Keep custom two"], "Companion import overwrote camera defaults")
        store.flushRecovery()
    }
    test("unmapped input or stale REC callback cannot create a mislabeled tile") {
        let store = recordingStore(), original = storeProjectForDefaultFixture()
        store.project.sources[0].defaultShotTitle = "Wide"
        let current = store.project
        store.recorded(projectID: current.id, sceneID: store.sceneID, input: 9009, start: 120, duration: 10)
        store.recorded(projectID: original.id, sceneID: store.sceneID, input: 1, start: 120, duration: 10)
        try require(store.project == current && !store.dirty && store.fake.updates == 0, "Unmapped/stale REC created cue or metadata")
        try require(store.logs.first?.text.contains("unmapped") == true, "Unmapped input lost diagnostic")
    }
    test("auto-setlist REC splitting retains one title and each song timing") {
        let store = recordingStore()
        store.project.settings.autoScene = true
        store.project.scenes.append(.init(name: "Next", startFrame: 200, durationFrames: 100))
        store.project.sources[1].defaultShotTitle = "Singer close"
        store.recorded(projectID: store.project.id, sceneID: nil, route: .init(kind: .aux, index: 1), input: 2, start: 190, duration: 30)
        let clips = store.project.scenes.flatMap(\.shots).filter { $0.notes == "Recorded manual switch" }
        try require(clips.count == 2 && clips.allSatisfy { $0.title == "Singer close" && $0.sourceID == 2 && $0.route == .init(kind: .aux, index: 1) }, "REC song splitting changed naming")
        try require(clips.map(\.startFrame) == [190, 200] && clips.map(\.durationFrames) == [10, 20], "REC song splitting changed timing")
        store.flushRecovery()
    }
    await testAsync("queued final REC callback uses current default after REC stops") {
        let store = recordingStore(), id = store.project.id
        store.recording = true
        store.fake.onSessionRecord?(store.documentSessionID, id, store.sceneID, .init(kind: .preview), 2, 150, 20)
        try require(store.updateSourceDefaultShotTitle(2, to: "Final close", projectID: id), "REC default edit failed")
        store.recording = false
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        let recorded = store.shots.filter { $0.notes == "Recorded manual switch" }
        try require(recorded.count == 1 && recorded[0].title == "Final close" && recorded[0].route.kind == .preview, "Final callback was dropped or used stale title")
        try require(!store.recording, "Final callback restarted REC")
        store.flushRecovery()
    }
}

private func storeProjectForDefaultFixture() -> ShowProject { .init(name: "Other project") }
