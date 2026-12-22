import Foundation
import KosaCore

struct TimelineLane: Identifiable {
    let source: CameraSource?
    let route: SwitcherRoute
    let id: String
    init(source: CameraSource?, route: SwitcherRoute) {
        self.source = source; self.route = route
        id = Self.key(sourceID: source?.id, route: route)
    }
    static func key(sourceID: Int?, route: SwitcherRoute) -> String {
        "\(sourceID.map(String.init) ?? "route")-\(route.kind.rawValue)-\(route.index)"
    }
}

/// Indexes used by a rendered timeline. Frame/clock updates do not rebuild this
/// data; its revision belongs to project editing, rather than playback.
struct TimelineRenderData {
    let scenes: [ShowScene]
    let sceneLookup: [UUID: ShowScene]
    let projection: TimelineProjection
    let lanes: [TimelineLane]
    let cameraRows: [Int]
    let laneRows: [String: Int]
    let sources: [Int: CameraSource]
    let laneShots: [UUID: [String: [Shot]]]
    let markerEdges: [UUID: [Int64]]
    let sceneRouteShots: [UUID: [SwitcherRoute: [Shot]]]
    let globalRouteShots: [SwitcherRoute: [Shot]]
    let autoScene: Bool
    let shotIndexes: [UUID: [String: TimelineShotIndex]]
    let sortedMarkers: [UUID: [TimelineMarker]]
    let reindexedSceneCount: Int

    init(project: ShowProject, sceneID: UUID?, wholeSetlist: Bool, cameras: Bool, reusing previous: TimelineRenderData? = nil) {
        scenes = wholeSetlist ? project.scenes : project.scenes.first(where: { $0.id == sceneID }).map { [$0] } ?? []
        projection = TimelineProjection(scenes: scenes)
        sceneLookup = Dictionary(scenes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        sources = Dictionary(project.sources.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        autoScene = project.settings.autoScene
        let allShots = scenes.flatMap(\.shots)
        let routeOrder: (SwitcherRoute, SwitcherRoute) -> Bool = { $0.label < $1.label }
        if cameras {
            let bySource = Dictionary(grouping: allShots, by: \.sourceID)
            lanes = project.sources.flatMap { source in
                let routes = bySource[source.id].map { Array(Set($0.map(\.route))).sorted(by: routeOrder) } ?? [.init()]
                return routes.map { TimelineLane(source: source, route: $0) }
            }
        } else {
            let routes = Array(Set(allShots.map(\.route))).sorted(by: routeOrder)
            lanes = (routes.isEmpty ? [.init()] : routes).map { TimelineLane(source: nil, route: $0) }
        }
        cameraRows = lanes.compactMap { $0.source?.id }
        laneRows = Dictionary(lanes.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        var rows: [UUID: [String: [Shot]]] = [:]
        var edges: [UUID: [Int64]] = [:]
        var routes: [UUID: [SwitcherRoute: [Shot]]] = [:]
        var indexes: [UUID: [String: TimelineShotIndex]] = [:]
        var markers: [UUID: [TimelineMarker]] = [:]
        var reindexed = 0
        for scene in scenes {
            if previous?.sceneLookup[scene.id] == scene, let previous {
                rows[scene.id] = previous.laneShots[scene.id]; edges[scene.id] = previous.markerEdges[scene.id]
                routes[scene.id] = previous.sceneRouteShots[scene.id]; indexes[scene.id] = previous.shotIndexes[scene.id]
                markers[scene.id] = previous.sortedMarkers[scene.id]
                continue
            }
            reindexed += 1
            rows[scene.id] = Dictionary(grouping: scene.shots) { TimelineLane.key(sourceID: cameras ? $0.sourceID : nil, route: $0.route) }
            edges[scene.id] = scene.shots.flatMap { [$0.startFrame, $0.endFrame] }.sorted()
            routes[scene.id] = Dictionary(grouping: scene.shots, by: \.route)
            indexes[scene.id] = rows[scene.id]?.mapValues(TimelineShotIndex.init)
            markers[scene.id] = scene.markers.sorted { $0.frame < $1.frame }
        }
        reindexedSceneCount = reindexed
        laneShots = rows; markerEdges = edges; sceneRouteShots = routes
        shotIndexes = indexes; sortedMarkers = markers
        globalRouteShots = project.settings.autoScene ? Dictionary(grouping: project.scenes.flatMap(\.shots), by: \.route) : [:]
    }

    func neighbours(sceneID: UUID, route: SwitcherRoute) -> [Shot] {
        (autoScene ? globalRouteShots[route] : sceneRouteShots[sceneID]?[route]) ?? []
    }

    /// Text, colours and media do not change interval geometry. Reuse sorted
    /// indices and bounds instead of sorting/grouping every lane after typing.
    init(updatingMetadata previous: TimelineRenderData, project: ShowProject) {
        let sceneIDs = Set(previous.scenes.map(\.id))
        scenes = project.scenes.filter { sceneIDs.contains($0.id) }
        sceneLookup = Dictionary(scenes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let updatedSources = Dictionary(project.sources.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        sources = updatedSources
        let shots = Dictionary(project.scenes.lazy.flatMap(\.shots).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        func refreshed(_ values: [Shot]) -> [Shot] { values.map { shots[$0.id] ?? $0 } }
        lanes = previous.lanes.map { TimelineLane(source: $0.source.flatMap { updatedSources[$0.id] }, route: $0.route) }
        reindexedSceneCount = 0
        projection = previous.projection; cameraRows = previous.cameraRows; laneRows = previous.laneRows
        markerEdges = previous.markerEdges; autoScene = previous.autoScene
        laneShots = previous.laneShots.mapValues { $0.mapValues(refreshed) }
        sceneRouteShots = previous.sceneRouteShots.mapValues { $0.mapValues(refreshed) }
        globalRouteShots = previous.globalRouteShots.mapValues(refreshed)
        shotIndexes = previous.shotIndexes.mapValues { $0.mapValues { $0.updatingMetadata(shots) } }
        let markers = Dictionary(project.scenes.lazy.flatMap(\.markers).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        sortedMarkers = previous.sortedMarkers.mapValues { values in
            return values.map { markers[$0.id] ?? $0 }
        }
    }

    func visibleShots(sceneID: UUID, laneID: String, frames: Range<Int64>, retaining selected: UUID?) -> [Shot] {
        shotIndexes[sceneID]?[laneID]?.intersecting(frames, retaining: selected) ?? []
    }

    func visibleMarkers(sceneID: UUID, frames: Range<Int64>) -> ArraySlice<TimelineMarker> {
        guard let values = sortedMarkers[sceneID] else { return [] }
        let first = timelineLowerBound(values) { $0.frame < frames.lowerBound }
        let end = timelineLowerBound(values) { $0.frame < frames.upperBound }
        return values[first..<end]
    }

    func visibleSegments(frames: Range<Int64>) -> ArraySlice<TimelineProjection.Segment> {
        let values = projection.segments
        let first = timelineLowerBound(values) { $0.visualEnd <= frames.lowerBound }
        let end = timelineLowerBound(values) { $0.visualStart < frames.upperBound }
        return values[first..<max(first, end)]
    }
}

/// Prefix maximum end times also find a long shot beginning before the viewport,
/// including imported timelines containing overlapping intervals.
struct TimelineShotIndex {
    let shots: [Shot]
    private let maximumEnds: [Int64]
    private let byID: [UUID: Int]

    init(_ values: [Shot]) {
        shots = values.sorted { $0.startFrame < $1.startFrame }
        var maximum = Int64.min
        maximumEnds = shots.map { maximum = max(maximum, $0.endFrame); return maximum }
        byID = Dictionary(shots.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
    }

    func intersecting(_ frames: Range<Int64>, retaining selected: UUID? = nil) -> [Shot] {
        let first = timelineLowerBound(maximumEnds) { $0 <= frames.lowerBound }
        let end = timelineLowerBound(shots) { $0.startFrame < frames.upperBound }
        var result = shots[first..<max(first, end)].filter { $0.endFrame > frames.lowerBound }
        if let selected, let index = byID[selected], !(shots[index].startFrame < frames.upperBound && shots[index].endFrame > frames.lowerBound) { result.append(shots[index]) }
        return result
    }

    func shot(id: UUID) -> Shot? { byID[id].map { shots[$0] } }

    private init(shots: [Shot], maximumEnds: [Int64], byID: [UUID: Int]) {
        self.shots = shots; self.maximumEnds = maximumEnds; self.byID = byID
    }
    func updatingMetadata(_ values: [UUID: Shot]) -> Self {
        .init(shots: shots.map { values[$0.id] ?? $0 }, maximumEnds: maximumEnds, byID: byID)
    }
}

/// Keep mouse controls at every zoom when the viewport has few shots. Dense
/// overviews retain wide blocks; the view can add one selected narrow shot.
struct TimelineInteractiveShotPlan {
    static let maximumBlocks = 256
    let usesOverview: Bool
    let shots: [Shot]
    static func budget(lanes: Int, segments: Int) -> Int {
        let slots = max(1, lanes).multipliedReportingOverflow(by: max(1, segments))
        return slots.overflow ? 0 : maximumBlocks / max(1, slots.partialValue)
    }
    init(shots: [Shot], pixelsPerFrame: Double, budget: Int = maximumBlocks) {
        let limit = max(0, min(Self.maximumBlocks, budget))
        usesOverview = shots.count > limit
        if usesOverview {
            self.shots = Array(shots.lazy.filter { Double($0.durationFrames) * pixelsPerFrame >= 26 }.prefix(max(0, limit - 1)))
        } else { self.shots = shots }
    }
}

final class TimelineRenderCache {
    private struct Key: Equatable {
        let projectID: UUID
        let revision: UInt64
        let sceneID: UUID?
        let wholeSetlist: Bool
        let cameras: Bool
    }
    private var key: Key?
    private var value: TimelineRenderData?
    private var projectSnapshot: ShowProject?
    private(set) var rebuildCount = 0
    private(set) var metadataRefreshCount = 0

    func resolve(project: ShowProject, revision: UInt64, sceneID: UUID?, wholeSetlist: Bool, cameras: Bool) -> TimelineRenderData {
        let next = Key(projectID: project.id, revision: revision, sceneID: wholeSetlist ? nil : sceneID, wholeSetlist: wholeSetlist, cameras: cameras)
        if key == next, let value { return value }
        if let key, key.projectID == next.projectID, key.sceneID == next.sceneID,
           key.wholeSetlist == next.wholeSetlist, key.cameras == next.cameras,
           let previous = projectSnapshot, let value, Self.sameGeometry(previous, project) {
            let refreshed = TimelineRenderData(updatingMetadata: value, project: project)
            self.value = refreshed; self.key = next; projectSnapshot = project; metadataRefreshCount += 1
            return refreshed
        }
        let reuse = key.map { $0.projectID == next.projectID && $0.sceneID == next.sceneID && $0.wholeSetlist == next.wholeSetlist && $0.cameras == next.cameras } == true ? self.value : nil
        let value = TimelineRenderData(project: project, sceneID: sceneID, wholeSetlist: wholeSetlist, cameras: cameras, reusing: reuse)
        self.value = value; key = next; projectSnapshot = project; rebuildCount += 1
        return value
    }

    private static func sameGeometry(_ lhs: ShowProject, _ rhs: ShowProject) -> Bool {
        guard lhs.frameRate == rhs.frameRate, lhs.settings.autoScene == rhs.settings.autoScene,
              lhs.sources.map(\.id) == rhs.sources.map(\.id), lhs.scenes.count == rhs.scenes.count else { return false }
        for (a, b) in zip(lhs.scenes, rhs.scenes) {
            guard a.id == b.id, a.startFrame == b.startFrame, a.durationFrames == b.durationFrames,
                  a.shots.count == b.shots.count, a.markers.count == b.markers.count else { return false }
            for (x, y) in zip(a.shots, b.shots) {
                guard x.id == y.id, x.sourceID == y.sourceID, x.route == y.route,
                      x.startFrame == y.startFrame, x.durationFrames == y.durationFrames else { return false }
            }
            for (x, y) in zip(a.markers, b.markers) {
                guard x.id == y.id, x.frame == y.frame else { return false }
            }
        }
        return true
    }
}
