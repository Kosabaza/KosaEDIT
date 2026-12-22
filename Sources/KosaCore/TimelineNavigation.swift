import Foundation

/// Keyboard navigation uses the same adjacent-song projection as the timeline.
/// Source timecodes are kept intact, including repeated or descending timecodes.
public struct TimelineNavigation: Sendable {
    public enum Direction: Sendable { case previousFrame, nextFrame, previousCut, nextCut }
    public typealias Location = TimelineProjection.Location

    public let projection: TimelineProjection
    /// Distinct enabled shot starts, expressed in visible timeline coordinates.
    public let cuts: [Int64]

    public init(scenes: [ShowScene], selectedSceneID: UUID?, wholeSetlist: Bool,
                routes: Set<SwitcherRoute>? = nil, sourceIDs: Set<Int>? = nil,
                maximumFrame: Int64 = Int64.max - 1) {
        let visible = (wholeSetlist ? scenes : scenes.filter { $0.id == selectedSceneID }).compactMap { scene -> ShowScene? in
            guard scene.startFrame >= 0, scene.startFrame <= maximumFrame, scene.durationFrames > 0,
                  maximumFrame < Int64.max else { return nil }
            var bounded = scene
            bounded.durationFrames = min(scene.durationFrames, maximumFrame - scene.startFrame + 1)
            return bounded
        }
        projection = TimelineProjection(scenes: visible)
        let lookup = Dictionary(visible.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var starts = Set<Int64>()
        for segment in projection.segments {
            guard let scene = lookup[segment.sceneID] else { continue }
            for shot in scene.shots where shot.enabled && (routes?.contains(shot.route) ?? true) && (sourceIDs?.contains(shot.sourceID) ?? true) {
                guard shot.startFrame >= segment.sourceStart,
                      shot.startFrame - segment.sourceStart < segment.duration else { continue }
                starts.insert(segment.visualFrame(for: shot.startFrame))
            }
        }
        cuts = starts.sorted()
    }

    /// Frame movement clamps at the visible ends. Cut movement is strictly
    /// before/after the cursor, so simultaneous Program/Preview/AUX cues take
    /// one key press. Shot ends and disabled cues are not mixer cuts.
    public func destination(_ direction: Direction, frame: Int64, selectedSceneID: UUID?) -> Location? {
        guard let current = visualPosition(frame: frame, selectedSceneID: selectedSceneID) else { return nil }
        let target: Int64
        switch direction {
        case .previousFrame: target = max(0, current - 1)
        case .nextFrame: target = min(projection.duration - 1, current + 1)
        case .previousCut:
            let index = lowerBound(current)
            guard index > 0 else { return nil }
            target = cuts[index - 1]
        case .nextCut:
            let index = lowerBound(current)
            let next = index < cuts.count && cuts[index] == current ? index + 1 : index
            guard next < cuts.count else { return nil }
            target = cuts[next]
        }
        guard let result = projection.location(at: target), result.frame != frame || result.sceneID != selectedSceneID else { return nil }
        return result
    }

    private func visualPosition(frame: Int64, selectedSceneID: UUID?) -> Int64? {
        guard !projection.segments.isEmpty else { return nil }
        if let position = projection.visualFrame(for: frame, preferredSceneID: selectedSceneID) { return position }
        // Outside a song's source interval, anchor to its nearest visible edge.
        // Selection disambiguates repeated source timecodes and LTC gaps.
        if let segment = projection.segments.first(where: { $0.sceneID == selectedSceneID }) {
            return frame < segment.sourceStart ? segment.visualStart : segment.visualEnd - 1
        }
        return projection.segments.first?.visualStart
    }

    private func lowerBound(_ frame: Int64) -> Int {
        var low = 0, high = cuts.count
        while low < high {
            let mid = low + (high - low) / 2
            if cuts[mid] < frame { low = mid + 1 } else { high = mid }
        }
        return low
    }
}
