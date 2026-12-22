import Foundation

/// Immutable lookup for display state. Unlike the cue engine it also retains
/// overlapping shots, so an invalid edit remains visible until it is corrected.
public struct ShotIntervalIndex: Sendable {
    private let lanes: [Lane]

    public init(_ shots: [Shot]) {
        let valid = shots.filter { $0.enabled && $0.durationFrames > 0 && $0.startFrame <= Int64.max - $0.durationFrames }
        lanes = Dictionary(grouping: valid, by: \.route).values.map { Lane($0) }
    }

    public func activeIDs(at frame: Int64) -> Set<UUID> {
        var result: Set<UUID> = []
        for lane in lanes { lane.insertActiveIDs(at: frame, into: &result) }
        return result
    }

    private struct Lane: Sendable {
        let shots: [Shot]
        let maximumEnds: [Int64]

        init(_ shots: [Shot]) {
            self.shots = shots.sorted { $0.startFrame < $1.startFrame }
            var ends: [Int64] = []; ends.reserveCapacity(shots.count)
            var maximum = Int64.min
            for shot in self.shots { maximum = max(maximum, shot.endFrame); ends.append(maximum) }
            maximumEnds = ends
        }

        func insertActiveIDs(at frame: Int64, into result: inout Set<UUID>) {
            var lower = 0, upper = shots.count
            while lower < upper {
                let middle = lower + (upper - lower) / 2
                if shots[middle].startFrame <= frame { lower = middle + 1 } else { upper = middle }
            }
            var index = lower
            while index > 0, maximumEnds[index - 1] > frame {
                index -= 1
                if shots[index].endFrame > frame { result.insert(shots[index].id) }
            }
        }
    }
}
