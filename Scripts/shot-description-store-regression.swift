import Foundation

@MainActor func runShotDescriptionStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    test("description catalog saves assignments and normalized multiline instructions as one metadata edit") {
        let store = recordingStore(), before = store.project
        let clock = store.playback.sample, updates = store.fake.updates, seeks = store.fake.seekRequests
        let media = store.referenceMediaLoadIdentity
        let list = ShotDescriptionList(name: "  Vocals  ", descriptions: ["  Hold wide\r\n\tFollow singer  ", "", "Hold wide\n\tFollow singer"], cameraIDs: [1, 1], appliesToAllCameras: false)
        try store.saveShotDescriptionLists([list], expectedProjectID: before.id, expectedLists: [], expectedDocumentSessionID: store.documentSessionID)
        let saved = try requireValue(store.project.shotDescriptionLists.first, "Description list was not saved")
        try require(saved.name == "Vocals" && saved.descriptions == ["Hold wide\n\tFollow singer"] && saved.cameraIDs == [1], "Catalog normalization lost line breaks, assignments or order")
        try require(store.project.scenes == before.scenes && store.project.shotNameLists == before.shotNameLists && store.dirty && store.editorUndoCount == 1, "List save changed cues/names or was not one Undo")
        try require(store.fake.updates == updates && store.fake.seekRequests == seeks && store.playback.sample == clock && store.referenceMediaLoadIdentity == media, "Catalog save reconfigured show timing or reference media")
        store.flushRecovery()
        let recovered = try ProjectIO.load(from: store.testRecoveryURL)
        try require(recovered.shotDescriptionLists == [saved], "Recovery lost the description lists")
    }
    test("description list Undo Redo retains playback and does not reconfigure the conductor") {
        let store = recordingStore(), original = store.project
        let list = ShotDescriptionList(name: "Camera one", descriptions: ["Follow vocal"], cameraIDs: [1], appliesToAllCameras: false)
        store.playing = true; store.playback.setRunning(true)
        let clock = store.playback.sample, updates = store.fake.updates, media = store.referenceMediaLoadIdentity
        try store.saveShotDescriptionLists([list], expectedProjectID: original.id, expectedLists: [])
        let edited = store.project
        store.undo(); try require(store.project == original, "Undo did not restore the prior catalog")
        store.redo(); try require(store.project == edited && store.editorUndoCount == 1, "Redo lost the catalog or added history")
        try require(store.playing && store.playback.sample == clock && store.fake.updates == updates && store.referenceMediaLoadIdentity == media, "Metadata history disturbed live playback")
        store.flushRecovery()
    }
    test("catalog Undo Redo after protection changes retains current protection and playback") {
        let store = recordingStore()
        let list = ShotDescriptionList(name: "Vocals", descriptions: ["Hold"])
        try store.saveShotDescriptionLists([list], expectedProjectID: store.project.id, expectedLists: [])
        func protection(_ byte: UInt8) throws -> ProjectEditProtection {
            let data = try JSONSerialization.data(withJSONObject: ["version": 1, "iterations": 100_000,
                "salt": Data(repeating: byte, count: 16).base64EncodedString(),
                "verifier": Data(repeating: byte, count: 32).base64EncodedString()])
            return try JSONDecoder().decode(ProjectEditProtection.self, from: data)
        }
        let first = try protection(1), second = try protection(2)
        store.playing = true; store.playback.setRunning(true)
        let clock = store.playback.sample, updates = store.fake.updates, media = store.referenceMediaLoadIdentity
        for record in [Optional(first), Optional(second), nil] {
            store.project.editProtection = record
            store.undo()
            try require(store.project.shotDescriptionLists.isEmpty && store.project.editProtection == record, "Catalog Undo restored an obsolete protection record")
            store.redo()
            try require(store.project.shotDescriptionLists == [list] && store.project.editProtection == record, "Catalog Redo restored an obsolete protection record")
            try require(store.playing && store.playback.sample == clock && store.fake.updates == updates && store.referenceMediaLoadIdentity == media,
                "Protection change made catalog history reconfigure playback or reload media")
        }
        store.flushRecovery()
    }
    test("selecting a description changes only notes and later list edits keep the copied cue text") {
        let store = recordingStore(), scene = store.project.scenes[0], shot = scene.shots[0]
        let list = ShotDescriptionList(name: "Movement", descriptions: ["Start wide\nSlow push toward artist"], cameraIDs: [1], appliesToAllCameras: false)
        try store.saveShotDescriptionLists([list], expectedProjectID: store.project.id, expectedLists: [])
        let updates = store.fake.updates, clock = store.playback.sample
        let text = try requireValue(ShotDescriptionCatalog.descriptions(for: 1, in: store.project.shotDescriptionLists).first, "Camera palette empty")
        try require(ShotDescriptionCatalog.descriptions(for: 2, in: store.project.shotDescriptionLists).isEmpty, "Camera-specific description leaked to another camera")
        try require(store.updateShotNotes(text, shotID: shot.id, sceneID: scene.id, projectID: store.project.id, expectedNotes: shot.notes, expectedSourceID: 1, expectedDocumentSessionID: store.documentSessionID), "Description assignment failed")
        var expected = shot; expected.notes = text
        try require(store.project.scenes[0].shots[0] == expected && store.project.scenes[0].shots[1] == scene.shots[1], "Description assignment changed timing, camera, title or independent AUX")
        try store.saveShotDescriptionLists([], expectedProjectID: store.project.id, expectedLists: [list])
        try require(store.project.scenes[0].shots[0].notes == text && store.fake.updates == updates && store.playback.sample == clock, "Deleting the palette changed the copied cue or live clock")
        store.undo(); try require(store.project.shotDescriptionLists == [list] && store.project.scenes[0].shots[0].notes == text, "Catalog Undo changed copied notes")
        store.undo(); try require(store.project.scenes[0].shots[0] == shot, "Notes Undo lost original text")
        store.flushRecovery()
    }
    test("description catalog rejects changed project lists and document sessions atomically") {
        let store = recordingStore()
        let list = ShotDescriptionList(name: "First", descriptions: ["Hold"])
        let session = store.documentSessionID
        try store.saveShotDescriptionLists([list], expectedProjectID: store.project.id, expectedLists: [])
        let before = store.project, history = store.editorUndoCount
        for (projectID, expectedLists, expectedSession) in [
            (UUID(), [list], session), (before.id, [], session), (before.id, [list], UUID())
        ] {
            do {
                try store.saveShotDescriptionLists([], expectedProjectID: projectID, expectedLists: expectedLists, expectedDocumentSessionID: expectedSession)
                throw AppStoreTestFailure("Stale catalog editor was accepted")
            } catch is ProjectIOError {}
            try require(store.project == before && store.editorUndoCount == history, "Rejected catalog editor partially changed history or project")
        }
        store.documentSessionID = UUID()
        do {
            try store.saveShotDescriptionLists([], expectedProjectID: before.id, expectedLists: [list], expectedDocumentSessionID: session)
            throw AppStoreTestFailure("Old editor survived a reopen of the same project")
        } catch is ProjectIOError {}
        try require(store.project == before && store.editorUndoCount == history, "Same-project reopen guard changed catalog data")
        store.flushRecovery()
    }
    test("invalid descriptions and deleted camera assignments cannot partially save") {
        let store = recordingStore(), before = store.project
        let invalid: [ShotDescriptionList] = [
            .init(name: "", descriptions: ["Hold"]),
            .init(name: "Too long", descriptions: [String(repeating: "x", count: 4097)]),
            .init(name: "Deleted camera", descriptions: ["Hold"], cameraIDs: [99], appliesToAllCameras: false),
            .init(name: "Control", descriptions: ["Hold\u{0000}now"])
        ]
        for list in invalid {
            do { try store.saveShotDescriptionLists([list], expectedProjectID: before.id, expectedLists: []); throw AppStoreTestFailure("Invalid description catalog accepted") }
            catch is ShotDescriptionCatalogError {}
            try require(store.project == before && store.editorUndoCount == 0 && !store.dirty, "Invalid list partially saved")
        }
    }
    test("armed and protected projects enforce the description-list edit and history policy") {
        let store = recordingStore(), before = store.project
        let list = ShotDescriptionList(name: "Vocals", descriptions: ["Follow"])
        store.automationState = "Armed"
        do { try store.saveShotDescriptionLists([list], expectedProjectID: before.id, expectedLists: []); throw AppStoreTestFailure("ARM edit lock bypassed") }
        catch is ProjectIOError {}
        try require(store.project == before && store.editorUndoCount == 0, "ARM rejection consumed history")
        store.project.settings.editWhileArmed = true
        let updates = store.fake.updates
        try store.saveShotDescriptionLists([list], expectedProjectID: store.project.id, expectedLists: [])
        try require(store.isArmed && store.fake.updates == updates, "Permitted catalog metadata disarmed or reconfigured automation")
        store.isProjectLocked = true
        do { try store.saveShotDescriptionLists([], expectedProjectID: store.project.id, expectedLists: [list]); throw AppStoreTestFailure("Password edit lock bypassed") }
        catch is ProjectIOError {}
        store.undo()
        try require(store.project.shotDescriptionLists == [list] && store.editorUndoCount == 1, "Locked catalog Undo changed the project")
        store.isProjectLocked = false; store.project.settings.editWhileArmed = false
        store.undo(); try require(store.project.shotDescriptionLists == [list] && store.editorUndoCount == 1, "ARM allowed catalog Undo")
        store.automationState = "Disarmed"; store.undo()
        try require(store.project.shotDescriptionLists.isEmpty, "Disarmed catalog Undo failed")
        store.flushRecovery()
    }
    test("an unchanged normalized description list does not dirty or add history") {
        let store = recordingStore()
        let list = ShotDescriptionList(name: "Vocals", descriptions: ["Hold\nFollow"])
        try store.saveShotDescriptionLists([list], expectedProjectID: store.project.id, expectedLists: [])
        store.dirty = false
        var same = list; same.name = " Vocals "; same.descriptions = ["  Hold\r\nFollow  ", ""]
        let history = store.editorUndoCount, updates = store.fake.updates
        try store.saveShotDescriptionLists([same], expectedProjectID: store.project.id, expectedLists: [list])
        try require(!store.dirty && store.editorUndoCount == history && store.project.shotDescriptionLists == [list] && store.fake.updates == updates, "Normalized no-op created metadata history")
        store.flushRecovery()
    }
    test("description assignment rejects stale camera notes permissions and same-project document sessions") {
        let store = recordingStore(), scene = store.project.scenes[0], shot = scene.shots[0]
        let session = store.documentSessionID
        store.documentSessionID = UUID()
        try require(!store.updateShotNotes("Stale", shotID: shot.id, sceneID: scene.id, projectID: store.project.id,
            expectedNotes: shot.notes, expectedSourceID: shot.sourceID, expectedDocumentSessionID: session), "Old document note editor was accepted")
        try require(!store.updateShotNotes("Stale", shotID: shot.id, sceneID: scene.id, projectID: store.project.id,
            expectedNotes: "Other edit", expectedSourceID: shot.sourceID), "Overwritten notes accepted")
        try require(!store.updateShotNotes("Stale", shotID: shot.id, sceneID: scene.id, projectID: store.project.id,
            expectedNotes: shot.notes, expectedSourceID: 2), "Changed camera accepted")
        store.isProjectLocked = true
        try require(!store.updateShotNotes("Stale", shotID: shot.id, sceneID: scene.id, projectID: store.project.id), "Locked notes accepted")
        try require(store.project.scenes[0] == scene && store.editorUndoCount == 0, "A rejected note assignment altered the show")
    }
    test("description lists survive save and reopening independently for each project") {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-description-projects-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = recordingStore()
        let list = ShotDescriptionList(name: "Camera one", descriptions: ["Hold wide\nWait for cue"], cameraIDs: [1], appliesToAllCameras: false)
        try store.saveShotDescriptionLists([list], expectedProjectID: store.project.id, expectedLists: [])
        let first = directory.appendingPathComponent("First.kosaedit"), second = directory.appendingPathComponent("Second.kosaedit")
        try ProjectIO.save(store.project, to: first)
        try ProjectIO.save(ShowProject.blank(name: "Other show"), to: second)
        store.testLoadAndWait(second)
        try require(store.project.shotDescriptionLists.isEmpty && store.project.scenes.isEmpty, "New project inherited another project's descriptions")
        store.testLoadAndWait(first)
        try require(store.project.shotDescriptionLists == [list] && store.project.scenes[0].shots[0].notes == "Original Program", "Reopening lost the library or changed existing notes")
        store.dirty = false; store.openShotDescriptionLists(); store.newProject()
        try require(store.project.shotDescriptionLists.isEmpty && !store.showShotDescriptionLists, "New project kept the prior description editor or library")
        store.flushRecovery()
    }
}
