import Foundation
import Testing
@testable import KosaCore

@Suite struct TimelineNavigationTests {
    private func model(_ scenes: [ShowScene], whole: Bool = false,
                       routes: Set<SwitcherRoute>? = nil, sourceIDs: Set<Int>? = nil) -> TimelineNavigation {
        .init(scenes: scenes, selectedSceneID: scenes.first?.id, wholeSetlist: whole, routes: routes, sourceIDs: sourceIDs)
    }
    @Test func oneFrameStepsAreExactAtNonzeroTimecode() {
        let song = ShowScene(name: "Song", startFrame: 90_000, durationFrames: 100)
        let navigation = model([song])
        #expect(navigation.destination(.previousFrame, frame: 90_020, selectedSceneID: song.id)?.frame == 90_019)
        #expect(navigation.destination(.nextFrame, frame: 90_020, selectedSceneID: song.id)?.frame == 90_021)
    }
    @Test func sceneEndsClampWithoutOverflowOrNegativeFrames() {
        let song = ShowScene(name: "Song", startFrame: 0, durationFrames: 10)
        let navigation = model([song])
        #expect(navigation.destination(.previousFrame, frame: 0, selectedSceneID: song.id) == nil)
        #expect(navigation.destination(.nextFrame, frame: 9, selectedSceneID: song.id) == nil)
        #expect(navigation.destination(.nextFrame, frame: Int64.max, selectedSceneID: song.id)?.frame == 9)
        #expect(navigation.destination(.previousFrame, frame: Int64.min, selectedSceneID: song.id)?.frame == 0)
    }
    @Test func cutSearchIsStrictAndCoalescesSimultaneousOutputs() {
        let song = ShowScene(name: "Song", startFrame: 100, durationFrames: 100, shots: [
            .init(sourceID: 1, startFrame: 100, durationFrames: 20),
            .init(sourceID: 2, startFrame: 120, durationFrames: 20),
            .init(sourceID: 2, startFrame: 120, durationFrames: 20, route: .init(kind: .preview)),
            .init(sourceID: 2, startFrame: 120, durationFrames: 20, route: .init(kind: .aux)),
            .init(sourceID: 1, startFrame: 160, durationFrames: 20)])
        let navigation = model([song])
        #expect(navigation.cuts == [0, 20, 60])
        #expect(navigation.destination(.previousCut, frame: 120, selectedSceneID: song.id)?.frame == 100)
        #expect(navigation.destination(.nextCut, frame: 120, selectedSceneID: song.id)?.frame == 160)
        #expect(navigation.destination(.previousCut, frame: 100, selectedSceneID: song.id) == nil)
        #expect(navigation.destination(.nextCut, frame: 160, selectedSceneID: song.id) == nil)
    }
    @Test func gapsMoveToShotStartsAndNeverToDurationEnds() {
        let song = ShowScene(name: "Song", startFrame: 0, durationFrames: 100, shots: [
            .init(sourceID: 1, startFrame: 10, durationFrames: 5), .init(sourceID: 2, startFrame: 80, durationFrames: 5)])
        let navigation = model([song])
        #expect(navigation.destination(.previousCut, frame: 50, selectedSceneID: song.id)?.frame == 10)
        #expect(navigation.destination(.nextCut, frame: 50, selectedSceneID: song.id)?.frame == 80)
    }
    @Test func disabledAndOutsideShotsDoNotBecomeCuts() {
        let song = ShowScene(name: "Song", startFrame: 100, durationFrames: 100, shots: [
            .init(sourceID: 1, startFrame: 90, durationFrames: 20),
            .init(sourceID: 1, startFrame: 110, durationFrames: 20, enabled: false),
            .init(sourceID: 1, startFrame: 140, durationFrames: 20),
            .init(sourceID: 1, startFrame: 200, durationFrames: 20)])
        #expect(model([song]).cuts == [40])
    }
    @Test func visibleRouteAndCameraFiltersLimitCutSearch() {
        let song = ShowScene(name: "Song", startFrame: 0, durationFrames: 100, shots: [
            .init(sourceID: 1, startFrame: 10, durationFrames: 10),
            .init(sourceID: 2, startFrame: 20, durationFrames: 10, route: .init(kind: .aux)),
            .init(sourceID: 3, startFrame: 30, durationFrames: 10, route: .init(kind: .preview))])
        #expect(model([song], routes: [.init(kind: .aux)]).cuts == [20])
        #expect(model([song], sourceIDs: [1, 3]).cuts == [10, 30])
        #expect(model([song], routes: [], sourceIDs: [1]).cuts.isEmpty)
    }
    @Test func selectedSongDoesNotEscapeToAnotherScene() {
        let first = ShowScene(name: "First", startFrame: 100, durationFrames: 10)
        let second = ShowScene(name: "Second", startFrame: 1000, durationFrames: 10,
                               shots: [.init(sourceID: 1, startFrame: 1000, durationFrames: 5)])
        let navigation = model([first, second])
        #expect(navigation.projection.segments.count == 1)
        #expect(navigation.destination(.nextFrame, frame: 109, selectedSceneID: first.id) == nil)
        #expect(navigation.destination(.nextCut, frame: 109, selectedSceneID: first.id) == nil)
    }
    @Test func wholeSetlistFrameMovementCrossesAdjacentVisualSongBoundary() {
        let first = ShowScene(name: "First", startFrame: 100, durationFrames: 10)
        let second = ShowScene(name: "Second", startFrame: 1000, durationFrames: 10)
        let navigation = model([first, second], whole: true)
        let next = navigation.destination(.nextFrame, frame: 109, selectedSceneID: first.id)
        #expect(next?.sceneID == second.id)
        #expect(next?.frame == 1000)
        let previous = navigation.destination(.previousFrame, frame: 1000, selectedSceneID: second.id)
        #expect(previous?.sceneID == first.id)
        #expect(previous?.frame == 109)
    }
    @Test func repeatedAndDescendingTimecodesKeepCutsInSetlistOrder() {
        let first = ShowScene(name: "First", startFrame: 500, durationFrames: 100,
                              shots: [.init(sourceID: 1, startFrame: 520, durationFrames: 20)])
        let repeated = ShowScene(name: "Repeated", startFrame: 500, durationFrames: 100,
                                 shots: [.init(sourceID: 2, startFrame: 520, durationFrames: 20)])
        let earlier = ShowScene(name: "Earlier", startFrame: 0, durationFrames: 100,
                                shots: [.init(sourceID: 1, startFrame: 20, durationFrames: 20)])
        let navigation = model([first, repeated, earlier], whole: true)
        #expect(navigation.cuts == [20, 120, 220])
        let next = navigation.destination(.nextCut, frame: 520, selectedSceneID: first.id)
        #expect(next?.sceneID == repeated.id)
        #expect(next?.frame == 520)
        #expect(navigation.destination(.nextCut, frame: 520, selectedSceneID: repeated.id)?.sceneID == earlier.id)
        #expect(navigation.destination(.previousCut, frame: 20, selectedSceneID: earlier.id)?.sceneID == repeated.id)
    }
    @Test func emptyOrInvalidScenesDoNotCreateNavigationTargets() {
        let empty = ShowScene(name: "Empty", startFrame: 0, durationFrames: 0)
        let invalid = ShowScene(name: "Invalid", startFrame: -10, durationFrames: 100)
        #expect(model([empty]).destination(.nextFrame, frame: 0, selectedSceneID: empty.id) == nil)
        #expect(model([invalid]).destination(.nextCut, frame: 0, selectedSceneID: invalid.id) == nil)
        #expect(model([]).projection.duration == 0)
    }
    @Test func lastProjectTimecodeFrameIsAnInclusiveLimit() {
        let last = FrameRate.fps2997DF.framesPerDay - 1
        let song = ShowScene(name: "Midnight", startFrame: last - 5, durationFrames: 100,
                             shots: [.init(sourceID: 1, startFrame: last + 1, durationFrames: 5)])
        let navigation = TimelineNavigation(scenes: [song], selectedSceneID: song.id, wholeSetlist: false, maximumFrame: last)
        #expect(navigation.projection.duration == 6)
        #expect(navigation.destination(.nextFrame, frame: last, selectedSceneID: song.id) == nil)
        #expect(navigation.destination(.previousFrame, frame: last, selectedSceneID: song.id)?.frame == last - 1)
        #expect(navigation.cuts.isEmpty)
    }
    @Test func nearIntegerLimitDoesNotOverflow() {
        let song = ShowScene(name: "Limit", startFrame: Int64.max - 10, durationFrames: 100,
                             shots: [.init(sourceID: 1, startFrame: Int64.max - 3, durationFrames: 1)])
        let navigation = model([song])
        #expect(navigation.projection.duration == 10)
        #expect(navigation.destination(.nextFrame, frame: Int64.max - 2, selectedSceneID: song.id)?.frame == Int64.max - 1)
        #expect(navigation.destination(.nextFrame, frame: Int64.max - 1, selectedSceneID: song.id) == nil)
        #expect(navigation.destination(.nextCut, frame: Int64.max - 5, selectedSceneID: song.id)?.frame == Int64.max - 3)
    }
}
