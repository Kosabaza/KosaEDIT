import Foundation
import KosaCore

/// Owned by AppStore on the main actor; rebuilt only after a project edit.
/// Construction indexes scenes and sources only. A small edit in one song
/// must not sort/hash every shot in the show before the next display frame.
final class ProjectPresentationCache {
    let project: ShowProject
    let scenes: [UUID: ShowScene]
    let sources: [Int: CameraSource]
    let sourcesByInput: [UInt64: CameraSource]
    private var sceneShots: [UUID: [Shot]] = [:]
    private var sceneShotIDs: [UUID: [UUID: Shot]] = [:]
    private var sceneMarkers: [UUID: [TimelineMarker]] = [:]
    private var programShots: [UUID: [Shot]] = [:]
    private var enabledShots: [UUID: [Shot]] = [:]
    private var sourceShots: [UUID: [Int: [Shot]]] = [:]
    private var rawFrameIntervals: [UUID: ShotIntervalIndex] = [:]
    // Compatibility for callers that explicitly need the complete show index.
    // The timeline/operator use the scene-scoped methods below instead.
    lazy var sortedShots = Dictionary(project.scenes.map { ($0.id, shots(in: $0.id)) }, uniquingKeysWith: { first, _ in first })
    lazy var sortedMarkers = Dictionary(project.scenes.map { ($0.id, markers(in: $0.id)) }, uniquingKeysWith: { first, _ in first })
    private lazy var globalShotIndex: (shots: [UUID: Shot], scenes: [UUID: UUID]) = {
        var shots: [UUID: Shot] = [:], scenes: [UUID: UUID] = [:]
        for scene in project.scenes {
            for shot in scene.shots where shots[shot.id] == nil {
                shots[shot.id] = shot; scenes[shot.id] = scene.id
            }
        }
        return (shots, scenes)
    }()
    var shotsByID: [UUID: Shot] { globalShotIndex.shots }
    var shotScenes: [UUID: UUID] { globalShotIndex.scenes }
    lazy var shotRoutes: Set<SwitcherRoute> = Set(project.scenes.flatMap { $0.shots.map(\.route) })
    lazy var unmanagedShotCount: Int = {
        let permissions = project.settings.controlPermissions
        var blocked = 0
        for scene in project.scenes {
            for shot in scene.shots where shot.enabled {
                if !permissions.permits(.source(inputID: 0, route: shot.route, transition: shot.transition, frames: shot.transitionFrames)) { blocked += 1 }
            }
        }
        return blocked
    }()
    lazy var validation = ProjectIO.validate(project)
    lazy var allShots = project.scenes.flatMap(\.shots).sorted { $0.startFrame < $1.startFrame }

    init(_ project: ShowProject) {
        self.project = project
        scenes = Dictionary(project.scenes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        sources = Dictionary(project.sources.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        sourcesByInput = Dictionary(project.sources.map { ($0.inputID, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func shots(in sceneID: UUID) -> [Shot] {
        if let cached = sceneShots[sceneID] { return cached }
        let ordered = scenes[sceneID]?.shots.sorted { $0.startFrame < $1.startFrame } ?? []
        sceneShots[sceneID] = ordered
        return ordered
    }

    func markers(in sceneID: UUID) -> [TimelineMarker] {
        if let cached = sceneMarkers[sceneID] { return cached }
        let ordered = scenes[sceneID]?.markers.sorted { $0.frame < $1.frame } ?? []
        sceneMarkers[sceneID] = ordered
        return ordered
    }

    func shot(id: UUID, sceneID: UUID?) -> Shot? {
        guard let sceneID else { return nil }
        if let cached = sceneShotIDs[sceneID] { return cached[id] }
        let indexed = Dictionary((scenes[sceneID]?.shots ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        sceneShotIDs[sceneID] = indexed
        return indexed[id]
    }

    /// Whole-setlist editing pays for the global index only when a selected
    /// cue is outside the clock's current scene. Ordinary clock views stay on
    /// their existing scene-scoped caches.
    func shot(id: UUID) -> Shot? { globalShotIndex.shots[id] }
    func sceneID(forShotID id: UUID, hint: UUID? = nil) -> UUID? {
        if let hint, shot(id: id, sceneID: hint) != nil { return hint }
        return globalShotIndex.scenes[id]
    }

    /// The upcoming portion starts at a binary-search boundary; current lanes
    /// use a cached scene interval index. Conductor IDs are only a hint because
    /// dispatch offset and publication cadence may differ from the display's
    /// raw frame. A long AUX shot remains visible with empty/stale hint IDs.
    func upcomingShots(sceneID: UUID?, sourceID: Int?, after frame: Int64, activeIDs: Set<UUID>, limit: Int = 25) -> [Shot] {
        guard let sceneID, limit > 0 else { return [] }
        let ordered: [Shot]
        if let sourceID {
            if sourceShots[sceneID] == nil {
                var grouped: [Int: [Shot]] = [:]
                for shot in enabled(in: sceneID) {
                    grouped[shot.sourceID, default: []].append(shot)
                    if let alternative = shot.alternativeSourceID, alternative != shot.sourceID { grouped[alternative, default: []].append(shot) }
                }
                sourceShots[sceneID] = grouped
            }
            ordered = sourceShots[sceneID]?[sourceID] ?? []
        } else { ordered = enabled(in: sceneID) }
        var lower = 0, upper = ordered.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if ordered[middle].startFrame <= frame { lower = middle + 1 } else { upper = middle }
        }
        if rawFrameIntervals[sceneID] == nil { rawFrameIntervals[sceneID] = ShotIntervalIndex(enabled(in: sceneID)) }
        let currentIDs = (rawFrameIntervals[sceneID]?.activeIDs(at: frame) ?? []).union(activeIDs)
        var result = currentIDs.compactMap { id -> Shot? in
            guard let current = shot(id: id, sceneID: sceneID) else { return nil }
            let end = current.startFrame.addingReportingOverflow(current.durationFrames)
            guard current.enabled, !end.overflow,
                  current.startFrame <= frame, end.partialValue > frame,
                  sourceID == nil || current.sourceID == sourceID || current.alternativeSourceID == sourceID else { return nil }
            return current
        }.sorted { $0.startFrame < $1.startFrame }
        if result.count >= limit { return Array(result.prefix(limit)) }
        result.reserveCapacity(min(limit, result.count + ordered.count - lower))
        while lower < ordered.count, result.count < limit {
            let candidate = ordered[lower], end = candidate.startFrame.addingReportingOverflow(candidate.durationFrames)
            if !end.overflow && end.partialValue > frame { result.append(candidate) }
            lower += 1
        }
        return result
    }

    private func enabled(in sceneID: UUID) -> [Shot] {
        if let cached = enabledShots[sceneID] { return cached }
        let filtered = shots(in: sceneID).filter(\.enabled)
        enabledShots[sceneID] = filtered
        return filtered
    }

    func currentMarker(sceneID: UUID?, at frame: Int64) -> TimelineMarker? {
        guard let sceneID else { return nil }
        let ordered = markers(in: sceneID), next = markerBoundary(ordered, after: frame)
        return next > 0 ? ordered[next - 1] : nil
    }

    func nextMarker(sceneID: UUID?, after frame: Int64) -> TimelineMarker? {
        guard let sceneID else { return nil }
        let ordered = markers(in: sceneID), next = markerBoundary(ordered, after: frame)
        return next < ordered.count ? ordered[next] : nil
    }

    private func markerBoundary(_ markers: [TimelineMarker], after frame: Int64) -> Int {
        var lower = 0, upper = markers.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if markers[middle].frame <= frame { lower = middle + 1 } else { upper = middle }
        }
        return lower
    }

    func nextProgramShot(sceneID: UUID?, after frame: Int64) -> Shot? {
        guard let sceneID else { return nil }
        let shots: [Shot]
        if let cached = programShots[sceneID] { shots = cached }
        else {
            shots = self.shots(in: sceneID).filter { $0.enabled && $0.route == .init() }
            programShots[sceneID] = shots
        }
        var lower = 0, upper = shots.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if shots[middle].startFrame <= frame { lower = middle + 1 } else { upper = middle }
        }
        return lower < shots.count ? shots[lower] : nil
    }
}
