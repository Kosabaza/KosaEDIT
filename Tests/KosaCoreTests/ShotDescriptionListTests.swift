import Foundation
import Testing
@testable import KosaCore

@Suite struct ShotDescriptionListTests {
    private var cameras: [CameraSource] {
        [.init(id: 1, inputID: 101, name: "Wide"), .init(id: 2, inputID: 102, name: "Close"), .init(id: 3, inputID: 103, name: "Drums")]
    }

    @Test func cameraCanUseSeveralListsAndGlobalDescriptionsInStableOrder() throws {
        let global = ShotDescriptionList(name: "General", descriptions: ["Hold steady", "Follow artist"])
        let shared = ShotDescriptionList(name: "Vocals", descriptions: ["Follow artist", "Push in", "push in"], cameraIDs: [1, 2], appliesToAllCameras: false)
        let first = ShotDescriptionList(name: "Camera 1", descriptions: ["Show audience"], cameraIDs: [1], appliesToAllCameras: false)
        let unassigned = ShotDescriptionList(name: "Later", descriptions: ["Unavailable"], appliesToAllCameras: false)
        let lists = try ShotDescriptionCatalog.validated([global, shared, first, unassigned], cameraIDs: [1, 2, 3])
        #expect(ShotDescriptionCatalog.lists(for: 1, in: lists).map(\.id) == [global.id, shared.id, first.id])
        #expect(ShotDescriptionCatalog.descriptions(for: 1, in: lists) == ["Hold steady", "Follow artist", "Push in", "push in", "Show audience"])
        #expect(ShotDescriptionCatalog.descriptions(for: 2, in: lists) == ["Hold steady", "Follow artist", "Push in", "push in"])
        #expect(ShotDescriptionCatalog.descriptions(for: 3, in: lists) == ["Hold steady", "Follow artist"])
        #expect(ShotDescriptionCatalog.lists(for: 3, in: [unassigned]).isEmpty)
    }

    @Test func descriptionsPreserveInternalWhitespaceAndNormalizeLineBreaksIdempotently() throws {
        let original = ShotDescriptionList(name: " \t Vocal\n instructions \r\n", descriptions: [
            " \r\n Hold  steady\r\n\tFollow artist\r\n\r\n  End on wide \t ",
            "Hold  steady\n\tFollow artist\n\n  End on wide", "hold steady", " \r\n\t ", "Żółć\u{00A0} 🎥"
        ], cameraIDs: [2, 1, 2], appliesToAllCameras: false)
        let result = try #require(ShotDescriptionCatalog.validated([original], cameraIDs: [1, 2]).first)
        #expect(result.name == "Vocal instructions")
        #expect(result.descriptions == ["Hold  steady\n\tFollow artist\n\n  End on wide", "hold steady", "Żółć\u{00A0} 🎥"])
        #expect(result.cameraIDs == [2, 1] && !result.appliesToAllCameras && result.id == original.id)
        #expect(original.descriptions.count == 5 && original.cameraIDs == [2, 1, 2])
        #expect(try ShotDescriptionCatalog.validated([result], cameraIDs: [1, 2]) == [result])
    }

    @Test func loneCarriageReturnsBecomeNewlinesWithoutFlatteningParagraphs() throws {
        let result = try #require(ShotDescriptionCatalog.validated([
            .init(name: "General", descriptions: ["Intro\r  Hold\r\rOutro", "Intro\n  Hold\n\nOutro"])
        ], cameraIDs: []).first)
        #expect(result.descriptions == ["Intro\n  Hold\n\nOutro"])
    }

    @Test func emptyCatalogAndEmptyUnassignedListAreValid() throws {
        #expect(try ShotDescriptionCatalog.validated([], cameraIDs: []) == [])
        let list = ShotDescriptionList(name: "Draft", appliesToAllCameras: false)
        #expect(try ShotDescriptionCatalog.validated([list], cameraIDs: []) == [list])
        #expect(ShotDescriptionCatalog.lists(for: 1, in: [list]).isEmpty)
        #expect(ShotDescriptionCatalog.descriptions(for: 1, in: [list]).isEmpty)
        #expect(ShowProject().shotDescriptionLists.isEmpty && ShowProject.blank().shotDescriptionLists.isEmpty && ShowProject.demo().shotDescriptionLists.isEmpty)
    }

    @Test func duplicateIdentitiesAreInvalidButDuplicateListNamesAreAllowed() throws {
        let first = ShotDescriptionList(name: "Vocals")
        let second = ShotDescriptionList(name: "Vocals")
        #expect(try ShotDescriptionCatalog.validated([first, second], cameraIDs: []).count == 2)
        #expect(throws: ShotDescriptionCatalogError.duplicateID) {
            try ShotDescriptionCatalog.validated([first, first], cameraIDs: [])
        }
    }

    @Test(arguments: [true, false])
    func unknownCameraCannotBeHiddenByGlobalScope(_ global: Bool) {
        let list = ShotDescriptionList(name: "Vocals", cameraIDs: [1, 999], appliesToAllCameras: global)
        #expect(throws: ShotDescriptionCatalogError.unknownCamera) { try ShotDescriptionCatalog.validated([list], cameraIDs: [1]) }
    }

    @Test func unicodeCharacterLimitsAcceptExactBoundaries() throws {
        let list = ShotDescriptionList(name: String(repeating: "🎥", count: 80), descriptions: [String(repeating: "ą", count: 4096)])
        #expect(try ShotDescriptionCatalog.validated([list], cameraIDs: []) == [list])
        #expect(throws: ShotDescriptionCatalogError.nameTooLong) {
            try ShotDescriptionCatalog.validated([.init(name: String(repeating: "🎥", count: 81))], cameraIDs: [])
        }
        #expect(throws: ShotDescriptionCatalogError.descriptionTooLong) {
            try ShotDescriptionCatalog.validated([.init(name: "Vocals", descriptions: [String(repeating: "ą", count: 4097)])], cameraIDs: [])
        }
    }

    @Test func utf8LimitAlsoBoundsLongCombiningCharacterSequences() throws {
        let boundary = "a" + String(repeating: "\u{0301}", count: 32_767) + "b"
        #expect(boundary.count == 2 && boundary.utf8.count == 65_536)
        let list = ShotDescriptionList(name: "Unicode", descriptions: [boundary])
        #expect(try ShotDescriptionCatalog.validated([list], cameraIDs: []) == [list])
        #expect(throws: ShotDescriptionCatalogError.descriptionTooManyBytes) {
            try ShotDescriptionCatalog.validated([.init(name: "Unicode", descriptions: [boundary + "c"])], cameraIDs: [])
        }
    }

    @Test func maximumListAndUniqueDescriptionCountsAreBounded() throws {
        let lists = (0..<128).map { ShotDescriptionList(name: "List \($0)") }
        #expect(try ShotDescriptionCatalog.validated(lists, cameraIDs: []).count == 128)
        #expect(throws: ShotDescriptionCatalogError.tooManyLists) {
            try ShotDescriptionCatalog.validated(lists + [.init(name: "Extra")], cameraIDs: [])
        }
        let descriptions = (0..<512).map { "Instruction \($0)" }
        #expect(try ShotDescriptionCatalog.validated([.init(name: "Full", descriptions: descriptions + descriptions)], cameraIDs: []).first?.descriptions == descriptions)
        #expect(throws: ShotDescriptionCatalogError.tooManyDescriptions) {
            try ShotDescriptionCatalog.validated([.init(name: "Too many", descriptions: descriptions + ["Extra"])], cameraIDs: [])
        }
    }

    @Test func blankNamesAreInvalidAndBlankDescriptionsAreOmitted() throws {
        #expect(throws: ShotDescriptionCatalogError.emptyName) {
            try ShotDescriptionCatalog.validated([.init(name: " \t\n")], cameraIDs: [])
        }
        #expect(try ShotDescriptionCatalog.validated([.init(name: "General", descriptions: [" \t\r\n "])], cameraIDs: []).first?.descriptions.isEmpty == true)
    }

    @Test(arguments: ["\u{0000}", "\u{0007}", "\u{000B}", "\u{000C}", "\u{001B}", "\u{007F}", "\u{0085}"])
    func unsupportedControlsAreRejectedEvenAtTheEdges(_ control: String) {
        for name in [control + "Vocals", "Vocals" + control] {
            #expect(throws: ShotDescriptionCatalogError.invalidText) {
                try ShotDescriptionCatalog.validated([.init(name: name)], cameraIDs: [])
            }
        }
        for description in [control + "Hold", "Hold" + control, "Hold" + control + "steady"] {
            #expect(throws: ShotDescriptionCatalogError.invalidText) {
                try ShotDescriptionCatalog.validated([.init(name: "Vocals", descriptions: [description])], cameraIDs: [])
            }
        }
    }

    @Test func legacyMissingOrNullCatalogKeepsExistingNameListsAndEveryProjectField() throws {
        var original = ShowProject.demo()
        original.shotNameLists = [.init(name: "Names", titles: ["Close-up"], cameraIDs: [1], appliesToAllCameras: false)]
        original.applicationSettings = ["network": .object(["token": .string("local-project-token")])]
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        json.removeValue(forKey: "shotDescriptionLists")
        let missing = try JSONDecoder().decode(ShowProject.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(missing == original && missing.shotDescriptionLists.isEmpty)
        json["shotDescriptionLists"] = NSNull()
        let null = try JSONDecoder().decode(ShowProject.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(null == original && null.schemaVersion == 1)
        for malformed: Any in ["invalid", [42], ["name": "Wrong type"]] {
            json["shotDescriptionLists"] = malformed
            #expect(throws: DecodingError.self) {
                try JSONDecoder().decode(ShowProject.self, from: JSONSerialization.data(withJSONObject: json))
            }
        }
    }

    @Test func malformedOrIncompleteListCannotSilentlyBecomeAnEmptyCatalog() throws {
        let list = ShotDescriptionList(name: "General", descriptions: ["Hold steady"], cameraIDs: [1], appliesToAllCameras: false)
        let json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(list)) as? [String: Any])
        for required in ["id", "name", "descriptions", "cameraIDs", "appliesToAllCameras"] {
            var missing = json; missing.removeValue(forKey: required)
            #expect(throws: DecodingError.self) {
                try JSONDecoder().decode(ShotDescriptionList.self, from: JSONSerialization.data(withJSONObject: missing))
            }
        }
        for (key, value): (String, Any) in [("descriptions", [42]), ("cameraIDs", ["one"]), ("appliesToAllCameras", "yes")] {
            var malformed = json; malformed[key] = value
            #expect(throws: DecodingError.self) {
                try JSONDecoder().decode(ShotDescriptionList.self, from: JSONSerialization.data(withJSONObject: malformed))
            }
        }
    }

    @Test func newProjectDecoderStillRequiresLegacyFields() throws {
        let json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(ShowProject.demo())) as? [String: Any])
        for required in ["schemaVersion", "id", "name", "frameRate", "sources", "scenes", "settings"] {
            var missing = json; missing.removeValue(forKey: required)
            #expect(throws: DecodingError.self) {
                try JSONDecoder().decode(ShowProject.self, from: JSONSerialization.data(withJSONObject: missing))
            }
        }
    }

    @Test func saveLoadKeepsEachProjectsCatalogAndExistingNameListsIndependent() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("KosaEdit-shot-descriptions-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        var first = ShowProject.demo()
        first.shotNameLists = [.init(name: "Names", titles: ["Close-up"])]
        first.shotDescriptionLists = [.init(name: "Vocals", descriptions: ["Follow artist\n\tHold steady", "Show hands"], cameraIDs: [1, 2], appliesToAllCameras: false)]
        first.applicationSettings = ["token": .string("project-A")]
        var second = first
        second.id = UUID()
        second.shotDescriptionLists = [.init(name: "Drums", descriptions: ["Follow drummer"], cameraIDs: [5], appliesToAllCameras: false)]
        second.applicationSettings = ["token": .string("project-B")]
        let firstURL = directory.appendingPathComponent("first.kosaedit")
        let secondURL = directory.appendingPathComponent("second.kosaedit")
        try ProjectIO.save(first, to: firstURL)
        try ProjectIO.save(second, to: secondURL)
        let loadedFirst = try ProjectIO.load(from: firstURL)
        let loadedSecond = try ProjectIO.load(from: secondURL)
        #expect(loadedFirst == first && loadedSecond == second)
        #expect(loadedFirst.shotNameLists == loadedSecond.shotNameLists)
        #expect(ShotDescriptionCatalog.descriptions(for: 1, in: loadedFirst.shotDescriptionLists) == ["Follow artist\n\tHold steady", "Show hands"])
        #expect(ShotDescriptionCatalog.descriptions(for: 1, in: loadedSecond.shotDescriptionLists).isEmpty)
        #expect(loadedFirst.sources == loadedSecond.sources && loadedFirst.scenes == loadedSecond.scenes)
        var withoutCatalog = first; withoutCatalog.shotDescriptionLists = []
        let plainEngine = TimelineEngine(project: withoutCatalog)
        let catalogEngine = TimelineEngine(project: loadedFirst)
        #expect(plainEngine.arm(at: 90_000) == catalogEngine.arm(at: 90_000))
    }

    @Test func projectValidationRejectsInvalidCatalogWithoutReplacingSavedFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("KosaEdit-invalid-shot-descriptions-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("show.kosaedit")
        var project = ShowProject(sources: cameras, shotDescriptionLists: [.init(name: "Global", descriptions: ["Hold steady"])])
        try ProjectIO.save(project, to: url)
        let saved = try Data(contentsOf: url)
        project.shotDescriptionLists[0].cameraIDs = [999]
        #expect(ProjectIO.validate(project).contains { $0.severity == .error && $0.message == ShotDescriptionCatalogError.unknownCamera.localizedDescription })
        #expect(throws: ProjectIOError.self) { try ProjectIO.save(project, to: url) }
        #expect(try Data(contentsOf: url) == saved)
        try JSONEncoder().encode(project).write(to: url)
        #expect(throws: ProjectIOError.self) { try ProjectIO.load(from: url) }
    }

    @Test func recoveryAndCSVImportPreserveBothCatalogsWithoutAssigningImportedCameras() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("KosaEdit-description-recovery-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let recoveryURL = directory.appendingPathComponent("recovery.kosaedit")
        var project = ShowProject(sources: Array(cameras.prefix(2)), scenes: [
            .init(name: "Song", startFrame: 100, durationFrames: 100, shots: [.init(sourceID: 1, startFrame: 100, durationFrames: 100, title: "Original", notes: "Keep original instructions")])
        ], shotNameLists: [.init(name: "Titles", titles: ["Wide"])], shotDescriptionLists: [
            .init(name: "Global", descriptions: ["Hold steady"]),
            .init(name: "Vocals", descriptions: ["Show face"], cameraIDs: [1, 2], appliesToAllCameras: false)
        ])
        let writer = ProjectRecoveryWriter(url: recoveryURL, delay: 60)
        writer.submit(project)
        project.shotDescriptionLists[1].descriptions.append("Follow singer\nHold until cue")
        writer.submit(project); writer.flush()
        let recovered = try ProjectIO.load(from: recoveryURL)
        #expect(recovered == project)
        let source = ShowProject(sources: cameras, scenes: [
            .init(name: "Imported song", startFrame: 100, durationFrames: 100, shots: [.init(sourceID: 3, startFrame: 100, durationFrames: 100, title: "Kit", notes: "Keep on drummer\nPan to cymbals")])
        ])
        let csv = ProjectIO.exportCSV(scene: source.scenes[0], project: source)
        let imported = try ProjectIO.importCSV(csv, into: recovered, sceneID: recovered.scenes[0].id)
        #expect(imported.shotNameLists == recovered.shotNameLists && imported.shotDescriptionLists == recovered.shotDescriptionLists)
        #expect(imported.sources.map(\.id) == [1, 2, 3])
        #expect(imported.scenes[0].shots[0].sourceID == 3 && imported.scenes[0].shots[0].notes == "Keep on drummer\nPan to cymbals")
        #expect(ShotDescriptionCatalog.descriptions(for: 3, in: imported.shotDescriptionLists) == ["Hold steady"])
        #expect(recovered.scenes[0].shots[0].notes == "Keep original instructions")
        #expect(ProjectIO.validate(imported).isEmpty)
    }

    @Test(arguments: ["\n", "\r", "\r\n"])
    func csvQuotesDescriptionsContainingOnlyALineBreakWithoutCommaOrQuote(_ lineBreak: String) throws {
        let description = "Hold steady" + lineBreak + "Follow artist"
        let project = ShowProject(sources: cameras, scenes: [
            .init(name: "Song", startFrame: 100, durationFrames: 100, shots: [.init(sourceID: 1, startFrame: 100, durationFrames: 100, notes: description)])
        ])
        let csv = ProjectIO.exportCSV(scene: project.scenes[0], project: project)
        #expect(csv.contains("\"" + description + "\""))
        let imported = try ProjectIO.importCSV(csv, into: project, sceneID: project.scenes[0].id)
        #expect(imported.scenes[0].shots[0].notes == description)
    }

    @Test func deletingAssignedCameraKeepsListsUnassignedAndDoesNotAdoptShotReplacement() throws {
        var original = ShowProject(sources: cameras, scenes: [.init(name: "Song", startFrame: 0, durationFrames: 250, shots: [.init(sourceID: 1, startFrame: 0, durationFrames: 250, notes: "Keep these instructions")])])
        original.shotDescriptionLists = [
            .init(name: "Camera 1", descriptions: ["Push in"], cameraIDs: [1], appliesToAllCameras: false),
            .init(name: "Shared", descriptions: ["Hold steady"], cameraIDs: [1, 3], appliesToAllCameras: false),
            .init(name: "Global", descriptions: ["Follow artist"], cameraIDs: [1], appliesToAllCameras: true)
        ]
        let edited = try SourceEditing.removing(1, from: original, replacementID: 2)
        #expect(edited.scenes[0].shots[0].sourceID == 2 && edited.scenes[0].shots[0].notes == "Keep these instructions")
        #expect(edited.shotDescriptionLists[0].cameraIDs.isEmpty && !edited.shotDescriptionLists[0].appliesToAllCameras)
        #expect(edited.shotDescriptionLists[1].cameraIDs == [3])
        #expect(edited.shotDescriptionLists[2].cameraIDs.isEmpty && edited.shotDescriptionLists[2].appliesToAllCameras)
        #expect(ShotDescriptionCatalog.descriptions(for: 2, in: edited.shotDescriptionLists) == ["Follow artist"])
        #expect(ProjectIO.validate(edited).isEmpty)
        #expect(original.shotDescriptionLists[0].cameraIDs == [1])
        #expect(edited.shotDescriptionLists.map(\.id) == original.shotDescriptionLists.map(\.id))
    }

    @Test func unusedCameraRemovalAlsoCleansCatalogAndUndoValueIsIntact() throws {
        let original = ShowProject(sources: cameras, shotDescriptionLists: [.init(name: "Close", descriptions: ["Follow face"], cameraIDs: [2], appliesToAllCameras: false)])
        let removed = try SourceEditing.removing(2, from: original)
        #expect(removed.shotDescriptionLists[0].cameraIDs.isEmpty && !removed.shotDescriptionLists[0].appliesToAllCameras)
        #expect(ProjectIO.validate(removed).isEmpty)
        #expect(original.shotDescriptionLists[0].cameraIDs == [2] && original.sources.count == 3)
    }

    @Test func removingShotsAndCameraCleansOnlyThatCamerasAssignments() throws {
        let original = ShowProject(sources: cameras, scenes: [.init(name: "Song", startFrame: 0, durationFrames: 250, shots: [.init(sourceID: 1, startFrame: 0, durationFrames: 250)])], shotDescriptionLists: [
            .init(name: "Shared", descriptions: ["Hold steady"], cameraIDs: [1, 2], appliesToAllCameras: false)
        ])
        let removed = try SourceEditing.removing(1, from: original, removeShots: true)
        #expect(removed.scenes[0].shots.isEmpty && removed.shotDescriptionLists[0].cameraIDs == [2])
        #expect(ProjectIO.validate(removed).isEmpty)
    }

    @Test func chosenDescriptionIsAnIndependentSnapshotOfCatalogText() throws {
        var project = ShowProject(sources: cameras, shotDescriptionLists: [.init(name: "Vocals", descriptions: ["Follow singer\nHold steady"], cameraIDs: [1], appliesToAllCameras: false)])
        let description = try #require(ShotDescriptionCatalog.descriptions(for: 1, in: project.shotDescriptionLists).first)
        project.scenes = [.init(name: "Song", startFrame: 100, durationFrames: 100, shots: [.init(sourceID: 1, startFrame: 100, durationFrames: 100, notes: description)])]
        project.shotDescriptionLists[0].descriptions[0] = "Changed catalog instruction"
        #expect(project.scenes[0].shots[0].notes == "Follow singer\nHold steady")
        project.shotDescriptionLists.removeAll()
        #expect(project.scenes[0].shots[0].notes == "Follow singer\nHold steady")
        let encoded = try JSONEncoder().encode(project)
        let restored = try JSONDecoder().decode(ShowProject.self, from: encoded)
        #expect(restored == project && restored.scenes[0].shots[0].notes == description)
    }
}
