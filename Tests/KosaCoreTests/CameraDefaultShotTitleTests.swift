import Foundation
import Testing
@testable import KosaCore

@Suite struct CameraDefaultShotTitleTests {
    private func project() -> ShowProject {
        .init(sources: [.init(id: 7, inputID: 1007, name: "Camera 7", colorHex: "#AABBCC", operatorName: "Alex")],
              scenes: [.init(name: "Song", startFrame: 100, durationFrames: 200,
                             shots: [.init(sourceID: 7, startFrame: 100, durationFrames: 200, title: "Existing title")])])
    }

    @Test func oldProjectWithoutFieldDecodesAndUsesCurrentCameraName() throws {
        let original = project()
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        var sources = try #require(json["sources"] as? [[String: Any]])
        sources[0].removeValue(forKey: "defaultShotTitle"); json["sources"] = sources
        let decoded = try JSONDecoder().decode(ShowProject.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded == original)
        #expect(decoded.sources[0].defaultShotTitle.isEmpty)
        #expect(decoded.sources[0].effectiveRecordingShotTitle == "Camera 7")
        #expect(decoded.schemaVersion == 1)
    }

    @Test func defaultTitleEditPreservesAllRoutingCameraFieldsAndExistingShots() throws {
        let original = project()
        let edited = try SourceEditing.settingDefaultShotTitle(7, to: " \n  Vocal close 🎥  \t ", in: original)
        var expected = original; expected.sources[0].defaultShotTitle = "Vocal close 🎥"
        #expect(edited == expected)
        #expect(edited.sources[0].effectiveRecordingShotTitle == "Vocal close 🎥")
        #expect(edited.scenes[0].shots[0].title == "Existing title")
    }

    @Test func titlePersistsAcrossAtomicProjectSaveLoad() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Kosa-default-shot-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let edited = try SourceEditing.settingDefaultShotTitle(7, to: "Żółć • Singer 🎥", in: project())
        let url = folder.appendingPathComponent("default.kosaedit")
        try ProjectIO.save(edited, to: url)
        #expect(try ProjectIO.load(from: url) == edited)
        #expect(try ProjectIO.load(from: url).sources[0].effectiveRecordingShotTitle == "Żółć • Singer 🎥")
    }

    @Test func clearDefaultRestoresDynamicNameRatherThanSnapshot() throws {
        var edited = try SourceEditing.settingDefaultShotTitle(7, to: "Close", in: project())
        edited = try SourceEditing.settingDefaultShotTitle(7, to: " \t\n ", in: edited)
        edited = try SourceEditing.renaming(7, to: "New camera name", in: edited)
        #expect(edited.sources[0].defaultShotTitle == "")
        #expect(edited.sources[0].effectiveRecordingShotTitle == "New camera name")
        #expect(edited.scenes[0].shots[0].title == "Existing title")
    }

    @Test func cameraRenameKeepsCustomDefault() throws {
        let withDefault = try SourceEditing.settingDefaultShotTitle(7, to: "Vocal close", in: project())
        let renamed = try SourceEditing.renaming(7, to: "ATEM input label", in: withDefault)
        #expect(renamed.sources[0].defaultShotTitle == "Vocal close")
        #expect(renamed.sources[0].effectiveRecordingShotTitle == "Vocal close")
    }

    @Test(arguments: ["First\nSecond", "First\rSecond", "First\tSecond", "First\u{0000}Second", "First\u{2028}Second"])
    func rejectsInteriorControlCharactersAndLineSeparators(_ proposed: String) throws {
        #expect(throws: SourceEditingError.self) { try SourceEditing.settingDefaultShotTitle(7, to: proposed, in: project()) }
        var invalid = project(); invalid.sources[0].defaultShotTitle = proposed
        #expect(ProjectIO.validate(invalid).contains { $0.severity == .error })
        #expect(throws: SourceEditingError.self) { try JSONDecoder().decode(ShowProject.self, from: JSONEncoder().encode(invalid)) }
    }

    @Test func exactUTF8ByteBoundaryAllowsUnicodeButRejectsLargerValue() throws {
        let accepted = String(repeating: "🎥", count: 1024)
        #expect(accepted.utf8.count == 4096)
        #expect(try SourceEditing.normalizedDefaultShotTitle(accepted) == accepted)
        #expect(throws: SourceEditingError.self) { try SourceEditing.normalizedDefaultShotTitle(accepted + "a") }
        #expect(throws: SourceEditingError.self) { try SourceEditing.normalizedDefaultShotTitle(String(repeating: "a", count: 4097)) }
    }

    @Test func missingCameraCannotAddAnImplicitSource() {
        let original = project()
        #expect(throws: SourceEditingError.self) { try SourceEditing.settingDefaultShotTitle(99, to: "Close", in: original) }
        #expect(original.sources.count == 1)
    }

    @Test(arguments: ["", " \t\n ", "Invalid\nName", String(repeating: "a", count: 4097)])
    func invalidLegacyCameraNameHasSafeRecordingFallback(_ name: String) {
        var camera = CameraSource(id: 1, inputID: 1, name: name)
        #expect(camera.effectiveRecordingShotTitle == "Rehearsal take")
        camera.defaultShotTitle = "Valid custom title"
        #expect(camera.effectiveRecordingShotTitle == "Valid custom title")
    }

    @Test func legacyInitializerKeepsAllDefaultsAndExplicitExistingFields() {
        let camera = CameraSource(id: 2, inputID: 9002, name: "Wide")
        #expect(camera.colorHex == "#4CA8F5" && camera.operatorName == "" && camera.defaultShotTitle == "")
        #expect(camera.id == 2 && camera.inputID == 9002 && camera.name == "Wide")
    }
}
