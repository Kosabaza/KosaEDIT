import Foundation
import Testing
@testable import KosaCore

@Suite struct ProjectCreationTests {
    @Test func freshProjectHasTenMappedCamerasAndNoDemoTimeline() {
        let project = ShowProject.blank()
        #expect(project.sources.map(\.id) == Array(1...10))
        #expect(project.sources.map(\.inputID) == (1...10).map(UInt64.init))
        #expect(project.sources.allSatisfy { !$0.name.isEmpty && !$0.colorHex.isEmpty })
        #expect(project.scenes.isEmpty && project.shotNameLists.isEmpty && project.shotDescriptionLists.isEmpty && project.editProtection == nil)
        #expect(ProjectIO.validate(project).isEmpty)
    }

    @Test func freshProjectCanBeSavedAndReopenedWithoutCreatingASong() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-blank-core-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let project = ShowProject.blank(name: "Private production", frameRate: .fps2997DF)
        let file = folder.appendingPathComponent("Empty.kosaedit")
        try ProjectIO.save(project, to: file)
        let restored = try ProjectIO.load(from: file)
        #expect(restored == project)
        #expect(restored.schemaVersion == 1 && restored.scenes.isEmpty)
    }

    @Test func independentBlankProjectsDoNotShareIdentityOrEditedCameraState() {
        var first = ShowProject.blank()
        let second = ShowProject.blank()
        first.sources[0].name = "Lead vocal"
        first.sources[0].defaultShotTitle = "Close-up"
        first.scenes.append(.init(name: "Opening", startFrame: 100, durationFrames: 500))
        #expect(first.id != second.id)
        #expect(second.sources[0].name == "Camera 1" && second.sources[0].defaultShotTitle.isEmpty)
        #expect(second.scenes.isEmpty)
    }

    @Test func explicitDemoProjectRemainsAvailableSeparatelyFromFreshProduction() {
        let blank = ShowProject.blank()
        let demo = ShowProject.demo()
        #expect(blank.scenes.isEmpty && !demo.scenes.isEmpty)
        #expect(!demo.scenes.flatMap(\.shots).isEmpty)
        #expect(blank.sources.count == demo.sources.count)
    }
}
