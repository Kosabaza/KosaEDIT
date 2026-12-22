import Foundation

/// A one-pass operator decision. Its ID is a nonce, not the persistent shot ID.
public struct CameraChoiceRequest: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let projectID: UUID
    public let sceneID: UUID
    public let shotID: UUID
    public let primarySourceID: Int
    public let alternativeSourceID: Int
    public let startFrame: Int64
    public let showFrame: Int64
    public let route: SwitcherRoute
    public let transition: TransitionKind
    public let title: String
    public init(id: UUID = UUID(), projectID: UUID, sceneID: UUID, shot: Shot, showFrame: Int64) {
        self.id = id; self.projectID = projectID; self.sceneID = sceneID; shotID = shot.id
        primarySourceID = shot.sourceID; alternativeSourceID = shot.alternativeSourceID ?? shot.sourceID
        startFrame = shot.startFrame; self.showFrame = showFrame; route = shot.route
        transition = shot.transition; title = shot.title
    }
}

/// Immutable interval index. Clock ticks inspect only currently open decision
/// windows, never scan all the shots on a large show.
public struct CameraChoiceSchedule: Sendable {
    public struct Candidate: Equatable, Sendable {
        public let sceneID: UUID
        public let shot: Shot
        public let openingFrame: Int64
    }
    private var values: [Candidate]
    private let maximumEnds: [Int64]
    public init(project: ShowProject) {
        values = project.scenes.flatMap { scene in
            scene.shots.compactMap { shot -> Candidate? in
                guard shot.enabled, shot.route.kind == .program, let alternative = shot.alternativeSourceID,
                      alternative != shot.sourceID, shot.cameraChoiceLeadSeconds.isFinite,
                      (0...120).contains(shot.cameraChoiceLeadSeconds), shot.startFrame >= 0 else { return nil }
                let lead = Int64((shot.cameraChoiceLeadSeconds * project.frameRate.actual).rounded(.up))
                return Candidate(sceneID: scene.id, shot: shot, openingFrame: max(0, shot.startFrame - lead))
            }
        }.sorted { a, b in
            if a.openingFrame != b.openingFrame { return a.openingFrame < b.openingFrame }
            if a.shot.startFrame != b.shot.startFrame { return a.shot.startFrame < b.shot.startFrame }
            return a.shot.id.uuidString < b.shot.id.uuidString
        }
        var maximum = Int64.min
        maximumEnds = values.map { maximum = max(maximum, $0.shot.startFrame); return maximum }
    }
    /// Descriptive edits do not start a new decision pass. Refresh only titles
    /// while retaining the sorted window geometry and its prefix index. This
    /// runs when the project changes, never on the high-frequency clock tick.
    public mutating func refreshTitles(from project: ShowProject) {
        guard !values.isEmpty else { return }
        let scheduledIDs = Set(values.map { $0.shot.id })
        var titles: [UUID: String] = [:]
        for scene in project.scenes {
            for shot in scene.shots where scheduledIDs.contains(shot.id) { titles[shot.id] = shot.title }
        }
        for index in values.indices {
            let candidate = values[index]
            guard let title = titles[candidate.shot.id], title != candidate.shot.title else { continue }
            var shot = candidate.shot; shot.title = title
            values[index] = Candidate(sceneID: candidate.sceneID, shot: shot, openingFrame: candidate.openingFrame)
        }
    }
    public func candidates(at frame: Int64, sceneID: UUID?, autoScene: Bool) -> [Candidate] {
        var lower = 0, upper = values.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if values[middle].openingFrame <= frame { lower = middle + 1 } else { upper = middle }
        }
        var result: [Candidate] = [], index = lower
        while index > 0, maximumEnds[index - 1] > frame {
            index -= 1
            let value = values[index]
            if value.shot.startFrame > frame, autoScene || value.sceneID == sceneID { result.append(value) }
        }
        return result.sorted {
            if $0.shot.startFrame != $1.shot.startFrame { return $0.shot.startFrame < $1.shot.startFrame }
            if $0.shot.route.index != $1.shot.route.index { return $0.shot.route.index < $1.shot.route.index }
            return $0.shot.id.uuidString < $1.shot.id.uuidString
        }
    }
}
