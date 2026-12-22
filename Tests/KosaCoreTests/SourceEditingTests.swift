import Foundation
import Testing
@testable import KosaCore

@Suite struct SourceEditingTests {
    private func project() -> ShowProject {
        .init(sources: [.init(id: 1, inputID: 1, name: "Wide"), .init(id: 2, inputID: 2, name: "Close")], scenes: [
            .init(name: "One", startFrame: 100, durationFrames: 100, shots: [.init(sourceID: 1, startFrame: 100, durationFrames: 50), .init(sourceID: 1, startFrame: 100, durationFrames: 50, route: .init(kind: .aux), enabled: false)]),
            .init(name: "Two", startFrame: 300, durationFrames: 100, shots: [.init(sourceID: 1, startFrame: 300, durationFrames: 100, route: .init(kind: .preview))])])
    }
    @Test func renameChangesOnlyDisplayNameAcrossAllTimelineRoutes() throws {
        var original = project()
        original.sources[0].operatorName = "Operator 1"
        original.sources[0].colorHex = "#20AA99"
        original.scenes[0].shots[0].alternativeSourceID = 2
        original.settings.editWhileArmed = false
        let updated = try SourceEditing.renaming(1, to: "  Main stage 🎥  ", in: original)
        var expected = original; expected.sources[0].name = "Main stage 🎥"
        #expect(updated == expected)
        #expect(updated.sources[0].id == 1 && updated.sources[0].inputID == original.sources[0].inputID)
    }
    @Test func renameTrimsSurroundingWhitespaceAndKeepsUnicode() throws {
        #expect(try SourceEditing.normalizedName("\n\t  Żółć • Sänger 🎥 \r\n") == "Żółć • Sänger 🎥")
        #expect(try SourceEditing.normalizedName("Środek sceny") == "Środek sceny")
    }
    @Test(arguments: ["", "  \t\r\n ", "Camera\nTwo", "Camera\tTwo", "Camera\u{0000}", "Camera\u{2028}Two"])
    func renameRejectsEmptyAndMultilineNames(_ name: String) {
        #expect(throws: SourceEditingError.self) { try SourceEditing.renaming(1, to: name, in: project()) }
    }
    @Test func renamingRemovedCameraFailsWithoutChangingOriginal() {
        let original = project()
        #expect(throws: SourceEditingError.self) { try SourceEditing.renaming(999, to: "New", in: original) }
        #expect(original.sources.map(\.name) == ["Wide", "Close"])
    }
    @Test func renamingToSameNormalizedNameIsAnExactNoOp() throws {
        let original = project()
        #expect(try SourceEditing.renaming(1, to: "  Wide  ", in: original) == original)
    }
    @Test func usageIncludesAllSongsRoutesAndDisabledShots() {
        let usage = SourceEditing.usage(of: 1, in: project())
        #expect(usage.count == 2)
        #expect(usage.reduce(0) { $0 + $1.shotCount } == 3)
        #expect(usage[0].routes.count == 2)
    }
    @Test func usedCameraCannotLeaveDanglingShots() {
        #expect(throws: SourceEditingError.self) { try SourceEditing.removing(1, from: project()) }
    }
    @Test func reassignKeepsIDsTimingRoutesAndNotes() throws {
        let original = project()
        let edited = try SourceEditing.removing(1, from: original, replacementID: 2)
        #expect(edited.sources.map(\.id) == [2])
        #expect(edited.scenes.flatMap(\.shots).allSatisfy { $0.sourceID == 2 })
        for (before, after) in zip(original.scenes.flatMap(\.shots), edited.scenes.flatMap(\.shots)) {
            var expected = before; expected.sourceID = 2
            #expect(after == expected)
        }
    }
    @Test func deletingShotsKeepsScenesAndOtherSources() throws {
        let edited = try SourceEditing.removing(1, from: project(), removeShots: true)
        #expect(edited.scenes.count == 2)
        #expect(edited.scenes.flatMap(\.shots).isEmpty)
        #expect(edited.sources.map(\.id) == [2])
    }
    @Test func unusedCameraNeedsNoReplacement() throws {
        let original = project()
        let edited = try SourceEditing.removing(2, from: original)
        #expect(edited.sources.map(\.id) == [1])
        #expect(edited.scenes == original.scenes)
    }
    @Test func invalidReplacementIsRejected() {
        #expect(throws: SourceEditingError.self) { try SourceEditing.removing(1, from: project(), replacementID: 1) }
        #expect(throws: SourceEditingError.self) { try SourceEditing.removing(1, from: project(), replacementID: 999) }
    }
    @Test func alternativeReferencesCountAsUsageIncludingDisabledShots() {
        var original = project()
        original.scenes[0].shots[0].alternativeSourceID = 2
        original.scenes[0].shots[1].alternativeSourceID = 2
        let usage = SourceEditing.usage(of: 2, in: original)
        #expect(usage.count == 1); #expect(usage[0].shotCount == 2)
        #expect(throws: SourceEditingError.self) { try SourceEditing.removing(2, from: original) }
    }
    @Test func deletingAlternativeKeepsPrimaryShotsAndClearsOptionalReference() throws {
        var original = project(); original.scenes[0].shots[0].alternativeSourceID = 2
        let edited = try SourceEditing.removing(2, from: original, removeShots: true)
        #expect(edited.scenes.flatMap(\.shots).count == original.scenes.flatMap(\.shots).count)
        #expect(edited.scenes[0].shots[0].alternativeSourceID == nil)
        var expected = original; expected.scenes[0].shots[0].alternativeSourceID = nil; expected.sources.removeAll { $0.id == 2 }
        #expect(edited == expected)
    }
    @Test func reassigningPrimaryToAlternativeClearsDuplicateChoice() throws {
        var original = project(); original.scenes[0].shots[0].alternativeSourceID = 2
        let edited = try SourceEditing.removing(1, from: original, replacementID: 2)
        #expect(edited.scenes[0].shots[0].sourceID == 2)
        #expect(edited.scenes[0].shots[0].alternativeSourceID == nil)
        #expect(ProjectIO.validate(edited).isEmpty)
    }
    @Test func reassigningAlternativePreservesPrimaryAndOtherCueData() throws {
        var original = project(); original.sources.append(.init(id: 3, inputID: 3, name: "Third"))
        original.scenes[0].shots[0].alternativeSourceID = 2
        let edited = try SourceEditing.removing(2, from: original, replacementID: 3)
        var expected = original.scenes[0].shots[0]; expected.alternativeSourceID = 3
        #expect(edited.scenes[0].shots[0] == expected)
        #expect(ProjectIO.validate(edited).isEmpty)
    }
}
