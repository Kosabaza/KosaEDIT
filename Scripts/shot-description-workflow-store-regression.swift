import Foundation

@MainActor func runShotDescriptionWorkflowStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    func workflowStore() -> AppStore {
        let store = recordingStore()
        store.project.scenes[0].shots[1].sourceID = 2
        return store
    }
    test("description workspace follows the selected shot through normal seek without resetting same-song media") {
        let store = workflowStore(), shot = store.project.scenes[0].shots[0]
        let target = store.shotDescriptionTargets([shot.id])[0]
        store.playing = true
        var clock = store.playback.sample; clock.frame = 175; clock.running = true; clock.playbackSpeed = 1.5
        store.playback.apply(clock)
        let updates = store.fake.updates, media = store.referenceMediaLoadIdentity, project = store.project
        try require(store.selectDescriptionWorkspaceShot(target, expectedProjectID: project.id,
            expectedDocumentSessionID: store.documentSessionID), "Workspace did not navigate")
        try require(store.selectedShotID == shot.id && store.playback.sample.frame == shot.startFrame &&
            store.fake.seekRequests == [shot.startFrame], "Workspace selection missed the shot start or duplicated seek")
        try require(store.playing && store.playback.sample.running && store.playback.sample.playbackSpeed == 1.5,
            "Selecting a description shot changed transport speed or stopped playback")
        try require(store.fake.updates == updates && store.referenceMediaLoadIdentity == media &&
            store.project == project && store.editorUndoCount == 0, "Same-song navigation reset media, schedule or history")
        let sample = store.playback.sample
        try require(!store.selectDescriptionWorkspaceShot(target, expectedProjectID: project.id,
            expectedDocumentSessionID: store.documentSessionID, movePlayhead: false) &&
            store.fake.seekRequests.count == 1 && store.playback.sample == sample, "Reloading a selected draft sought again")
    }
    test("description workspace resolves the owning song when songs repeat source timecode") {
        let store = workflowStore()
        let shot = Shot(sourceID: 2, startFrame: 120, durationFrames: 25)
        let later = ShowScene(name: "Repeated TC song", startFrame: 100, durationFrames: 100, shots: [shot])
        store.project.scenes.append(later)
        let target = store.shotDescriptionTargets([shot.id])[0], updates = store.fake.updates
        try require(store.selectDescriptionWorkspaceShot(target, expectedProjectID: store.project.id,
            expectedDocumentSessionID: store.documentSessionID), "Repeated-timecode navigation failed")
        let projection = TimelineProjection(scenes: store.project.scenes)
        try require(store.sceneID == later.id && store.selectedShotID == shot.id && store.fake.updates == updates + 1 &&
            store.fake.seekRequests == [120] && projection.visualFrame(for: store.playback.sample.frame,
            preferredSceneID: store.sceneID) == 120, "Workspace followed the wrong song or sought twice")
    }
    test("description selection leaves live LTC REC and editing locks in control of the clock") {
        for mode in 0..<4 {
            let store = workflowStore(), liveSceneID = store.sceneID
            let shot = Shot(sourceID: 2, startFrame: 400, durationFrames: 20)
            let later = ShowScene(name: "Later", startFrame: 400, durationFrames: 100, shots: [shot])
            store.project.scenes.append(later)
            let target = store.shotDescriptionTargets([shot.id])[0]
            switch mode {
            case 0: store.ltcActive = true
            case 1: store.recording = true
            case 2: store.isProjectLocked = true
            default: store.automationState = "Armed"; store.project.settings.editWhileArmed = false
            }
            let sample = store.playback.sample, updates = store.fake.updates
            try require(!store.selectDescriptionWorkspaceShot(target, expectedProjectID: store.project.id,
                expectedDocumentSessionID: store.documentSessionID), "Protected mode \(mode) sought the show")
            try require(store.selectedShotID == shot.id && store.sceneID == liveSceneID &&
                store.fake.seekRequests.isEmpty && store.fake.updates == updates && store.playback.sample == sample,
                "Protected mode \(mode) changed live transport or its song")
        }
    }
    test("description workspace rejects stale document shot and geometry before changing selection") {
        for mode in 0..<8 {
            let store = workflowStore(), shot = store.project.scenes[0].shots[0]
            let target = store.shotDescriptionTargets([shot.id])[0]
            var projectID = store.project.id, sessionID = store.documentSessionID
            switch mode {
            case 0: projectID = UUID()
            case 1: sessionID = UUID()
            case 2: store.project.scenes[0].shots.removeFirst()
            case 3: store.project.scenes[0].shots[0].startFrame += 1
            case 4: store.project.scenes[0].shots[0].sourceID = 2
            case 5: store.project.scenes[0].id = UUID()
            case 6: store.projectDocumentActivity = .opening
            default: store.projectDocumentActivity = .saving
            }
            let selected = store.selectedShotID, sample = store.playback.sample, owner = store.sceneID
            try require(!store.selectDescriptionWorkspaceShot(target, expectedProjectID: projectID,
                expectedDocumentSessionID: sessionID), "Stale workspace selection \(mode) was accepted")
            try require(store.selectedShotID == selected && store.sceneID == owner && store.playback.sample == sample &&
                store.fake.seekRequests.isEmpty, "Stale workspace selection \(mode) changed the show")
        }
    }
    test("description workspace uses the ordinary armed seek command when live editing is allowed") {
        let store = workflowStore(), shot = store.project.scenes[0].shots[0]
        store.automationState = "Armed"; store.project.settings.editWhileArmed = true
        let target = store.shotDescriptionTargets([shot.id])[0]
        try require(store.selectDescriptionWorkspaceShot(target, expectedProjectID: store.project.id,
            expectedDocumentSessionID: store.documentSessionID), "Allowed live edit navigation failed")
        try require(store.fake.seekCommandRequests.count == 1 && store.fake.seekCommandRequests[0].1 == store.project.id &&
            store.fake.seekCommandRequests[0].2 != nil && store.fake.disarmRequests == 0,
            "Workspace bypassed the normal project/command seek path or directly disarmed")
    }
    test("local favorite slots resolve by camera and apply a shared multi-shot favorite atomically") {
        let store = workflowStore(), shots = store.project.scenes[0].shots
        store.project.shotDescriptionWorkspace.favorites = [
            .init(name: "Front", text: "Slow push", cameraIDs: [1], appliesToAllCameras: false, shortcutSlot: 1),
            .init(name: "Side", text: "Hold detail", cameraIDs: [2], appliesToAllCameras: false, shortcutSlot: 1),
            .init(name: "Shared", text: "Hold to phrase end", shortcutSlot: 2)]
        store.setTimelineShotSelection([shots[0].id], primaryID: shots[0].id)
        let updates = store.fake.updates, seeks = store.fake.seekRequests, clock = store.playback.sample
        try require(store.applyDescriptionFavoriteSlot(1) && store.project.scenes[0].shots[0].notes == "Slow push" && store.editorUndoCount == 1, "Local camera slot did not apply its favorite")
        store.setTimelineShotSelection(Set(shots.map(\.id)))
        let before = store.project
        try require(!store.applyDescriptionFavoriteSlot(1) && store.project == before && store.editorUndoCount == 1, "Mixed camera-specific slot partially edited the selection")
        try require(store.applyDescriptionFavoriteSlot(2) && store.project.scenes[0].shots.allSatisfy { $0.notes == "Hold to phrase end" } && store.editorUndoCount == 2, "Shared favorite did not apply in one batch")
        store.undo(); try require(store.project == before, "One Undo failed to restore the complete shared favorite batch")
        try require(store.fake.updates == updates && store.fake.seekRequests == seeks && store.playback.sample == clock, "Local favorite slot disturbed show control")
        store.flushRecovery()
    }
    test("description workflow batch applies names instructions recents and review in one metadata Undo") {
        let store = workflowStore(), original = store.project
        let ids = Set(original.scenes[0].shots.map(\.id))
        store.project.shotDescriptionWorkspace.reviewShotIDs = Array(ids)
        store.setTimelineShotSelection(ids)
        let before = store.project, updates = store.fake.updates, seeks = store.fake.seekRequests
        let clock = store.playback.sample, media = store.referenceMediaLoadIdentity
        let targets = store.shotDescriptionTargets()
        try require(store.applyShotDescription("Hold to phrase end", title: "Chorus", to: targets,
            expectedProjectID: before.id, expectedDocumentSessionID: store.documentSessionID), "Batch metadata edit was rejected")
        try require(store.project.scenes[0].shots.allSatisfy { $0.title == "Chorus" && $0.notes == "Hold to phrase end" }, "Batch did not update both selected routes")
        try require(store.project.shotDescriptionWorkspace.reviewShotIDs.isEmpty && store.project.shotDescriptionWorkspace.recents.count == 2 && store.editorUndoCount == 1, "Batch did not clear review/store recents in one Undo")
        let edited = store.project
        store.undo(); try require(store.project == before, "One Undo did not restore all batch metadata")
        store.redo(); try require(store.project == edited, "One Redo did not restore the batch")
        try require(store.fake.updates == updates && store.fake.seekRequests == seeks && store.playback.sample == clock && store.referenceMediaLoadIdentity == media, "Metadata batch/history reset live playback")
        store.flushRecovery()
    }
    test("description workflow rejects stale title notes camera timing scene and document drafts atomically") {
        for mode in 0..<8 {
            let store = workflowStore(), targets = store.shotDescriptionTargets(Set(store.project.scenes[0].shots.map(\.id)))
            let projectID = store.project.id, session = store.documentSessionID
            switch mode {
            case 0: store.project.scenes[0].shots[1].title += " changed"
            case 1: store.project.scenes[0].shots[1].notes += " changed"
            case 2: store.project.scenes[0].shots[1].sourceID = 1
            case 3: store.project.scenes[0].shots[1].startFrame += 1
            case 4: store.project.scenes[0].shots.removeLast()
            case 5: store.documentSessionID = UUID()
            case 6: store.project.id = UUID()
            default: store.project.scenes[0].id = UUID()
            }
            let before = store.project, history = store.editorUndoCount, updates = store.fake.updates
            try require(!store.applyShotDescription("Replace", to: targets, expectedProjectID: projectID, expectedDocumentSessionID: session), "Stale batch mode \(mode) was accepted")
            try require(store.project == before && store.editorUndoCount == history && store.fake.updates == updates, "Stale batch mode \(mode) partially committed")
        }
    }
    test("description workflow rejects locked armed opening saving and invalid byte drafts") {
        for mode in 0..<6 {
            let store = workflowStore(), shot = store.project.scenes[0].shots[0]
            let targets = store.shotDescriptionTargets([shot.id])
            switch mode {
            case 0: store.isProjectLocked = true
            case 1: store.automationState = "Armed"
            case 2: store.projectDocumentActivity = .opening
            case 3: store.projectDocumentActivity = .saving
            default: break
            }
            let before = store.project
            let notes = mode == 4 ? String(repeating: "x", count: 65_537) : "Valid"
            let title = mode == 5 ? String(repeating: "x", count: 65_537) : nil
            try require(!store.applyShotDescription(notes, title: title, to: targets, expectedProjectID: before.id, expectedDocumentSessionID: store.documentSessionID), "Invalid/locked draft \(mode) was accepted")
            try require(store.project == before && store.editorUndoCount == 0, "Rejected description draft changed history")
        }
    }
    test("description workflow supports explicit clearing and leaves unselected shot metadata intact") {
        let store = workflowStore(), first = store.project.scenes[0].shots[0], second = store.project.scenes[0].shots[1]
        let targets = store.shotDescriptionTargets([first.id])
        try require(store.applyShotDescription("", title: "", to: targets, expectedProjectID: store.project.id, expectedDocumentSessionID: store.documentSessionID), "Explicit empty text was rejected")
        try require(store.project.scenes[0].shots[0].title.isEmpty && store.project.scenes[0].shots[0].notes.isEmpty && store.project.scenes[0].shots[1] == second && store.project.shotDescriptionWorkspace.recents.isEmpty, "Clearing affected another shot or remembered empty instruction")
        store.flushRecovery()
    }
    test("description workflow title-only batch does not overwrite existing instructions or recents") {
        let store = workflowStore(), scene = store.project.scenes[0]
        let notes = scene.shots.map(\.notes)
        try require(store.applyShotDescription(nil, title: "Bridge", to: store.shotDescriptionTargets(Set(scene.shots.map(\.id))), expectedProjectID: store.project.id, expectedDocumentSessionID: store.documentSessionID), "Title-only batch failed")
        try require(store.project.scenes[0].shots.map(\.notes) == notes && store.project.shotDescriptionWorkspace.recents.isEmpty && store.editorUndoCount == 1, "Title-only batch replaced instructions")
        store.flushRecovery()
    }
    test("description workflow duplicate empty and missing target snapshots are rejected") {
        let store = workflowStore(), target = try requireValue(store.shotDescriptionTargets([store.project.scenes[0].shots[0].id]).first, "Missing target")
        for targets in [[], [target, target], [.init(shotID: UUID(), sceneID: target.sceneID, sourceID: target.sourceID, startFrame: target.startFrame, title: target.title, notes: target.notes)]] {
            try require(!store.applyShotDescription("Hold", to: targets, expectedProjectID: store.project.id, expectedDocumentSessionID: store.documentSessionID), "Invalid target group was accepted")
        }
        try require(store.editorUndoCount == 0, "Invalid targets created history")
    }
    test("favorite application checks camera assignment and copies text independently of later favorite edits") {
        let store = workflowStore(), scene = store.project.scenes[0]
        let favorite = ShotDescriptionFavorite(name: "Wide", text: "Hold steady", cameraIDs: [1], appliesToAllCameras: false, shortcutSlot: 1)
        let workspace = ShotDescriptionWorkspace(favorites: [favorite])
        try store.saveShotDescriptionWorkspace(workspace, expectedProjectID: store.project.id, expectedWorkspace: .init(), expectedDocumentSessionID: store.documentSessionID)
        let before = store.project, count = store.editorUndoCount
        try require(!store.applyFavoriteDescription(favorite.id, to: store.shotDescriptionTargets(Set(scene.shots.map(\.id))), expectedProjectID: before.id, expectedDocumentSessionID: store.documentSessionID), "Camera-specific favorite applied to wrong camera")
        try require(store.project == before && store.editorUndoCount == count, "Rejected favorite partially changed selection")
        try require(store.applyFavoriteDescription(favorite.id, to: store.shotDescriptionTargets([scene.shots[0].id]), expectedProjectID: before.id, expectedDocumentSessionID: store.documentSessionID), "Matching camera favorite failed")
        let expected = store.project.shotDescriptionWorkspace
        var revised = expected; revised.favorites[0].text = "Push in"
        try store.saveShotDescriptionWorkspace(revised, expectedProjectID: before.id, expectedWorkspace: expected, expectedDocumentSessionID: store.documentSessionID)
        try require(store.project.scenes[0].shots[0].notes == "Hold steady", "Editing a favorite retroactively changed a cue")
        store.flushRecovery()
    }
    test("favorite workspace persists catalogs composer and review without transport work on save Undo Redo") {
        let store = workflowStore(), id = store.project.scenes[0].shots[0].id
        let original = store.project, updates = store.fake.updates, media = store.referenceMediaLoadIdentity, clock = store.playback.sample
        let proposed = ShotDescriptionWorkspace(favorites: [.init(name: "Singer", text: "Close", shortcutSlot: 1)], recents: [.init(cameraID: 1, text: "Wide")], composer: .init(subjects: ["Singer"], sizes: ["Close"], movements: ["Push"], notes: []), reviewShotIDs: [id])
        try store.saveShotDescriptionWorkspace(proposed, expectedProjectID: original.id, expectedWorkspace: .init(), expectedDocumentSessionID: store.documentSessionID)
        let edited = store.project
        store.undo(); try require(store.project == original, "Workspace Undo lost original metadata")
        store.redo(); try require(store.project == edited && store.editorUndoCount == 1, "Workspace Redo did not restore project metadata")
        try require(store.fake.updates == updates && store.referenceMediaLoadIdentity == media && store.playback.sample == clock, "Workspace save/history disturbed transport")
        store.flushRecovery()
        let recovered = try ProjectIO.load(from: store.testRecoveryURL)
        try require(recovered.shotDescriptionWorkspace == proposed, "Recovery lost workflow settings")
    }
    test("workspace saves reject stale workspace project and same-project reopened document") {
        let store = workflowStore(), before = store.project, session = store.documentSessionID
        let proposed = ShotDescriptionWorkspace(favorites: [.init(name: "Hold", text: "Hold")])
        for mode in 0..<3 {
            do {
                try store.saveShotDescriptionWorkspace(proposed, expectedProjectID: mode == 0 ? UUID() : before.id,
                    expectedWorkspace: mode == 1 ? proposed : before.shotDescriptionWorkspace,
                    expectedDocumentSessionID: mode == 2 ? UUID() : session)
                throw AppStoreTestFailure("Stale workspace save was accepted")
            } catch is ProjectIOError {}
        }
        try require(store.project == before && store.editorUndoCount == 0, "Rejected workspace draft changed project")
    }
    test("copy previous description skips empty shots and different cameras and remains in one song") {
        let store = workflowStore(), id = store.project.scenes[0].id
        let first = Shot(sourceID: 1, startFrame: 100, durationFrames: 10, title: "First", notes: "Slow push")
        let blank = Shot(sourceID: 1, startFrame: 120, durationFrames: 10, title: "Blank", notes: "")
        let other = Shot(sourceID: 2, startFrame: 140, durationFrames: 10, title: "Other", notes: "Wrong camera")
        let last = Shot(sourceID: 1, startFrame: 160, durationFrames: 10, title: "Last", notes: "Old")
        store.project.scenes[0].shots = [first, blank, other, last]
        let updates = store.fake.updates, clock = store.playback.sample
        try require(store.copyPreviousCameraDescription(shotID: last.id, sceneID: id), "Copy previous described shot failed")
        try require(store.project.scenes[0].shots[3].notes == "Slow push" && store.project.scenes[0].shots[1] == blank && store.editorUndoCount == 1, "Copy used blank/wrong-camera notes or changed another cue")
        try require(!store.copyPreviousCameraDescription(shotID: first.id, sceneID: id), "First shot copied nonexistent previous description")
        try require(store.fake.updates == updates && store.playback.sample == clock && store.fake.seekRequests.isEmpty, "Copy previous changed live playback")
        store.flushRecovery()
    }
    test("select all shots for camera stays in requested song and never seeks the show") {
        let store = workflowStore(), live = store.sceneID, liveClock = store.playback.sample, updates = store.fake.updates
        let first = Shot(sourceID: 1, startFrame: 300, durationFrames: 20), second = Shot(sourceID: 1, startFrame: 340, durationFrames: 20, route: .init(kind: .aux, index: 0))
        let later = ShowScene(name: "Later", startFrame: 300, durationFrames: 100, shots: [first, second, .init(sourceID: 2, startFrame: 370, durationFrames: 20)])
        store.project.scenes.append(later)
        try require(store.selectShotsForCamera(1, sceneID: later.id) && store.selectedShotIDs == [first.id, second.id], "Camera selection missed another output or included another camera")
        try require(store.sceneID == live && store.playback.sample == liveClock && store.fake.updates == updates && store.fake.seekRequests.isEmpty && store.editorUndoCount == 0, "Camera selection disturbed playback/history")
        try require(!store.selectShotsForCamera(999, sceneID: later.id), "Missing camera selection succeeded")
    }
    test("sequential description selection traverses shots without seeking or changing song") {
        let store = workflowStore(), scene = store.project.scenes[0], first = scene.shots[0], second = scene.shots[1]
        let updates = store.fake.updates, clock = store.playback.sample, media = store.referenceMediaLoadIdentity
        store.setTimelineShotSelection([first.id])
        try require(store.stepDescriptionShot(1) == second.id && store.selectedShotID == second.id, "Sequential next did not select next cue")
        try require(store.stepDescriptionShot(1) == nil && store.selectedShotID == second.id, "Sequential boundary wrapped or cleared selection")
        try require(store.stepDescriptionShot(-1) == first.id && store.stepDescriptionShot(-1) == nil, "Sequential previous/boundary is incorrect")
        try require(store.fake.updates == updates && store.fake.seekRequests.isEmpty && store.playback.sample == clock && store.referenceMediaLoadIdentity == media && store.editorUndoCount == 0, "Sequential selection touched live playback/history")
    }
    test("queue navigation after describing origin respects equal-time camera and ID ordering") {
        let store = workflowStore(), sceneID = store.project.scenes[0].id
        let before = Shot(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, sourceID: 1, startFrame: 100, durationFrames: 20, title: "Before", notes: "")
        let origin = Shot(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, sourceID: 1, startFrame: 100, durationFrames: 20, route: .init(kind: .aux, index: 0), title: "Origin", notes: "Described")
        let after = Shot(id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!, sourceID: 1, startFrame: 100, durationFrames: 20, route: .init(kind: .aux, index: 1), title: "After", notes: "")
        let different = Shot(sourceID: 2, startFrame: 100, durationFrames: 20, route: .init(kind: .aux, index: 2), title: "Other", notes: "")
        store.project.scenes[0].shots = [after, origin, before, different]
        try require(store.stepDescriptionShot(1, from: origin.id, sceneID: sceneID, onlyNeedsDescription: true) == after.id, "Queue next jumped backward to equal-time earlier-ID cue")
        try require(store.stepDescriptionShot(-1, from: origin.id, sceneID: sceneID, onlyNeedsDescription: true) == before.id, "Queue previous jumped forward to equal-time later-ID cue")
        try require(store.fake.seekRequests.isEmpty, "Queue navigation sought clock")
    }
    test("review marking and queue filters are metadata-only and preserve explicit empty descriptions") {
        let store = workflowStore(), id = store.project.scenes[0].shots[0].id
        store.project.scenes[0].shots[0].notes = ""; store.project.scenes[0].shots[0].title = "New shot"
        let before = store.project, updates = store.fake.updates
        try require(store.setShotDescriptionReview(true, shotIDs: [id], expectedProjectID: before.id, expectedDocumentSessionID: store.documentSessionID), "Review mark failed")
        let entry = try requireValue(store.descriptionQueue(reasons: [.flagged]).first, "Marked cue missing from review queue")
        try require(entry.id == id && entry.reasons == [.flagged] && store.editorUndoCount == 1, "Queue filter/review history incorrect")
        try require(store.setShotDescriptionReview(false, shotIDs: [id], expectedProjectID: before.id, expectedDocumentSessionID: store.documentSessionID), "Review clear failed")
        try require(store.descriptionQueue(reasons: [.flagged]).isEmpty && store.project.scenes[0].shots[0].notes.isEmpty && store.fake.updates == updates, "Review clear changed description or outputs")
        store.undo(); try require(store.project.shotDescriptionWorkspace.reviewShotIDs == [id] && store.fake.updates == updates, "Review Undo touched conductor")
        store.flushRecovery()
    }
    test("deleting selected cues prunes review flags and Undo restores both") {
        let store = workflowStore(), id = store.project.scenes[0].shots[0].id
        store.project.shotDescriptionWorkspace.reviewShotIDs = [id]
        let before = store.project
        store.setTimelineShotSelection([id]); try require(store.deleteTimelineSelection(), "Cue deletion failed")
        try require(store.project.shotDescriptionWorkspace.reviewShotIDs.isEmpty, "Deleted cue retained review flag")
        store.undo(); try require(store.project == before, "Delete Undo did not restore review flag")
        store.flushRecovery()
    }
    test("workflow gateway cannot commit timing changes as harmless metadata") {
        let store = workflowStore(), before = store.project
        var candidate = before; candidate.scenes[0].shots[0].startFrame += 1
        try require(!store.commitShotDescriptionMetadata(candidate, expectedProjectID: before.id, expectedDocumentSessionID: store.documentSessionID), "Workflow gateway accepted a timing mutation")
        try require(store.project == before && store.editorUndoCount == 0, "Rejected gateway mutation changed project")
    }
    test("switching document session closes description workspace even when project ID is unchanged") {
        let store = workflowStore()
        store.openDescriptionWorkspace(.sequential)
        try require(store.showShotDescriptionWorkspace && store.descriptionWorkspaceMode == .sequential, "Workspace command did not open chosen mode")
        store.documentSessionID = UUID()
        try require(!store.showShotDescriptionWorkspace, "Reopened project retained stale description editor")
    }
}
