import Foundation
import Testing
@testable import KosaCore

@Suite("Alternative cameras keep timed takes deterministic")
struct AlternativeCameraTests {
    private func project(_ shots: [Shot]) -> ShowProject {
        .init(sources: [
            .init(id: 1, inputID: 101, name: "Wide"),
            .init(id: 2, inputID: 202, name: "Close"),
            .init(id: 3, inputID: 303, name: "Drums")
        ], scenes: [.init(name: "Song", startFrame: 0, durationFrames: 500, shots: shots)])
    }
    private func shot(start: Int64 = 100, route: SwitcherRoute = .init()) -> Shot {
        .init(sourceID: 1, startFrame: start, durationFrames: 100, transition: .mix, transitionFrames: 12,
              route: route, title: "Chorus", notes: "Keep the artist framed", macroIndex: 7,
              alternativeSourceID: 2, cameraChoiceLeadSeconds: 5)
    }
    private func inputs(_ intents: [OutputIntent]) -> [UInt64] {
        intents.compactMap { if case .source(let input, _, _, _) = $0.command { return input }; return nil }
    }

    @Test func legacyShotJSONDefaultsToPrimaryWithFiveSecondLead() throws {
        let original = shot()
        let encoded = try JSONEncoder().encode(original)
        var json = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        json.removeValue(forKey: "alternativeSourceID"); json.removeValue(forKey: "cameraChoiceLeadSeconds")
        let decoded = try JSONDecoder().decode(Shot.self, from: JSONSerialization.data(withJSONObject: json))
        var expected = original; expected.alternativeSourceID = nil; expected.cameraChoiceLeadSeconds = 5
        #expect(decoded == expected)
    }
    @Test func configuredChoicePersistsInProjectWithoutRuntimeState() throws {
        let original = project([shot()])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".kosaedit")
        defer { try? FileManager.default.removeItem(at: url) }
        try ProjectIO.save(original, to: url)
        #expect(try ProjectIO.load(from: url) == original)
    }
    @Test func unansweredCueUsesPrimaryAtBoundaryAndDoesNotPauseClock() {
        let cue = shot(); let engine = TimelineEngine(project: project([cue]))
        #expect(engine.arm(at: 0).isEmpty)
        #expect(engine.tick(frame: 99).isEmpty)
        let taken = engine.tick(frame: 100)
        #expect(inputs(taken) == [101]); #expect(taken.map(\.shotID) == [cue.id, cue.id])
        #expect(taken.map(\.command).last == .macro(index: 7))
        #expect(engine.state == .armed); #expect(engine.currentFrame == 100)
    }
    @Test func alternativeSelectionOnlyChangesInputAndDoesNotEditProject() {
        let cue = shot(); let original = project([cue]); let engine = TimelineEngine(project: original)
        _ = engine.arm(at: 0)
        #expect(engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
        #expect(engine.choiceSourceID(forShotID: cue.id) == 2)
        let taken = engine.tick(frame: 100)
        #expect(taken.map(\.command) == [.source(inputID: 202, route: cue.route, transition: .mix, frames: 12), .macro(index: 7)])
        #expect(engine.tick(frame: 100).isEmpty); #expect(engine.tick(frame: 101).isEmpty)
        #expect(engine.project == original); #expect(engine.choiceSourceID(forShotID: cue.id) == nil)
    }
    @Test func primarySelectionOverridesAnEarlierAlternativeAnswer() {
        let cue = shot(); let engine = TimelineEngine(project: project([cue])); _ = engine.arm(at: 0)
        #expect(engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
        #expect(engine.setCameraChoice(sourceID: 1, forShotID: cue.id))
        #expect(inputs(engine.tick(frame: 100)) == [101])
    }
    @Test func invalidLateDisabledAndDisarmedAnswersCannotDispatch() {
        let cue = shot(); let engine = TimelineEngine(project: project([cue]))
        #expect(!engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
        _ = engine.arm(at: 0)
        #expect(!engine.setCameraChoice(sourceID: 3, forShotID: cue.id))
        #expect(!engine.setCameraChoice(sourceID: 2, forShotID: UUID()))
        _ = engine.tick(frame: 100)
        #expect(!engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
        var disabled = cue; disabled.enabled = false
        let off = TimelineEngine(project: project([disabled])); _ = off.arm(at: 0)
        #expect(!off.setCameraChoice(sourceID: 2, forShotID: disabled.id))
    }
    @Test func armInsideCueImmediatelyChasesPrimaryAndDoesNotRepeatMacro() {
        let cue = shot(); let engine = TimelineEngine(project: project([cue]))
        #expect(engine.arm(at: 120).map(\.command) == [.source(inputID: 101, route: cue.route, transition: .mix, frames: 12)])
        #expect(!engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
    }
    @Test func parallelMEChoicesDoNotChangePreviewOrAux() {
        let program = shot(), secondME = shot(route: .init(kind: .program, index: 1))
        let preview = Shot(sourceID: 1, startFrame: 100, durationFrames: 100, route: .init(kind: .preview))
        let aux = Shot(sourceID: 2, startFrame: 100, durationFrames: 100, route: .init(kind: .aux, index: 3))
        let engine = TimelineEngine(project: project([program, secondME, preview, aux])); _ = engine.arm(at: 0)
        #expect(engine.setCameraChoice(sourceID: 2, forShotID: program.id))
        #expect(engine.setCameraChoice(sourceID: 1, forShotID: secondME.id))
        let takes = engine.tick(frame: 100).filter { if case .source = $0.command { return true }; return false }
        #expect(takes.first { $0.shotID == program.id }?.command == .source(inputID: 202, route: program.route, transition: .mix, frames: 12))
        #expect(takes.first { $0.shotID == secondME.id }?.command == .source(inputID: 101, route: secondME.route, transition: .mix, frames: 12))
        #expect(takes.first { $0.shotID == preview.id }?.command == .source(inputID: 101, route: preview.route, transition: .cut, frames: 25))
        #expect(takes.first { $0.shotID == aux.id }?.command == .source(inputID: 202, route: aux.route, transition: .cut, frames: 25))
    }
    @Test func cutSupportsChoiceAndMacroStillRunsOnlyOnce() {
        var cue = shot(); cue.transition = .cut
        let engine = TimelineEngine(project: project([cue])); _ = engine.arm(at: 0)
        #expect(engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
        #expect(engine.tick(frame: 100).map(\.command) == [.source(inputID: 202, route: cue.route, transition: .cut, frames: 12), .macro(index: 7)])
        #expect(engine.tick(frame: 101).isEmpty)
    }
    @Test func seekDisarmAndResumeBeginWithPrimaryFallback() {
        let cue = shot(); var original = project([cue]); original.settings.seek = .chase
        let engine = TimelineEngine(project: original); _ = engine.arm(at: 0)
        #expect(engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
        _ = engine.seek(to: 50)
        #expect(engine.choiceSourceID(forShotID: cue.id) == nil)
        #expect(inputs(engine.tick(frame: 100)) == [101])
        _ = engine.seek(to: 0); #expect(engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
        engine.disarm(); #expect(engine.choiceSourceID(forShotID: cue.id) == nil)
        _ = engine.resume(at: 50); #expect(inputs(engine.tick(frame: 100)) == [101])
    }
    @Test func askSeekClearsChoiceEvenWhilePaused() {
        let cue = shot(); let engine = TimelineEngine(project: project([cue])); _ = engine.arm(at: 0)
        #expect(engine.setCameraChoice(sourceID: 2, forShotID: cue.id)); _ = engine.seek(to: 50)
        #expect(engine.choiceSourceID(forShotID: cue.id) == nil); #expect(!engine.state.isArmed)
        #expect(!engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
    }
    @Test func sourceMappingAndAlternativeChangesInvalidateTransientAnswer() {
        let cue = shot(); var original = project([cue]); let engine = TimelineEngine(project: original); _ = engine.arm(at: 0)
        #expect(engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
        original.sources[1].inputID = 222; engine.update(project: original)
        #expect(engine.choiceSourceID(forShotID: cue.id) == nil)
        #expect(engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
        original.scenes[0].shots[0].alternativeSourceID = 3; engine.update(project: original)
        #expect(engine.choiceSourceID(forShotID: cue.id) == nil)
        #expect(!engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
        #expect(inputs(engine.tick(frame: 100)) == [101])
    }
    @Test func descriptiveEditsPreserveChoiceAndCueIdentity() {
        let cue = shot(); var original = project([cue]); let engine = TimelineEngine(project: original); _ = engine.arm(at: 0)
        #expect(engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
        original.scenes[0].shots[0].title = "Renamed cue"; original.scenes[0].shots[0].notes = "Updated notes"
        original.sources[1].name = "New label"; engine.update(project: original)
        #expect(engine.choiceSourceID(forShotID: cue.id) == 2)
        #expect(inputs(engine.tick(frame: 100)) == [202])
    }
    @Test func choiceRevisionTracksPassAndControlTimingButNotDescriptionsOrAnswers() {
        let cue = shot(); var original = project([cue]); let engine = TimelineEngine(project: original); _ = engine.arm(at: 0)
        let initial = engine.cameraChoiceRevision
        #expect(engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
        #expect(engine.cameraChoiceRevision == initial)
        original.name = "Renamed show"; original.scenes[0].shots[0].notes = "New instructions"
        engine.update(project: original); #expect(engine.cameraChoiceRevision == initial)
        original.settings.offsetFrames = 2; engine.update(project: original)
        #expect(engine.cameraChoiceRevision > initial); #expect(engine.choiceSourceID(forShotID: cue.id) == nil)
        let offsetRevision = engine.cameraChoiceRevision
        original.frameRate = .fps2997; engine.update(project: original)
        #expect(engine.cameraChoiceRevision > offsetRevision)
        let rateRevision = engine.cameraChoiceRevision
        original.frameRate = .fps30; engine.update(project: original)
        #expect(engine.cameraChoiceRevision > rateRevision, "Actual-rate changes invalidate lead timing even when frames per day match")
        let beforeSeek = engine.cameraChoiceRevision; _ = engine.seek(to: 0)
        #expect(engine.cameraChoiceRevision > beforeSeek)
        let beforeDisarm = engine.cameraChoiceRevision; engine.disarm()
        #expect(engine.cameraChoiceRevision > beforeDisarm)
    }
    @Test func disabledSceneAndRemovedCueRejectOldAnswers() {
        let cue = shot(); var original = project([cue]); original.settings.autoScene = false
        let empty = ShowScene(name: "Empty", startFrame: 500, durationFrames: 100); original.scenes.append(empty)
        let engine = TimelineEngine(project: original); _ = engine.arm(at: 0)
        #expect(engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
        engine.selectedSceneID = empty.id
        #expect(engine.choiceSourceID(forShotID: cue.id) == nil)
        #expect(!engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
        engine.selectedSceneID = original.scenes[0].id
        original.scenes[0].shots.removeAll(); engine.update(project: original)
        #expect(!engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
    }
    @Test func validationRejectsBadMappingsRoutesAndLeadAfterCachedArm() {
        let edits: [(inout Shot) -> Void] = [
            { $0.alternativeSourceID = 999 }, { $0.alternativeSourceID = 1 },
            { $0.route = .init(kind: .preview); $0.transition = .cut },
            { $0.route = .init(kind: .aux); $0.transition = .cut },
            { $0.cameraChoiceLeadSeconds = -.infinity }, { $0.cameraChoiceLeadSeconds = .nan },
            { $0.cameraChoiceLeadSeconds = -1 }, { $0.cameraChoiceLeadSeconds = 121 }
        ]
        for edit in edits {
            var original = project([shot()]); let engine = TimelineEngine(project: original); _ = engine.arm(at: 0)
            edit(&original.scenes[0].shots[0]); engine.update(project: original)
            #expect(ProjectIO.validate(original).contains { $0.severity == .error })
            #expect(!engine.state.isArmed); #expect(engine.arm(at: 0).isEmpty)
        }
        var valid = project([shot()]); valid.scenes[0].shots[0].cameraChoiceLeadSeconds = 0
        #expect(ProjectIO.validate(valid).isEmpty)
        valid.scenes[0].shots[0].cameraChoiceLeadSeconds = 120; #expect(ProjectIO.validate(valid).isEmpty)
    }
    @Test func configuredAlternativeDoesNotRelaxOverlapOrGapRules() {
        let cue = shot(); var overlapping = cue; overlapping.id = UUID(); overlapping.startFrame = 110
        #expect(ProjectIO.validate(project([cue, overlapping])).contains { $0.message.contains("Overlapping") })
        var original = project([cue]); original.settings.gap = .black
        let engine = TimelineEngine(project: original); _ = engine.arm(at: 0)
        #expect(engine.setCameraChoice(sourceID: 2, forShotID: cue.id))
        #expect(inputs(engine.tick(frame: 100)) == [202]); #expect(inputs(engine.tick(frame: 200)) == [0])
        #expect(engine.tick(frame: 201).isEmpty)
    }
    @Test func csvPreservesAlternativeMappingsAndLeadWithLegacyDefaults() throws {
        var cue = shot(); cue.cameraChoiceLeadSeconds = 3.75
        let original = project([cue]); let csv = ProjectIO.exportCSV(scene: original.scenes[0], project: original)
        var empty = original; empty.sources.removeAll(); empty.scenes[0].shots.removeAll()
        let imported = try ProjectIO.importCSV(csv, into: empty, sceneID: original.scenes[0].id)
        #expect(imported.sources.map(\.inputID) == [101, 202])
        #expect(imported.scenes[0].shots[0].alternativeSourceID == 2)
        #expect(imported.scenes[0].shots[0].cameraChoiceLeadSeconds == 3.75)
        let legacy = "source_id,start_tc,duration_frames,transition,transition_frames,route,index,title,notes,enabled\r\n1,00:00:04:00,100,CUT,0,Program,1,Intro,Note,true\r\n"
        let old = try ProjectIO.importCSV(legacy, into: original, sceneID: original.scenes[0].id)
        #expect(old.scenes[0].shots[0].alternativeSourceID == nil); #expect(old.scenes[0].shots[0].cameraChoiceLeadSeconds == 5)
    }
    @Test func csvRejectsAlternativeMappingAndLeadCorruption() {
        let original = project([shot()]); let csv = ProjectIO.exportCSV(scene: original.scenes[0], project: original)
        var remapped = original; remapped.sources[1].inputID = 999
        #expect(throws: ProjectIOError.self) { try ProjectIO.importCSV(csv, into: remapped, sceneID: original.scenes[0].id) }
        let invalid = csv.replacingOccurrences(of: ",5.0\r\n", with: ",nan\r\n")
        #expect(invalid != csv)
        #expect(throws: ProjectIOError.self) { try ProjectIO.importCSV(invalid, into: original, sceneID: original.scenes[0].id) }
    }
    @Test func edlRejectsAlternativeInsteadOfSilentlyDiscardingIt() {
        let original = project([shot()])
        #expect(throws: ProjectIOError.self) { try ProjectIO.exportEDL(scene: original.scenes[0], project: original) }
    }
}
