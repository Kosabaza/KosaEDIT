import Foundation
import Testing
@testable import KosaCore

final class SceneShotCoverageIndexTests {
    @Test func coveragePreservesExactActiveShotsAcrossOverlappingSongs() {
        var scenes: [ShowScene] = []
        for i in 0..<160 {
            let songStart = Int64(i * 100)
            let shotStart = Int64(i / 3 * 100 - 40)
            let auxStart = Int64(i / 3 * 100 + 90)
            let shots: [Shot] = [
                Shot(sourceID: 1, startFrame: shotStart, durationFrames: 180),
                Shot(sourceID: 2, startFrame: auxStart, durationFrames: 100, route: SwitcherRoute(kind: .aux, index: i % 8))
            ]
            scenes.append(ShowScene(name: "Song \(i)", startFrame: songStart, durationFrames: 10, shots: shots))
        }
        let indexes: [UUID: ShotIntervalIndex] = Dictionary(uniqueKeysWithValues: scenes.map { ($0.id, ShotIntervalIndex($0.shots)) })
        let coverage = SceneShotCoverageIndex(coverages: scenes.compactMap { SceneShotCoverageIndex.Coverage(sceneID: $0.id, shots: $0.shots) })
        for frame in stride(from: Int64(-50), through: 5_600, by: 17) {
            let all = indexes.values.reduce(into: Set<UUID>()) { $0.formUnion($1.activeIDs(at: frame)) }
            let candidates = coverage.candidateSceneIDs(at: frame).reduce(into: Set<UUID>()) { $0.formUnion(indexes[$1]!.activeIDs(at: frame)) }
            #expect(candidates == all)
        }
    }

    @Test func coverageUsesHalfOpenShotBoundariesAndKeepsGapsConservative() {
        let id = UUID(), shots = [Shot(sourceID: 1, startFrame: 100, durationFrames: 20), Shot(sourceID: 2, startFrame: 200, durationFrames: 20)]
        let index = SceneShotCoverageIndex(coverages: [.init(sceneID: id, shots: shots)!])
        #expect(index.candidateSceneIDs(at: 99).isEmpty)
        #expect(index.candidateSceneIDs(at: 100) == [id])
        #expect(index.candidateSceneIDs(at: 150) == [id])
        #expect(ShotIntervalIndex(shots).activeIDs(at: 150).isEmpty)
        #expect(index.candidateSceneIDs(at: 219) == [id])
        #expect(index.candidateSceneIDs(at: 220).isEmpty)
    }

    @Test func coverageIgnoresTheSameInvalidShotsAsTheDisplayIntervalIndex() {
        var disabled = Shot(sourceID: 1, startFrame: -500, durationFrames: 100); disabled.enabled = false
        let invalid = [disabled, Shot(sourceID: 1, startFrame: Int64.max - 1, durationFrames: 10),
                       Shot(sourceID: 1, startFrame: 0, durationFrames: 0), Shot(sourceID: 1, startFrame: 0, durationFrames: -1)]
        #expect(SceneShotCoverageIndex.Coverage(sceneID: UUID(), shots: invalid) == nil)
        let valid = Shot(sourceID: 1, startFrame: -20, durationFrames: 50)
        let id = UUID(), index = SceneShotCoverageIndex(coverages: [.init(sceneID: id, shots: invalid + [valid])!])
        #expect(index.candidateSceneIDs(at: -20) == [id])
        #expect(index.candidateSceneIDs(at: 29) == [id])
        #expect(index.candidateSceneIDs(at: 30).isEmpty)
        #expect(index.candidateSceneIDs(at: Int64.max).isEmpty)
    }

    @Test func emptyAndExtremeRangesAreSafe() {
        #expect(SceneShotCoverageIndex(coverages: []).candidateSceneIDs(at: 0).isEmpty)
        let first = UUID(), last = UUID()
        let index = SceneShotCoverageIndex(coverages: [
            .init(sceneID: first, shots: [.init(sourceID: 1, startFrame: Int64.min, durationFrames: 1)])!,
            .init(sceneID: last, shots: [.init(sourceID: 1, startFrame: Int64.max - 1, durationFrames: 1)])!
        ])
        #expect(index.candidateSceneIDs(at: Int64.min) == [first])
        #expect(index.candidateSceneIDs(at: Int64.min + 1).isEmpty)
        #expect(index.candidateSceneIDs(at: Int64.max - 1) == [last])
        #expect(index.candidateSceneIDs(at: Int64.max).isEmpty)
    }
}
