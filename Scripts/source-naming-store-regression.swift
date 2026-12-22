// Real AppStore and Combine, with the inert adapters of appstore-regression.
@MainActor func runSourceNamingStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    test("camera rename while ARM changes metadata without reconfiguring outputs") {
        let store = recordingStore()
        store.project.settings.editWhileArmed = false
        store.automationState = "Armed"; store.playing = true
        let original = store.project, updates = store.fake.updates, frame = store.frame
        try require(store.renameSource(1, to: "  Stage left 🎥  "), "ARM blocked display-name editing")
        var expected = original; expected.sources[0].name = "Stage left 🎥"
        try require(store.project == expected, "Rename changed input, routes or timeline data")
        try require(store.isArmed && store.playing && store.frame == frame, "Rename altered the live transport")
        try require(store.fake.updates == updates, "Metadata rename reconfigured the conductor")
        try require(store.dirty, "Accepted rename did not mark the project for save")
        store.flushRecovery()
    }
    test("camera rename during rehearsal REC keeps recording and route assignments") {
        let store = recordingStore(); store.recording = true; store.automationState = "Armed"
        let scenes = store.project.scenes, updates = store.fake.updates
        try require(store.renameSource(1, to: "Rehearsal wide"), "REC blocked camera metadata")
        try require(store.recording && store.isArmed && store.project.scenes == scenes, "Rename disturbed recording or cuts")
        try require(store.fake.updates == updates, "REC rename reconfigured conductor")
        store.flushRecovery()
    }
    test("camera name commit has one atomic Undo and Redo") {
        let store = recordingStore(), original = store.project
        try require(store.renameSource(1, to: "Lead vocal"), "Rename failed")
        let renamed = store.project
        store.undo(); try require(store.project == original, "One Undo did not restore the old name")
        store.undo(); try require(store.project == original, "Typing created more than one Undo entry")
        store.redo(); try require(store.project == renamed, "Redo did not restore the accepted name")
        store.flushRecovery()
    }
    test("camera name Undo and Redo while ARM keep outputs and transport intact") {
        let store = recordingStore(), original = store.project
        store.project.settings.editWhileArmed = false
        store.automationState = "Armed"; store.playing = true
        let armedOriginal = store.project, updates = store.fake.updates
        try require(store.renameSource(1, to: "Live name"), "Rename while ARM failed")
        let renamed = store.project
        store.undo()
        try require(store.project == armedOriginal && store.isArmed && store.playing && store.frame == 120, "Metadata Undo was blocked or changed transport")
        store.redo()
        try require(store.project == renamed && store.isArmed && store.playing, "Metadata Redo was blocked or changed ARM")
        try require(store.fake.updates == updates && store.project.scenes == original.scenes, "Metadata history reconfigured outputs or timeline")
        store.flushRecovery()
    }
    test("camera-name history never bypasses the live lock for earlier routing edits") {
        let store = recordingStore()
        store.mutate { $0.scenes[0].shots[0].sourceID = 2 }
        let routed = store.project
        store.automationState = "Armed"
        let updates = store.fake.updates
        try require(!store.canEdit && store.renameSource(1, to: "Safe metadata"), "Test requires locked routing and allowed name editing")
        store.undo()
        try require(store.project == routed, "Metadata Undo did not preserve the earlier routing change")
        store.undo()
        try require(store.project == routed && store.fake.updates == updates, "Armed Undo bypassed the edit lock and reverted live routing")
        store.redo()
        try require(store.source(1)?.name == "Safe metadata" && store.project.scenes == routed.scenes && store.fake.updates == updates, "Blocked routing Undo disturbed metadata Redo")
        store.flushRecovery()
    }
    test("same normalized camera name leaves project clean and creates no history") {
        let store = recordingStore(), original = store.project, updates = store.fake.updates
        try require(store.renameSource(1, to: "  CAM 1  "), "No-op rename was treated as an error")
        try require(store.project == original && !store.dirty && store.fake.updates == updates, "No-op rename published project or conductor changes")
        store.undo(); try require(store.project == original, "No-op rename created a history entry")
    }
    test("empty camera name is rejected without changing the project") {
        let store = recordingStore(), original = store.project
        try require(!store.renameSource(1, to: " \t\n "), "Empty camera name was accepted")
        try require(store.project == original && !store.dirty, "Empty name modified the project")
        try require(store.errorMessage == "Enter a camera name.", "Missing empty-name validation message")
    }
    test("multiline and control camera names are rejected at the commit API") {
        let store = recordingStore(), original = store.project
        for name in ["Camera\nTwo", "Camera\tTwo", "Camera\u{0000}"] {
            try require(!store.renameSource(1, to: name), "Invalid name was accepted")
            try require(store.project == original && !store.dirty, "Rejected name modified the project")
        }
    }
    test("camera removed during a draft cannot rename another camera") {
        let store = recordingStore()
        store.project.sources.removeAll { $0.id == 1 }
        let current = store.project, updates = store.fake.updates
        try require(!store.renameSource(1, to: "Stale draft"), "A deleted camera was re-created by rename")
        try require(store.project == current && store.fake.updates == updates, "Missing ID renamed a surviving camera or conductor state")
        try require(store.errorMessage == "The camera no longer exists.", "Missing stale-source validation message")
    }
    test("rename keeps selected camera shot and fractional visual clock") {
        let store = recordingStore()
        store.selectedShotID = store.project.scenes[0].shots[0].id
        store.selectedSourceID = 2
        var clock = store.playback.sample; clock.visualPosition = 120.75; store.playback.apply(clock)
        let selected = store.selectedShotID, sceneID = store.sceneID
        try require(store.renameSource(1, to: "Main"), "Rename failed")
        try require(store.selectedSourceID == 2 && store.selectedShotID == selected && store.sceneID == sceneID && store.frame == 120,
                    "Rename disturbed timeline or camera selection")
        try require(store.playback.sample.visualPosition == 120.75, "Rename reset the fractional visual clock phase")
        store.flushRecovery()
    }
}
