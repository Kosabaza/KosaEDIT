import Foundation
import Testing
@testable import KosaCore

@Suite struct TimelineGroupEditingTests {
    private func project(shots: [Shot], autoScene: Bool = false) -> ShowProject {
        var settings = AutomationSettings(); settings.autoScene = autoScene
        return .init(sources: [.init(id: 1, inputID: 1, name: "Wide"), .init(id: 2, inputID: 2, name: "Close")],
                     scenes: [.init(name: "Song", startFrame: 0, durationFrames: 1_000, shots: shots)], settings: settings)
    }
    @Test func groupMoveKeepsSpacingCamerasOutputsAndClampsTheWholeGroup() throws {
        let first = Shot(sourceID: 1, startFrame: 100, durationFrames: 100, title: "Wide", notes: "Hold")
        let second = Shot(sourceID: 2, startFrame: 250, durationFrames: 50, route: .init(kind: .aux, index: 3))
        let obstacle = Shot(sourceID: 1, startFrame: 400, durationFrames: 100, route: second.route)
        let show = project(shots: [first, second, obstacle]), scene = show.scenes[0]
        let plan = try TimelineGroupMovePlan(project: show, selection: [first, second].map { .init(sceneID: scene.id, shot: $0) })
        #expect(plan.offset(near: 150) == 100)
        let moved = try #require(plan.moved(offset: 100))
        #expect(moved.map { $0.shot.startFrame } == [200, 350])
        #expect(moved[1].shot.startFrame - moved[0].shot.startFrame == second.startFrame - first.startFrame)
        #expect(moved.map { $0.shot.sourceID } == [1, 2])
        #expect(moved[1].shot.route == second.route)
        #expect(moved[0].shot.notes == "Hold")
        #expect(plan.moved(offset: 150) == nil)
        #expect(plan.offset(near: Int64.min) == -100)
        #expect(plan.offset(near: Int64.max) == 700)
    }
    @Test func selectedNeighboursDoNotBlockEachOtherAndSnapAsAUnit() throws {
        let first = Shot(sourceID: 1, startFrame: 100, durationFrames: 50)
        let second = Shot(sourceID: 2, startFrame: 150, durationFrames: 50)
        let show = project(shots: [first, second]), scene = show.scenes[0]
        let plan = try TimelineGroupMovePlan(project: show, selection: [first, second].map { .init(sceneID: scene.id, shot: $0) }, magnets: [300])
        #expect(plan.offset(near: 98, snapFrames: 3) == 100)
        #expect(plan.moved(offset: 100)?.map { $0.shot.startFrame } == [200, 250])
        #expect(plan.offset(near: 98, snapFrames: 0, magnetSnapFrames: 3) == 100)
        #expect(plan.offset(near: 98, snapFrames: 0, magnetSnapFrames: 0) == 98)
    }
    @Test func wholeArrangementPlansAndClipboardAvoidQuadraticSelectedNeighbourScans() throws {
        let shots = (0..<25_000).map { Shot(sourceID: 1, startFrame: Int64($0 * 4), durationFrames: 2) }
        var show = project(shots: shots); show.scenes[0].durationFrames = 1_000_000
        let selected = shots.map { TimelineSelectedShot(sceneID: show.scenes[0].id, shot: $0) }
        let started = ProcessInfo.processInfo.systemUptime
        let plan = try TimelineGroupMovePlan(project: show, selection: selected)
        #expect(plan.offset(near: 10_000) == 10_000)
        let payload = TimelineGroupClipboard(projectID: show.id, frameRate: show.frameRate, shots: shots)
        let pasted = try payload.pasted(in: show, scene: show.scenes[0], at: 400_000)
        #expect(pasted.count == 25_000 && pasted.last?.shot.startFrame == 499_996)
        #expect(ProcessInfo.processInfo.systemUptime - started < 5)
    }
    @Test func manualSongsWithRepeatedTimecodeKeepIndependentCollisionRules() throws {
        let first = Shot(sourceID: 1, startFrame: 100, durationFrames: 50)
        var show = project(shots: [first])
        show.scenes.append(.init(name: "Other", startFrame: 0, durationFrames: 1_000,
                                 shots: [.init(sourceID: 2, startFrame: 200, durationFrames: 100)]))
        let selected = TimelineSelectedShot(sceneID: show.scenes[0].id, shot: first)
        #expect(try TimelineGroupMovePlan(project: show, selection: [selected]).offset(near: 100) == 100)
        show.settings.autoScene = true
        #expect(try TimelineGroupMovePlan(project: show, selection: [selected]).offset(near: 100) == 50)
    }
    @Test func groupPastePreservesRelativeTimingAndRejectsAnyCollisionAtomically() throws {
        let first = Shot(sourceID: 1, startFrame: 100, durationFrames: 50, title: "Intro", notes: "Stable")
        let second = Shot(sourceID: 2, startFrame: 170, durationFrames: 30, route: .init(kind: .preview))
        var show = project(shots: [first, second]), scene = show.scenes[0]
        let payload = TimelineGroupClipboard(projectID: show.id, frameRate: show.frameRate, shots: [first, second])
        let pasted = try payload.pasted(in: show, scene: scene, at: 400)
        #expect(pasted.map { $0.shot.startFrame } == [400, 470])
        #expect(Set(pasted.map { $0.shot.id }).isDisjoint(with: [first.id, second.id]))
        #expect(pasted[0].shot.notes == first.notes && pasted[1].shot.route == second.route)
        show.scenes[0].shots.append(.init(sourceID: 1, startFrame: 480, durationFrames: 50, route: second.route))
        scene = show.scenes[0]
        #expect(throws: (any Error).self) { _ = try payload.pasted(in: show, scene: scene, at: 400) }
        #expect(show.scenes[0].shots.count == 3)
        #expect(throws: (any Error).self) { _ = try payload.pasted(in: show, scene: scene, at: 980) }
    }
    @Test func groupPasteRejectsOverlappingPayloadAndOtherProject() throws {
        let first = Shot(sourceID: 1, startFrame: 100, durationFrames: 100)
        let second = Shot(sourceID: 2, startFrame: 150, durationFrames: 100)
        let show = project(shots: [])
        let payload = TimelineGroupClipboard(projectID: show.id, frameRate: show.frameRate, shots: [first, second])
        #expect(throws: (any Error).self) { _ = try payload.pasted(in: show, scene: show.scenes[0], at: 300) }
        let wrong = TimelineGroupClipboard(projectID: UUID(), frameRate: show.frameRate, shots: [first])
        #expect(throws: (any Error).self) { _ = try wrong.pasted(in: show, scene: show.scenes[0], at: 300) }
    }
    @Test func pasteCanSpanDistinctAutomaticSongsWithoutChangingRoutes() throws {
        let first = Shot(sourceID: 1, startFrame: 100, durationFrames: 50)
        let second = Shot(sourceID: 2, startFrame: 1_100, durationFrames: 50, route: .init(kind: .aux, index: 4))
        var show = project(shots: [], autoScene: true)
        show.scenes.append(.init(name: "Second", startFrame: 1_000, durationFrames: 1_000))
        let payload = TimelineGroupClipboard(projectID: show.id, frameRate: show.frameRate, shots: [first, second])
        let result = try payload.pasted(in: show, scene: show.scenes[0], at: 200)
        #expect(result.map(\.sceneID) == show.scenes.map(\.id))
        #expect(result[1].shot.startFrame == 1_200 && result[1].shot.route == second.route)
    }
    @Test func rollingCutPreservesTotalSpanAndMetadata() throws {
        let first = Shot(sourceID: 1, startFrame: 100, durationFrames: 100, title: "First")
        let second = Shot(sourceID: 2, startFrame: 200, durationFrames: 80, notes: "Keep")
        let result = try TimelineBoundaryEditing.roll(left: first, right: second, to: 205)
        #expect(result.left.startFrame == 100 && result.left.durationFrames == 105)
        #expect(result.right.startFrame == 205 && result.right.endFrame == 280)
        #expect(result.left.id == first.id && result.right.id == second.id && result.right.notes == "Keep")
        #expect(throws: (any Error).self) { _ = try TimelineBoundaryEditing.roll(left: first, right: second, to: 280) }
        var gap = second; gap.startFrame += 1
        #expect(throws: (any Error).self) { _ = try TimelineBoundaryEditing.roll(left: first, right: gap, to: 205) }
    }
    @Test func splitKeepsPictureAndAvoidsRepeatingMacroOrAlternativeChoice() throws {
        let shot = Shot(sourceID: 1, startFrame: 100, durationFrames: 100, transition: .mix,
                        title: "Wide", notes: "Hold", macroIndex: 2, alternativeSourceID: 2)
        let result = try TimelineBoundaryEditing.split(shot, at: 125)
        #expect(result.left.id == shot.id && result.left.durationFrames == 25)
        #expect(result.right.id != shot.id && result.right.startFrame == 125 && result.right.endFrame == 200)
        #expect(result.right.title == shot.title && result.right.notes == shot.notes && result.right.sourceID == 1)
        #expect(result.right.transition == .cut && result.right.macroIndex == nil && result.right.alternativeSourceID == nil)
        #expect(throws: (any Error).self) { _ = try TimelineBoundaryEditing.split(shot, at: shot.startFrame) }
        let overflow = Shot(sourceID: 1, startFrame: Int64.max, durationFrames: 2)
        #expect(throws: (any Error).self) { _ = try TimelineBoundaryEditing.split(overflow, at: 1) }
    }
    @Test func laneSettingsRoundTripAndOlderProjectsKeepAllLanesEditable() throws {
        var show = project(shots: [])
        let program = SwitcherRoute(), aux = SwitcherRoute(kind: .aux, index: 2)
        show.timelineLanes = .init(lockedLaneIDs: [TimelineLaneConfiguration.key(sourceID: nil, route: program)],
                                   hiddenLaneIDs: [TimelineLaneConfiguration.key(sourceID: 2, route: aux)])
        let data = try JSONEncoder().encode(show)
        let restored = try JSONDecoder().decode(ShowProject.self, from: data)
        #expect(restored.timelineLanes == show.timelineLanes)
        #expect(restored.timelineLanes.isLocked(sourceID: 1, route: program))
        #expect(restored.timelineLanes.isLocked(sourceID: 2, route: program))
        #expect(!restored.timelineLanes.isLocked(sourceID: 2, route: aux))
        #expect(restored.timelineLanes.isHidden(sourceID: 2, route: aux))
        #expect(!restored.timelineLanes.isHidden(sourceID: 1, route: aux))
        var old = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any]); old.removeValue(forKey: "timelineLanes")
        let legacy = try JSONDecoder().decode(ShowProject.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(legacy.timelineLanes == .init())
        #expect(legacy.settings == show.settings)
    }
}
