import Foundation

/// Collisions belong to a switcher output, never to a camera. The same camera
/// may run on Program, Preview and multiple AUX outputs at the same time.
public enum TimelineEditing {
    public static func move(_ shot: Shot, to proposedStart: Int64, within bounds: Range<Int64>,
                            neighbours: [Shot], snapFrames: Int64 = 0) -> Shot? {
        guard shot.durationFrames > 0, bounds.upperBound > bounds.lowerBound else { return nil }
        let occupied = neighbours.filter { $0.id != shot.id && $0.route == shot.route && $0.durationFrames > 0 }
            .sorted { $0.startFrame < $1.startFrame }
        var gaps: [Range<Int64>] = []
        var cursor = bounds.lowerBound
        for other in occupied {
            if other.endFrame <= cursor || other.startFrame >= bounds.upperBound { continue }
            let next = min(bounds.upperBound, max(bounds.lowerBound, other.startFrame))
            if next > cursor { gaps.append(cursor..<next) }
            cursor = max(cursor, min(bounds.upperBound, other.endFrame))
        }
        if cursor < bounds.upperBound { gaps.append(cursor..<bounds.upperBound) }
        let legal = gaps.filter { $0.upperBound - $0.lowerBound >= shot.durationFrames }
        guard !legal.isEmpty else { return nil }
        let proposal = max(bounds.lowerBound, min(bounds.upperBound - shot.durationFrames, proposedStart))
        let edges = legal.flatMap { [$0.lowerBound, $0.upperBound - shot.durationFrames] }
        let magnet = edges.min { abs($0 - proposal) < abs($1 - proposal) }
        let target = magnet.map { abs($0 - proposal) <= max(0, snapFrames) ? $0 : proposal } ?? proposal
        let candidates = legal.map { max($0.lowerBound, min($0.upperBound - shot.durationFrames, target)) }
        guard let start = candidates.min(by: { abs($0 - target) < abs($1 - target) }) else { return nil }
        var result = shot; result.startFrame = start
        return result
    }

    public static func resizeEnd(_ shot: Shot, to proposedEnd: Int64, within bounds: Range<Int64>,
                                 neighbours: [Shot], snapFrames: Int64 = 0) -> Shot? {
        guard bounds.contains(shot.startFrame), shot.startFrame < bounds.upperBound else { return nil }
        let others = neighbours.filter { $0.id != shot.id && $0.route == shot.route && $0.durationFrames > 0 }
        guard !others.contains(where: { $0.startFrame <= shot.startFrame && $0.endFrame > shot.startFrame }) else { return nil }
        let maximum = min(bounds.upperBound, others.filter { $0.startFrame > shot.startFrame }.map(\.startFrame).min() ?? bounds.upperBound)
        let minimum = shot.startFrame + 1
        let end = abs(maximum - proposedEnd) <= max(0, snapFrames) ? maximum : max(minimum, min(maximum, proposedEnd))
        var result = shot; result.durationFrames = max(1, end - shot.startFrame)
        return result
    }

    public static func moveMarker(_ marker: TimelineMarker, to proposedFrame: Int64, within bounds: Range<Int64>,
                                  edges: [Int64], snapFrames: Int64 = 0) -> TimelineMarker {
        guard !bounds.isEmpty else { return marker }
        let candidate = max(bounds.lowerBound, min(bounds.upperBound - 1, proposedFrame))
        let nearest = edges.filter(bounds.contains).min { abs($0 - candidate) < abs($1 - candidate) }
        var result = marker
        result.frame = nearest.map { abs($0 - candidate) <= max(0, snapFrames) ? $0 : candidate } ?? candidate
        return result
    }
}
