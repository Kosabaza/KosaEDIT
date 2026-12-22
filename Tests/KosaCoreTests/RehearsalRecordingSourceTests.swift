import Foundation
import Testing
@testable import KosaCore

@Suite("Recorded switcher source discovery")
struct RehearsalRecordingSourceTests {
    @Test(arguments: ["superSource", "mediaPlayerFill", "mediaPlayerKey", "colorGenerator", "black", "mixEffectBlockOutput", "external"])
    func allSDKSourceTypesCanBecomeProjectCameras(type: String) throws {
        let input = ATEMInput(id: type == "black" ? 0 : 7000, name: "SDK · \(type)", shortName: "SRC", type: type)
        let result = try #require(RehearsalRecordingSource.resolve(inputID: input.id, descriptor: input, sources: []))
        #expect(result.isNew && result.source.id == 1)
        #expect(result.source.inputID == input.id && result.source.name == input.name)
        #expect(result.source.defaultShotTitle.isEmpty && result.source.effectiveRecordingShotTitle == input.name)
    }
    @Test func currentMappingAndCustomRecordingTitleWinWithoutADescriptor() throws {
        let camera = CameraSource(id: 13, inputID: 7001, name: "My composite", defaultShotTitle: "Four cameras")
        for descriptor in [nil, ATEMInput(id: 7001, name: "SuperSource 2", shortName: "SS2", type: "superSource"), ATEMInput(id: 9999, name: "Wrong", shortName: "BAD")] {
            let result = try #require(RehearsalRecordingSource.resolve(inputID: 7001, descriptor: descriptor, sources: [camera]))
            #expect(!result.isNew && result.source == camera)
        }
    }
    @Test func unknownAndMismatchedInputsDoNotInventCameraMappings() {
        #expect(RehearsalRecordingSource.resolve(inputID: 7000, descriptor: nil, sources: []) == nil)
        #expect(RehearsalRecordingSource.resolve(inputID: 7000, descriptor: .init(id: 7001, name: "Other", shortName: "SS2"), sources: []) == nil)
    }
    @Test func numberingFillsHolesAndDoesNotConfuseInputIDsOrStopAtForty() throws {
        let descriptor = ATEMInput(id: UInt64.max, name: "SDK source", shortName: "SRC")
        let holes = [1, 2, 4, Int.max].map { CameraSource(id: $0, inputID: UInt64($0), name: "Existing") }
        #expect(try #require(RehearsalRecordingSource.resolve(inputID: UInt64.max, descriptor: descriptor, sources: holes)).source.id == 3)
        let forty = (1...40).map { CameraSource(id: $0, inputID: UInt64($0), name: "Camera \($0)") }
        let result = try #require(RehearsalRecordingSource.resolve(inputID: UInt64.max, descriptor: descriptor, sources: forty))
        #expect(result.source.id == 41 && result.source.inputID == UInt64.max)
    }
    @Test func namesUseValidLongThenShortThenNumericFallback() throws {
        let descriptions: [(ATEMInput, String)] = [
            (.init(id: 7000, name: " \n SuperSource 1 \t", shortName: "SS1"), "SuperSource 1"),
            (.init(id: 7000, name: "Bad\nName", shortName: " SS1 "), "SS1"),
            (.init(id: 7000, name: "", shortName: ""), "Input 7000"),
            (.init(id: 7000, name: "\u{0000}", shortName: "\t\n"), "Input 7000"),
            (.init(id: 7000, name: String(repeating: "🎥", count: 300), shortName: "SS1"), String(repeating: "🎥", count: 256)),
            (.init(id: 7000, name: "a" + String(repeating: "\u{0301}", count: 5000), shortName: "SS1"), "SS1")
        ]
        for (descriptor, expected) in descriptions {
            let source = try #require(RehearsalRecordingSource.resolve(inputID: 7000, descriptor: descriptor, sources: [])).source
            #expect(source.name == expected)
            #expect(source.name.count <= 256 && source.name.utf8.count <= 4096)
            #expect((try SourceEditing.normalizedName(source.name)) == source.name)
        }
    }
    @Test func repeatedResolutionUsesTheExistingCameraAcrossEveryOutput() throws {
        let descriptor = ATEMInput(id: 7000, name: "SuperSource 1", shortName: "SS1", type: "superSource")
        let first = try #require(RehearsalRecordingSource.resolve(inputID: 7000, descriptor: descriptor, sources: []))
        let again = try #require(RehearsalRecordingSource.resolve(inputID: 7000, descriptor: descriptor, sources: [first.source]))
        #expect(first.isNew && !again.isNew && again.source == first.source)
    }
}
