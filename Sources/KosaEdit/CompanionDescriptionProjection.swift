import Foundation
import KosaCore

/// Project-sized work is cached by document revision. Clock publications and
/// camera cuts only perform a dictionary lookup for the selected cue.
@MainActor final class CompanionDescriptionProjection {
    private var projectID: UUID?
    private var revision: UInt64?
    private var favorites: [[String: Any]] = []
    private var queue: [String: Any] = [:]
    private var cues: [UUID: [String: Any]] = [:]
    private var reviewIDs: Set<UUID> = []

    func snapshot(project: ShowProject, revision: UInt64, selectedCueID: UUID?) -> (favorites: [[String: Any]], queue: [String: Any], selectedCue: [String: Any], reviewIDs: Set<UUID>) {
        if projectID != project.id || self.revision != revision {
            projectID = project.id; self.revision = revision
            let reviews = Set(project.shotDescriptionWorkspace.reviewShotIDs)
            reviewIDs = reviews
            favorites = project.shotDescriptionWorkspace.favorites.prefix(ShotDescriptionWorkspaceCatalog.maximumFavorites).map { favorite in
                ["id": favorite.id.uuidString, "name": String(favorite.name.prefix(80)), "slot": favorite.shortcutSlot as Any? ?? NSNull(),
                 "cameraIDs": favorite.cameraIDs, "appliesToAllCameras": favorite.appliesToAllCameras]
            }
            let shots = project.scenes.flatMap(\.shots)
            let cameras = Dictionary(project.sources.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            // Counts do not require a sorted queue or copied queue entries.
            let remaining = shots.reduce(0) { count, shot in
                count + (ShotDescriptionReview.reasons(for: shot, camera: cameras[shot.sourceID], reviewShotIDs: reviews).isEmpty ? 0 : 1)
            }
            let completed = max(0, shots.count - remaining)
            queue = ["scope": "project", "remaining": remaining, "total": shots.count, "completed": completed,
                     "progress": shots.isEmpty ? 1.0 : Double(completed) / Double(shots.count)]
            cues = Dictionary(shots.map { shot in
                (shot.id, ["id": shot.id.uuidString, "camera": shot.sourceID, "notes": shot.notes, "needsReview": reviews.contains(shot.id)] as [String: Any])
            }, uniquingKeysWith: { first, _ in first })
        }
        return (favorites, queue, selectedCueID.flatMap { cues[$0] } ?? [:], reviewIDs)
    }
}
