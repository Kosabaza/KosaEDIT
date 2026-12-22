// Append to the isolated AppStore harness, then call
// runSetlistStoreRegressions(test: test) from its @MainActor main entrypoint.
@MainActor func runSetlistStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    test("song description and color are one undoable edit and survive project loading") {
        try withPreferencesFixture { preferences, _, directory in
            let store = AppStore(preferences: preferences, initialProject: preferencesProject())
            let scene = store.project.scenes[0], before = store.project
            try require(store.updateSetlistSong(scene.id, edit: .init(name: scene.name, startFrame: scene.startFrame,
                durationFrames: scene.durationFrames, bpm: scene.bpm, songDescription: "Chorus\nKeep audience wide", colorLabel: .purple, updatesColorLabel: true)), "Metadata edit was rejected")
            let edited = store.project
            try require(edited.scenes[0].songDescription == "Chorus\nKeep audience wide" && edited.scenes[0].colorLabel == .purple, "Song metadata was lost")
            try require(edited.scenes[0].shots == scene.shots && edited.scenes[0].markers == scene.markers, "Metadata changed timeline content")
            store.undo(); try require(store.project == before, "Metadata edit needed more than one Undo")
            store.redo(); try require(store.project == edited, "Redo did not restore metadata")
            let url = directory.appendingPathComponent("Song-description.kosaedit")
            try ProjectIO.save(edited, to: url); store.testLoadAndWait(url)
            try require(store.project.scenes[0].songDescription == edited.scenes[0].songDescription && store.project.scenes[0].colorLabel == .purple, "Opening a show reset song metadata")
        }
    }
    test("deliberate setlist navigation seeks during forward and reverse internal playback") {
        let store = recordingStore()
        let target = ShowScene(name: "Second", startFrame: 1000, durationFrames: 200)
        store.project.scenes.append(target)
        for speed in [1.0, 8.0, -2.0] {
            var reading = store.reading; reading.running = true; reading.playbackSpeed = speed; reading.basePlaybackSpeed = speed
            store.apply(reading)
            let count = store.fake.seekRequests.count
            try require(store.navigateToSetlistSong(target.id), "Internal playback prevented navigation")
            try require(store.sceneID == target.id && store.fake.seekRequests.count == count + 1 && store.fake.seekRequests.last == target.startFrame, "Song activation did not navigate to its start")
            try require(store.playing && store.playback.sample.running && store.playback.sample.playbackSpeed == speed && store.basePlaybackSpeed == speed, "Song jump paused or changed J/K/L speed")
        }
    }
    test("setlist navigation keeps LTC lock REC and missing-song safeguards") {
        let store = recordingStore(), selected = store.sceneID, original = store.project
        let target = ShowScene(name: "Second", startFrame: 1000, durationFrames: 200)
        store.project.scenes.append(target)
        let before = store.fake.seekRequests.count
        store.ltcActive = true; try require(!store.navigateToSetlistSong(target.id), "LTC-follow permitted a clock jump")
        store.ltcActive = false; store.recording = true; try require(!store.navigateToSetlistSong(target.id), "REC permitted a clock jump")
        store.recording = false; try require(!store.navigateToSetlistSong(UUID()), "Missing song changed the clock")
        try require(store.sceneID == selected && store.fake.seekRequests.count == before, "Rejected navigation altered selection or conductor")
        try require(store.project.scenes[0] == original.scenes[0] && !store.dirty, "Navigation edited show data")
    }
    test("setlist retime preserves cue IDs and is one undoable edit") {
        let store = recordingStore()
        store.project.scenes[0].markers = [.init(frame: 125, title: "Verse")]
        store.project.scenes[0].videoClip = .init(path: "/missing.mov", sourceInSeconds: 3, sourceOutSeconds: 7, timelineStartFrame: 100)
        let original = store.project, id = original.scenes[0].id
        let shotID = original.scenes[0].shots[0].id; store.selectedShotID = shotID
        try require(store.updateSetlistSong(id, edit: .init(name: "Renamed", startFrame: 500, durationFrames: 100, bpm: 98)), "Song edit was rejected")
        try require(store.project.scenes[0].shots[0].startFrame == 500 && store.project.scenes[0].shots[0].id == shotID, "Retime lost relative cue position or identity")
        try require(store.project.scenes[0].markers[0].frame == 525, "Marker did not move with song")
        try require(store.project.scenes[0].videoClip?.timelineStartFrame == 500 && store.project.scenes[0].videoClip?.sourceInSeconds == 3, "Video placement moved its source in point")
        try require(store.selectedShotID == shotID && store.dirty, "Selected shot or dirty state was lost")
        let edited = store.project
        store.undo(); try require(store.project == original, "Song retime required multiple Undo steps")
        store.redo(); try require(store.project == edited, "Song retime could not be redone")
    }
    test("setlist live edit lock prevents add duplicate delete reorder and retime") {
        let store = recordingStore(); store.automationState = "Armed"; store.project.settings.editWhileArmed = false
        let original = store.project, id = original.scenes[0].id, selected = store.sceneID
        try require(store.addSetlistSong() == nil && store.duplicateSetlistSong(id) == nil, "Locked setlist created songs")
        try require(!store.removeSetlistSong(id) && !store.moveSetlistSong(id, before: nil), "Locked setlist removed or reordered songs")
        try require(!store.updateSetlistSong(id, edit: .init(name: "X", startFrame: 300, durationFrames: 100, bpm: 120)), "Locked setlist changed timecode")
        try require(!store.arrangeSetlistSongs(from: 500, gapFrames: 0), "Locked setlist was arranged")
        try require(store.project == original && store.sceneID == selected && !store.dirty, "Rejected edit changed show state")
    }
    test("setlist add and removing the last song restore coherent selection") {
        let store = recordingStore(); store.project.scenes = []; store.sceneID = nil; store.frame = 1234
        let added = try requireValue(store.addSetlistSong(), "Add failed for an empty setlist")
        try require(store.sceneID == added && store.scene?.startFrame == 1234 && store.selectedShotID == nil, "New song selection or timecode was wrong")
        try require(store.removeSetlistSong(added) && store.project.scenes.isEmpty && store.sceneID == nil && store.selectedShotID == nil, "Removing the final song left stale selection")
        store.undo(); try require(store.project.scenes.count == 1 && store.sceneID == added, "Undo did not restore removed song selection")
    }
    test("setlist reorder changes visible order while preserving absolute timing and playhead") {
        let store = recordingStore()
        store.project.scenes.append(.init(name: "Two", startFrame: 500, durationFrames: 100))
        let original = store.project, sceneID = store.sceneID, frame = store.frame
        try require(store.moveSetlistSong(original.scenes[1].id, before: original.scenes[0].id), "Reorder failed")
        try require(store.project.scenes == original.scenes.reversed(), "Reorder changed more than order")
        try require(store.sceneID == sceneID && store.frame == frame, "Reorder sought or switched active song")
        store.undo(); try require(store.project == original, "Reorder could not be undone")
    }
    test("setlist duplicate has fresh identities and is placed after existing timecode ranges") {
        let store = recordingStore()
        store.project.scenes[0].markers = [.init(frame: 125, title: "Verse")]
        store.project.scenes.append(.init(name: "Two", startFrame: 500, durationFrames: 100))
        let original = store.project, source = original.scenes[0]
        let newID = try requireValue(store.duplicateSetlistSong(source.id), "Duplicate failed")
        let copy = try requireValue(store.project.scenes.first { $0.id == newID }, "Duplicate missing from project")
        try require(copy.startFrame == 600 && copy.shots[0].startFrame == 600, "Duplicate overlapped an existing song")
        try require(copy.shots[0].id != source.shots[0].id && copy.markers[0].id != source.markers[0].id, "Duplicate reused cue or marker IDs")
        try require(store.project.scenes[0] == source && store.sceneID == newID, "Duplicate changed original song or did not select copy")
        store.undo(); try require(store.project == original, "Duplicate could not be undone in one step")
    }
    test("setlist invalid arrangement leaves project history and dirty state unchanged") {
        let store = recordingStore()
        store.project.scenes.append(.init(name: "Two", startFrame: 500, durationFrames: 100))
        let original = store.project, id = store.sceneID, frame = store.frame
        try require(!store.arrangeSetlistSongs(from: store.project.frameRate.framesPerDay - 100, gapFrames: 10), "Cross-midnight arrangement was accepted")
        try require(store.project == original && store.sceneID == id && store.frame == frame && !store.dirty, "Failed arrangement partially edited the show")
        store.undo(); try require(store.project == original, "Failed arrangement inserted Undo history")
        try require(store.arrangeSetlistSongs(from: 1000, gapFrames: 25), "Valid arrangement was rejected")
        try require(store.project.scenes.map(\.startFrame) == [1000, 1125], "Arrangement ignored setlist order or gap")
        store.undo(); try require(store.project == original, "Whole arrangement required multiple Undo steps")
    }
    test("setlist end of day add clamps duration and rejects impossible duplicate") {
        let store = recordingStore(); store.project.scenes = []; store.sceneID = nil
        store.frame = store.project.frameRate.framesPerDay - 1
        let id = try requireValue(store.addSetlistSong(), "Last-frame song add failed")
        try require(store.scene?.durationFrames == 1, "Default song duration crossed midnight")
        let original = store.project
        try require(store.duplicateSetlistSong(id) == nil && store.addSetlistSong() == nil, "No-space operation wrapped to another day")
        try require(store.project == original, "Failed add/duplicate changed original song")
    }
}

private func requireValue<Value>(_ value: Value?, _ message: String) throws -> Value {
    guard let value else { throw AppStoreTestFailure(message) }
    return value
}
