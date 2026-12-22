import Foundation

public struct TimelineSelectedShot: Equatable, Sendable {
    public let sceneID: UUID
    public let shot: Shot
    public init(sceneID: UUID, shot: Shot) { self.sceneID = sceneID; self.shot = shot }
}

/// Precomputes legal common offsets. Every selected shot keeps its camera,
/// route, owner song and spacing. Pointer updates only search these intervals.
public struct TimelineGroupMovePlan: Sendable {
    public let selection: [TimelineSelectedShot]
    public let legalOffsets: [ClosedRange<Int64>]
    private let snapOffsets: [Int64]
    private let magnetOffsets: [Int64]

    public init(project: ShowProject, selection: [TimelineSelectedShot], magnets: [Int64] = []) throws {
        guard !selection.isEmpty, selection.count <= 100_000,
              Set(selection.map { $0.shot.id }).count == selection.count else {
            throw ProjectIOError.invalid("Select valid shots before moving the group.")
        }
        let scenes = Dictionary(project.scenes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let ids = Set(selection.map { $0.shot.id })
        var originals: [UUID: TimelineSelectedShot] = [:]
        var globalStationary: [SwitcherRoute: [Shot]] = [:]
        var sceneStationary: [UUID: [SwitcherRoute: [Shot]]] = [:]
        for scene in project.scenes {
            for shot in scene.shots {
                guard shot.startFrame >= 0, shot.startFrame < project.frameRate.framesPerDay,
                      shot.durationFrames > 0, shot.durationFrames <= project.frameRate.framesPerDay - shot.startFrame else {
                    throw ProjectIOError.invalid("The destination output contains an invalid shot range.")
                }
                if ids.contains(shot.id) { originals[shot.id] = .init(sceneID: scene.id, shot: shot) }
                else if project.settings.autoScene { globalStationary[shot.route, default: []].append(shot) }
                else { sceneStationary[scene.id, default: [:]][shot.route, default: []].append(shot) }
            }
        }
        var minimum = Int64.min, maximum = Int64.max
        for selected in selection {
            guard let scene = scenes[selected.sceneID], originals[selected.shot.id] == selected,
                  selected.shot.durationFrames > 0, selected.shot.startFrame >= scene.startFrame,
                  scene.startFrame >= 0, scene.durationFrames > 0,
                  scene.durationFrames <= project.frameRate.framesPerDay - scene.startFrame,
                  selected.shot.durationFrames <= scene.startFrame + scene.durationFrames - selected.shot.startFrame else {
                throw ProjectIOError.invalid("The selected shots changed or are outside their songs.")
            }
            minimum = max(minimum, scene.startFrame - selected.shot.startFrame)
            maximum = min(maximum, scene.startFrame + scene.durationFrames - selected.shot.endFrame)
        }
        var forbidden: [ClosedRange<Int64>] = [], snaps: Set<Int64> = [], extraMagnets: Set<Int64> = []
        for selected in selection {
            let neighbours = project.settings.autoScene ? globalStationary[selected.shot.route] ?? [] : sceneStationary[selected.sceneID]?[selected.shot.route] ?? []
            for other in neighbours where other.durationFrames > 0 {
                // For integer frame offsets, touching edges is legal.
                let first = other.startFrame - selected.shot.endFrame + 1
                let last = other.endFrame - selected.shot.startFrame - 1
                if first <= last, first <= maximum, last >= minimum {
                    forbidden.append(max(minimum, first)...min(maximum, last))
                }
                snaps.insert(other.startFrame - selected.shot.endFrame)
                snaps.insert(other.endFrame - selected.shot.startFrame)
            }
            for frame in magnets {
                extraMagnets.insert(frame - selected.shot.startFrame); extraMagnets.insert(frame - selected.shot.endFrame)
            }
        }
        var intervals: [ClosedRange<Int64>] = [], cursor = minimum
        for occupied in forbidden.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if occupied.upperBound < cursor { continue }
            if occupied.lowerBound > cursor { intervals.append(cursor...(occupied.lowerBound - 1)) }
            cursor = max(cursor, occupied.upperBound + 1)
            if cursor > maximum { break }
        }
        if cursor <= maximum { intervals.append(cursor...maximum) }
        self.selection = selection; legalOffsets = intervals
        snapOffsets = snaps.filter { $0 >= minimum && $0 <= maximum }.sorted()
        magnetOffsets = extraMagnets.filter { $0 >= minimum && $0 <= maximum }.sorted()
    }

    public func offset(near requested: Int64, snapFrames: Int64 = 0, magnetSnapFrames: Int64? = nil) -> Int64? {
        guard let first = legalOffsets.first, let last = legalOffsets.last else { return nil }
        let proposed = max(first.lowerBound, min(last.upperBound, requested))
        let threshold = max(0, snapFrames)
        let edge = nearest(proposed, in: snapOffsets).flatMap { abs($0 - proposed) <= threshold ? $0 : nil }
        let magnet = nearest(proposed, in: magnetOffsets).flatMap { abs($0 - proposed) <= max(0, magnetSnapFrames ?? threshold) ? $0 : nil }
        let target: Int64
        if let edge, let magnet { target = abs(edge - proposed) <= abs(magnet - proposed) ? edge : magnet }
        else { target = edge ?? magnet ?? proposed }
        var low = 0, high = legalOffsets.count
        while low < high { let mid = (low + high) / 2; if legalOffsets[mid].upperBound < target { low = mid + 1 } else { high = mid } }
        let right = low < legalOffsets.count ? max(legalOffsets[low].lowerBound, min(legalOffsets[low].upperBound, target)) : nil
        let left = low > 0 ? max(legalOffsets[low - 1].lowerBound, min(legalOffsets[low - 1].upperBound, target)) : nil
        if let left, let right { return abs(left - target) <= abs(right - target) ? left : right }
        return left ?? right
    }
    public func moved(offset: Int64) -> [TimelineSelectedShot]? {
        guard legalOffsets.contains(where: { $0.contains(offset) }) else { return nil }
        return selection.map { selected in var shot = selected.shot; shot.startFrame += offset; return .init(sceneID: selected.sceneID, shot: shot) }
    }
    private func nearest(_ target: Int64, in values: [Int64]) -> Int64? {
        var low = 0, high = values.count
        while low < high { let mid = (low + high) / 2; if values[mid] < target { low = mid + 1 } else { high = mid } }
        let right = low < values.count ? values[low] : nil, left = low > 0 ? values[low - 1] : nil
        if let left, let right { return abs(left - target) <= abs(right - target) ? left : right }
        return left ?? right
    }
}

public struct TimelineGroupClipboard: Codable, Equatable, Sendable {
    public var version = 2
    public let projectID: UUID
    public let frameRate: FrameRate
    public let shots: [Shot]
    public init(projectID: UUID, frameRate: FrameRate, shots: [Shot]) {
        self.projectID = projectID; self.frameRate = frameRate; self.shots = shots
    }
    public func pasted(in project: ShowProject, scene: ShowScene, at frame: Int64) throws -> [TimelineSelectedShot] {
        guard version == 2, projectID == project.id, frameRate == project.frameRate,
              !shots.isEmpty, shots.count <= 100_000, Set(shots.map(\.id)).count == shots.count,
              let anchor = shots.map(\.startFrame).min(), anchor >= 0, frame >= 0, frame < frameRate.framesPerDay else {
            throw ProjectIOError.invalid("These shots were copied from another project or frame rate. Copy them again in the current project.")
        }
        let sourceIDs = Set(project.sources.map(\.id))
        var result: [TimelineSelectedShot] = []
        for original in shots {
            guard original.startFrame >= 0, original.startFrame < frameRate.framesPerDay,
                  original.durationFrames > 0, original.durationFrames <= frameRate.framesPerDay - original.startFrame,
                  sourceIDs.contains(original.sourceID), original.alternativeSourceID.map(sourceIDs.contains) ?? true else {
                throw ProjectIOError.invalid("Choose cameras that still exist in this project.")
            }
            let relative = original.startFrame - anchor
            guard relative < frameRate.framesPerDay - frame else { throw ProjectIOError.invalid("The pasted group extends beyond the timecode day.") }
            var shot = original; shot.id = UUID(); shot.startFrame = frame + relative
            let owner: ShowScene
            if project.settings.autoScene {
                let candidates = project.scenes.filter { $0.startFrame <= shot.startFrame && $0.durationFrames > shot.startFrame - $0.startFrame && shot.durationFrames <= $0.durationFrames - (shot.startFrame - $0.startFrame) }
                guard candidates.count == 1, let candidate = candidates.first else { throw ProjectIOError.invalid("The pasted group must fit unambiguously inside its destination songs.") }
                owner = candidate
            } else { owner = scene }
            let prepared = try ShotPlacement.prepared(shot, scene: owner, neighbours: [], mode: .exact)
            result.append(.init(sceneID: owner.id, shot: prepared))
        }
        // One sorted sweep per affected output validates payload and existing
        // material together. A per-pasted-shot neighbour scan is quadratic for
        // whole arrangements and can stall the interface at paste time.
        struct Scope: Hashable { let sceneID: UUID?; let route: SwitcherRoute }
        struct Entry { let shot: Shot; let isNew: Bool }
        var grouped: [Scope: [Entry]] = [:]
        for selected in result {
            let key = Scope(sceneID: project.settings.autoScene ? nil : selected.sceneID, route: selected.shot.route)
            grouped[key, default: []].append(.init(shot: selected.shot, isNew: true))
        }
        for song in project.scenes { for shot in song.shots {
            let key = Scope(sceneID: project.settings.autoScene ? nil : song.id, route: shot.route)
            if grouped[key] != nil { grouped[key, default: []].append(.init(shot: shot, isNew: false)) }
        } }
        for entries in grouped.values {
            var maximumEnd: Int64 = -1, maximumNewEnd: Int64 = -1
            for entry in entries.sorted(by: { $0.shot.startFrame < $1.shot.startFrame }) {
                let shot = entry.shot
                guard shot.startFrame >= 0, shot.durationFrames > 0, shot.durationFrames <= frameRate.framesPerDay - shot.startFrame else {
                    throw ProjectIOError.invalid("The destination output contains an invalid shot range.")
                }
                if (entry.isNew ? maximumEnd : maximumNewEnd) > shot.startFrame {
                    throw ProjectIOError.invalid("The pasted shots overlap on the same output.")
                }
                maximumEnd = max(maximumEnd, shot.endFrame)
                if entry.isNew { maximumNewEnd = max(maximumNewEnd, shot.endFrame) }
            }
        }
        return result
    }
}

public enum TimelineBoundaryEditing {
    /// Rolling moves only a shared boundary. Later cuts and song/media timing
    /// stay unchanged. Both shots retain at least one frame.
    public static func roll(left: Shot, right: Shot, to frame: Int64) throws -> (left: Shot, right: Shot) {
        guard valid(left), valid(right), left.route == right.route, left.endFrame == right.startFrame,
              frame > left.startFrame, frame < right.endFrame else {
            throw ProjectIOError.invalid("Choose a shared cut and leave at least one frame in both shots.")
        }
        var first = left, second = right
        first.durationFrames = frame - left.startFrame
        second.startFrame = frame; second.durationFrames = right.endFrame - frame
        return (first, second)
    }
    public static func split(_ shot: Shot, at frame: Int64) throws -> (left: Shot, right: Shot) {
        guard valid(shot), shot.durationFrames > 1, frame > shot.startFrame, frame < shot.endFrame else {
            throw ProjectIOError.invalid("Move the playhead inside the selected shot before splitting.")
        }
        var first = shot, second = shot
        first.durationFrames = frame - shot.startFrame
        second.id = UUID(); second.startFrame = frame; second.durationFrames = shot.endFrame - frame
        // A split is a continuation of the same picture; do not rerun a macro
        // or offer a second live camera choice at the new internal boundary.
        second.transition = .cut; second.macroIndex = nil; second.alternativeSourceID = nil
        return (first, second)
    }
    private static func valid(_ shot: Shot) -> Bool {
        shot.startFrame >= 0 && shot.durationFrames > 0 && shot.durationFrames <= Int64.max - shot.startFrame
    }
}
