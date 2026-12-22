import Foundation

@MainActor func runTimelineCompanionStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    func cueEdit(_ store: AppStore, title: String? = nil, notes: String? = nil) -> RemoteCueMetadataEdit {
        let shot = store.project.scenes[0].shots[0]
        return .init(projectID: store.project.id, documentSessionID: store.documentSessionID, cueID: shot.id,
            title: title, notes: notes, expectedTitle: title == nil ? nil : shot.title, expectedNotes: notes == nil ? nil : shot.notes)
    }
    func defaultEdit(_ store: AppStore, title: String) -> RemoteCameraDefaultTitleEdit {
        .init(projectID: store.project.id, documentSessionID: store.documentSessionID, sourceID: 1,
            title: title, expectedTitle: store.project.sources[0].defaultShotTitle)
    }
    test("Companion cue title and description form one metadata edit without disturbing playback") {
        let store = recordingStore(), before = store.project, clock = store.playback.sample
        let updates = store.fake.updates, media = store.referenceMediaLoadIdentity
        let request = cueEdit(store, title: "Close · Żółć", notes: "Hold\nSlow push")
        try require(store.performRemoteCommand(.editCue(request)) == .accepted, "Valid metadata command rejected")
        var expected = before; expected.scenes[0].shots[0].title = "Close · Żółć"; expected.scenes[0].shots[0].notes = "Hold\nSlow push"
        try require(store.project == expected && store.editorUndoCount == 1 && store.dirty, "Remote metadata changed timing/camera/AUX or created multiple Undo entries")
        try require(store.fake.updates == updates && store.fake.seekRequests.isEmpty && store.playback.sample == clock && store.referenceMediaLoadIdentity == media, "Remote metadata reconfigured conductor, clock or media")
        store.undo(); try require(store.project == before, "One Undo did not restore both fields")
        store.redo(); try require(store.project == expected && store.fake.updates == updates, "Metadata Redo disturbed outputs")
        store.flushRecovery()
    }
    test("Companion CAS rejects an entire combined edit if either field has changed") {
        let store = recordingStore()
        var request = cueEdit(store, title: "Replace", notes: "Replace description")
        request.expectedNotes = "Old draft"
        let before = store.project
        guard case .conflict = store.performRemoteCommand(.editCue(request)) else { throw AppStoreTestFailure("Stale description CAS accepted") }
        try require(store.project == before && store.editorUndoCount == 0 && !store.dirty && store.fake.updates == 0, "Failed CAS partially replaced a field")
        request = cueEdit(store, title: "Replace", notes: "Replace description"); request.expectedTitle = "Old name"
        guard case .conflict = store.performRemoteCommand(.editCue(request)) else { throw AppStoreTestFailure("Stale title CAS accepted") }
        try require(store.project == before, "Stale title changed notes")
    }
    test("Companion cue edits reject reopened documents stale projects missing cues and busy states") {
        let store = recordingStore(), before = store.project
        var request = cueEdit(store, notes: "New")
        request.documentSessionID = UUID()
        guard case .conflict = store.performRemoteCommand(.editCue(request)) else { throw AppStoreTestFailure("Stale document session accepted") }
        request = cueEdit(store, notes: "New"); request.projectID = UUID()
        guard case .conflict = store.performRemoteCommand(.editCue(request)) else { throw AppStoreTestFailure("Stale project accepted") }
        request = cueEdit(store, notes: "New"); request.cueID = UUID()
        guard case .rejected = store.performRemoteCommand(.editCue(request)) else { throw AppStoreTestFailure("Missing cue accepted") }
        for activity in [ProjectDocumentActivity.opening, .saving] {
            store.projectDocumentActivity = activity
            guard case .conflict = store.performRemoteCommand(.editCue(cueEdit(store, notes: "New"))) else { throw AppStoreTestFailure("Busy project accepted remote metadata") }
        }
        try require(store.project == before && !store.dirty && store.fake.updates == 0, "Rejected identity/busy command changed the show")
    }
    test("Companion cue edits enforce ARM permission and password locks") {
        let store = recordingStore(), before = store.project
        store.automationState = "Armed"
        guard case .conflict = store.performRemoteCommand(.editCue(cueEdit(store, notes: "Blocked"))) else { throw AppStoreTestFailure("ARM editing lock bypassed") }
        try require(store.project == before, "ARM lock changed project")
        store.project.settings.editWhileArmed = true
        try require(store.performRemoteCommand(.editCue(cueEdit(store, notes: "Allowed live edit"))) == .accepted && store.isArmed && store.fake.updates == 0, "Permitted armed metadata disturbed automation")
        store.project.editProtection = try ProjectEditProtection.make(password: "Private companion fixture")
        store.lockProject()
        let locked = store.project
        guard case .conflict = store.performRemoteCommand(.editCue(cueEdit(store, notes: "Blocked"))) else { throw AppStoreTestFailure("Password lock bypassed") }
        try require(store.project == locked, "Locked project changed")
        store.flushRecovery()
    }
    test("Companion direct enum inputs cannot bypass metadata bounds and expected field pairs") {
        let store = recordingStore(), before = store.project
        var request = cueEdit(store, title: "A", notes: String(repeating: "ą", count: 32_769))
        guard case .rejected = store.performRemoteCommand(.editCue(request)) else { throw AppStoreTestFailure("Oversize metadata accepted through typed adapter") }
        request = cueEdit(store, title: "A"); request.expectedTitle = nil
        guard case .rejected = store.performRemoteCommand(.editCue(request)) else { throw AppStoreTestFailure("Missing expected value accepted through typed adapter") }
        request = cueEdit(store)
        guard case .rejected = store.performRemoteCommand(.editCue(request)) else { throw AppStoreTestFailure("Empty edit accepted") }
        try require(store.project == before && !store.dirty && store.editorUndoCount == 0, "Rejected typed metadata changed state")
    }
    test("Companion camera default changes only future REC naming and supports empty fallback") {
        let store = recordingStore(), before = store.project
        try require(store.performRemoteCommand(.cameraDefaultTitle(defaultEdit(store, title: "  Singer close  "))) == .accepted, "Camera default command rejected")
        try require(store.project.sources[0].defaultShotTitle == "Singer close" && store.project.scenes == before.scenes && store.fake.updates == 0 && store.editorUndoCount == 1, "Default renamed existing cues or changed show timing")
        try require(store.performRemoteCommand(.cameraDefaultTitle(defaultEdit(store, title: ""))) == .accepted && store.project.sources[0].defaultShotTitle.isEmpty, "Empty default did not restore camera-name fallback")
        store.flushRecovery()
    }
    test("Companion camera default guards stale session CAS missing camera permissions and invalid text") {
        let store = recordingStore(), before = store.project
        var request = defaultEdit(store, title: "New"); request.documentSessionID = UUID()
        guard case .conflict = store.performRemoteCommand(.cameraDefaultTitle(request)) else { throw AppStoreTestFailure("Default stale session accepted") }
        request = defaultEdit(store, title: "New"); request.expectedTitle = "Old"
        guard case .conflict = store.performRemoteCommand(.cameraDefaultTitle(request)) else { throw AppStoreTestFailure("Default stale CAS accepted") }
        request = defaultEdit(store, title: "New"); request.sourceID = 99
        guard case .rejected = store.performRemoteCommand(.cameraDefaultTitle(request)) else { throw AppStoreTestFailure("Missing camera default accepted") }
        for value in ["One\nTwo", String(repeating: "ą", count: 2049)] {
            guard case .rejected = store.performRemoteCommand(.cameraDefaultTitle(defaultEdit(store, title: value))) else { throw AppStoreTestFailure("Invalid camera default accepted") }
        }
        store.automationState = "Armed"
        guard case .conflict = store.performRemoteCommand(.cameraDefaultTitle(defaultEdit(store, title: "Locked"))) else { throw AppStoreTestFailure("Default bypassed editing permission") }
        try require(store.project == before && !store.dirty && store.editorUndoCount == 0, "Rejected camera default changed project")
    }
    test("Companion navigation shares frame and cut destinations including adjacent songs") {
        let store = recordingStore()
        store.project.scenes[0].shots = [.init(sourceID: 1, startFrame: 100, durationFrames: 25), .init(sourceID: 2, startFrame: 150, durationFrames: 25)]
        let next = ShowScene(name: "Next", startFrame: 900, durationFrames: 50, shots: [.init(sourceID: 1, startFrame: 900, durationFrames: 50)])
        store.project.scenes.append(next); store.frame = 120; store.playback.setFrame(120)
        try require(store.performRemoteCommand(.navigateTimeline(direction: .nextFrame, wholeSetlist: false)) == .accepted && store.fake.seekRequests.last == 121, "Next frame did not use display position")
        store.playback.setFrame(120)
        try require(store.performRemoteCommand(.navigateTimeline(direction: .previousFrame, wholeSetlist: false)) == .accepted && store.fake.seekRequests.last == 119, "Previous frame destination wrong")
        store.playback.setFrame(120)
        try require(store.performRemoteCommand(.navigateTimeline(direction: .nextCut, wholeSetlist: false)) == .accepted && store.fake.seekRequests.last == 150, "Next cut destination wrong")
        store.playback.setFrame(150); store.frame = 150
        try require(store.performRemoteCommand(.navigateTimeline(direction: .previousCut, wholeSetlist: false)) == .accepted && store.fake.seekRequests.last == 100, "Previous cut destination wrong")
        store.playback.setFrame(150); store.frame = 150
        try require(store.performRemoteCommand(.navigateTimeline(direction: .nextCut, wholeSetlist: true)) == .accepted && store.fake.seekRequests.last == 900 && store.sceneID == next.id, "All-song navigation did not use adjacent setlist projection")
    }
    test("Companion navigation cannot bypass LTC REC and end-of-song guards") {
        let store = recordingStore(), command = RemoteCommand.navigateTimeline(direction: .nextFrame, wholeSetlist: false)
        store.ltcActive = true
        guard case .conflict = store.performRemoteCommand(command) else { throw AppStoreTestFailure("LTC navigation accepted") }
        store.ltcActive = false; store.recording = true
        guard case .conflict = store.performRemoteCommand(command) else { throw AppStoreTestFailure("REC navigation accepted") }
        store.recording = false; store.frame = 199; store.playback.setFrame(199)
        guard case .conflict = store.performRemoteCommand(command) else { throw AppStoreTestFailure("Frame beyond visible song accepted") }
        try require(store.fake.seekRequests.isEmpty && store.fake.manualRoutes.isEmpty, "Blocked navigation sought or routed a camera")
    }
    test("Companion favorite and review edits are metadata-only single Undo and enforce camera assignment") {
        let store = recordingStore()
        store.project.scenes[0].shots[1].sourceID = 2
        let cue = store.project.scenes[0].shots[0]
        let favorite = ShotDescriptionFavorite(name: "Push", text: "Vocalist · Slow push", cameraIDs: [cue.sourceID], appliesToAllCameras: false, shortcutSlot: 1)
        store.project.shotDescriptionWorkspace.favorites = [favorite]
        let before = store.project, clock = store.playback.sample, media = store.referenceMediaLoadIdentity
        let request = RemoteDescriptionFavoriteEdit(projectID: store.project.id, documentSessionID: store.documentSessionID,
            cueID: cue.id, favoriteID: favorite.id, expectedNotes: cue.notes)
        try require(store.performRemoteCommand(.applyDescriptionFavorite(request)) == .accepted, "Favorite rejected")
        try require(store.project.scenes[0].shots[0].notes == favorite.text && store.editorUndoCount == 1, "Favorite did not create exactly one metadata Undo")
        try require(store.fake.updates == 0 && store.fake.seekRequests.isEmpty && store.playback.sample == clock && store.referenceMediaLoadIdentity == media, "Favorite disturbed clock, switcher or video")
        guard case .conflict = store.performRemoteCommand(.applyDescriptionFavorite(request)) else { throw AppStoreTestFailure("Stale favorite CAS accepted") }
        store.undo(); try require(store.project == before && store.fake.updates == 0, "Favorite Undo reset transport")
        let other = store.project.scenes[0].shots[1]
        var wrong = request; wrong.cueID = other.id; wrong.expectedNotes = other.notes
        guard case .rejected = store.performRemoteCommand(.applyDescriptionFavorite(wrong)) else { throw AppStoreTestFailure("Favorite applied to unassigned camera") }
        let review = RemoteDescriptionReviewEdit(projectID: store.project.id, documentSessionID: store.documentSessionID, cueID: cue.id, review: true, expectedReview: false)
        try require(store.performRemoteCommand(.descriptionReview(review)) == .accepted && store.project.shotDescriptionWorkspace.reviewShotIDs.contains(cue.id), "Review flag did not persist")
        guard case .conflict = store.performRemoteCommand(.descriptionReview(review)) else { throw AppStoreTestFailure("Stale review comparison accepted") }
        store.flushRecovery()
    }
    test("Companion previous description copies same camera inside song without seeking") {
        let store = recordingStore(), first = store.project.scenes[0].shots[0]
        store.project.scenes[0].shots[0].notes = "Singer · Hold"
        store.project.scenes[0].shots[1].sourceID = 2
        let next = Shot(sourceID: first.sourceID, startFrame: first.startFrame + 30, durationFrames: 20, title: "Next", notes: "Replace")
        store.project.scenes[0].shots.append(next)
        let request = RemoteDescriptionCopyEdit(projectID: store.project.id, documentSessionID: store.documentSessionID, cueID: next.id, expectedNotes: "Replace")
        try require(store.performRemoteCommand(.copyPreviousDescription(request)) == .accepted, "Previous description rejected")
        try require(store.project.scenes[0].shots.last?.notes == "Singer · Hold" && store.fake.updates == 0 && store.fake.seekRequests.isEmpty, "Previous description changed engine or wrong metadata")
        store.flushRecovery()
    }
    test("Companion description workflow rejects stale sessions locked edits and absent cues") {
        let store = recordingStore(), cue = store.project.scenes[0].shots[0]
        let favorite = ShotDescriptionFavorite(name: "Push", text: "Push")
        store.project.shotDescriptionWorkspace.favorites = [favorite]
        let request = RemoteDescriptionFavoriteEdit(projectID: store.project.id, documentSessionID: store.documentSessionID, cueID: cue.id, favoriteID: favorite.id, expectedNotes: cue.notes)
        var stale = request; stale.documentSessionID = UUID()
        guard case .conflict = store.performRemoteCommand(.applyDescriptionFavorite(stale)) else { throw AppStoreTestFailure("Reopened document favorite accepted") }
        stale = request; stale.cueID = UUID()
        guard case .rejected = store.performRemoteCommand(.applyDescriptionFavorite(stale)) else { throw AppStoreTestFailure("Missing favorite cue accepted") }
        let before = store.project
        store.automationState = "Armed"
        guard case .conflict = store.performRemoteCommand(.applyDescriptionFavorite(request)) else { throw AppStoreTestFailure("Favorite bypassed ARM editing policy") }
        let review = RemoteDescriptionReviewEdit(projectID: store.project.id, documentSessionID: store.documentSessionID, cueID: cue.id, review: true, expectedReview: false)
        guard case .conflict = store.performRemoteCommand(.descriptionReview(review)) else { throw AppStoreTestFailure("Review bypassed ARM editing policy") }
        let previous = RemoteDescriptionCopyEdit(projectID: store.project.id, documentSessionID: store.documentSessionID, cueID: cue.id, expectedNotes: cue.notes)
        guard case .conflict = store.performRemoteCommand(.copyPreviousDescription(previous)) else { throw AppStoreTestFailure("Copy previous bypassed ARM editing policy") }
        try require(store.project == before && store.editorUndoCount == 0 && !store.dirty, "Rejected description command changed project")
    }
    test("Companion queue selection is safe while armed and never seeks changes song or reloads video") {
        let store = recordingStore(), first = store.project.scenes[0].shots[0]
        store.project.shotDescriptionWorkspace.reviewShotIDs = [first.id]
        store.clearTimelineShotSelection(); store.automationState = "Armed"; store.ltcActive = true
        let clock = store.playback.sample, scene = store.sceneID, media = store.referenceMediaLoadIdentity
        let request = RemoteDescriptionQueueNavigation(projectID: store.project.id, documentSessionID: store.documentSessionID, forward: true, expectedSelectedCueID: nil)
        try require(store.performRemoteCommand(.descriptionQueue(request)) == .accepted && store.selectedShotID != nil, "Read-only queue selection rejected while armed")
        try require(store.fake.updates == 0 && store.fake.seekRequests.isEmpty && store.sceneID == scene && store.referenceMediaLoadIdentity == media && store.playback.sample == clock, "Queue touched active show clock, song or video")
        guard case .conflict = store.performRemoteCommand(.descriptionQueue(request)) else { throw AppStoreTestFailure("Stale queue selection accepted") }
        var stale = request; stale.documentSessionID = UUID(); stale.expectedSelectedCueID = store.selectedShotID
        guard case .conflict = store.performRemoteCommand(.descriptionQueue(stale)) else { throw AppStoreTestFailure("Stale queue document accepted") }
        try require(store.editorUndoCount == 0 && !store.dirty, "Selection created project metadata edit")
    }
    test("Companion description projection bounds favorites omits template text and caches clock-only publications") {
        let store = recordingStore(), cue = store.project.scenes[0].shots[0]
        let favorite = ShotDescriptionFavorite(name: "Push", text: String(repeating: "x", count: 4096), shortcutSlot: 1)
        store.project.shotDescriptionWorkspace.favorites = [favorite]
        store.project.shotDescriptionWorkspace.reviewShotIDs = [cue.id]
        let projection = CompanionDescriptionProjection()
        let first = projection.snapshot(project: store.project, revision: store.projectRevision, selectedCueID: cue.id)
        try require(first.favorites.count == 1 && first.favorites[0]["text"] == nil && first.favorites[0]["name"] as? String == "Push", "Feedback exposed full favorite text")
        try require(first.reviewIDs == [cue.id] && first.selectedCue["needsReview"] as? Bool == true, "Review snapshot incomplete")
        let data = try JSONSerialization.data(withJSONObject: ["descriptionFavorites": first.favorites, "descriptionQueue": first.queue, "selectedCue": first.selectedCue])
        try require(data.count < 4096, "Single favorite feedback includes large template body")
        var altered = store.project; altered.shotDescriptionWorkspace.favorites[0].name = "Not rebuilt on clock tick"
        let cached = projection.snapshot(project: altered, revision: store.projectRevision, selectedCueID: cue.id)
        try require(cached.favorites[0]["name"] as? String == "Push", "Clock-only projection rebuilt project metadata")
        let next = projection.snapshot(project: altered, revision: store.projectRevision + 1, selectedCueID: nil)
        try require(next.favorites[0]["name"] as? String == "Not rebuilt on clock tick" && next.selectedCue.isEmpty, "Metadata revision or clear selection not reflected")
    }

    test("Companion queue advances strictly beyond completed simultaneous shots") {
        let store = recordingStore()
        let first = Shot(sourceID: 1, startFrame: 100, durationFrames: 20, title: "Written vocal", notes: "Done")
        let second = Shot(sourceID: 2, startFrame: 100, durationFrames: 20, route: .init(kind: .aux), title: "Audience", notes: "")
        let third = Shot(sourceID: 1, startFrame: 130, durationFrames: 20, title: "Next phrase", notes: "")
        store.project.scenes[0].shots = [first, second, third]
        store.setTimelineShotSelection([first.id], primaryID: first.id)
        let request = RemoteDescriptionQueueNavigation(projectID: store.project.id, documentSessionID: store.documentSessionID, forward: true, expectedSelectedCueID: first.id)
        try require(store.performRemoteCommand(.descriptionQueue(request)) == .accepted && store.selectedShotID == second.id, "Queue skipped same-TC next camera after completed cue")
        store.project.scenes[0].shots[1].notes = "Complete"
        let forward = RemoteDescriptionQueueNavigation(projectID: store.project.id, documentSessionID: store.documentSessionID, forward: true, expectedSelectedCueID: second.id)
        try require(store.performRemoteCommand(.descriptionQueue(forward)) == .accepted && store.selectedShotID == third.id, "Completed simultaneous cue looped to earlier item")
        store.project.scenes[0].shots[0].notes = ""
        store.setTimelineShotSelection([second.id], primaryID: second.id)
        let reverse = RemoteDescriptionQueueNavigation(projectID: store.project.id, documentSessionID: store.documentSessionID, forward: false, expectedSelectedCueID: second.id)
        try require(store.performRemoteCommand(.descriptionQueue(reverse)) == .accepted && store.selectedShotID == first.id, "Reverse queue skipped same-TC preceding camera")
        try require(store.fake.seekRequests.isEmpty && store.fake.updates == 0, "Queue selection moved show clock")
    }

}
