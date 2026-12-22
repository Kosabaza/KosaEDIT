import Foundation
import Testing
@testable import KosaCore

final class TimecodeTests {
    @Test func testNonDropFrameRoundTripsAndMidnight() throws {
        for rate in FrameRate.allCases {
            for frame in [Int64(0), 1, 2, 59, 1_797, 1_798, 1_799, 1_800, 17_981, 17_982, 107_891, rate.framesPerDay - 1] {
                expectEqual(try Timecode.parse(Timecode.format(frame, rate: rate), rate: rate), frame, "\(rate): \(frame)")
            }
            expectEqual(Timecode.format(rate.framesPerDay, rate: rate), rate.dropFrame ? "00:00:00;00" : "00:00:00:00")
            expectEqual(Timecode.advancing(rate.framesPerDay - 1, by: 1, rate: rate), 0)
            expectEqual(Timecode.normalized(-1, rate: rate), rate.framesPerDay - 1)
        }
    }
    @Test func testDropFrameBoundariesThroughoutDay() throws {
        let rate = FrameRate.fps2997DF
        expectEqual(try Timecode.parse("00:01:00;02", rate: rate), 1_800)
        expectEqual(try Timecode.parse("00:10:00;00", rate: rate), 17_982)
        expectEqual(try Timecode.parse("01:00:00;00", rate: rate), 107_892)
        expectEqual(Timecode.format(1_799, rate: rate), "00:00:59;29")
        expectEqual(Timecode.format(1_800, rate: rate), "00:01:00;02")
        for minute in 0..<1440 {
            let frame = Int64(minute * 1800 - 2 * (minute - minute / 10))
            for delta in -3...3 where frame + Int64(delta) >= 0 {
                let candidate = frame + Int64(delta)
                expectEqual(try Timecode.parse(Timecode.format(candidate, rate: rate), rate: rate), candidate)
            }
        }
    }
    @Test func testRejectsInvalidAndSkippedLabels() {
        for label in ["00:01:00;00", "00:01:00;01", "00:11:00;00"] { expectThrows(try Timecode.parse(label, rate: .fps2997DF)) }
        for label in ["24:00:00:00", "00:60:00:00", "00:00:60:00", "00:00:00:25", "1:00:00:00", "01::02:03:04", "00;00:00:00", "00:00:00;00", "abcd"] { expectThrows(try Timecode.parse(label, rate: .fps25)) }
        expectNoThrow(try Timecode.parse("00:10:00;00", rate: .fps2997DF))
    }
    @Test func testActualRateIsSeparateFromLabelCount() {
        expectEqual(FrameRate.fps2997.frameDurationNumerator, 1001)
        expectEqual(FrameRate.fps2997.frameDurationDenominator, 30_000)
        expectEqual(FrameRate.fps2997.framesPerDay, 2_592_000)
        expectEqual(FrameRate.fps2997DF.framesPerDay, 2_589_408)
    }
}

final class TimelineEngineTests {
    private func project(_ shots: [Shot], settings: AutomationSettings = .init()) -> ShowProject {
        .init(sources: [1, 2, 3].map { .init(id: $0, inputID: UInt64($0), name: "CAM \($0)") }, scenes: [.init(name: "Scene", startFrame: 0, durationFrames: 200, shots: shots)], settings: settings)
    }
    private func input(_ output: OutputIntent) -> UInt64? { if case .source(let id, _, _, _) = output.command { return id }; return nil }
    @Test func testDisarmedNeverDispatchesAndArmChasesCurrentShot() {
        let shot = Shot(sourceID: 1, startFrame: 10, durationFrames: 30)
        let engine = TimelineEngine(project: project([shot]))
        expectTrue(engine.tick(frame: 20).isEmpty)
        let output = engine.arm(at: 20)
        expectEqual(output.map(\.shotID), [shot.id])
        expectTrue(engine.tick(frame: 21).isEmpty)
        expectTrue(engine.tick(frame: 21).isEmpty)
        expectEqual(engine.arm(at: 21).count, 1)
        engine.disarm()
        expectTrue(engine.tick(frame: 22).isEmpty)
    }
    @Test func testFrameJumpNeverReplaysExpiredCues() {
        let engine = TimelineEngine(project: project([.init(sourceID: 1, startFrame: 0, durationFrames: 10), .init(sourceID: 2, startFrame: 10, durationFrames: 10), .init(sourceID: 3, startFrame: 20, durationFrames: 50)]))
        expectEqual(engine.arm(at: 0).compactMap(input), [1])
        expectEqual(engine.tick(frame: 35).compactMap(input), [3])
    }
    @Test func testIndependentProgramPreviewAndAuxRoutes() {
        let routes = [SwitcherRoute(), .init(kind: .program, index: 1), .init(kind: .preview, index: 0), .init(kind: .aux, index: 3)]
        let shots = routes.enumerated().map { Shot(sourceID: $0.offset % 3 + 1, startFrame: 0, durationFrames: 40, route: $0.element) }
        let engine = TimelineEngine(project: project(shots))
        let outputs = engine.arm(at: 0)
        expectEqual(outputs.count, 4)
        expectEqual(Set(outputs.compactMap { if case .source(_, let route, _, _) = $0.command { return route }; return nil }), Set(routes))
        expectTrue(engine.tick(frame: 1).isEmpty)
    }
    @Test func testGapHoldOrSingleBlackIntent() {
        let shot = Shot(sourceID: 1, startFrame: 0, durationFrames: 10)
        let hold = TimelineEngine(project: project([shot]))
        _ = hold.arm(at: 0)
        expectTrue(hold.tick(frame: 10).isEmpty)
        var settings = AutomationSettings(); settings.gap = .black
        let black = TimelineEngine(project: project([shot], settings: settings))
        _ = black.arm(at: 0)
        expectEqual(black.tick(frame: 10).compactMap(input), [0])
        expectTrue(black.tick(frame: 11).isEmpty)
        expectTrue(black.tick(frame: 100).isEmpty)
    }
    @Test func testSeekRequiresOperatorOrChasesDestination() {
        let shots = [Shot(sourceID: 1, startFrame: 0, durationFrames: 20), .init(sourceID: 2, startFrame: 20, durationFrames: 20)]
        let engine = TimelineEngine(project: project(shots))
        _ = engine.arm(at: 0)
        expectTrue(engine.tick(frame: 25, discontinuity: true).isEmpty)
        guard case .paused = engine.state else { return recordFailure("A seek must pause automation") }
        expectTrue(engine.tick(frame: 26).isEmpty)
        expectEqual(engine.resume(at: 26).compactMap(input), [2])
        var settings = AutomationSettings(); settings.seek = .chase
        let chase = TimelineEngine(project: project(shots, settings: settings))
        _ = chase.arm(at: 25)
        expectEqual(chase.tick(frame: 2).compactMap(input), [1])
    }
    @Test func testManualPauseAndResumeAtNextCue() {
        let shots = [Shot(sourceID: 1, startFrame: 0, durationFrames: 20), .init(sourceID: 2, startFrame: 20, durationFrames: 20)]
        let pause = TimelineEngine(project: project(shots))
        _ = pause.arm(at: 0); pause.manualTakeover(at: 5)
        expectTrue(pause.tick(frame: 20).isEmpty)
        guard case .paused = pause.state else { return recordFailure("Manual takeover must pause") }
        var settings = AutomationSettings(); settings.takeover = .nextCue
        let next = TimelineEngine(project: project(shots, settings: settings))
        _ = next.arm(at: 0); next.manualTakeover(at: 5)
        expectTrue(next.tick(frame: 10).isEmpty)
        expectEqual(next.tick(frame: 20).compactMap(input), [2])
    }
    @Test func testManualTakeoverCanApplyToOneRoute() {
        var settings = AutomationSettings(); settings.takeover = .nextCue
        let aux = SwitcherRoute(kind: .aux, index: 0)
        let engine = TimelineEngine(project: project([.init(sourceID: 1, startFrame: 0, durationFrames: 30), .init(sourceID: 2, startFrame: 30, durationFrames: 30), .init(sourceID: 1, startFrame: 0, durationFrames: 10, route: aux), .init(sourceID: 3, startFrame: 10, durationFrames: 20, route: aux)], settings: settings))
        _ = engine.arm(at: 0); engine.manualTakeover(at: 5, route: .init())
        expectEqual(engine.tick(frame: 10).compactMap(input), [3])
        expectEqual(engine.tick(frame: 30).compactMap(input), [2])
    }
    @Test func testOffsetAndNaturalMidnightRollover() {
        var settings = AutomationSettings(); settings.offsetFrames = 2
        let engine = TimelineEngine(project: project([.init(sourceID: 1, startFrame: 0, durationFrames: 10), .init(sourceID: 2, startFrame: 10, durationFrames: 10)], settings: settings))
        _ = engine.arm(at: 0)
        expectEqual(engine.tick(frame: 8).compactMap(input), [2])
        let day = FrameRate.fps25.framesPerDay
        let show = ShowProject(sources: [.init(id: 1, inputID: 1, name: "CAM 1"), .init(id: 2, inputID: 2, name: "CAM 2")], scenes: [.init(name: "Late", startFrame: day - 10, durationFrames: 10, shots: [.init(sourceID: 1, startFrame: day - 10, durationFrames: 10)]), .init(name: "Early", startFrame: 0, durationFrames: 20, shots: [.init(sourceID: 2, startFrame: 0, durationFrames: 20)])])
        let midnight = TimelineEngine(project: show)
        _ = midnight.arm(at: day - 5)
        expectEqual(midnight.tick(frame: 0).compactMap(input), [2])
        expectEqual(midnight.state, .armed)
    }
    @Test func testManualSceneSelectionWithOverlappingSceneTimecodes() {
        var settings = AutomationSettings(); settings.autoScene = false
        let first = ShowScene(name: "Song 1", startFrame: 0, durationFrames: 20, shots: [.init(sourceID: 1, startFrame: 0, durationFrames: 20)])
        let second = ShowScene(name: "Song 2", startFrame: 0, durationFrames: 20, shots: [.init(sourceID: 2, startFrame: 0, durationFrames: 20)])
        var show = project([], settings: settings); show.scenes = [first, second]
        expectFalse(ProjectIO.validate(show).contains { $0.severity == .error })
        let engine = TimelineEngine(project: show); engine.selectedSceneID = second.id
        expectEqual(engine.arm(at: 5).compactMap(input), [2])
        show.settings.autoScene = true
        expectTrue(ProjectIO.validate(show).contains { $0.message.contains("Overlapping") })
    }
    @Test func testInvalidLiveEditPausesAndResumeCannotBypassValidation() {
        var show = project([.init(sourceID: 1, startFrame: 0, durationFrames: 20)])
        let engine = TimelineEngine(project: show)
        _ = engine.arm(at: 0)
        show.scenes[0].shots.append(.init(sourceID: 2, startFrame: 10, durationFrames: 20))
        engine.update(project: show)
        guard case .paused = engine.state else { return recordFailure("An ambiguous live edit must pause outputs") }
        expectTrue(engine.tick(frame: 10).isEmpty)
        expectTrue(engine.resume(at: 10).isEmpty)
        guard case .paused = engine.state else { return recordFailure("Resume must not bypass validation") }
    }
    @Test func testMacroRunsOnceOnlyAtActualShotBoundary() {
        let first = Shot(sourceID: 1, startFrame: 0, durationFrames: 20)
        let withMacro = Shot(sourceID: 2, startFrame: 20, durationFrames: 20, macroIndex: 7)
        let engine = TimelineEngine(project: project([first, withMacro]))
        expectEqual(engine.arm(at: 25).count, 1)
        expectTrue(engine.tick(frame: 26).isEmpty)
        _ = engine.arm(at: 0)
        let boundary = engine.tick(frame: 20)
        expectEqual(boundary.map(\.command), [.source(inputID: 2, route: .init(), transition: .cut, frames: 25), .macro(index: 7)])
        expectTrue(engine.tick(frame: 20).isEmpty)
        expectTrue(engine.tick(frame: 21).isEmpty)
    }
}

final class ClockFollowerTests {
    @Test func testDropoutContinuesFromLastLTCAndRelockAsksOperator() {
        let clock = ClockFollower(rate: .fps25)
        expectEqual(clock.poll(now: 0).mode, .idle)
        _ = clock.receive(frame: 100, now: 0)
        expectEqual(clock.poll(now: 0.2).frame, 105)
        expectEqual(clock.poll(now: 0.4).mode, .holdover)
        let returned = clock.receive(frame: 200, now: 1)
        expectEqual(returned.mode, .relockPending)
        expectEqual(returned.frame, 125)
        expectEqual(clock.acceptLTC(now: 1).frame, 200)
        expectEqual(clock.mode, .ltc)
    }
    @Test func testAutomaticRelockReportsJumpAndInternalPolicyDoesNotChase() {
        var settings = AutomationSettings(); settings.relock = .automatic
        let auto = ClockFollower(rate: .fps25, settings: settings)
        _ = auto.receive(frame: 100, now: 0)
        let reading = auto.receive(frame: 500, now: 1)
        expectEqual(reading.frame, 500); expectEqual(reading.mode, .ltc); expectTrue(reading.discontinuity)
        settings.relock = .internalClock
        let internalClock = ClockFollower(rate: .fps25, settings: settings)
        _ = internalClock.receive(frame: 100, now: 0)
        expectEqual(internalClock.receive(frame: 500, now: 1).frame, 125)
        expectEqual(internalClock.poll(now: 2).frame, 150)
    }
    @Test func testHoldoverLimitFreezesAndDayRollsOver() {
        var settings = AutomationSettings(); settings.ltcTimeoutSeconds = 0.25; settings.holdoverLimitSeconds = 0.5
        let clock = ClockFollower(rate: .fps25, settings: settings)
        _ = clock.receive(frame: 100, now: 0)
        expectEqual(clock.poll(now: 1), .init(frame: 118, mode: .stopped))
        expectEqual(clock.poll(now: 2), .init(frame: 118, mode: .stopped))
        let rollover = ClockFollower(rate: .fps25)
        _ = rollover.receive(frame: FrameRate.fps25.framesPerDay - 1, now: 0)
        expectEqual(rollover.poll(now: 0.08).frame, 1)
    }
    @Test func testExpiredHoldoverStaysFrozenUntilExplicitLTCResume() {
        var settings = AutomationSettings(); settings.ltcTimeoutSeconds = 0.25; settings.holdoverLimitSeconds = 0.5; settings.relock = .ask
        let clock = ClockFollower(rate: .fps25, settings: settings)
        _ = clock.receive(frame: 100, now: 0)
        expectEqual(clock.poll(now: 1), .init(frame: 118, mode: .stopped))
        expectEqual(clock.receive(frame: 500, now: 1.1), .init(frame: 118, mode: .relockPending))
        _ = clock.receive(frame: 501, now: 1.14)
        expectEqual(clock.poll(now: 1.2), .init(frame: 118, mode: .relockPending))
        expectEqual(clock.acceptLTC(now: 1.2), .init(frame: 502, mode: .ltc))
    }
    @Test func testSecondDropoutAfterStoppedResumeUsesFreshHoldoverLimit() {
        var settings = AutomationSettings(); settings.ltcTimeoutSeconds = 0.25; settings.holdoverLimitSeconds = 0.5; settings.relock = .ask
        let clock = ClockFollower(rate: .fps25, settings: settings)
        _ = clock.receive(frame: 100, now: 0)
        _ = clock.poll(now: 1)
        _ = clock.receive(frame: 200, now: 2)
        expectEqual(clock.acceptLTC(now: 2), .init(frame: 200, mode: .ltc))
        expectEqual(clock.poll(now: 2.42), .init(frame: 210, mode: .holdover))
        expectEqual(clock.poll(now: 3), .init(frame: 218, mode: .stopped))
        clock.reset()
        expectEqual(clock.poll(now: 4), .init(frame: 0, mode: .idle))
    }
}

final class ProjectIOTests {
    private func project() -> ShowProject {
        .init(sources: [.init(id: 1, inputID: 1, name: "Camera \"one\""), .init(id: 2, inputID: 2, name: "CAM 2")], scenes: [.init(name: "Song", startFrame: 0, durationFrames: 100, shots: [.init(sourceID: 1, startFrame: 0, durationFrames: 50, title: "Intro, wide", notes: "First line\nZażółć \"gęślą\""), .init(sourceID: 2, startFrame: 50, durationFrames: 50, transition: .mix, transitionFrames: 12, title: "Verse")])])
    }
    @Test func testJSONAtomicRoundTripAndFutureSchemaRejected() throws {
        let show = project()
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString + ".kosa")
        defer { try? FileManager.default.removeItem(at: url) }
        try ProjectIO.save(show, to: url)
        expectEqual(try ProjectIO.load(from: url), show)
        var future = show; future.schemaVersion = 999
        try JSONEncoder().encode(future).write(to: url, options: .atomic)
        expectThrows(try ProjectIO.load(from: url))
    }
    @Test func testCSVQuotedNewlineRoundTripAndRoutePreservation() throws {
        var show = project()
        show.scenes[0].shots[1].route = .init(kind: .aux, index: 3)
        show.scenes[0].shots[1].transition = .cut
        show.scenes[0].shots[1].enabled = false
        let csv = ProjectIO.exportCSV(scene: show.scenes[0], project: show)
        let imported = try ProjectIO.importCSV(csv, into: show, sceneID: show.scenes[0].id)
        let withBOM = try ProjectIO.importCSV("\u{FEFF}" + csv, into: show, sceneID: show.scenes[0].id)
        expectEqual(withBOM.scenes[0].shots.map(\.notes), show.scenes[0].shots.map(\.notes))
        expectEqual(imported.scenes[0].shots.map(\.notes), show.scenes[0].shots.map(\.notes))
        expectEqual(imported.scenes[0].shots.map(\.title), show.scenes[0].shots.map(\.title))
        expectEqual(imported.scenes[0].shots.map(\.route), show.scenes[0].shots.map(\.route))
        expectEqual(imported.scenes[0].shots.map(\.enabled), [true, false])
        expectThrows(try ProjectIO.importCSV(csv + "\"unclosed", into: show, sceneID: show.scenes[0].id))
    }
    @Test func testCSVRejectsFrameRateAndInputMappingMismatch() throws {
        let show = project()
        let csv = ProjectIO.exportCSV(scene: show.scenes[0], project: show)
        var different = show; different.frameRate = .fps30
        expectThrows(try ProjectIO.importCSV(csv, into: different, sceneID: show.scenes[0].id))
        different = show; different.sources[0].inputID = 99
        expectThrows(try ProjectIO.importCSV(csv, into: different, sceneID: show.scenes[0].id))
    }
    @Test func testCSVMacroRoundTripAndLegacyColumnOmission() throws {
        var show = project(); show.scenes[0].shots[1].macroIndex = 3
        let csv = ProjectIO.exportCSV(scene: show.scenes[0], project: show)
        expectEqual(try ProjectIO.importCSV(csv, into: show, sceneID: show.scenes[0].id).scenes[0].shots.map(\.macroIndex), [nil, 3])
        let legacy = "source_id,start_tc,duration_frames,transition,transition_frames,route,index,title,notes,enabled\r\n1,00:00:00:00,50,CUT,0,Program,1,Intro,Note,true\r\n"
        expectEqual(try ProjectIO.importCSV(legacy, into: show, sceneID: show.scenes[0].id).scenes[0].shots[0].macroIndex, nil)
        expectThrows(try ProjectIO.exportEDL(scene: show.scenes[0], project: show))
    }
    @Test func testValidationDetectsOverlapUnmappedSourceAndArithmeticOverflow() {
        var show = project()
        show.scenes[0].shots[1].startFrame = 25
        expectTrue(ProjectIO.validate(show).contains { $0.message.contains("Overlapping") })
        show.scenes[0].shots[1].sourceID = 999
        expectTrue(ProjectIO.validate(show).contains { $0.message.contains("unmapped") })
        show.scenes[0].startFrame = Int64.max; show.scenes[0].durationFrames = Int64.max
        show.scenes[0].shots[1].startFrame = Int64.max; show.scenes[0].shots[1].durationFrames = Int64.max
        expectFalse(ProjectIO.validate(show).isEmpty)
        expectTrue(TimelineEngine(project: show).arm(at: 0).count <= 1)
    }
    @Test func testEDLCutMixRoundTripAndUnsupportedRoutesRejected() throws {
        let show = project()
        let edl = try ProjectIO.exportEDL(scene: show.scenes[0], project: show)
        let imported = try ProjectIO.importEDL(edl, into: show, sceneID: show.scenes[0].id)
        expectEqual(imported.scenes[0].shots.map(\.sourceID), [1, 2])
        expectEqual(imported.scenes[0].shots.map(\.startFrame), [0, 50])
        expectEqual(imported.scenes[0].shots.map(\.durationFrames), [50, 50])
        expectEqual(imported.scenes[0].shots.map(\.transition), [.cut, .mix])
        expectEqual(imported.scenes[0].shots[1].transitionFrames, 12)
        expectEqual(imported.scenes[0].shots[0].title, "Intro, wide")
        var unsupported = show; unsupported.scenes[0].shots[0].route = .init(kind: .program, index: 1)
        expectThrows(try ProjectIO.exportEDL(scene: unsupported.scenes[0], project: unsupported))
        unsupported = show; unsupported.scenes[0].shots[1].transition = .wipe
        expectThrows(try ProjectIO.exportEDL(scene: unsupported.scenes[0], project: unsupported))
    }
    @Test func testExternalEDLRequiresExplicitReelMappingAndRejectsUnsupported() throws {
        let show = project()
        let edl = "TITLE: External\nFCM: NON-DROP FRAME\n001 AX V C 00:00:00:00 00:00:02:00 00:00:00:00 00:00:02:00\n"
        expectThrows(try ProjectIO.importEDL(edl, into: show, sceneID: show.scenes[0].id))
        expectEqual(try ProjectIO.importEDL(edl, into: show, sceneID: show.scenes[0].id, reelMap: ["AX": 1]).scenes[0].shots[0].durationFrames, 50)
        expectThrows(try ProjectIO.importEDL(edl.replacingOccurrences(of: " V C ", with: " V W001 025 "), into: show, sceneID: show.scenes[0].id, reelMap: ["AX": 1]))
    }
}

final class RehearsalRecordingTests {
    @Test func testRecordedBlockFullyReplacesCoveredShots() {
        let scene = ShowScene(name: "Song", startFrame: 0, durationFrames: 100, shots: [.init(sourceID: 1, startFrame: 10, durationFrames: 20), .init(sourceID: 2, startFrame: 30, durationFrames: 20)])
        let recorded = Shot(sourceID: 3, startFrame: 0, durationFrames: 60, notes: "New take")
        let result = RehearsalRecording.inserting(recorded, into: scene)
        expectEqual(result.shots, [recorded])
        expectEqual(result.durationFrames, 100)
    }
    @Test func testInnerRecordingSplitsOldShotAndRetainsDescriptions() {
        let original = Shot(sourceID: 1, startFrame: 0, durationFrames: 100, title: "Wide", notes: "Hold steady")
        let scene = ShowScene(name: "Song", startFrame: 0, durationFrames: 100, shots: [original])
        let recorded = Shot(sourceID: 2, startFrame: 30, durationFrames: 20)
        let result = RehearsalRecording.inserting(recorded, into: scene)
        expectEqual(result.shots.map(\.startFrame), [0, 30, 50])
        expectEqual(result.shots.map(\.durationFrames), [30, 20, 50])
        expectEqual(result.shots[0].id, original.id)
        expectFalse(result.shots[2].id == original.id)
        expectEqual(result.shots[2].title, original.title)
        expectEqual(result.shots[2].notes, original.notes)
        let project = ShowProject(sources: [.init(id: 1, inputID: 1, name: "CAM 1"), .init(id: 2, inputID: 2, name: "CAM 2")], scenes: [result])
        expectFalse(ProjectIO.validate(project).contains { $0.severity == .error })
    }
    @Test func testAdjacentShotsAndOtherMEStayIntact() {
        let before = Shot(sourceID: 1, startFrame: 0, durationFrames: 20)
        let after = Shot(sourceID: 1, startFrame: 40, durationFrames: 20)
        let otherME = Shot(sourceID: 3, startFrame: 0, durationFrames: 100, route: .init(kind: .program, index: 1))
        let scene = ShowScene(name: "Song", startFrame: 0, durationFrames: 100, shots: [before, after, otherME])
        let recorded = Shot(sourceID: 2, startFrame: 20, durationFrames: 20)
        let result = RehearsalRecording.inserting(recorded, into: scene)
        expectTrue(result.shots.contains(before))
        expectTrue(result.shots.contains(after))
        expectTrue(result.shots.contains(otherME))
        expectEqual(result.shots.count, 4)
    }
}

// Small assertion helpers keep looped checks readable and preserve the call-site location.
private func expectEqual<Value: Equatable>(_ actual: Value, _ expected: Value, _ message: String = "", sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(actual == expected, Comment(rawValue: message), sourceLocation: sourceLocation)
}
private func expectTrue(_ actual: Bool, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(actual, sourceLocation: sourceLocation)
}
private func expectFalse(_ actual: Bool, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(!actual, sourceLocation: sourceLocation)
}
private func expectThrows<Value>(_ expression: @autoclosure () throws -> Value, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(throws: (any Error).self, sourceLocation: sourceLocation) { try expression() }
}
private func expectNoThrow<Value>(_ expression: @autoclosure () throws -> Value, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(throws: Never.self, sourceLocation: sourceLocation) { try expression() }
}
private func recordFailure(_ message: String, sourceLocation: SourceLocation = #_sourceLocation) {
    Issue.record(Comment(rawValue: message), sourceLocation: sourceLocation)
}
