import Foundation

/// Conservative per-song shot coverage. It includes out-of-song and overlapping
/// edits exactly as ShotIntervalIndex does; scene boundaries never hide a shot.
/// Display publication queries only candidate songs instead of every setlist item.
public struct SceneShotCoverageIndex: Sendable {
    public struct Coverage: Equatable, Sendable {
        public let sceneID: UUID
        public let startFrame: Int64
        public let endFrame: Int64
        public init?(sceneID: UUID, shots: [Shot]) {
            var start = Int64.max, end = Int64.min
            var found = false
            for shot in shots where shot.enabled && shot.durationFrames > 0 && shot.startFrame <= Int64.max - shot.durationFrames {
                start = min(start, shot.startFrame); end = max(end, shot.endFrame); found = true
            }
            guard found else { return nil }
            self.sceneID = sceneID; startFrame = start; endFrame = end
        }
    }
    private let ranges: [Coverage]
    private let maximumEnds: [Int64]
    public init(coverages: [Coverage]) {
        ranges = coverages.sorted { $0.startFrame < $1.startFrame }
        var maximum = Int64.min
        maximumEnds = ranges.map { maximum = max(maximum, $0.endFrame); return maximum }
    }
    public func candidateSceneIDs(at frame: Int64) -> [UUID] {
        var low = 0, high = ranges.count
        while low < high {
            let mid = low + (high - low) / 2
            if ranges[mid].startFrame <= frame { low = mid + 1 } else { high = mid }
        }
        var result: [UUID] = [], index = low
        while index > 0, maximumEnds[index - 1] > frame {
            index -= 1
            if ranges[index].endFrame > frame { result.append(ranges[index].sceneID) }
        }
        return result
    }
}
