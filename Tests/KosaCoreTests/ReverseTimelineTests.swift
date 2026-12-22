import Foundation
import Testing
@testable import KosaCore

@Suite("Armed continuous reverse transport")
struct ReverseTimelineTests {
    private let program = SwitcherRoute()
    private func fixture(routes: [SwitcherRoute] = [.init()]) -> ShowProject {
        let shots = routes.flatMap { route in
            [Shot(sourceID: 1, startFrame: 0, durationFrames: 100, route: route, macroIndex: 3),
             Shot(sourceID: 2, startFrame: 100, durationFrames: 100,
                  transition: route.kind == .program ? .mix : .cut, transitionFrames: 12, route: route, macroIndex: 7),
             Shot(sourceID: 3, startFrame: 200, durationFrames: 100,
                  transition: route.kind == .program ? .dip : .cut, transitionFrames: 15, route: route, macroIndex: 9)]
        }
        return ShowProject(sources: (1...3).map { .init(id: $0, inputID: UInt64($0), name: "CAM \($0)") },
                           scenes: [.init(name: "Song", startFrame: 0, durationFrames: 400, shots: shots)])
    }
    private func commands(_ intents: [OutputIntent]) -> [SwitcherCommand] { intents.map(\.command) }

    @Test func reverseKeepsARMAndCutsOnlyAtActiveShotChangesAcrossAllRoutes() {
        let routes: [SwitcherRoute] = [.init(), .init(kind: .preview), .init(index: 1), .init(kind: .preview, index: 1), .init(kind: .aux), .init(kind: .aux, index: 1)]
        let engine = TimelineEngine(project: fixture(routes: routes))
        _ = engine.arm(at: 250)
        let initial = engine.tick(frame: 249, direction: .reverse)
        #expect(initial.count == routes.count)
        #expect(routes.allSatisfy { commands(initial).contains(.source(inputID: 3, route: $0, transition: .cut, frames: 0)) })
        for frame: Int64 in stride(from: 248, through: 200, by: -1) { #expect(engine.tick(frame: frame, direction: .reverse).isEmpty) }
        let boundary = engine.tick(frame: 199, direction: .reverse)
        #expect(boundary.count == routes.count)
        #expect(routes.allSatisfy { commands(boundary).contains(.source(inputID: 2, route: $0, transition: .cut, frames: 0)) })
        for frame: Int64 in stride(from: 198, through: 100, by: -1) { #expect(engine.tick(frame: frame, direction: .reverse).isEmpty) }
        let earliest = commands(engine.tick(frame: 99, direction: .reverse))
        #expect(earliest.count == routes.count && routes.allSatisfy { earliest.contains(.source(inputID: 1, route: $0, transition: .cut, frames: 0)) })
        #expect(engine.state == .armed && engine.currentFrame == 99)
    }

    @Test func reverseArmAndResumeChaseWithCutWithoutBoundaryMacros() {
        let engine = TimelineEngine(project: fixture())
        #expect(commands(engine.arm(at: 100, direction: .reverse)) == [.source(inputID: 2, route: program, transition: .cut, frames: 0)])
        engine.pause(reason: "Operator")
        #expect(commands(engine.resume(at: 100, direction: .reverse)) == [.source(inputID: 2, route: program, transition: .cut, frames: 0)])
        #expect(engine.state == .armed && engine.playbackDirection == .reverse)
        #expect(engine.tick(frame: 100, direction: .reverse).isEmpty)
    }

    @Test func directionChangesNeverResumeOperatorPauseOrArmDisarmedAutomation() {
        let engine = TimelineEngine(project: fixture())
        #expect(engine.tick(frame: 150, direction: .reverse).isEmpty)
        #expect(engine.state == .disarmed)
        _ = engine.arm(at: 150)
        engine.pause(reason: "Operator takeover")
        let steps: [(Int64, TimelinePlaybackDirection)] = [(149, .reverse), (148, .reverse), (149, .forward), (99, .reverse)]
        for (frame, direction) in steps {
            #expect(engine.tick(frame: frame, direction: direction).isEmpty)
            #expect(engine.state == .paused(reason: "Operator takeover"))
        }
    }

    @Test func returningForwardChasesOnceThenRestoresMixAndMacrosOnNextBoundary() {
        let engine = TimelineEngine(project: fixture())
        _ = engine.arm(at: 250)
        _ = engine.tick(frame: 249, direction: .reverse)
        _ = engine.tick(frame: 99, direction: .reverse)
        #expect(commands(engine.tick(frame: 99, direction: .forward)) == [.source(inputID: 1, route: program, transition: .cut, frames: 0)])
        #expect(engine.tick(frame: 99).isEmpty)
        let forward = engine.tick(frame: 100)
        #expect(commands(forward) == [.source(inputID: 2, route: program, transition: .mix, frames: 12), .macro(index: 7)])
        #expect(engine.tick(frame: 100).isEmpty)
        _ = engine.tick(frame: 99, direction: .reverse)
        _ = engine.tick(frame: 99, direction: .forward)
        #expect(commands(engine.tick(frame: 100)) == commands(forward))
        #expect(commands(engine.tick(frame: 200)) == [.source(inputID: 3, route: program, transition: .dip, frames: 15), .macro(index: 9)])
    }

    @Test func reverseGapsRespectHoldOrBlackAndBlackIsIssuedOnlyOnce() {
        for black in [false, true] {
            var show = fixture()
            show.scenes[0].shots = [.init(sourceID: 1, startFrame: 0, durationFrames: 50), .init(sourceID: 2, startFrame: 100, durationFrames: 50)]
            if black { show.settings.gap = .black }
            let engine = TimelineEngine(project: show)
            _ = engine.arm(at: 120, direction: .reverse)
            let gap = commands(engine.tick(frame: 99, direction: .reverse))
            #expect(gap == (black ? [.source(inputID: 0, route: program, transition: .cut, frames: 0)] : []))
            #expect(engine.tick(frame: 98, direction: .reverse).isEmpty)
            #expect(commands(engine.tick(frame: 49, direction: .reverse)) == [.source(inputID: 1, route: program, transition: .cut, frames: 0)])
            #expect(engine.state == .armed)
        }
    }

    @Test func reverseManualNextCueWaitsForPreviousBoundaryAndRemainsRouteLocal() {
        let aux = SwitcherRoute(kind: .aux)
        var show = fixture()
        show.settings.takeover = .nextCue
        show.scenes[0].shots.append(contentsOf: [.init(sourceID: 1, startFrame: 0, durationFrames: 110, route: aux), .init(sourceID: 2, startFrame: 110, durationFrames: 190, route: aux)])
        let engine = TimelineEngine(project: show)
        _ = engine.arm(at: 120, direction: .reverse)
        engine.manualTakeover(at: 120, route: program)
        #expect(engine.tick(frame: 119, direction: .reverse).isEmpty)
        #expect(commands(engine.tick(frame: 109, direction: .reverse)) == [.source(inputID: 1, route: aux, transition: .cut, frames: 0)])
        #expect(engine.tick(frame: 100, direction: .reverse).isEmpty)
        #expect(commands(engine.tick(frame: 99, direction: .reverse)) == [.source(inputID: 1, route: program, transition: .cut, frames: 0)])
        #expect(engine.state == .armed)
    }

    @Test func reverseDiscontinuitiesStillUseExplicitSeekPolicy() {
        for chase in [false, true] {
            var show = fixture(); if chase { show.settings.seek = .chase }
            let engine = TimelineEngine(project: show)
            _ = engine.arm(at: 150, direction: .reverse)
            let discontinuity = commands(engine.tick(frame: 0, discontinuity: true, direction: .reverse))
            if chase {
                #expect(discontinuity == [.source(inputID: 1, route: program, transition: .cut, frames: 0)])
                #expect(engine.state == .armed)
            } else {
                #expect(discontinuity.isEmpty)
                if case .paused = engine.state {} else { Issue.record("Explicit reverse seek did not pause") }
            }
        }
    }

    @Test func reverseCrossesSongAndOffsetBoundariesWithoutSeekPause() {
        var show = fixture()
        show.scenes = [.init(name: "A", startFrame: 0, durationFrames: 100, shots: [.init(sourceID: 1, startFrame: 0, durationFrames: 100)]),
                       .init(name: "B", startFrame: 100, durationFrames: 100, shots: [.init(sourceID: 2, startFrame: 100, durationFrames: 100)])]
        show.settings.offsetFrames = 10
        let engine = TimelineEngine(project: show)
        _ = engine.arm(at: 140, direction: .reverse)
        #expect(engine.tick(frame: 90, direction: .reverse).isEmpty)
        #expect(commands(engine.tick(frame: 89, direction: .reverse)) == [.source(inputID: 1, route: program, transition: .cut, frames: 0)])
        #expect(engine.state == .armed)
    }

    @Test func laneCacheRebuildsAfterTimingMappingAndSelectedSongChanges() {
        var show = fixture()
        let engine = TimelineEngine(project: show)
        _ = engine.arm(at: 110, direction: .reverse)
        show.scenes[0].shots[0].durationFrames = 120
        show.scenes[0].shots[1].startFrame = 120; show.scenes[0].shots[1].durationFrames = 80
        engine.update(project: show)
        #expect(commands(engine.tick(frame: 109, direction: .reverse)) == [.source(inputID: 1, route: program, transition: .cut, frames: 0)])
        show.sources[0].inputID = 11
        engine.update(project: show)
        #expect(commands(engine.tick(frame: 108, direction: .reverse)) == [.source(inputID: 11, route: program, transition: .cut, frames: 0)])
        show.settings.autoScene = false
        show.scenes.append(.init(name: "B", startFrame: 400, durationFrames: 100, shots: [.init(sourceID: 3, startFrame: 400, durationFrames: 100)]))
        engine.update(project: show); engine.selectedSceneID = show.scenes[1].id
        #expect(commands(engine.tick(frame: 450, direction: .reverse)) == [.source(inputID: 3, route: program, transition: .cut, frames: 0)])
        #expect(engine.state == .armed)
    }

    @Test func reverseInvalidatesFutureCameraChoicesAndForwardCanChooseAgain() {
        var show = fixture(); show.scenes[0].shots[1].alternativeSourceID = 3
        let engine = TimelineEngine(project: show), id = show.scenes[0].shots[1].id
        _ = engine.arm(at: 75)
        #expect(engine.setCameraChoice(sourceID: 3, forShotID: id))
        let revision = engine.cameraChoiceRevision
        _ = engine.tick(frame: 74, direction: .reverse)
        #expect(engine.cameraChoiceRevision != revision && engine.choiceSourceID(forShotID: id) == nil)
        #expect(!engine.setCameraChoice(sourceID: 3, forShotID: id))
        _ = engine.tick(frame: 74, direction: .forward)
        #expect(engine.setCameraChoice(sourceID: 3, forShotID: id))
        #expect(commands(engine.tick(frame: 100)).first == .source(inputID: 3, route: program, transition: .mix, frames: 12))
    }

    @Test func reverseGapCacheReturnsToTheSameShotAndMetadataEditsAvoidExtraCuts() {
        var show = fixture(); show.settings.gap = .black
        let engine = TimelineEngine(project: show)
        _ = engine.arm(at: 299, direction: .reverse)
        #expect(commands(engine.tick(frame: 300, direction: .reverse)) == [.source(inputID: 0, route: program, transition: .cut, frames: 0)])
        #expect(commands(engine.tick(frame: 299, direction: .reverse)) == [.source(inputID: 3, route: program, transition: .cut, frames: 0)])
        show.scenes[0].shots[2].notes = "New notes"; show.scenes[0].name = "Renamed"
        engine.update(project: show)
        #expect(engine.tick(frame: 298, direction: .reverse).isEmpty)
        #expect(engine.state == .armed)
    }

    @Test func reverseBeforeFirstAndAfterLastCuePreservesBlackGapBoundaries() {
        var show = fixture(); show.settings.gap = .black
        show.scenes[0].shots = [.init(sourceID: 1, startFrame: 50, durationFrames: 50), .init(sourceID: 2, startFrame: 150, durationFrames: 50)]
        let engine = TimelineEngine(project: show)
        #expect(commands(engine.arm(at: 250, direction: .reverse)) == [.source(inputID: 0, route: program, transition: .cut, frames: 0)])
        #expect(engine.tick(frame: 200, direction: .reverse).isEmpty)
        #expect(commands(engine.tick(frame: 199, direction: .reverse)) == [.source(inputID: 2, route: program, transition: .cut, frames: 0)])
        #expect(commands(engine.tick(frame: 149, direction: .reverse)) == [.source(inputID: 0, route: program, transition: .cut, frames: 0)])
        #expect(engine.tick(frame: 100, direction: .reverse).isEmpty)
        #expect(commands(engine.tick(frame: 99, direction: .reverse)) == [.source(inputID: 1, route: program, transition: .cut, frames: 0)])
        #expect(engine.tick(frame: 50, direction: .reverse).isEmpty)
        #expect(commands(engine.tick(frame: 49, direction: .reverse)) == [.source(inputID: 0, route: program, transition: .cut, frames: 0)])
        #expect(engine.tick(frame: 0, direction: .reverse).isEmpty && engine.state == .armed)
    }

    @Test func reverseCrossesTheAdjustedMidnightWithoutTreatingItAsASeek() {
        var show = fixture(); let day = show.frameRate.framesPerDay
        show.settings.offsetFrames = -25
        show.scenes = [.init(name: "Start", startFrame: 0, durationFrames: 100, shots: [.init(sourceID: 1, startFrame: 0, durationFrames: 100)]),
                       .init(name: "End", startFrame: day - 100, durationFrames: 100, shots: [.init(sourceID: 2, startFrame: day - 100, durationFrames: 100)])]
        let engine = TimelineEngine(project: show)
        _ = engine.arm(at: 30, direction: .reverse)
        #expect(engine.tick(frame: 25, direction: .reverse).isEmpty)
        #expect(commands(engine.tick(frame: 24, direction: .reverse)) == [.source(inputID: 2, route: program, transition: .cut, frames: 0)])
        #expect(engine.tick(frame: 23, direction: .reverse).isEmpty)
        #expect(engine.state == .armed)
    }

    @Test func reverseManualNextCueAlsoResumesAcrossTheAdjustedMidnight() {
        var show = fixture(); let day = show.frameRate.framesPerDay
        show.settings.offsetFrames = -25; show.settings.takeover = .nextCue
        show.scenes = [.init(name: "Start", startFrame: 0, durationFrames: 100, shots: [.init(sourceID: 1, startFrame: 0, durationFrames: 100)]),
                       .init(name: "End", startFrame: day - 100, durationFrames: 100, shots: [.init(sourceID: 2, startFrame: day - 100, durationFrames: 100)])]
        let engine = TimelineEngine(project: show)
        _ = engine.arm(at: 30, direction: .reverse)
        engine.manualTakeover(at: 30, route: program)
        #expect(engine.tick(frame: 25, direction: .reverse).isEmpty)
        #expect(commands(engine.tick(frame: 24, direction: .reverse)) == [.source(inputID: 2, route: program, transition: .cut, frames: 0)])
        #expect(engine.tick(frame: 23, direction: .reverse).isEmpty)
        #expect(engine.state == .armed)
    }

    @Test func reverseManualNextCueFromAGapWaitsUntilTheFirstActiveShot() {
        var show = fixture(); show.settings.takeover = .nextCue; show.settings.gap = .black
        show.scenes[0].shots = [.init(sourceID: 1, startFrame: 0, durationFrames: 50), .init(sourceID: 2, startFrame: 100, durationFrames: 50)]
        let engine = TimelineEngine(project: show)
        _ = engine.arm(at: 80)
        engine.manualTakeover(at: 80, route: program)
        #expect(engine.tick(frame: 79, direction: .reverse).isEmpty)
        #expect(engine.tick(frame: 78, direction: .reverse).isEmpty)
        #expect(engine.tick(frame: 50, direction: .reverse).isEmpty)
        #expect(commands(engine.tick(frame: 49, direction: .reverse)) == [.source(inputID: 1, route: program, transition: .cut, frames: 0)])
        #expect(engine.state == .armed)
    }

    @Test func changingDirectionDuringManualNextCueDoesNotOverrideTheOperator() {
        var show = fixture(); show.settings.takeover = .nextCue
        let engine = TimelineEngine(project: show)
        _ = engine.arm(at: 150)
        engine.manualTakeover(at: 150, route: program)
        #expect(engine.tick(frame: 149, direction: .reverse).isEmpty)
        #expect(engine.tick(frame: 150, direction: .forward).isEmpty)
        #expect(engine.tick(frame: 151, direction: .forward).isEmpty)
        #expect(engine.tick(frame: 149, direction: .reverse).isEmpty)
        #expect(commands(engine.tick(frame: 99, direction: .reverse)) == [.source(inputID: 1, route: program, transition: .cut, frames: 0)])
        #expect(engine.state == .armed)
    }

    @Test func fortyThousandCueShowCachesLaneSearchesAcrossTenThousandReverseTicks() {
        let routes = (0..<8).map { SwitcherRoute(kind: .aux, index: $0) }
        let shots = routes.flatMap { route in
            (0..<5000).map { index in Shot(sourceID: index % 3 + 1, startFrame: Int64(index * 100), durationFrames: 100, route: route) }
        }
        let show = ShowProject(sources: (1...3).map { .init(id: $0, inputID: UInt64($0), name: "CAM \($0)") },
                               scenes: [.init(name: "Large", startFrame: 0, durationFrames: 500_000, shots: shots)])
        let engine = TimelineEngine(project: show)
        #expect(engine.arm(at: 499_999, direction: .reverse).count == routes.count)
#if DEBUG
        let searches = engine.laneBinarySearchCount, hits = engine.laneCacheHitCount
#endif
        let started = ProcessInfo.processInfo.systemUptime
        var emitted = 0
        for frame: Int64 in stride(from: 499_999, through: 490_000, by: -1) { emitted += engine.tick(frame: frame, direction: .reverse).count }
        let elapsed = ProcessInfo.processInfo.systemUptime - started
        #expect(emitted == 99 * routes.count && engine.state == .armed)
#if DEBUG
        let newSearches = engine.laneBinarySearchCount - searches
        let newHits = engine.laneCacheHitCount - hits
        #expect(newSearches == 99 * UInt64(routes.count))
        #expect(newSearches + newHits == 9_999 * UInt64(routes.count))
        print("Reverse lane cache: 40,000 cues / 10,000 ticks / \(routes.count) routes in \(String(format: "%.4f", elapsed)) s; \(newSearches) binary searches, \(newHits) cache hits; naive binary search: \(9_999 * routes.count)")
#else
        print("Reverse lane cache: 40,000 cues / 10,000 ticks in \(String(format: "%.4f", elapsed)) s")
#endif
    }
}
