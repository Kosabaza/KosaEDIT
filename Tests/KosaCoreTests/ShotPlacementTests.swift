import Testing
@testable import KosaCore

@Suite struct ShotPlacementTests {
    private var original: Shot { .init(sourceID: 1, startFrame: 100, durationFrames: 100, title: "Existing", notes: "Operator", macroIndex: 5) }
    @Test func exactCollisionRequiresAnExplicitDecision() {
        let scene = ShowScene(name: "Song", startFrame: 100, durationFrames: 200, shots: [original])
        #expect(throws: ProjectIOError.self) { try ShotPlacement.prepared(.init(sourceID: 2, startFrame: 125, durationFrames: 20), scene: scene, neighbours: scene.shots, mode: .exact) }
    }
    @Test func punchInSplitsOnlyItsOutputAndDoesNotRepeatAMacro() throws {
        let before = original
        var scene = ShowScene(name: "Song", startFrame: 100, durationFrames: 200, shots: [before])
        let aux = Shot(sourceID: 1, startFrame: 100, durationFrames: 100, route: .init(kind: .aux))
        scene.shots.append(aux)
        let inserted = try ShotPlacement.prepared(.init(sourceID: 2, startFrame: 125, durationFrames: 25), scene: scene, neighbours: scene.shots, mode: .replaceRange)
        let result = ShotPlacement.applying(inserted, to: scene, mode: .replaceRange)
        #expect(result.shots.contains(aux))
        #expect(result.durationFrames == scene.durationFrames)
        let retained = result.shots.filter { $0.route == .init() && $0.id != inserted.id }.sorted { $0.startFrame < $1.startFrame }
        #expect(retained.count == 2)
        #expect(retained[0].id == before.id && retained[0].durationFrames == 25 && retained[0].macroIndex == 5)
        #expect(retained[1].id != before.id && retained[1].startFrame == 150 && retained[1].durationFrames == 50 && retained[1].macroIndex == nil && retained[1].notes == "Operator")
    }
    @Test func replacementCannotTrimAnotherSong() {
        let scene = ShowScene(name: "Song", startFrame: 100, durationFrames: 200)
        #expect(throws: ProjectIOError.self) { try ShotPlacement.prepared(.init(sourceID: 2, startFrame: 125, durationFrames: 20), scene: scene, neighbours: [original], mode: .replaceRange) }
    }
    @Test func nearestGapKeepsDurationAndSongBounds() throws {
        let scene = ShowScene(name: "Song", startFrame: 100, durationFrames: 200, shots: [original])
        let result = try ShotPlacement.prepared(.init(sourceID: 2, startFrame: 125, durationFrames: 20), scene: scene, neighbours: scene.shots, mode: .nearestGap)
        #expect(result.startFrame == 200 && result.durationFrames == 20)
    }
    @Test func editingOwnShotDoesNotCollideWithItself() throws {
        let scene = ShowScene(name: "Song", startFrame: 100, durationFrames: 200, shots: [original])
        var changed = scene.shots[0]; changed.title = "Changed"
        let result = try ShotPlacement.prepared(changed, scene: scene, neighbours: scene.shots, mode: .exact)
        #expect(ShotPlacement.applying(result, to: scene, mode: .exact).shots == [changed])
    }
    @Test func nearestGapCanMoveAShotBackFromTheSongEnd() throws {
        let scene = ShowScene(name: "Song", startFrame: 100, durationFrames: 200)
        let result = try ShotPlacement.prepared(.init(sourceID: 1, startFrame: 290, durationFrames: 20), scene: scene, neighbours: [], mode: .nearestGap)
        #expect(result.startFrame == 280 && result.endFrame == 300)
    }
    @Test func untilNextCutUsesOnlyThisOutput() throws {
        let next = Shot(sourceID: 2, startFrame: 170, durationFrames: 30)
        let preview = Shot(sourceID: 1, startFrame: 120, durationFrames: 50, route: .init(kind: .preview))
        let scene = ShowScene(name: "Song", startFrame: 100, durationFrames: 200, shots: [next, preview])
        let result = try ShotPlacement.prepared(.init(sourceID: 2, startFrame: 110, durationFrames: 5), scene: scene, neighbours: scene.shots, mode: .exact, untilNextCut: true)
        #expect(result.durationFrames == 60 && result.endFrame == 170)
    }
    @Test func automaticEndSkipsDisabledCutsAndCanReplaceTheirStoredRange() throws {
        let disabled = Shot(sourceID: 1, startFrame: 170, durationFrames: 20, enabled: false)
        let next = Shot(sourceID: 2, startFrame: 220, durationFrames: 30)
        let scene = ShowScene(name: "Song", startFrame: 100, durationFrames: 200, shots: [disabled, next])
        let result = try ShotPlacement.prepared(.init(sourceID: 1, startFrame: 110, durationFrames: 1), scene: scene, neighbours: scene.shots, mode: .replaceRange, untilNextCut: true)
        #expect(result.endFrame == 220)
        #expect(ShotPlacement.applying(result, to: scene, mode: .replaceRange).shots.contains(next))
    }
    @Test func unsupportedOutputAndMacroIndicesAreRejectedWithoutOverflow() {
        var project = ShowProject.demo()
        project.scenes[0].shots[0].route.index = Int.max
        project.scenes[0].shots[0].macroIndex = Int.max
        #expect(ProjectIO.validate(project).filter { $0.severity == .error }.count >= 2)
        #expect(SwitcherRoute(index: Int.max).label.contains("9223372036854775808"))
    }
    @Test func sameCameraCanAppearOnDifferentOutputs() throws {
        let scene = ShowScene(name: "Song", startFrame: 100, durationFrames: 200, shots: [original])
        let shot = Shot(sourceID: 1, startFrame: 125, durationFrames: 20, transition: .mix, route: .init(kind: .preview), alternativeSourceID: 2)
        let result = try ShotPlacement.prepared(shot, scene: scene, neighbours: scene.shots, mode: .exact)
        #expect(result.transition == .cut && result.alternativeSourceID == nil)
    }
    @Test func hugeDurationAndInvalidTransitionNeverOverflow() {
        let scene = ShowScene(name: "Song", startFrame: 100, durationFrames: 200)
        #expect(throws: ProjectIOError.self) { try ShotPlacement.prepared(.init(sourceID: 1, startFrame: 125, durationFrames: Int64.max), scene: scene, neighbours: [], mode: .exact) }
        #expect(throws: ProjectIOError.self) { try ShotPlacement.prepared(.init(sourceID: 1, startFrame: 125, durationFrames: 20, transition: .mix, transitionFrames: 0), scene: scene, neighbours: [], mode: .exact) }
    }
}
