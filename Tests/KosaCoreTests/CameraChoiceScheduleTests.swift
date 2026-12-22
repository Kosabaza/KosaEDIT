import Foundation
import Testing
@testable import KosaCore

@Suite struct CameraChoiceScheduleTests {
    private func project(_ shots: [Shot]) -> ShowProject {
        .init(sources: [.init(id: 1, inputID: 1, name: "A"), .init(id: 2, inputID: 2, name: "B")],
            scenes: [.init(name: "Song", startFrame: 0, durationFrames: 10_000, shots: shots)])
    }
    @Test func windowHasStrictDeadline() {
        let p = project([.init(sourceID: 1, startFrame: 200, durationFrames: 50, alternativeSourceID: 2)])
        let index = CameraChoiceSchedule(project: p)
        #expect(index.candidates(at: 74, sceneID: nil, autoScene: true).isEmpty)
        #expect(index.candidates(at: 75, sceneID: nil, autoScene: true).count == 1)
        #expect(index.candidates(at: 199, sceneID: nil, autoScene: true).count == 1)
        #expect(index.candidates(at: 200, sceneID: nil, autoScene: true).isEmpty)
    }
    @Test func longWindowDoesNotHideBehindShortExpiredWindows() {
        var shots = [Shot(sourceID: 1, startFrame: 3000, durationFrames: 30, alternativeSourceID: 2, cameraChoiceLeadSeconds: 120)]
        shots += (1...20).map { Shot(sourceID: 1, startFrame: Int64($0 * 20), durationFrames: 10, alternativeSourceID: 2, cameraChoiceLeadSeconds: 1) }
        let index = CameraChoiceSchedule(project: project(shots))
        #expect(index.candidates(at: 1000, sceneID: nil, autoScene: true).map { $0.shot.id } == [shots[0].id])
    }
    @Test func sceneScopeDisabledAndInvalidWindows() {
        let valid = Shot(sourceID: 1, startFrame: 200, durationFrames: 30, alternativeSourceID: 2)
        var disabled = valid; disabled.id = UUID(); disabled.enabled = false
        var invalid = valid; invalid.id = UUID(); invalid.cameraChoiceLeadSeconds = .nan
        var preview = valid; preview.id = UUID(); preview.route = .init(kind: .preview)
        var p = project([valid, disabled, invalid, preview]); p.settings.autoScene = false
        let second = ShowScene(name: "Other", startFrame: 0, durationFrames: 500, shots: [.init(sourceID: 1, startFrame: 210, durationFrames: 20, alternativeSourceID: 2)])
        p.scenes.append(second)
        let index = CameraChoiceSchedule(project: p)
        #expect(index.candidates(at: 100, sceneID: p.scenes[0].id, autoScene: false).map { $0.shot.id } == [valid.id])
        #expect(index.candidates(at: 100, sceneID: nil, autoScene: false).isEmpty)
        #expect(index.candidates(at: 100, sceneID: nil, autoScene: true).count == 2)
    }
    @Test func simultaneousMEWindowsStayDistinctAndActualRateSetsOpening() {
        var p = project([.init(sourceID: 1, startFrame: 200, durationFrames: 50, alternativeSourceID: 2),
                         .init(sourceID: 1, startFrame: 200, durationFrames: 50, route: .init(index: 1), alternativeSourceID: 2)])
        p.frameRate = .fps2997
        let index = CameraChoiceSchedule(project: p)
        #expect(index.candidates(at: 49, sceneID: nil, autoScene: true).isEmpty)
        #expect(index.candidates(at: 50, sceneID: nil, autoScene: true).map { $0.shot.route.index } == [0, 1])
    }
    @Test func refreshingTitlesRetainsWindowGeometryAndIgnoresUnscheduledCues() {
        let first = Shot(sourceID: 1, startFrame: 200, durationFrames: 50, title: "First", alternativeSourceID: 2)
        let second = Shot(sourceID: 1, startFrame: 300, durationFrames: 50, title: "Second", alternativeSourceID: 2)
        var p = project([first, second])
        var schedule = CameraChoiceSchedule(project: p)
        let before = schedule.candidates(at: 180, sceneID: nil, autoScene: true)
        p.scenes[0].shots[0].title = "Renamed first"
        p.scenes[0].shots[1].title = "Renamed second"
        p.scenes[0].shots.append(.init(sourceID: 1, startFrame: 190, durationFrames: 5, title: "Unscheduled", alternativeSourceID: 2))
        schedule.refreshTitles(from: p)
        let after = schedule.candidates(at: 180, sceneID: nil, autoScene: true)
        #expect(after.map { $0.shot.title } == ["Renamed first", "Renamed second"])
        #expect(after.map { $0.shot.id } == before.map { $0.shot.id })
        #expect(after.map { $0.openingFrame } == before.map { $0.openingFrame })
        #expect(after.map { $0.shot.startFrame } == before.map { $0.shot.startFrame })
        #expect(schedule.candidates(at: 74, sceneID: nil, autoScene: true).isEmpty)
        #expect(schedule.candidates(at: 200, sceneID: nil, autoScene: true).map { $0.shot.id } == [second.id])
    }
}
