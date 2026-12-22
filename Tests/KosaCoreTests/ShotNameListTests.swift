import Foundation
import Testing
@testable import KosaCore

@Suite struct ShotNameListTests {
    private var cameras: [CameraSource] {
        [.init(id: 1, inputID: 101, name: "Wide"), .init(id: 2, inputID: 102, name: "Close"), .init(id: 3, inputID: 103, name: "Drums")]
    }

    @Test func cameraCanUseSeveralListsAndGlobalTitlesInStableOrder() throws {
        let global = ShotNameList(name: "General", titles: ["Wide", "Hold"])
        let shared = ShotNameList(name: "Vocals", titles: ["Hold", "Close", "close"], cameraIDs: [1, 2], appliesToAllCameras: false)
        let first = ShotNameList(name: "Camera 1", titles: ["Push in"], cameraIDs: [1], appliesToAllCameras: false)
        let unassigned = ShotNameList(name: "Later", titles: ["Unavailable"], appliesToAllCameras: false)
        let lists = try ShotNameCatalog.validated([global, shared, first, unassigned], cameraIDs: [1, 2, 3])
        #expect(ShotNameCatalog.lists(for: 1, in: lists).map(\.id) == [global.id, shared.id, first.id])
        #expect(ShotNameCatalog.titles(for: 1, in: lists) == ["Wide", "Hold", "Close", "close", "Push in"])
        #expect(ShotNameCatalog.titles(for: 2, in: lists) == ["Wide", "Hold", "Close", "close"])
        #expect(ShotNameCatalog.titles(for: 3, in: lists) == ["Wide", "Hold"])
        #expect(ShotNameCatalog.lists(for: 3, in: [unassigned]).isEmpty)
    }

    @Test func normalizationTrimsAndCollapsesWhitespaceWithoutChangingCaseOrInput() throws {
        let original = ShotNameList(name: " \t Vocal\n shots \r\n", titles: ["  Close\t up ", "Close up", "close up", "\r\n\t", "Żółć\u{00A0} 🎥"], cameraIDs: [2, 1, 2], appliesToAllCameras: false)
        let result = try #require(ShotNameCatalog.validated([original], cameraIDs: [1, 2]).first)
        #expect(result.name == "Vocal shots")
        #expect(result.titles == ["Close up", "close up", "Żółć 🎥"])
        #expect(result.cameraIDs == [2, 1] && !result.appliesToAllCameras && result.id == original.id)
        #expect(original.titles.count == 5 && original.cameraIDs == [2, 1, 2])
        #expect(try ShotNameCatalog.validated([result], cameraIDs: [1, 2]) == [result])
    }

    @Test func emptyCatalogAndEmptyUnassignedListAreValid() throws {
        #expect(try ShotNameCatalog.validated([], cameraIDs: []) == [])
        let list = ShotNameList(name: "Draft", appliesToAllCameras: false)
        #expect(try ShotNameCatalog.validated([list], cameraIDs: []) == [list])
        #expect(ShotNameCatalog.lists(for: 1, in: [list]).isEmpty)
        #expect(ShotNameCatalog.titles(for: 1, in: [list]).isEmpty)
        #expect(ShowProject().shotNameLists.isEmpty && ShowProject.demo().shotNameLists.isEmpty)
    }

    @Test func duplicateIdentitiesAreInvalidButDuplicateListNamesAreAllowed() throws {
        let first = ShotNameList(name: "Vocals")
        let second = ShotNameList(name: "Vocals")
        #expect(try ShotNameCatalog.validated([first, second], cameraIDs: []).count == 2)
        #expect(throws: ShotNameCatalogError.duplicateID) {
            try ShotNameCatalog.validated([first, first], cameraIDs: [])
        }
    }

    @Test(arguments: [true, false])
    func unknownCameraCannotBeHiddenByGlobalScope(_ global: Bool) {
        let list = ShotNameList(name: "Vocals", cameraIDs: [1, 999], appliesToAllCameras: global)
        #expect(throws: ShotNameCatalogError.unknownCamera) { try ShotNameCatalog.validated([list], cameraIDs: [1]) }
    }

    @Test func UnicodeCharacterLengthLimitsAcceptExactBoundaries() throws {
        let list = ShotNameList(name: String(repeating: "🎥", count: 80), titles: [String(repeating: "ą", count: 256)])
        #expect(try ShotNameCatalog.validated([list], cameraIDs: []) == [list])
        #expect(throws: ShotNameCatalogError.nameTooLong) {
            try ShotNameCatalog.validated([.init(name: String(repeating: "🎥", count: 81))], cameraIDs: [])
        }
        #expect(throws: ShotNameCatalogError.titleTooLong) {
            try ShotNameCatalog.validated([.init(name: "Vocals", titles: [String(repeating: "ą", count: 257)])], cameraIDs: [])
        }
    }

    @Test func maximumCatalogAndTitleCountsAreBounded() throws {
        let lists = (0..<128).map { ShotNameList(name: "List \($0)") }
        #expect(try ShotNameCatalog.validated(lists, cameraIDs: []).count == 128)
        #expect(throws: ShotNameCatalogError.tooManyLists) {
            try ShotNameCatalog.validated(lists + [.init(name: "Extra")], cameraIDs: [])
        }
        let titles = (0..<512).map { "Shot \($0)" }
        #expect(try ShotNameCatalog.validated([.init(name: "Full", titles: titles + titles)], cameraIDs: []).first?.titles == titles)
        #expect(throws: ShotNameCatalogError.tooManyTitles) {
            try ShotNameCatalog.validated([.init(name: "Too many", titles: titles + ["Extra"])], cameraIDs: [])
        }
    }

    @Test func blankNamesAndRemainingControlCharactersAreInvalid() {
        #expect(throws: ShotNameCatalogError.emptyName) {
            try ShotNameCatalog.validated([.init(name: " \t\n")], cameraIDs: [])
        }
        #expect(throws: ShotNameCatalogError.invalidText) {
            try ShotNameCatalog.validated([.init(name: "Vocals\u{0000}")], cameraIDs: [])
        }
        #expect(throws: ShotNameCatalogError.invalidText) {
            try ShotNameCatalog.validated([.init(name: "Vocals", titles: ["Shot\u{0007}"])], cameraIDs: [])
        }
    }

    @Test func legacyMissingOrNullCatalogKeepsEveryExistingProjectField() throws {
        var original = ShowProject.demo()
        original.applicationSettings = ["network": .object(["token": .string("local-project-token")])]
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        json.removeValue(forKey: "shotNameLists")
        let missing = try JSONDecoder().decode(ShowProject.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(missing == original && missing.shotNameLists.isEmpty)
        json["shotNameLists"] = NSNull()
        let null = try JSONDecoder().decode(ShowProject.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(null == original && null.schemaVersion == 1)
        json["shotNameLists"] = "invalid"
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(ShowProject.self, from: JSONSerialization.data(withJSONObject: json))
        }
    }

    @Test func newProjectDecoderStillRequiresLegacyFields() throws {
        let original = ShowProject.demo()
        let json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        for required in ["schemaVersion", "id", "name", "frameRate", "sources", "scenes", "settings"] {
            var missing = json; missing.removeValue(forKey: required)
            #expect(throws: DecodingError.self) {
                try JSONDecoder().decode(ShowProject.self, from: JSONSerialization.data(withJSONObject: missing))
            }
        }
    }

    @Test func saveLoadKeepsEachProjectsCatalogAndRoutingIndependent() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("KosaEdit-shot-names-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        var first = ShowProject.demo()
        first.shotNameLists = [.init(name: "Vocals", titles: ["Wide", "Close"], cameraIDs: [1, 2], appliesToAllCameras: false)]
        first.applicationSettings = ["token": .string("project-A")]
        var second = first
        second.id = UUID()
        second.shotNameLists = [.init(name: "Drums", titles: ["Kit"], cameraIDs: [5], appliesToAllCameras: false)]
        second.applicationSettings = ["token": .string("project-B")]
        let firstURL = directory.appendingPathComponent("first.kosaedit")
        let secondURL = directory.appendingPathComponent("second.kosaedit")
        try ProjectIO.save(first, to: firstURL)
        try ProjectIO.save(second, to: secondURL)
        let loadedFirst = try ProjectIO.load(from: firstURL)
        let loadedSecond = try ProjectIO.load(from: secondURL)
        #expect(loadedFirst == first && loadedSecond == second)
        #expect(ShotNameCatalog.titles(for: 1, in: loadedFirst.shotNameLists) == ["Wide", "Close"])
        #expect(ShotNameCatalog.titles(for: 1, in: loadedSecond.shotNameLists).isEmpty)
        #expect(loadedFirst.sources == loadedSecond.sources && loadedFirst.scenes == loadedSecond.scenes)
        var withoutCatalog = first; withoutCatalog.shotNameLists = []
        let plainEngine = TimelineEngine(project: withoutCatalog)
        let catalogEngine = TimelineEngine(project: loadedFirst)
        #expect(plainEngine.arm(at: 90_000) == catalogEngine.arm(at: 90_000))
    }

    @Test func projectValidationRejectsInvalidCatalogWithoutReplacingSavedFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("KosaEdit-invalid-shot-names-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("show.kosaedit")
        var project = ShowProject(sources: cameras, shotNameLists: [.init(name: "Global", titles: ["Wide"])])
        try ProjectIO.save(project, to: url)
        let saved = try Data(contentsOf: url)
        project.shotNameLists[0].cameraIDs = [999]
        #expect(ProjectIO.validate(project).contains { $0.severity == .error && $0.message == ShotNameCatalogError.unknownCamera.localizedDescription })
        #expect(throws: ProjectIOError.self) { try ProjectIO.save(project, to: url) }
        #expect(try Data(contentsOf: url) == saved)
        try JSONEncoder().encode(project).write(to: url)
        #expect(throws: ProjectIOError.self) { try ProjectIO.load(from: url) }
    }

    @Test func recoveryAndCSVImportPreserveCatalogsWithoutAssigningImportedCameras() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("KosaEdit-catalog-recovery-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let recoveryURL = directory.appendingPathComponent("recovery.kosaedit")
        var project = ShowProject(sources: Array(cameras.prefix(2)), scenes: [
            .init(name: "Song", startFrame: 100, durationFrames: 100, shots: [.init(sourceID: 1, startFrame: 100, durationFrames: 100, title: "Original")])
        ], shotNameLists: [
            .init(name: "Global", titles: ["Wide"]),
            .init(name: "Vocals", titles: ["Face"], cameraIDs: [1, 2], appliesToAllCameras: false)
        ])
        let writer = ProjectRecoveryWriter(url: recoveryURL, delay: 60)
        writer.submit(project)
        project.shotNameLists[1].titles.append("Singer")
        project.scenes[0].shots[0].title = "Chosen custom title"
        writer.submit(project); writer.flush()
        let recovered = try ProjectIO.load(from: recoveryURL)
        #expect(recovered == project)

        let source = ShowProject(sources: cameras, scenes: [
            .init(name: "Imported song", startFrame: 100, durationFrames: 100, shots: [.init(sourceID: 3, startFrame: 100, durationFrames: 100, title: "Kit")])
        ])
        let csv = ProjectIO.exportCSV(scene: source.scenes[0], project: source)
        let imported = try ProjectIO.importCSV(csv, into: recovered, sceneID: recovered.scenes[0].id)
        #expect(imported.shotNameLists == recovered.shotNameLists)
        #expect(imported.sources.map(\.id) == [1, 2, 3])
        #expect(imported.scenes[0].shots[0].sourceID == 3 && imported.scenes[0].shots[0].title == "Kit")
        #expect(ShotNameCatalog.titles(for: 3, in: imported.shotNameLists) == ["Wide"])
        #expect(recovered.scenes[0].shots[0].title == "Chosen custom title")
        #expect(ProjectIO.validate(imported).isEmpty)
    }

    @Test func deletingAssignedCameraKeepsListUnassignedAndDoesNotAdoptShotReplacement() throws {
        var original = ShowProject(sources: cameras, scenes: [.init(name: "Song", startFrame: 0, durationFrames: 250, shots: [.init(sourceID: 1, startFrame: 0, durationFrames: 250)])])
        original.shotNameLists = [
            .init(name: "Camera 1", titles: ["Push"], cameraIDs: [1], appliesToAllCameras: false),
            .init(name: "Shared", titles: ["Hold"], cameraIDs: [1, 3], appliesToAllCameras: false),
            .init(name: "Global", titles: ["Wide"], cameraIDs: [1], appliesToAllCameras: true)
        ]
        let edited = try SourceEditing.removing(1, from: original, replacementID: 2)
        #expect(edited.scenes[0].shots[0].sourceID == 2)
        #expect(edited.shotNameLists[0].cameraIDs.isEmpty && !edited.shotNameLists[0].appliesToAllCameras)
        #expect(edited.shotNameLists[1].cameraIDs == [3])
        #expect(edited.shotNameLists[2].cameraIDs.isEmpty && edited.shotNameLists[2].appliesToAllCameras)
        #expect(ShotNameCatalog.titles(for: 2, in: edited.shotNameLists) == ["Wide"])
        #expect(ProjectIO.validate(edited).isEmpty)
        #expect(original.shotNameLists[0].cameraIDs == [1])
        #expect(edited.shotNameLists.map(\.id) == original.shotNameLists.map(\.id))
    }

    @Test func unusedCameraRemovalAlsoCleansCatalogAndUndoValueIsIntact() throws {
        let original = ShowProject(sources: cameras, shotNameLists: [.init(name: "Close", titles: ["Face"], cameraIDs: [2], appliesToAllCameras: false)])
        let removed = try SourceEditing.removing(2, from: original)
        #expect(removed.shotNameLists[0].cameraIDs.isEmpty && !removed.shotNameLists[0].appliesToAllCameras)
        #expect(ProjectIO.validate(removed).isEmpty)
        #expect(original.shotNameLists[0].cameraIDs == [2] && original.sources.count == 3)
    }
}
