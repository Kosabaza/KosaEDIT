@MainActor private extension AppStore { var editorUndoCount: Int { undoHistory.count } }
@MainActor func runShotEditorStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    test("quick notes edit and its Undo Redo retain media identity and conductor timing") {
        let store = recordingStore(), shot = store.project.scenes[0].shots[0]
        store.selectedShotID = shot.id
        let updates = store.fake.updates, identity = store.referenceMediaLoadIdentity, clock = store.playback.sample
        let result = store.updateShotNotes("New cue description · Łódź", shotID: shot.id, sceneID: store.sceneID!, projectID: store.project.id, expectedNotes: shot.notes)
        try require(result && store.editorUndoCount == 1 && store.selectedShot?.notes == "New cue description · Łódź", "Notes edit was lost or produced multiple history entries")
        store.undo(); try require(store.selectedShot?.notes == shot.notes, "Notes Undo did not restore the original description")
        store.redo(); try require(store.selectedShot?.notes == "New cue description · Łódź", "Notes Redo did not restore the edited description")
        try require(store.referenceMediaLoadIdentity == identity && store.fake.updates == updates && store.playback.sample == clock, "Metadata history reloaded reference media or reset show timing")
    }
    test("duration input accepts large whole frame counts without locale grouping or partial-number coercion") {
        try require(ShotDurationInput.parse("10000") == 10_000 && ShotDurationInput.parse(" 18530 ") == 18_530 && ShotDurationInput.parse(String(Int64.max)) == Int64.max, "Valid large frame count was limited")
        for invalid in ["", "0", "-10", "1.853", "1,853", "1 853", "18.5", "abc", String(Int64.max) + "0"] {
            try require(ShotDurationInput.parse(invalid) == nil, "Invalid or grouped input \(invalid) became a different duration")
        }
    }
    test("exact duration beyond 1853 frames extends only its song in one undoable commit") {
        let store = recordingStore(), song = store.project.scenes[0], shot = store.project.scenes[0].shots[0]
        store.project.scenes[0].markers = [.init(frame: 150, title: "Marker")]
        store.project.scenes[0].videoClip = .init(path: "/private/tmp/test-reference.mov", sourceInSeconds: 2, timelineStartFrame: 100)
        let before = store.project, clock = store.playback.sample, seeks = store.fake.seekRequests
        let saved = try store.saveShotDuration(10_000, shotID: shot.id, sceneID: song.id, projectID: before.id, expectedShot: shot)
        var expected = before; expected.scenes[0].durationFrames = 10_000; expected.scenes[0].shots[0].durationFrames = 10_000
        try require(saved.durationFrames == 10_000 && store.project == expected && store.editorUndoCount == 1, "Exact duration was clamped or changed independent outputs/media/markers")
        try require(store.playback.sample == clock && store.fake.seekRequests == seeks, "Duration edit moved the show clock")
        store.undo(); try require(store.project == before, "Undo did not restore song duration and shot together")
        store.redo(); try require(store.project == expected, "Redo did not restore the long shot and its song")
        store.flushRecovery()
    }
    test("long modal add and edit extend the song while keeping independent route shots") {
        let store = recordingStore(), song = store.project.scenes[0]
        let independent = song.shots[1]
        store.newShotEditor(sceneID: song.id, sourceID: 2, start: 125, route: .init(kind: .preview))
        let add = try requireValue(store.shotEditorRequest, "Missing add draft")
        var draft = add.draft; draft.durationFrames = 8000
        let saved = try store.saveShotEditor(add, draft: draft, mode: .exact, untilNextCut: false)
        try require(saved.durationFrames == 8000 && store.project.scenes[0].durationFrames == 8025 && store.project.scenes[0].shots.contains(independent), "Long add was shortened or modified AUX")
        store.openShotEditor(saved.id)
        let edit = try requireValue(store.shotEditorRequest, "Missing edit draft")
        draft = edit.draft; draft.durationFrames = 10_000
        let edited = try store.saveShotEditor(edit, draft: draft, mode: .exact, untilNextCut: false)
        try require(edited.durationFrames == 10_000 && store.project.scenes[0].durationFrames == 10_025 && store.editorUndoCount == 2, "Modal edit failed to preserve requested long duration")
        store.flushRecovery()
    }
    test("an exact duration rejects next-song collision and same-output conflict without changing project history") {
        let store = recordingStore(), song = store.project.scenes[0], shot = store.project.scenes[0].shots[0]
        store.project.settings.autoScene = true
        let next = ShowScene(name: "Next song", startFrame: 500, durationFrames: 100, shots: [.init(sourceID: 2, startFrame: 500, durationFrames: 100, route: .init(kind: .aux))])
        store.project.scenes.append(next)
        let before = store.project
        do { _ = try store.saveShotDuration(1000, shotID: shot.id, sceneID: song.id, projectID: before.id, expectedShot: shot); throw AppStoreTestFailure("Duration crossed next song") }
        catch let error as ProjectIOError { try require(error.localizedDescription.contains("next song"), "Next-song error was unclear") }
        try require(store.project == before && store.editorUndoCount == 0, "Rejected song extension moved later songs or changed Undo")
        store.project.scenes[0].shots.append(.init(sourceID: 2, startFrame: 175, durationFrames: 25))
        let conflict = store.project
        do { _ = try store.saveShotDuration(300, shotID: shot.id, sceneID: song.id, projectID: before.id, expectedShot: shot); throw AppStoreTestFailure("Duration overlapped next output shot") }
        catch let error as ProjectIOError { try require(error.localizedDescription.contains("occupied"), "Output conflict error was unclear") }
        try require(store.project == conflict && store.editorUndoCount == 0, "Conflict caused a partial song extension or silently shortened the shot")
    }
    test("long duration permits the exact next-song boundary and keeps manual independent song timings") {
        let store = recordingStore(), song = store.project.scenes[0], shot = store.project.scenes[0].shots[0]
        let next = ShowScene(name: "Next song", startFrame: 500, durationFrames: 100)
        store.project.scenes.append(next); store.project.settings.autoScene = true
        _ = try store.saveShotDuration(400, shotID: shot.id, sceneID: song.id, projectID: store.project.id, expectedShot: shot)
        try require(store.project.scenes[0].shots[0].endFrame == 500 && store.project.scenes[1] == next, "Exact song boundary was rejected or moved next song")
        store.project.settings.autoScene = false
        let current = store.project.scenes[0].shots[0]
        _ = try store.saveShotDuration(1000, shotID: shot.id, sceneID: song.id, projectID: store.project.id, expectedShot: current)
        try require(store.project.scenes[0].shots[0].durationFrames == 1000 && store.project.scenes[1] == next, "Manual independent timelines were automatically retimed")
        store.flushRecovery()
    }
    test("typed duration handles every frame rate day boundary and rejects overflow without a partial edit") {
        for rate in FrameRate.allCases {
            let store = recordingStore(); store.project.frameRate = rate
            let song = store.project.scenes[0], shot = song.shots[0], dayDuration = rate.framesPerDay - shot.startFrame
            _ = try store.saveShotDuration(dayDuration, shotID: shot.id, sceneID: song.id, projectID: store.project.id, expectedShot: shot)
            let current = store.project.scenes[0].shots[0], before = store.project, undo = store.editorUndoCount
            try require(current.endFrame == rate.framesPerDay && ProjectIO.validate(store.project).isEmpty, "Exact midnight boundary invalid for \(rate)")
            for invalid in [dayDuration + 1, Int64.max, 0, -1] {
                do { _ = try store.saveShotDuration(invalid, shotID: shot.id, sceneID: song.id, projectID: before.id, expectedShot: current); throw AppStoreTestFailure("Invalid duration accepted for \(rate)") }
                catch is ProjectIOError {}
                try require(store.project == before && store.editorUndoCount == undo, "Invalid duration partially extended song for \(rate)")
            }
            store.flushRecovery()
        }
    }
    test("stale or locked duration input cannot mutate a newer shot or a different project") {
        let store = recordingStore(), song = store.project.scenes[0], shot = song.shots[0]
        var current = shot; current.title = "Newer title"; store.updateShot(current)
        let before = store.project
        do { _ = try store.saveShotDuration(10_000, shotID: shot.id, sceneID: song.id, projectID: before.id, expectedShot: shot); throw AppStoreTestFailure("Stale input accepted") }
        catch is ProjectIOError {}
        do { _ = try store.saveShotDuration(10_000, shotID: shot.id, sceneID: song.id, projectID: UUID(), expectedShot: current); throw AppStoreTestFailure("Wrong project input accepted") }
        catch is ProjectIOError {}
        store.automationState = "Armed"
        do { _ = try store.saveShotDuration(10_000, shotID: shot.id, sceneID: song.id, projectID: before.id, expectedShot: current); throw AppStoreTestFailure("Locked input accepted") }
        catch is ProjectIOError {}
        try require(store.project == before && store.editorUndoCount == 1, "Rejected duration discarded newer changes or consumed history")
        store.flushRecovery()
    }
    test("automatic duration and nearest-gap placement keep existing song boundaries") {
        let store = recordingStore(), song = store.project.scenes[0]
        store.newShotEditor(sceneID: song.id, sourceID: 2, start: 150, route: .init(kind: .preview))
        let add = try requireValue(store.shotEditorRequest, "Missing draft")
        var draft = add.draft; draft.durationFrames = 50_000
        let auto = try store.saveShotEditor(add, draft: draft, mode: .exact, untilNextCut: true)
        try require(auto.endFrame == 200 && store.project.scenes[0].durationFrames == 100, "Until next cut extended the song")
        draft.id = UUID(); draft.route = .init(kind: .aux, index: 1); draft.startFrame = 190; draft.durationFrames = 40
        let request = ShotEditorRequest(projectID: store.project.id, sceneID: song.id, original: nil, draft: draft, placement: .nearestGap)
        let moved = try store.saveShotEditor(request, draft: draft, mode: .nearestGap, untilNextCut: false)
        try require(moved.startFrame == 160 && moved.durationFrames == 40 && store.project.scenes[0].durationFrames == 100, "Nearest gap extended song instead of using existing space")
        store.flushRecovery()
    }
    test("shot editor preselects track camera output and exact position without seeking") {
        let store = recordingStore(); let before = store.playback.sample, seeks = store.fake.seekRequests
        let scene = store.project.scenes[0]
        store.newShotEditor(sceneID: scene.id, sourceID: 2, start: 125, route: .init(kind: .aux, index: 3))
        let request = try requireValue(store.shotEditorRequest, "No draft")
        try require(request.draft.sourceID == 2 && request.draft.startFrame == 125 && request.draft.route == .init(kind: .aux, index: 3), "Track context lost")
        try require(store.playback.sample == before && store.fake.seekRequests == seeks && !store.dirty, "Opening editor changed transport or project")
    }
    test("double-click edit captures original cue without changing clock or live state") {
        let store = recordingStore(); let shot = store.project.scenes[0].shots[0], before = store.playback.sample
        store.openShotEditor(shot.id)
        let request = try requireValue(store.shotEditorRequest, "No editor")
        try require(request.original == shot && store.selectedShotID == shot.id && store.playback.sample == before, "Quick edit sought or selected another shot")
    }
    test("replace range is one atomic Undo and preserves independent AUX shots") {
        let store = recordingStore(), scene = store.project.scenes[0]
        let before = store.project
        store.newShotEditor(sceneID: scene.id, sourceID: 2, start: 120)
        let request = try requireValue(store.shotEditorRequest, "No add draft")
        var draft = request.draft; draft.durationFrames = 10
        let saved = try store.saveShotEditor(request, draft: draft, mode: .replaceRange, untilNextCut: false)
        try require(store.project.scenes[0].shots.contains(saved) && store.dirty && store.editorUndoCount == 1, "Insertion not atomic")
        try require(store.project.scenes[0].shots.filter { $0.route.kind == .aux } == before.scenes[0].shots.filter { $0.route.kind == .aux }, "Other output was changed")
        store.undo(); try require(store.project == before, "Undo did not restore all fragments")
        store.redo(); try require(store.project.scenes[0].shots.contains(saved), "Redo lost insertion")
        store.flushRecovery()
    }
    test("stale shot draft rejects replacement without discarding a newer edit") {
        let store = recordingStore(), shot = store.project.scenes[0].shots[0]
        store.openShotEditor(shot.id); let request = try requireValue(store.shotEditorRequest, "No editor")
        var current = shot; current.title = "Newer edit"; store.updateShot(current)
        let before = store.project
        do { _ = try store.saveShotEditor(request, draft: request.draft, mode: .exact, untilNextCut: false); throw AppStoreTestFailure("Stale draft accepted") }
        catch let error as ProjectIOError { try require(error.localizedDescription.contains("changed"), "Wrong error") }
        try require(store.project == before, "Stale draft overwrote current shot")
        store.flushRecovery()
    }
    test("future shot selection and readonly quick edit never change the live song or REC scope") {
        let store = recordingStore(); store.project.settings.autoScene = false
        let live = store.sceneID, before = store.playback.sample
        let future = ShowScene(name: "Future", startFrame: 500, durationFrames: 100, shots: [.init(sourceID: 2, startFrame: 500, durationFrames: 100)])
        store.project.scenes.append(future); store.automationState = "Armed"; store.recording = true
        let updates = store.fake.updates, seeks = store.fake.seekRequests
        store.selectTimelineShot(future.shots[0], sceneID: future.id); store.openShotEditor(future.shots[0].id)
        try require(store.sceneID == live && store.playback.sample == before && store.fake.updates == updates && store.fake.seekRequests == seeks && store.recording && store.isArmed, "Selecting a future shot changed live context")
    }
    test("add after the last shot rejects missing space instead of replacing its final frame") {
        let store = recordingStore(), shot = store.project.scenes[0].shots[0], before = store.project
        store.selectCue(shot.id); store.newShotAfterSelection()
        try require(store.shotEditorRequest == nil && store.errorMessage != nil && store.project == before, "After-song insertion became a one-frame overwrite")
    }
    test("locked ARM and removed camera cannot commit a shot draft") {
        let store = recordingStore(), shot = store.project.scenes[0].shots[0]
        store.openShotEditor(shot.id); let request = try requireValue(store.shotEditorRequest, "No editor")
        store.automationState = "Armed"
        do { _ = try store.saveShotEditor(request, draft: request.draft, mode: .exact, untilNextCut: false); throw AppStoreTestFailure("ARM draft committed") }
        catch is ProjectIOError {}
        store.automationState = "Disarmed"
        var draft = request.draft; draft.sourceID = 999
        do { _ = try store.saveShotEditor(request, draft: draft, mode: .exact, untilNextCut: false); throw AppStoreTestFailure("Unknown camera committed") }
        catch is ProjectIOError {}
    }
    test("long shots use the configured duration and can fill the song without changing other outputs") {
        try withPreferencesFixture { preferences, _, directory in
            preferences.update { $0.newShotSeconds = 600 }
            let store = AppStore(preferences: preferences, initialProject: .demo())
            let aux = Shot(sourceID: 2, startFrame: 100, durationFrames: 30_000, route: .init(kind: .aux, index: 0))
            let song = ShowScene(name: "Long song", startFrame: 100, durationFrames: 30_000, shots: [aux])
            store.project = .init(sources: [.init(id: 1, inputID: 1, name: "A"), .init(id: 2, inputID: 2, name: "B")], scenes: [song])
            store.sceneID = song.id; store.frame = 100; store.selectedSourceID = 1
            store.newShotEditor(sceneID: song.id, start: 100)
            let request = try requireValue(store.shotEditorRequest, "Long shot draft missing")
            try require(request.draft.durationFrames == 15_000, "Ten minute default was truncated to two minutes")
            var draft = request.draft; draft.durationFrames = song.durationFrames
            let saved = try store.saveShotEditor(request, draft: draft, mode: .exact, untilNextCut: false)
            try require(saved.durationFrames == 30_000 && store.project.scenes[0].shots.contains(aux), "Song-long shot was shortened or changed AUX")
            store.persistProjectConfiguration(markDirty: false)
            let file = directory.appendingPathComponent("long-shot.kosaedit")
            try ProjectIO.save(store.project, to: file)
            let loaded = try ProjectIO.load(from: file)
            let configuration = try ProjectApplicationConfiguration.decode(loaded.applicationSettings ?? [:])
            try require(loaded.scenes[0].shots.contains(saved) && configuration.userPreferences.newShotSeconds == 600, "Project lost long shot or duration preference")
            store.flushRecovery()
        }
    }
    test("day-long default is bounded by the song in the editor and by midnight in quick add") {
        try withPreferencesFixture { preferences, _, _ in
            preferences.update { $0.newShotSeconds = 86_400 }
            let store = AppStore(preferences: preferences, initialProject: .demo()), day = FrameRate.fps25.framesPerDay
            let song = ShowScene(name: "Midnight", startFrame: day - 200, durationFrames: 200)
            store.project = .init(sources: [.init(id: 1, inputID: 1, name: "Camera")], scenes: [song])
            store.sceneID = song.id; store.frame = day - 100; store.selectedSourceID = 1
            store.newShotEditor(sceneID: song.id, start: day - 100)
            try require(store.shotEditorRequest?.draft.durationFrames == 100, "Large default exceeded song end in editor")
            store.addShot()
            let added = try requireValue(store.selectedShot, "Quick add rejected a safely bounded long default")
            try require(added.endFrame == day && added.durationFrames == 100 && ProjectIO.validate(store.project).isEmpty, "Quick add crossed midnight or created an invalid project")
            store.flushRecovery()
        }
    }
    test("project shot-name lists commit once and Undo preserves all existing shot titles") {
        let store = recordingStore(), original = store.project, clock = store.playback.sample, sceneID = store.sceneID
        let updates = store.fake.updates, player = AVPlayer()
        store.mediaPlayer = player
        let lists = [ShotNameList(name: "Vocal", titles: ["Close-up", " Wide "], cameraIDs: [1], appliesToAllCameras: false), ShotNameList(name: "Common", titles: ["Stage", "Audience"])]
        try store.saveShotNameLists(lists, expectedProjectID: original.id, expectedLists: [])
        try require(store.editorUndoCount == 1 && store.project.shotNameLists.count == 2 && store.project.scenes == original.scenes && store.dirty, "Catalog change mutated existing cues or was not one Undo")
        try require(store.playback.sample == clock && store.sceneID == sceneID && store.fake.seekRequests.isEmpty, "Catalog change moved the show clock")
        let normalized = store.project.shotNameLists
        try store.saveShotNameLists(normalized, expectedProjectID: original.id, expectedLists: normalized)
        try require(store.editorUndoCount == 1, "No-op catalogue Save added another Undo")
        store.undo(); try require(store.project.shotNameLists.isEmpty && store.project.scenes == original.scenes, "Undo changed shots or lost old catalog")
        store.redo(); try require(store.project.shotNameLists == normalized, "Redo lost normalized catalogs")
        try require(store.fake.updates == updates && store.mediaPlayer === player, "Catalog history reconfigured the conductor or reloaded reference media")
        store.flushRecovery()
    }
    test("stale catalogue editor and armed catalogue save cannot overwrite the project") {
        let store = recordingStore(), original = store.project
        let list = ShotNameList(name: "Common", titles: ["Stage"])
        try store.saveShotNameLists([list], expectedProjectID: original.id, expectedLists: [])
        let current = store.project
        do { try store.saveShotNameLists([], expectedProjectID: original.id, expectedLists: []); throw AppStoreTestFailure("Stale catalogue accepted") }
        catch is ProjectIOError {}
        do { try store.saveShotNameLists([], expectedProjectID: UUID(), expectedLists: [list]); throw AppStoreTestFailure("Wrong project catalogue accepted") }
        catch is ProjectIOError {}
        store.automationState = "Armed"
        do { try store.saveShotNameLists([], expectedProjectID: original.id, expectedLists: [list]); throw AppStoreTestFailure("Locked catalogue accepted") }
        catch is ProjectIOError {}
        try require(store.project == current && store.fake.seekRequests.isEmpty, "Rejected catalogue changed the show")
        store.flushRecovery()
    }
    test("armed camera-name history cannot bypass the lock for catalog Undo or Redo") {
        let store = recordingStore()
        store.project.settings.editWhileArmed = false
        let original = store.project, clock = store.playback.sample
        let list = ShotNameList(name: "Vocals", titles: ["Close-up"], cameraIDs: [1], appliesToAllCameras: false)
        try store.saveShotNameLists([list], expectedProjectID: original.id, expectedLists: [])
        let catalogProject = store.project
        store.automationState = "Armed"; store.playing = true
        let updates = store.fake.updates, seeks = store.fake.seekRequests
        try require(!store.canEdit && store.renameSource(1, to: "Live camera"), "Test requires a locked catalog and allowed camera rename")
        store.undo()
        try require(store.project == catalogProject, "Camera-name Undo changed the catalog")
        store.undo()
        try require(store.project == catalogProject && store.editorUndoCount == 1, "ARM bypassed the catalog Undo lock or consumed its history")
        store.redo()
        try require(store.source(1)?.name == "Live camera" && store.project.shotNameLists == [list], "Blocked catalog Undo disturbed allowed camera-name Redo")
        try require(store.fake.updates == updates && store.fake.seekRequests == seeks && store.playback.sample == clock && store.isArmed && store.playing, "Locked history or camera metadata changed live transport")

        store.undo(); store.automationState = "Disarmed"; store.undo()
        try require(store.project == original && store.editorUndoCount == 0, "Disarmed catalog Undo failed after the blocked attempt")
        store.automationState = "Armed"
        let beforeRedo = store.fake.updates
        store.redo()
        try require(store.project == original && store.editorUndoCount == 0 && store.fake.updates == beforeRedo, "ARM bypassed the catalog Redo lock or consumed its history")
        store.automationState = "Disarmed"; store.redo()
        try require(store.project == catalogProject && store.editorUndoCount == 1, "Blocked catalog Redo discarded the later disarmed action")
        try require(store.fake.seekRequests == seeks && store.playback.sample == clock && store.playing, "Catalog history moved the show clock")
        store.flushRecovery()
    }
    test("title selection and manual naming share guarded commits without changing camera routing") {
        let store = recordingStore(), original = store.project, shot = store.project.scenes[0].shots[0], scene = store.project.scenes[0]
        let clock = store.playback.sample, selected = store.selectedShotID, updates = store.fake.updates, player = AVPlayer()
        store.mediaPlayer = player
        try require(store.updateShotTitle("Wokal · zbliżenie", shotID: shot.id, sceneID: scene.id, projectID: original.id, expectedTitle: shot.title, expectedSourceID: shot.sourceID), "Chosen title rejected")
        let changed = try requireValue(store.scheduledShot(shot.id, sceneID: scene.id), "Changed cue missing")
        var expected = shot; expected.title = "Wokal · zbliżenie"
        try require(changed == expected && store.playback.sample == clock && store.selectedShotID == selected && store.sceneID == scene.id && store.fake.seekRequests.isEmpty, "Naming moved or rerouted a shot")
        try require(!store.updateShotTitle("Stale", shotID: shot.id, sceneID: scene.id, projectID: original.id, expectedTitle: shot.title), "Stale title overwrote a newer name")
        try require(!store.updateShotTitle("Wrong", shotID: shot.id, sceneID: scene.id, projectID: UUID()), "Wrong project title was accepted")
        try require(store.updateShotTitle("Manual name", shotID: shot.id, sceneID: scene.id, projectID: original.id, expectedTitle: expected.title), "Manual name rejected")
        store.undo(); try require(store.scheduledShot(shot.id, sceneID: scene.id)?.title == expected.title, "Title Undo lost the chosen name")
        store.redo(); try require(store.scheduledShot(shot.id, sceneID: scene.id)?.title == "Manual name", "Title Redo lost manual text")
        try require(store.fake.updates == updates && store.mediaPlayer === player, "Title history reconfigured the conductor or reloaded reference media")
        store.automationState = "Armed"
        try require(!store.updateShotTitle("Locked", shotID: shot.id, sceneID: scene.id, projectID: original.id), "Locked title changed")
        store.flushRecovery()
    }
    test("title-only history respects ARM while routing history still refreshes show control") {
        let store = recordingStore(), scene = store.project.scenes[0], shot = store.project.scenes[0].shots[0]
        store.project.settings.editWhileArmed = false
        try require(store.updateShotTitle("Title only", shotID: shot.id, sceneID: scene.id, projectID: store.project.id), "Title setup failed")
        let current = store.project, updates = store.fake.updates
        store.automationState = "Armed"; store.undo()
        try require(store.project == current && store.fake.updates == updates, "Title Undo bypassed ARM")
        store.automationState = "Disarmed"; store.undo()
        let restored = store.project
        store.automationState = "Armed"; store.redo()
        try require(store.project == restored && store.fake.updates == updates, "Title Redo bypassed ARM")
        store.automationState = "Disarmed"; store.redo()
        var routeEdit = try requireValue(store.scheduledShot(shot.id, sceneID: scene.id), "Shot disappeared")
        routeEdit.route = .init(kind: .aux, index: 3)
        store.updateShot(routeEdit)
        let routed = store.project
        try require(store.fake.updates == updates + 1 && routed != current, "Routing edit was treated as display metadata")
        store.undo(); try require(store.project == current && store.fake.updates == updates + 2, "Routing Undo skipped show-control refresh")
        store.redo(); try require(store.project == routed && store.fake.updates == updates + 3, "Routing Redo skipped show-control refresh")
        store.flushRecovery()
    }
}
