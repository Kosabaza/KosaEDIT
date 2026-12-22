import AppKit

// Real AppStore, inert conductor/media adapters, isolated named pasteboards.
@MainActor func runTimelineSelectionStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    test("group clipboard pastes all cameras and outputs with preserved spacing and one Undo") {
        let store = recordingStore()
        let first = Shot(sourceID: 1, startFrame: 100, durationFrames: 40, title: "Wide", notes: "Hold")
        let second = Shot(sourceID: 2, startFrame: 160, durationFrames: 40, route: .init(kind: .aux, index: 2), title: "Aux")
        store.project.scenes[0].durationFrames = 1_000; store.project.scenes[0].shots = [first, second]
        store.setTimelineShotSelection([first.id, second.id], primaryID: second.id)
        let board = NSPasteboard.withUniqueName(); defer { board.releaseGlobally() }
        let original = store.project
        try require(store.copyTimelineShot(to: board) && board.data(forType: AppStore.timelineGroupPasteboardType) != nil, "Multi-selection did not copy a typed group")
        store.frame = 400
        try require(store.pasteTimelineShot(from: board), "Group paste rejected valid space")
        let pasted = store.project.scenes[0].shots.filter { ![first.id, second.id].contains($0.id) }.sorted { $0.startFrame < $1.startFrame }
        try require(pasted.count == 2 && pasted.map(\.startFrame) == [400, 460] && pasted.map(\.sourceID) == [1, 2] && pasted[1].route == second.route && pasted[0].notes == first.notes, "Group paste lost spacing or routing")
        try require(store.selectedShotIDs == Set(pasted.map(\.id)) && store.editorUndoCount == 1, "Pasted group was not selected or created more than one Undo")
        store.undo(); try require(store.project == original && store.editorUndoCount == 0, "Group paste Undo did not restore all shots")
    }
    test("group paste and group drag reject locked lanes without partial document changes") {
        let store = recordingStore()
        store.project.scenes[0].durationFrames = 1_000
        let originals = store.project.scenes[0].shots
        store.setTimelineShotSelection(Set(originals.map(\.id)), primaryID: originals[0].id)
        let plan = try TimelineGroupMovePlan(project: store.project, selection: store.timelineSelectedShots)
        let session = TimelineShotDragSession(projectID: store.project.id, sceneID: store.project.scenes[0].id, kind: .move,
            plan: .init(shot: originals[0], bounds: 100..<1_100, neighbours: originals),
            pixelsPerSecond: 25, rate: .fps25, bpm: 120, snapToBeat: false, snapFrames: 0,
            documentSessionID: store.documentSessionID, groupPlan: plan)
        let board = NSPasteboard.withUniqueName(); defer { board.releaseGlobally() }
        try require(store.copyTimelineShot(to: board), "Could not prepare group payload")
        store.project.timelineLanes.lockedLaneIDs.insert(TimelineLaneConfiguration.key(sourceID: nil, route: originals[1].route))
        let before = store.project
        store.frame = 500
        try require(!store.pasteTimelineShot(from: board) && store.project == before && store.editorUndoCount == 0, "Locked group paste changed part of the project")
        try require(!store.commitTimelineDrag(session, delta: 25) && store.project == before && store.editorUndoCount == 0, "Locked group drag changed part of the project")
        try require(!store.deleteTimelineSelection() && store.project == before, "Batch delete bypassed a locked lane")
    }
    test("group drag commits a common frame offset and rejects a stale same-project session") {
        let store = recordingStore(); store.project.scenes[0].durationFrames = 1_000
        let before = store.project, scene = before.scenes[0]
        store.setTimelineShotSelection(Set(scene.shots.map(\.id)))
        let plan = try TimelineGroupMovePlan(project: before, selection: store.timelineSelectedShots)
        let session = TimelineShotDragSession(projectID: before.id, sceneID: scene.id, kind: .move,
            plan: .init(shot: scene.shots[0], bounds: 100..<1_100, neighbours: scene.shots),
            pixelsPerSecond: 25, rate: .fps25, bpm: 120, snapToBeat: false, snapFrames: 0,
            documentSessionID: store.documentSessionID, groupPlan: plan)
        try require(store.commitTimelineDrag(session, delta: 25) && store.project.scenes[0].shots.allSatisfy { $0.startFrame == 125 } && store.editorUndoCount == 1, "Group move did not commit once")
        store.undo(); try require(store.project == before, "Group move Undo failed")
        store.documentSessionID = UUID()
        try require(!store.commitTimelineDrag(session, delta: 25) && store.project == before && store.editorUndoCount == 0, "Drag from a reopened document was accepted")
    }
    test("split and shared-cut keyboard edits preserve song media and use one Undo") {
        let store = recordingStore(), sceneID = store.project.scenes[0].id
        let shot = store.project.scenes[0].shots[0], aux = store.project.scenes[0].shots[1]
        store.selectTimelineShot(shot, sceneID: sceneID); store.frame = 125
        let before = store.project
        try require(store.splitTimelineShotAtPlayhead(), "Valid split was rejected")
        let split = store.project.scenes[0].shots.filter { $0.route == shot.route }.sorted { $0.startFrame < $1.startFrame }
        try require(split.count == 2 && split[0].endFrame == 125 && split[1].startFrame == 125 && split[1].endFrame == 200 && store.project.scenes[0].durationFrames == before.scenes[0].durationFrames && store.project.scenes[0].shots.contains(aux) && store.editorUndoCount == 1, "Split changed the song or another output")
        store.setTimelineShotSelection([split[0].id], primaryID: split[0].id)
        try require(store.nudgeTimelineBoundary(5), "Valid shared cut nudge rejected")
        let rolled = store.project.scenes[0].shots.filter { $0.route == shot.route }.sorted { $0.startFrame < $1.startFrame }
        try require(rolled[0].endFrame == 130 && rolled[1].startFrame == 130 && rolled[1].endFrame == 200 && store.editorUndoCount == 2, "Nudge failed to keep total span")
        store.undo(); store.undo(); try require(store.project == before && store.editorUndoCount == 0, "Split and nudge Undo were not atomic")
    }
    test("camera lane lock protects Replace Range and whole-song retiming deletion and duplication") {
        let store = recordingStore(), scene = store.project.scenes[0], original = scene.shots[0]
        store.project.timelineLanes.lockedLaneIDs.insert(TimelineLaneConfiguration.key(sourceID: original.sourceID, route: original.route))
        let before = store.project
        let draft = Shot(sourceID: 2, startFrame: 125, durationFrames: 25, title: "Replacement")
        let request = ShotEditorRequest(projectID: before.id, sceneID: scene.id, original: nil, draft: draft, placement: .replaceRange)
        do {
            _ = try store.saveShotEditor(request, draft: draft, mode: .replaceRange, untilNextCut: false)
            throw AppStoreTestFailure("Replace Range edited a locked neighbouring camera")
        } catch is ProjectIOError { }
        try require(!store.updateSetlistSong(scene.id, edit: .init(name: scene.name, startFrame: 500, durationFrames: 100, bpm: scene.bpm)), "Song retime bypassed its locked lane")
        try require(!store.removeSetlistSong(scene.id) && store.duplicateSetlistSong(scene.id) == nil, "Song delete or duplication bypassed its locked lane")
        try require(!store.arrangeSetlistSongs(from: 500, gapFrames: 0), "Arrangement bypassed its locked lane")
        try require(store.project == before && store.editorUndoCount == 0, "A blocked song operation partially changed the project")
        try require(store.updateSetlistSong(scene.id, edit: .init(name: "Renamed", startFrame: scene.startFrame, durationFrames: scene.durationFrames, bpm: scene.bpm)), "Lane lock unnecessarily blocked a name-only song edit")
    }
    test("timeline primary and legacy cue selection normalize the selected set without seeking") {
        let store = recordingStore(), scene = store.project.scenes[0]
        let ids = Set(scene.shots.map(\.id)), clock = store.playback.sample, updates = store.fake.updates
        store.setTimelineShotSelection(ids, primaryID: scene.shots[1].id)
        try require(store.selectedShotIDs == ids && store.selectedShotID == scene.shots[1].id && store.selectedShot == scene.shots[1], "Primary selection diverged from the selected set")
        store.selectedShotID = scene.shots[0].id
        try require(store.selectedShotIDs == [scene.shots[0].id], "Legacy assignment retained unrelated selected shots")
        store.setTimelineShotSelection(ids)
        store.selectCue(scene.shots[1].id)
        try require(store.selectedShotIDs == [scene.shots[1].id], "Cue selection did not return to one editing context")
        store.selectedShotID = nil
        try require(store.selectedShotIDs.isEmpty && store.selectedShot == nil, "Clearing the legacy primary left a hidden selection")
        try require(store.playback.sample == clock && store.fake.updates == updates && store.fake.seekRequests.isEmpty && store.editorUndoCount == 0 && !store.dirty, "Selection mutated playback or document history")
    }
    test("Shift click adds and removes shots while a normal click replaces selection") {
        let store = recordingStore(), scene = store.project.scenes[0], first = scene.shots[0], second = scene.shots[1]
        store.selectTimelineShot(first, sceneID: scene.id)
        store.selectTimelineShot(second, sceneID: scene.id, extending: true)
        try require(store.selectedShotIDs == [first.id, second.id] && store.selectedShotID == second.id, "Shift click did not add the shot and primary")
        store.selectTimelineShot(second, sceneID: scene.id, extending: true)
        try require(store.selectedShotIDs == [first.id] && store.selectedShotID == first.id, "Shift removal lost the remaining primary")
        store.selectTimelineShot(second, sceneID: UUID(), extending: true)
        try require(store.selectedShotIDs == [first.id], "A stale scene click changed selection")
        store.selectTimelineShot(second, sceneID: scene.id)
        try require(store.selectedShotIDs == [second.id], "Normal click did not replace selection")
        store.selectTimelineShot(second, sceneID: scene.id, extending: true)
        try require(store.selectedShotIDs.isEmpty && store.selectedShotID == nil, "Toggling the last shot did not clear selection")
    }
    test("marquee selection filters stale IDs and survives live song following") {
        let store = recordingStore(), first = store.project.scenes[0].shots[0]
        let future = Shot(sourceID: 2, startFrame: 300, durationFrames: 40, title: "Future")
        let song = ShowScene(name: "Later", startFrame: 300, durationFrames: 100, shots: [future])
        store.project.scenes.append(song)
        let updates = store.fake.updates
        store.setTimelineShotSelection([first.id, future.id, UUID()], primaryID: future.id)
        try require(store.selectedShotIDs == [first.id, future.id] && store.selectedShot == future, "Marquee retained stale IDs or lost the future editing context")
        var reading = store.reading; reading.frame = 320; reading.running = true; store.apply(reading)
        try require(store.sceneID == song.id && store.selectedShotIDs == [first.id, future.id] && store.selectedShotID == future.id, "Clock scene following discarded multi-selection")
        try require(store.fake.updates == updates && store.fake.seekRequests.isEmpty, "Marquee selection reconfigured the live clock")
    }
    test("batch deletion removes only selected shots across songs and routes with one Undo") {
        let store = recordingStore(), firstScene = store.project.scenes[0]
        let future = Shot(sourceID: 2, startFrame: 300, durationFrames: 40, title: "Future")
        let song = ShowScene(name: "Later", startFrame: 300, durationFrames: 100, shots: [future])
        store.project.scenes.append(song)
        let before = store.project, clock = store.playback.sample
        store.setTimelineShotSelection([firstScene.shots[0].id, future.id], primaryID: future.id)
        try require(store.deleteTimelineSelection(), "Batch delete was rejected")
        try require(store.project.scenes[0].shots == [firstScene.shots[1]] && store.project.scenes[1].shots.isEmpty, "Batch delete removed another route or retained a selected shot")
        try require(store.project.scenes.map(\.durationFrames) == before.scenes.map(\.durationFrames) && store.editorUndoCount == 1 && store.selectedShotIDs.isEmpty && store.selectedShotID == nil, "Batch delete changed song duration or created multiple history entries")
        try require(store.playback.sample == clock && store.fake.seekRequests.isEmpty, "Deleting selection moved playback")
        store.undo(); try require(store.project == before && store.editorUndoCount == 0, "One Undo did not restore the complete selection deletion")
        store.redo(); try require(store.project.scenes[0].shots == [firstScene.shots[1]] && store.project.scenes[1].shots.isEmpty, "Redo did not reapply the batch")
        store.flushRecovery()
    }
    test("legacy delete deletes the selected group and respects ARM opening and project lock") {
        for mode in 0..<3 {
            let store = recordingStore(), before = store.project
            store.setTimelineShotSelection(Set(before.scenes[0].shots.map(\.id)))
            if mode == 0 { store.automationState = "Armed" }
            if mode == 1 { store.isProjectLocked = true }
            if mode == 2 { store.projectDocumentActivity = .opening }
            store.deleteShot()
            try require(store.project == before && store.editorUndoCount == 0 && store.selectedShotIDs.count == 2, "A blocked legacy delete changed the group")
        }
        let store = recordingStore()
        store.project.settings.editWhileArmed = true; store.automationState = "Armed"
        store.setTimelineShotSelection(Set(store.project.scenes[0].shots.map(\.id)))
        store.deleteShot()
        try require(store.project.scenes[0].shots.isEmpty && store.editorUndoCount == 1 && store.isArmed, "Permitted armed batch deletion did not use one history entry")
        store.flushRecovery()
    }
    test("document changes clear selection and removal prunes only missing members") {
        let store = recordingStore(), scene = store.project.scenes[0]
        store.setTimelineShotSelection(Set(scene.shots.map(\.id)), primaryID: scene.shots[0].id)
        store.mutate { $0.scenes[0].shots.removeFirst() }
        try require(store.selectedShotIDs == [scene.shots[1].id] && store.selectedShotID == scene.shots[1].id, "Project edit left a removed shot selected")
        store.documentSessionID = UUID()
        try require(store.selectedShotIDs.isEmpty && store.selectedShotID == nil, "Reopening the same project retained the old selection")
        store.selectCue(scene.shots[1].id)
        var another = store.project; another.id = UUID(); store.project = another
        try require(store.selectedShotIDs.isEmpty && store.selectedShotID == nil, "Changing projects retained a shot selection")
        store.flushRecovery()
    }
    test("shot field clipboard copies exact Unicode and multiline text to a private pasteboard") {
        let store = recordingStore(), sceneID = store.project.scenes[0].id, shotID = store.project.scenes[0].shots[0].id
        let title = "Żuraw — close 🎥", notes = "  Follow singer\r\n\tWait, then widen\n "
        store.project.scenes[0].shots[0].title = title; store.project.scenes[0].shots[0].notes = notes
        let board = NSPasteboard.withUniqueName(); defer { board.releaseGlobally() }
        try require(store.copyTimelineShotText(.title, shotID: shotID, sceneID: sceneID, to: board), "Name copy failed")
        try require(board.string(forType: .string) == title && !store.canPasteTimelineShotText(.titleAndNotes, from: board), "Name copy changed text or fabricated a pair")
        try require(store.copyTimelineShotText(.notes, shotID: shotID, sceneID: sceneID, to: board), "Description copy failed")
        try require(board.string(forType: .string) == notes && store.canPasteTimelineShotText(.notes, from: board), "Description copy normalized exact whitespace")
        try require(!store.dirty && store.editorUndoCount == 0, "Copying fields dirtied the project")
    }
    test("pasting a name description pair targets only the context shot and stays metadata-only through Undo") {
        let store = recordingStore(), sceneID = store.project.scenes[0].id
        let source = store.project.scenes[0].shots[0], target = store.project.scenes[0].shots[1]
        store.project.scenes[0].shots[0].title = "🎥 SOLO"; store.project.scenes[0].shots[0].notes = "Hold\n\tFollow"
        let before = store.project, clock = store.playback.sample, updates = store.fake.updates, media = store.referenceMediaLoadIdentity
        store.setTimelineShotSelection([source.id, target.id], primaryID: source.id)
        let board = NSPasteboard.withUniqueName(); defer { board.releaseGlobally() }
        try require(store.copyTimelineShotText(.titleAndNotes, shotID: source.id, sceneID: sceneID, to: board), "Pair copy failed")
        try require(store.canPasteTimelineShotText(.titleAndNotes, from: board), "Typed pair was not recognized")
        try require(store.pasteTimelineShotText(.titleAndNotes, shotID: target.id, sceneID: sceneID, from: board), "Pair paste failed")
        var expected = target; expected.title = before.scenes[0].shots[0].title; expected.notes = before.scenes[0].shots[0].notes
        try require(store.project.scenes[0].shots == [before.scenes[0].shots[0], expected] && store.editorUndoCount == 1, "Pair paste changed camera timing or unrelated selected cues")
        try require(store.selectedShotIDs == [source.id, target.id] && store.selectedShotID == source.id, "Context paste changed selection")
        store.undo(); try require(store.project == before, "Pair Undo did not restore both fields")
        store.redo(); try require(store.project.scenes[0].shots[1] == expected, "Pair Redo failed")
        try require(store.playback.sample == clock && store.fake.updates == updates && store.fake.seekRequests.isEmpty && store.referenceMediaLoadIdentity == media, "Field paste/history reconfigured playback or media")
        store.flushRecovery()
    }
    test("individual field paste accepts ordinary text and extracts the chosen field from a pair") {
        let store = recordingStore(), scene = store.project.scenes[0], source = scene.shots[0], target = scene.shots[1]
        let board = NSPasteboard.withUniqueName(); defer { board.releaseGlobally() }
        board.setString("Manual\ntext", forType: .string)
        try require(store.pasteTimelineShotText(.title, shotID: target.id, sceneID: scene.id, from: board), "Plain text name paste failed")
        try require(store.project.scenes[0].shots[1].title == "Manual\ntext" && store.project.scenes[0].shots[1].notes == target.notes, "Name paste changed notes")
        store.project.scenes[0].shots[0].title = "Separate title"; store.project.scenes[0].shots[0].notes = "Separate\nnotes"
        try require(store.copyTimelineShotText(.titleAndNotes, shotID: source.id, sceneID: scene.id, to: board), "Pair preparation failed")
        try require(store.pasteTimelineShotText(.notes, shotID: target.id, sceneID: scene.id, from: board), "Pair description extraction failed")
        try require(store.project.scenes[0].shots[1].title == "Manual\ntext" && store.project.scenes[0].shots[1].notes == "Separate\nnotes", "Pair paste joined title with description")
        board.clearContents(); board.setString("", forType: .string)
        try require(store.pasteTimelineShotText(.notes, shotID: target.id, sceneID: scene.id, from: board) && store.project.scenes[0].shots[1].notes.isEmpty, "An intentionally empty description could not be pasted")
        store.flushRecovery()
    }
    test("malformed and oversized shot text clipboard payloads fail atomically") {
        let store = recordingStore(), scene = store.project.scenes[0], shot = scene.shots[0], before = store.project
        let board = NSPasteboard.withUniqueName(); defer { board.releaseGlobally() }
        let invalid = [Data("not json".utf8), Data(#"{"version":2,"title":"Name","notes":"Description"}"#.utf8), Data(repeating: 0, count: 1_048_577)]
        for data in invalid {
            board.clearContents(); board.setData(data, forType: AppStore.timelineShotTextPasteboardType)
            board.setString("Fallback must not mask malformed typed data", forType: .string)
            try require(!store.canPasteTimelineShotText(.titleAndNotes, from: board) && !store.pasteTimelineShotText(.notes, shotID: shot.id, sceneID: scene.id, from: board), "Invalid typed clipboard payload was accepted")
        }
        board.clearContents(); board.setString(String(repeating: "x", count: 65_537), forType: .string)
        try require(!store.canPasteTimelineShotText(.title, from: board) && !store.pasteTimelineShotText(.notes, shotID: shot.id, sceneID: scene.id, from: board), "Oversized ordinary text was accepted")
        board.clearContents(); board.setString("Only one field", forType: .string)
        try require(!store.pasteTimelineShotText(.titleAndNotes, shotID: shot.id, sceneID: scene.id, from: board), "Plain text was ambiguously split into two fields")
        try require(store.project == before && store.editorUndoCount == 0 && !store.dirty, "Rejected payload partially changed document history")
    }
    test("clipboard context guards reject reopened documents missing shots and edit locks") {
        let store = recordingStore(), scene = store.project.scenes[0], shot = scene.shots[0], session = store.documentSessionID
        let board = NSPasteboard.withUniqueName(); defer { board.releaseGlobally() }
        board.setString("Keep clipboard", forType: .string)
        store.documentSessionID = UUID()
        try require(!store.copyTimelineShotText(.notes, shotID: shot.id, sceneID: scene.id, expectedDocumentSessionID: session, to: board) && board.string(forType: .string) == "Keep clipboard", "Stale copy overwrote the private pasteboard")
        try require(!store.pasteTimelineShotText(.title, shotID: shot.id, sceneID: scene.id, expectedDocumentSessionID: session, from: board), "Stale menu pasted after same-project reopen")
        try require(!store.pasteTimelineShotText(.title, shotID: shot.id, sceneID: scene.id, expectedProjectID: UUID(), from: board), "Wrong project accepted paste")
        try require(!store.copyTimelineShotText(.title, shotID: shot.id, sceneID: UUID(), to: board) && !store.pasteTimelineShotText(.notes, shotID: UUID(), sceneID: scene.id, from: board), "A removed context shot was accepted")
        store.automationState = "Armed"
        try require(!store.pasteTimelineShotText(.notes, shotID: shot.id, sceneID: scene.id, from: board), "ARM edit lock was bypassed")
        store.automationState = "Disarmed"; store.isProjectLocked = true
        try require(!store.pasteTimelineShotText(.notes, shotID: shot.id, sceneID: scene.id, from: board), "Protected document accepted paste")
        try require(store.copyTimelineShotText(.notes, shotID: shot.id, sceneID: scene.id, to: board), "Read-only metadata copy was unnecessarily locked")
        try require(store.project.scenes[0] == scene && store.editorUndoCount == 0, "Rejected context operations altered the show")
    }
    test("atomic shot metadata helper validates compare-and-set bounds and unchanged values") {
        let store = recordingStore(), scene = store.project.scenes[0], shot = scene.shots[0]
        try require(!store.updateShotText("New", notes: "New", shotID: shot.id, sceneID: scene.id, projectID: store.project.id, expectedTitle: "Stale"), "Stale title comparison accepted both fields")
        try require(!store.updateShotText("New", notes: "New", shotID: shot.id, sceneID: scene.id, projectID: store.project.id, expectedNotes: "Stale"), "Stale description comparison accepted both fields")
        try require(!store.updateShotText(nil, notes: nil, shotID: shot.id, sceneID: scene.id, projectID: store.project.id), "Empty metadata request accepted")
        try require(!store.updateShotText(String(repeating: "🎥", count: 16_385), notes: "Valid", shotID: shot.id, sceneID: scene.id, projectID: store.project.id), "UTF8 title bound was checked as characters")
        try require(!store.updateShotText("Valid", notes: String(repeating: "x", count: 65_537), shotID: shot.id, sceneID: scene.id, projectID: store.project.id), "Oversized notes partially saved the valid title")
        try require(store.updateShotText(shot.title, notes: shot.notes, shotID: shot.id, sceneID: scene.id, projectID: store.project.id, expectedTitle: shot.title, expectedNotes: shot.notes, expectedDocumentSessionID: store.documentSessionID), "Unchanged valid metadata did not succeed")
        try require(store.project.scenes[0] == scene && store.editorUndoCount == 0 && !store.dirty, "Rejected or unchanged metadata created history")
    }
}
