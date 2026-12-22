import Foundation

private extension Conductor {
    func measurePublication(at value: Int64, iterations: Int) -> (Double, Set<UUID>) {
        queue.sync {
            frame = value; baseFrame = value; baseTime = now
            var active: Set<UUID> = []
            onUpdate = { active = $0.activeShotIDs }
            let start = ProcessInfo.processInfo.systemUptime
            for _ in 0..<iterations { publish() }
            return ((ProcessInfo.processInfo.systemUptime - start) * 1000 / Double(iterations), active)
        }
    }
}
private var benchmarkScenes: [ShowScene] = []
for song in 0..<1000 {
    let start = Int64(song * 2000)
    let shots: [Shot] = (0..<40).map { index in .init(sourceID: index % 10 + 1, startFrame: start + Int64(index * 40), durationFrames: 30) }
    benchmarkScenes.append(.init(name: "Song \(song)", startFrame: start, durationFrames: 2000, shots: shots))
}
let project = ShowProject(name: "Private 1000-song fixture", sources: (1...10).map { .init(id: $0, inputID: UInt64($0), name: "Cam \($0)") }, scenes: benchmarkScenes)
let conductor = Conductor(project: project, startsTimer: false)
let frame = Int64(500 * 2000 + 45)
var readings: [Double] = []
for _ in 0..<5 {
    let result = conductor.measurePublication(at: frame, iterations: 500)
    guard result.1 == [benchmarkScenes[500].shots[1].id] else { fatalError("Publication lost exact active IDs") }
    readings.append(result.0)
}
print("Conductor publish 1000 songs/40000 shots median_ms=\(readings.sorted()[2]) samples=\(readings)")
