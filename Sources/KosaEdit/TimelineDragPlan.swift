import Foundation
import Combine
import KosaCore

/// Gesture-local collision plan. Occupancy is sorted once at mouse-down;
/// changing the proposed position only performs binary searches afterwards.
struct TimelineDragPlan {
    let shot: Shot
    let bounds: Range<Int64>
    private let legal: [Range<Int64>]
    private let edges: [Int64]
    private let resizeMaximum: Int64?
    private let trimMinimum: Int64?
    private let magnets: [Int64]
    private let movingMagnets: [Int64]
    private let extraSnapFrames: Int64?

    init(shot: Shot, bounds: Range<Int64>, neighbours: [Shot], magnets: [Int64] = [], magnetSnapFrames: Int64? = nil) {
        self.shot = shot; self.bounds = bounds
        self.magnets = magnets.filter { $0 >= bounds.lowerBound && $0 <= bounds.upperBound }.sorted()
        movingMagnets = magnets.flatMap { [$0, $0 - shot.durationFrames] }.filter { $0 >= bounds.lowerBound && $0 <= bounds.upperBound - shot.durationFrames }.sorted()
        extraSnapFrames = magnetSnapFrames
        let occupied = neighbours.filter { $0.id != shot.id && $0.route == shot.route && $0.durationFrames > 0 }.sorted { $0.startFrame < $1.startFrame }
        var gaps: [Range<Int64>] = [], cursor = bounds.lowerBound
        for other in occupied {
            if other.endFrame <= cursor || other.startFrame >= bounds.upperBound { continue }
            let next = min(bounds.upperBound, max(bounds.lowerBound, other.startFrame))
            if next > cursor { gaps.append(cursor..<next) }
            cursor = max(cursor, min(bounds.upperBound, other.endFrame))
        }
        if cursor < bounds.upperBound { gaps.append(cursor..<bounds.upperBound) }
        legal = shot.durationFrames > 0 ? gaps.filter { $0.upperBound - $0.lowerBound >= shot.durationFrames } : []
        edges = legal.flatMap { [$0.lowerBound, $0.upperBound - shot.durationFrames] }
        if bounds.contains(shot.startFrame), !occupied.contains(where: { $0.startFrame <= shot.startFrame && $0.endFrame > shot.startFrame }) {
            resizeMaximum = min(bounds.upperBound, occupied.first(where: { $0.startFrame > shot.startFrame })?.startFrame ?? bounds.upperBound)
        } else { resizeMaximum = nil }
        if shot.durationFrames > 0, shot.endFrame <= bounds.upperBound,
           shot.endFrame > bounds.lowerBound,
           !occupied.contains(where: { $0.startFrame < shot.endFrame && $0.endFrame >= shot.endFrame }) {
            trimMinimum = max(bounds.lowerBound, occupied.filter { $0.endFrame < shot.endFrame }.map(\.endFrame).max() ?? bounds.lowerBound)
        } else { trimMinimum = nil }
    }

    func moving(to proposedStart: Int64, snapFrames: Int64) -> Shot? {
        guard !legal.isEmpty else { return nil }
        let proposal = max(bounds.lowerBound, min(bounds.upperBound - shot.durationFrames, proposedStart))
        let target = snapped(proposal, edges: edges, snapFrames: snapFrames, additional: movingMagnets)
        let index = timelineLowerBound(legal) { $0.upperBound - shot.durationFrames < target }
        let right = index < legal.count ? max(legal[index].lowerBound, min(legal[index].upperBound-shot.durationFrames, target)) : nil
        let left = index > 0 ? max(legal[index-1].lowerBound, min(legal[index-1].upperBound-shot.durationFrames, target)) : nil
        let start: Int64
        if let left, let right { start = abs(left-target) <= abs(right-target) ? left : right }
        else if let left { start = left }
        else if let right { start = right }
        else { return nil }
        var result = shot; result.startFrame = start; return result
    }

    func resizing(to proposedEnd: Int64, snapFrames: Int64) -> Shot? {
        guard let maximum = resizeMaximum else { return nil }
        let minimum = shot.startFrame + 1
        let proposal = max(minimum, min(maximum, proposedEnd))
        let end = snapped(proposal, edges: [maximum], snapFrames: snapFrames, additional: magnets.filter { $0 >= minimum && $0 <= maximum })
        var result = shot; result.durationFrames = max(1, end-shot.startFrame); return result
    }

    /// The left edge trims time from this shot; its end and later shots stay put.
    func trimmingStart(to proposedStart: Int64, snapFrames: Int64) -> Shot? {
        guard let minimum = trimMinimum else { return nil }
        let maximum = shot.endFrame - 1
        let proposal = max(minimum, min(maximum, proposedStart))
        let start = snapped(proposal, edges: [minimum], snapFrames: snapFrames, additional: magnets.filter { $0 >= minimum && $0 <= maximum })
        var result = shot; result.startFrame = start; result.durationFrames = shot.endFrame - start; return result
    }
    private func snapped(_ proposal: Int64, edges: [Int64], snapFrames: Int64, additional: [Int64]) -> Int64 {
        func nearest(_ values: [Int64]) -> Int64? {
            guard !values.isEmpty else { return nil }
            let index = timelineLowerBound(values) { $0 < proposal }
            let right = index < values.count ? values[index] : nil
            let left = index > 0 ? values[index - 1] : nil
            if let left, let right { return abs(left - proposal) <= abs(right - proposal) ? left : right }
            return left ?? right
        }
        let edge = nearest(edges).flatMap { abs($0 - proposal) <= max(0, snapFrames) ? $0 : nil }
        let magnet = nearest(additional).flatMap { abs($0 - proposal) <= max(0, extraSnapFrames ?? snapFrames) ? $0 : nil }
        if let edge, let magnet { return abs(edge - proposal) <= abs(magnet - proposal) ? edge : magnet }
        return edge ?? magnet ?? proposal
    }
}

enum TimelineShotDragKind { case move, start, end, rollStart, rollEnd }

/// Only shot leaves subscribe to pointer previews. Project geometry and the
/// show clock are unchanged until one atomic commit on mouse release.
final class TimelineDragShotPreview: ObservableObject {
    @Published private(set) var shot: Shot?
    init(shot: Shot? = nil) { self.shot = shot }
    func update(_ value: Shot?) { if shot != value { shot = value } }
}
final class TimelineGroupDragPreview {
    private var shots: [UUID: Shot] = [:]
    private final class WeakFlag { weak var value: TimelineDragShotPreview?; init(_ value: TimelineDragShotPreview) { self.value = value } }
    private var flags: [UUID: WeakFlag] = [:]
    func flag(for id: UUID) -> TimelineDragShotPreview {
        if let value = flags[id]?.value { return value }
        if flags.count > 512 { flags = flags.filter { $0.value.value != nil } }
        let flag = TimelineDragShotPreview(shot: shots[id]); flags[id] = WeakFlag(flag); return flag
    }
    func update(_ values: [TimelineSelectedShot]) {
        let next = Dictionary(values.map { ($0.shot.id, $0.shot) }, uniquingKeysWith: { first, _ in first })
        let changed = Set(next.keys).union(shots.keys).filter { next[$0] != shots[$0] }
        shots = next
        for id in changed { flags[id]?.value?.update(next[id]) }
    }
    func clear() {
        let previous = Array(shots.keys); shots = [:]
        for id in previous { flags[id]?.value?.update(nil) }
    }
}

/// A pointer operation owns one immutable original and one collision index.
/// The global pointer delta stays independent of the resized view's layout.
struct TimelineShotDragSession {
    let projectID: UUID
    let sceneID: UUID
    let kind: TimelineShotDragKind
    let plan: TimelineDragPlan
    let pixelsPerSecond: Double
    let rate: FrameRate
    let bpm: Double
    let snapToBeat: Bool
    let snapFrames: Int64
    var cameraRows: [Int] = []
    var originalRow: Int = 0
    var rowHeight: Double = 62
    var documentSessionID: UUID? = nil
    var groupPlan: TimelineGroupMovePlan? = nil
    var rollingPartner: Shot? = nil
    var additionalMagnetSnapFrames: Int64? = nil

    func sourceID(verticalDelta: Double) -> Int {
        guard kind == .move, verticalDelta.isFinite, rowHeight.isFinite, rowHeight > 0, !cameraRows.isEmpty else { return plan.shot.sourceID }
        let offset = (verticalDelta / rowHeight).rounded()
        guard abs(offset) < Double(Int.max) else { return plan.shot.sourceID }
        let row = originalRow.addingReportingOverflow(Int(offset))
        guard !row.overflow, cameraRows.indices.contains(row.partialValue) else { return plan.shot.sourceID }
        return cameraRows[row.partialValue]
    }

    func rowOffset(verticalDelta: Double) -> Double {
        guard kind == .move, verticalDelta.isFinite, rowHeight.isFinite, rowHeight > 0, !cameraRows.isEmpty else { return 0 }
        let offset = (verticalDelta / rowHeight).rounded()
        guard abs(offset) < Double(Int.max) else { return 0 }
        let row = originalRow.addingReportingOverflow(Int(offset))
        guard !row.overflow, cameraRows.indices.contains(row.partialValue) else { return 0 }
        return offset * rowHeight
    }

    func preview(delta: Double, verticalDelta: Double = 0) -> Shot {
        if groupPlan != nil || rollingPartner != nil {
            return previews(delta: delta, verticalDelta: verticalDelta).first(where: { $0.shot.id == plan.shot.id })?.shot ?? plan.shot
        }
        var result = horizontalPreview(delta: delta)
        result.sourceID = sourceID(verticalDelta: verticalDelta)
        if result.alternativeSourceID == result.sourceID { result.alternativeSourceID = nil }
        return result
    }

    func previews(delta: Double, verticalDelta: Double = 0) -> [TimelineSelectedShot] {
        let frames = TimelineBeatGrid.frameDelta(pixels: delta, pixelsPerSecond: pixelsPerSecond,
            rate: rate, bpm: bpm, snapToBeat: snapToBeat) ?? 0
        if let groupPlan {
            let bounded = max(-rate.framesPerDay, min(rate.framesPerDay, frames))
            let offset = groupPlan.offset(near: bounded, snapFrames: snapFrames, magnetSnapFrames: additionalMagnetSnapFrames) ?? 0
            return groupPlan.moved(offset: offset) ?? groupPlan.selection
        }
        if let partner = rollingPartner {
            let left = kind == .rollStart ? partner : plan.shot
            let right = kind == .rollStart ? plan.shot : partner
            let sum = right.startFrame.addingReportingOverflow(frames)
            var target = max(left.startFrame + 1, min(right.endFrame - 1, sum.overflow ? (frames > 0 ? right.endFrame - 1 : left.startFrame + 1) : sum.partialValue))
            let snap = plan.bounds.lowerBound...plan.bounds.upperBound
            if snap.contains(target), let magnet = rollingMagnets.min(by: { abs($0 - target) < abs($1 - target) }), abs(magnet - target) <= max(0, additionalMagnetSnapFrames ?? snapFrames),
               magnet > left.startFrame, magnet < right.endFrame { target = magnet }
            if let rolled = try? TimelineBoundaryEditing.roll(left: left, right: right, to: target) {
                return [.init(sceneID: sceneID, shot: rolled.left), .init(sceneID: sceneID, shot: rolled.right)]
            }
            return [.init(sceneID: sceneID, shot: left), .init(sceneID: sceneID, shot: right)]
        }
        return [.init(sceneID: sceneID, shot: preview(delta: delta, verticalDelta: verticalDelta))]
    }
    var rollingMagnets: [Int64] = []

    private func horizontalPreview(delta: Double) -> Shot {
        let original = plan.shot
        guard delta != 0, let frames = TimelineBeatGrid.frameDelta(pixels: delta, pixelsPerSecond: pixelsPerSecond,
            rate: rate, bpm: bpm, snapToBeat: snapToBeat) else { return original }
        let anchor = kind == .end || kind == .rollEnd ? original.endFrame : original.startFrame
        let sum = anchor.addingReportingOverflow(frames)
        // Clamp before collision math, avoiding overflow in distance-to-edge.
        let proposed = sum.overflow ? (frames > 0 ? plan.bounds.upperBound : plan.bounds.lowerBound)
            : max(plan.bounds.lowerBound, min(plan.bounds.upperBound, sum.partialValue))
        switch kind {
        case .move: return plan.moving(to: proposed, snapFrames: snapFrames) ?? original
        case .start: return plan.trimmingStart(to: proposed, snapFrames: snapFrames) ?? original
        case .end: return plan.resizing(to: proposed, snapFrames: snapFrames) ?? original
        case .rollStart, .rollEnd: return original
        }
    }
}

/// Edges are sorted by the render cache. Values outside the current song do not
/// attract the mouse even when neighbouring songs share an absolute timecode.
func timelineNearestEdge(_ frame: Int64, edges: [Int64], bounds: Range<Int64>) -> Int64? {
    let first = timelineLowerBound(edges) { $0 < bounds.lowerBound }
    let end = timelineLowerBound(edges) { $0 < bounds.upperBound }
    guard end > first else { return nil }
    let index = timelineLowerBound(edges) { $0 < frame }
    let right = index < end ? edges[max(first, index)] : nil
    let left = index > first ? edges[min(end, index)-1] : nil
    if let left, let right { return abs(left-frame) <= abs(right-frame) ? left : right }
    return left ?? right
}
