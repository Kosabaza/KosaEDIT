// Future-cue selection edits the selected cue while the show clock keeps its
// active scene. Conductor and network/hardware adapters remain inert.
@MainActor func runCueSelectionStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    test("future cue selection survives stopped and running clock updates without changing conductor scene") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo()), project = preferencesProject()
            store.project = project; store.sceneID = project.scenes[0].id; store.frame = 120
            let future = project.scenes[1].shots[0], updates = store.fake.updates
            store.selectCue(future.id)
            try require(store.sceneID == project.scenes[0].id && store.frame == 120 && store.fake.updates == updates, "Selecting a future cue changed the live clock or conductor scope")
            for running in [false, true] {
                var reading = store.reading; reading.frame = 120; reading.running = running; store.apply(reading)
                try require(store.selectedShotID == future.id && store.selectedShot == future && store.sceneID == project.scenes[0].id, "Clock publication cleared the future cue editing context")
            }
            var later = store.reading; later.frame = 320; store.apply(later)
            try require(store.sceneID == project.scenes[1].id && store.selectedShotID == future.id, "Auto song following lost explicit cue selection")
        }
    }
    test("editing a selected future cue changes its owning song and preserves clock and Undo context") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo()), original = preferencesProject()
            store.project = original; store.sceneID = original.scenes[0].id; store.frame = 120
            var future = original.scenes[1].shots[0]; store.selectCue(future.id)
            future.startFrame = 310; future.durationFrames = 40; future.title = "Edited future cue"; future.notes = "Keep clock running"
            store.updateShot(future)
            try require(store.project.scenes[0] == original.scenes[0] && store.project.scenes[1].shots == [future], "Editing future cue used the current scene instead of its owner")
            try require(store.sceneID == original.scenes[0].id && store.frame == 120 && store.selectedShot == future, "Editing future cue changed clock scope or lost Inspector selection")
            store.undo()
            try require(store.project == original && store.selectedShotID == future.id && store.selectedShot == original.scenes[1].shots[0], "Undo lost the selected foreign cue or its original content")
            store.redo()
            try require(store.selectedShot == future, "Redo lost owner-aware selection")
        }
    }
    test("duplicating a future cue inserts the copy in its owner and keeps its selection independent of playback") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo()), original = preferencesProject()
            store.project = original; store.sceneID = original.scenes[0].id; store.frame = 120
            let future = original.scenes[1].shots[0]; store.selectCue(future.id); store.duplicateShot()
            let copy = try requireValue(store.selectedShot, "Duplicated foreign cue was not selected")
            try require(copy.id != future.id && copy.startFrame == future.endFrame && copy.durationFrames == future.durationFrames, "Future cue copy lost identity or duration")
            try require(store.project.scenes[0] == original.scenes[0] && store.project.scenes[1].shots.count == 2 && store.project.scenes[1].shots.contains(copy), "Future cue copy was inserted into the current song")
            var reading = store.reading; reading.frame = 120; reading.running = true; store.apply(reading)
            try require(store.sceneID == original.scenes[0].id && store.selectedShotID == copy.id && store.selectedShot == copy, "Clock publication discarded the duplicated foreign cue")
        }
    }
    test("Go to selected future cue preserves selection and guards LTC and rehearsal recording") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo()), project = preferencesProject()
            store.project = project; store.sceneID = project.scenes[0].id; store.frame = 120
            let future = project.scenes[1].shots[0]; store.selectCue(future.id)
            store.ltcActive = true; store.goToSelectedCue()
            store.ltcActive = false; store.recording = true; store.goToSelectedCue()
            try require(store.fake.seekRequests.isEmpty && store.sceneID == project.scenes[0].id && store.selectedShotID == future.id, "Cue navigation moved an LTC or recording clock")
            store.recording = false; store.goToSelectedCue()
            try require(store.fake.seekRequests == [future.startFrame] && store.sceneID == project.scenes[1].id && store.selectedShotID == future.id, "Explicit cue navigation lost selection or performed extra seeks")
        }
    }
    test("ordinary scene selection resets cue persistence and auto following clears ordinary shot selection") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo()), project = preferencesProject()
            store.project = project; store.sceneID = project.scenes[0].id; store.frame = 120
            store.selectCue(project.scenes[1].shots[0].id)
            store.selectScene(project.scenes[0].id, seekToStart: false)
            try require(store.selectedShotID == nil, "Ordinary song selection retained a previous explicit cue")
            store.selectedShotID = project.scenes[0].shots[0].id
            var reading = store.reading; reading.frame = 320; store.apply(reading)
            try require(store.sceneID == project.scenes[1].id && store.selectedShotID == nil, "Ordinary timeline selection no longer cleared when the active song changed")
        }
    }
    test("shared reference AVPlayer applies speed changes immediately within the media sync throttle") {
        try withPreferencesFixture { preferences, _, _ in
            guard let path = ProcessInfo.processInfo.environment["KOSA_TEST_REFERENCE_MOVIE"] else { throw AppStoreTestFailure("Missing generated reference fixture") }
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.project = .init(sources: [], scenes: [.init(name: "Video", startFrame: 0, durationFrames: 250, videoClip: .init(path: path, timelineStartFrame: 0))])
            store.sceneID = store.project.scenes[0].id; store.frame = 0
            let player = AudioContinuityPlayer(); player.testItem.setPreparationStatus(.readyToPlay); player.isMuted = true
            store.mediaPlayer = player; store.mediaDuration = 10
            let original = store.project
            var reading = store.reading; reading.frame = 0; reading.running = true; reading.playbackSpeed = 0.5; reading.basePlaybackSpeed = 0.5
            store.apply(reading)
            try require(store.mediaInRange && abs(player.rate - 0.5) < 0.001, "Reference player did not start at the internal clock speed")
            reading.playbackSpeed = 2; reading.basePlaybackSpeed = 2; store.apply(reading)
            try require(abs(player.rate - 2) < 0.001 && store.mediaPlayer === player, "Media throttle delayed speed adjustment or replaced the shared player")
            try require(store.project == original && !store.dirty, "Video speed synchronization edited project content")
            player.pause(); store.mediaPlayer = nil
        }
    }
}
