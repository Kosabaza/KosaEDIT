import Foundation
import Testing
import KosaCore

@Suite("Cached timeline engine preserves the previous intent/state sequence")
struct TimelineEngineCacheTests {
    private func fixture() -> ShowProject {
        let scenes = (0..<3).map { index -> ShowScene in
            let start = Int64(index * 300)
            return .init(name: "Song \(index + 1)", startFrame: start, durationFrames: 250, shots: [
                .init(sourceID: 1, startFrame: start, durationFrames: 100),
                .init(sourceID: 2, startFrame: start + 100, durationFrames: 100, transition: .mix, transitionFrames: 10, macroIndex: 3),
                .init(sourceID: 3, startFrame: start + 50, durationFrames: 100, route: .init(kind: .preview)),
                .init(sourceID: 2, startFrame: start, durationFrames: 250, route: .init(kind: .aux))
            ], markers: [.init(frame: start, title: "Start"), .init(frame: start + 60, title: "Verse")])
        }
        var project = ShowProject(sources: (1...3).map { .init(id: $0, inputID: UInt64($0), name: "CAM \($0)") }, scenes: scenes)
        project.settings.autoScene = true; project.settings.seek = .chase; project.settings.takeover = .nextCue; project.settings.gap = .black
        return project
    }
    private func equalState(_ engine: TimelineEngine, _ legacy: LegacyTimelineEngine) {
        #expect(engine.state == legacy.state)
        #expect(engine.currentFrame == legacy.currentFrame)
        #expect(engine.selectedSceneID == legacy.selectedSceneID)
        #expect(engine.project == legacy.project)
    }

    @Test func metadataMarkerAndSourceNameChangesPreserveEmittedAndTakeoverState() {
        var project = fixture()
        let engine = TimelineEngine(project: project), legacy = LegacyTimelineEngine(project: project)
        #expect(engine.arm(at: 0) == legacy.arm(at: 0))
        #expect(engine.tick(frame: 61) == legacy.tick(frame: 61))
        engine.manualTakeover(at: 62, route: .init()); legacy.manualTakeover(at: 62, route: .init())
        project.name = "Renamed show"; project.scenes[0].name = "New song name"; project.scenes[0].bpm = 140
        project.sources[0].name = "New camera label"; project.sources[0].operatorName = "Operator"
        project.scenes[0].shots[0].title = "New title"; project.scenes[0].shots[0].notes = "New operator instructions"
        project.scenes[0].markers[1].frame = 80; project.scenes[0].markers[1].title = "New marker"
        project.scenes[0].markers.append(.init(frame: 160, title: "Solo"))
        engine.update(project: project); legacy.update(project: project); equalState(engine, legacy)
        for frame: Int64 in [63, 79, 80, 99, 100, 101, 149, 150, 200, 250, 300] {
            #expect(engine.tick(frame: frame) == legacy.tick(frame: frame)); equalState(engine, legacy)
        }
    }

    @Test func editedSceneChangesAndSceneSelectionMatchLegacy() {
        var project = fixture()
        let engine = TimelineEngine(project: project), legacy = LegacyTimelineEngine(project: project)
        #expect(engine.arm(at: 70) == legacy.arm(at: 70))
        project.scenes[0].shots[0].durationFrames = 80
        project.scenes[0].shots[1].startFrame = 80; project.scenes[0].shots[1].durationFrames = 120
        project.scenes[0].shots.append(.init(sourceID: 3, startFrame: 200, durationFrames: 50))
        project.scenes[0].shots.reverse()
        project.sources[1].inputID = 12
        engine.update(project: project); legacy.update(project: project); equalState(engine, legacy)
        for frame: Int64 in [71, 79, 80, 81, 199, 200, 201, 250, 300] {
            #expect(engine.tick(frame: frame) == legacy.tick(frame: frame)); equalState(engine, legacy)
        }
        project.settings.autoScene = false
        engine.update(project: project); legacy.update(project: project)
        for scene in project.scenes.reversed() {
            engine.selectedSceneID = scene.id; legacy.selectedSceneID = scene.id
            #expect(engine.seek(to: scene.startFrame + 5) == legacy.seek(to: scene.startFrame + 5))
            #expect(engine.tick(frame: scene.startFrame + 100) == legacy.tick(frame: scene.startFrame + 100)); equalState(engine, legacy)
        }
        project.scenes.removeFirst()
        engine.update(project: project); legacy.update(project: project); equalState(engine, legacy)
        #expect(engine.resume(at: 300) == legacy.resume(at: 300)); equalState(engine, legacy)
    }

    @Test func frameRateOffsetSceneOrderingAndRolloverMatchLegacy() {
        var project = fixture()
        let engine = TimelineEngine(project: project), legacy = LegacyTimelineEngine(project: project)
        #expect(engine.arm(at: 0) == legacy.arm(at: 0))
        project.frameRate = .fps30; project.settings.offsetFrames = 40; project.scenes.reverse()
        engine.update(project: project); legacy.update(project: project); equalState(engine, legacy)
        for frame: Int64 in [0, 9, 10, 59, 60, 110, 160, 210, 260, 310, 360, 710] {
            #expect(engine.tick(frame: frame) == legacy.tick(frame: frame)); equalState(engine, legacy)
        }
        #expect(engine.seek(to: project.frameRate.framesPerDay - 50) == legacy.seek(to: project.frameRate.framesPerDay - 50))
        #expect(engine.tick(frame: project.frameRate.framesPerDay - 41) == legacy.tick(frame: project.frameRate.framesPerDay - 41))
        #expect(engine.tick(frame: project.frameRate.framesPerDay - 40) == legacy.tick(frame: project.frameRate.framesPerDay - 40)); equalState(engine, legacy)
        project.settings.seek = .ask
        engine.update(project: project); legacy.update(project: project)
        #expect(engine.tick(frame: 0, discontinuity: true) == legacy.tick(frame: 0, discontinuity: true)); equalState(engine, legacy)
    }

    @Test func validationInvalidationCoversEveryRuleAfterAnErrorFreeCachedArm() {
        let invalidChanges: [(String, (inout ShowProject) -> Void)] = [
            ("schema", { $0.schemaVersion = 2 }),
            ("duplicate source", { $0.sources[1].id = $0.sources[0].id }),
            ("duplicate scene", { $0.scenes[1].id = $0.scenes[0].id }),
            ("duplicate shot", { $0.scenes[1].shots[0].id = $0.scenes[0].shots[0].id }),
            ("unmapped source", { $0.scenes[0].shots[0].sourceID = 77 }),
            ("scene range", { $0.scenes[0].startFrame = -1 }),
            ("scene midnight", { $0.scenes[0].durationFrames = $0.frameRate.framesPerDay + 1 }),
            ("BPM", { $0.scenes[0].bpm = 0 }),
            ("reference segment", { $0.scenes[0].videoClip = .init(path: "/fixture.mov", sourceInSeconds: 3, sourceOutSeconds: 2, timelineStartFrame: 0) }),
            ("shot negative start", { $0.scenes[0].shots[0].startFrame = -1 }),
            ("shot empty duration", { $0.scenes[0].shots[0].durationFrames = 0 }),
            ("shot midnight", { $0.scenes[0].shots[0].durationFrames = $0.frameRate.framesPerDay + 1 }),
            ("outside song", { $0.scenes[0].shots[0].startFrame = 250 }),
            ("negative route", { $0.scenes[0].shots[0].route.index = -1 }),
            ("negative macro", { $0.scenes[0].shots[0].macroIndex = -1 }),
            ("negative transition length", { $0.scenes[0].shots[0].transitionFrames = -1 }),
            ("zero AUTO length", { $0.scenes[0].shots[1].transitionFrames = 0 }),
            ("preview AUTO", { $0.scenes[0].shots[1].route = .init(kind: .preview) }),
            ("AUX AUTO", { $0.scenes[0].shots[1].route = .init(kind: .aux) }),
            ("outside marker", { $0.scenes[0].markers[0].frame = 250 }),
            ("scene overlap", { $0.scenes[0].shots.append(.init(sourceID: 3, startFrame: 20, durationFrames: 25)) }),
            ("LTC timeout", { $0.settings.ltcTimeoutSeconds = 0 }),
            ("holdover limit", { $0.settings.holdoverLimitSeconds = -1 }),
            ("global overlap", { project in
                project.scenes[1].startFrame -= 250
                for index in project.scenes[1].shots.indices { project.scenes[1].shots[index].startFrame -= 250 }
                for index in project.scenes[1].markers.indices { project.scenes[1].markers[index].frame -= 250 }
            })
        ]
        for (label, change) in invalidChanges {
            let valid = fixture(); var invalid = valid; change(&invalid)
            let engine = TimelineEngine(project: valid), legacy = LegacyTimelineEngine(project: valid)
            #expect(engine.arm(at: 0) == legacy.arm(at: 0))
            engine.update(project: invalid); legacy.update(project: invalid)
            #expect(engine.state == legacy.state, "Invalidation failed for \(label)")
            #expect(!engine.state.isArmed, "Invalid project stayed armed: \(label)")
            #expect(engine.arm(at: 0) == legacy.arm(at: 0)); equalState(engine, legacy)
            engine.update(project: valid); legacy.update(project: valid)
            #expect(engine.resume(at: 100) == legacy.resume(at: 100)); equalState(engine, legacy)
        }
    }

    @Test func invalidCachedErrorsKeepTheirLatestTitlesAndSceneNames() {
        var project = fixture(); project.scenes[0].shots[0].sourceID = 99
        let engine = TimelineEngine(project: project), legacy = LegacyTimelineEngine(project: project)
        #expect(engine.arm(at: 0) == legacy.arm(at: 0)); equalState(engine, legacy)
        project.scenes[0].shots[0].title = "Renamed invalid source"
        project.scenes[0].shots[0].notes = "Notes are irrelevant to validation"
        project.scenes[0].name = "Renamed song"
        engine.update(project: project); legacy.update(project: project)
        #expect(engine.arm(at: 0) == legacy.arm(at: 0)); equalState(engine, legacy)
        project.scenes[0].shots[0].sourceID = 1
        project.scenes[0].markers[0].frame = 250
        engine.update(project: project); legacy.update(project: project)
        #expect(engine.arm(at: 0) == legacy.arm(at: 0)); equalState(engine, legacy)
        project.scenes[0].markers[0].title = "Renamed out-of-range marker"
        engine.update(project: project); legacy.update(project: project)
        #expect(engine.arm(at: 0) == legacy.arm(at: 0)); equalState(engine, legacy)
    }

    @Test func trimmingWithinValidatedRangesAndRestoringPreservesGapAndPassState() {
        let initial = fixture(); var project = initial
        let engine = TimelineEngine(project: project), legacy = LegacyTimelineEngine(project: project)
        #expect(engine.arm(at: 0) == legacy.arm(at: 0))
        project.scenes[0].shots[0].durationFrames = 80
        engine.update(project: project); legacy.update(project: project)
        for frame: Int64 in [79, 80, 81] { #expect(engine.tick(frame: frame) == legacy.tick(frame: frame)); equalState(engine, legacy) }
        project.scenes[0].shots[0].startFrame = 20; project.scenes[0].shots[0].durationFrames = 50
        engine.update(project: project); legacy.update(project: project)
        #expect(engine.seek(to: 25) == legacy.seek(to: 25)); equalState(engine, legacy)
        engine.update(project: initial); legacy.update(project: initial)
        #expect(engine.tick(frame: 30) == legacy.tick(frame: 30)); equalState(engine, legacy)
        project = initial; project.scenes[0].shots[0].durationFrames = 110
        engine.update(project: project); legacy.update(project: project)
        #expect(!engine.state.isArmed && engine.state == legacy.state, "Extension overlapping the next shot bypassed validation")
        engine.update(project: initial); legacy.update(project: initial)
        #expect(engine.resume(at: 100) == legacy.resume(at: 100)); equalState(engine, legacy)
    }
}
