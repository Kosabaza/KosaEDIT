import Foundation
import KosaCore

/// The editor owns this value, rather than a live binding to the clock-driven
/// selection. All targets are compared before a batch changes anything.
struct ShotDescriptionEditTarget: Identifiable, Equatable {
    var id: UUID { shotID }
    let shotID: UUID
    let sceneID: UUID
    let sourceID: Int
    let startFrame: Int64
    let title: String
    let notes: String
}

@MainActor extension AppStore {
    func openDescriptionWorkspace(_ mode: ShotDescriptionWorkspaceMode = .queue) {
        descriptionWorkspaceMode = mode; showShotDescriptionWorkspace = true
    }

    /// The description workspace follows an explicitly selected editing shot.
    /// Other cue selections and metadata commits keep their independent clock.
    /// Returns whether navigation ran, so the workspace can deduplicate loads.
    @discardableResult func selectDescriptionWorkspaceShot(_ target: ShotDescriptionEditTarget,
                                                           expectedProjectID: UUID,
                                                           expectedDocumentSessionID: UUID,
                                                           movePlayhead: Bool = true) -> Bool {
        guard project.id == expectedProjectID, documentSessionID == expectedDocumentSessionID,
              !projectDocumentActivity.isBusy,
              let owner = project.scenes.first(where: { $0.id == target.sceneID }),
              let shot = owner.shots.first(where: { $0.id == target.shotID }),
              shot.sourceID == target.sourceID, shot.startFrame == target.startFrame else { return false }
        selectCue(shot.id)
        guard movePlayhead, canEdit, canNavigateTimeline else { return false }
        // Selecting the owner disambiguates songs with repeated source TC.
        // Use the normal seek path, retaining internal playback and ARM policy.
        if sceneID != owner.id { selectScene(owner.id, seekToStart: false); selectCue(shot.id) }
        seek(shot.startFrame)
        return true
    }

    func shotDescriptionTargets(_ ids: Set<UUID>? = nil) -> [ShotDescriptionEditTarget] {
        var wanted = ids ?? selectedShotIDs
        if ids == nil, let selectedShotID { wanted.insert(selectedShotID) }
        guard !wanted.isEmpty else { return [] }
        return project.scenes.flatMap { scene in
            scene.shots.compactMap { shot -> ShotDescriptionEditTarget? in
                guard wanted.contains(shot.id) else { return nil }
                return .init(shotID: shot.id, sceneID: scene.id, sourceID: shot.sourceID,
                             startFrame: shot.startFrame, title: shot.title, notes: shot.notes)
            }
        }.sorted {
            if $0.startFrame != $1.startFrame { return $0.startFrame < $1.startFrame }
            if $0.sourceID != $1.sourceID { return $0.sourceID < $1.sourceID }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    /// A title and/or instruction for an entire selection is one metadata edit,
    /// including its recent-history update and optional review acknowledgement.
    @discardableResult func applyShotDescription(_ notes: String?, title: String? = nil,
                                                to targets: [ShotDescriptionEditTarget], expectedProjectID: UUID,
                                                expectedDocumentSessionID: UUID, clearReview: Bool = true) -> Bool {
        guard canEdit, !projectDocumentActivity.isBusy, project.id == expectedProjectID,
              documentSessionID == expectedDocumentSessionID, !targets.isEmpty,
              title != nil || notes != nil,
              Set(targets.map(\.shotID)).count == targets.count,
              title.map({ $0.utf8.count <= 65_536 }) ?? true,
              notes.map({ $0.utf8.count <= 65_536 }) ?? true else { return false }
        let expected = Dictionary(uniqueKeysWithValues: targets.map { ($0.shotID, $0) })
        var candidate = project, matched = 0
        for sceneIndex in candidate.scenes.indices {
            for shotIndex in candidate.scenes[sceneIndex].shots.indices {
                let shot = candidate.scenes[sceneIndex].shots[shotIndex]
                guard let target = expected[shot.id] else { continue }
                guard candidate.scenes[sceneIndex].id == target.sceneID, shot.sourceID == target.sourceID,
                      shot.startFrame == target.startFrame, shot.title == target.title, shot.notes == target.notes else { return false }
                if let notes { candidate.scenes[sceneIndex].shots[shotIndex].notes = notes }
                if let title { candidate.scenes[sceneIndex].shots[shotIndex].title = title }
                matched += 1
            }
        }
        guard matched == targets.count else { return false }
        if let notes, !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            candidate.shotDescriptionWorkspace = ShotDescriptionWorkspaceCatalog.remembering(notes,
                cameraIDs: Set(targets.map(\.sourceID)), in: candidate.shotDescriptionWorkspace)
        }
        if clearReview { candidate.shotDescriptionWorkspace.reviewShotIDs.removeAll { expected[$0] != nil } }
        return commitShotDescriptionMetadata(candidate, expectedProjectID: expectedProjectID,
                                             expectedDocumentSessionID: expectedDocumentSessionID)
    }

    @discardableResult func applyFavoriteDescription(_ favoriteID: UUID, to targets: [ShotDescriptionEditTarget],
                                                    expectedProjectID: UUID, expectedDocumentSessionID: UUID) -> Bool {
        guard let favorite = project.shotDescriptionWorkspace.favorites.first(where: { $0.id == favoriteID }),
              targets.allSatisfy({ favorite.applies(to: $0.sourceID) }) else { return false }
        return applyShotDescription(favorite.text, to: targets, expectedProjectID: expectedProjectID,
                                    expectedDocumentSessionID: expectedDocumentSessionID)
    }

    func saveShotDescriptionWorkspace(_ proposed: ShotDescriptionWorkspace, expectedProjectID: UUID,
                                      expectedWorkspace: ShotDescriptionWorkspace, expectedDocumentSessionID: UUID) throws {
        guard canEdit, !projectDocumentActivity.isBusy, project.id == expectedProjectID,
              documentSessionID == expectedDocumentSessionID,
              project.shotDescriptionWorkspace == expectedWorkspace else {
            throw ProjectIOError.invalid("The project changed or editing is locked. Reopen the description workspace.")
        }
        var candidate = project
        candidate.shotDescriptionWorkspace = try ShotDescriptionWorkspaceCatalog.validated(proposed,
            cameraIDs: Set(project.sources.map(\.id)), shotIDs: Set(project.scenes.flatMap(\.shots).map(\.id)))
        guard commitShotDescriptionMetadata(candidate, expectedProjectID: expectedProjectID,
                                            expectedDocumentSessionID: expectedDocumentSessionID) else {
            throw ProjectIOError.invalid("The project changed or editing is locked. Reopen the description workspace.")
        }
    }

    @discardableResult func copyPreviousCameraDescription(shotID: UUID? = nil, sceneID requestedSceneID: UUID? = nil) -> Bool {
        guard let id = shotID ?? selectedShotID,
              let owner = project.scenes.first(where: { scene in
                  (requestedSceneID == nil || scene.id == requestedSceneID) && scene.shots.contains { $0.id == id }
              }), let target = shotDescriptionTargets([id]).first,
              let previous = owner.shots.filter({ $0.sourceID == target.sourceID && $0.startFrame < target.startFrame && !$0.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
                .max(by: { lhs, rhs in lhs.startFrame == rhs.startFrame ? lhs.id.uuidString < rhs.id.uuidString : lhs.startFrame < rhs.startFrame }),
              !previous.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        return applyShotDescription(previous.notes, to: [target], expectedProjectID: project.id,
                                    expectedDocumentSessionID: documentSessionID)
    }

    @discardableResult func selectShotsForCamera(_ cameraID: Int, sceneID requestedSceneID: UUID? = nil) -> Bool {
        guard let id = requestedSceneID ?? sceneID,
              let owner = project.scenes.first(where: { $0.id == id }) else { return false }
        let ids = Set(owner.shots.filter { $0.sourceID == cameraID }.map(\.id))
        guard !ids.isEmpty else { return false }
        setTimelineShotSelection(ids)
        return true
    }

    func descriptionQueue(sceneID: UUID? = nil, cameraID: Int? = nil,
                          reasons: Set<ShotDescriptionReviewReason> = Set(ShotDescriptionReviewReason.allCases)) -> [ShotDescriptionQueueEntry] {
        ShotDescriptionReview.queue(in: project, sceneID: sceneID, cameraID: cameraID, reasons: reasons)
    }

    @discardableResult func setShotDescriptionReview(_ needed: Bool, shotIDs: Set<UUID>,
                                                    expectedProjectID: UUID, expectedDocumentSessionID: UUID) -> Bool {
        guard !shotIDs.isEmpty, shotIDs.isSubset(of: Set(project.scenes.flatMap(\.shots).map(\.id))) else { return false }
        var candidate = project
        if needed {
            let existing = Set(candidate.shotDescriptionWorkspace.reviewShotIDs)
            candidate.shotDescriptionWorkspace.reviewShotIDs += shotIDs.subtracting(existing).sorted { $0.uuidString < $1.uuidString }
        } else { candidate.shotDescriptionWorkspace.reviewShotIDs.removeAll { shotIDs.contains($0) } }
        return commitShotDescriptionMetadata(candidate, expectedProjectID: expectedProjectID,
                                             expectedDocumentSessionID: expectedDocumentSessionID)
    }

    /// Advances the editing context only. No seek, song selection, reference
    /// reload, LTC command, or conductor update is emitted by this operation.
    @discardableResult func stepDescriptionShot(_ direction: Int, from shotID: UUID? = nil,
                                               sceneID requestedSceneID: UUID? = nil, cameraID: Int? = nil,
                                               onlyNeedsDescription: Bool = false) -> UUID? {
        guard direction != 0 else { return nil }
        let origin = shotID ?? selectedShotID
        let ownerID = requestedSceneID ?? origin.flatMap { ownerSceneID(forShotID: $0) } ?? sceneID
        guard let ownerID, let owner = project.scenes.first(where: { $0.id == ownerID }) else { return nil }
        let queueIDs = onlyNeedsDescription ? Set(descriptionQueue(sceneID: ownerID, cameraID: cameraID).map(\.id)) : nil
        func precedes(_ lhs: Shot, _ rhs: Shot) -> Bool {
            if lhs.startFrame != rhs.startFrame { return lhs.startFrame < rhs.startFrame }
            if lhs.sourceID != rhs.sourceID { return lhs.sourceID < rhs.sourceID }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        let candidates = owner.shots.filter { shot in
            (cameraID == nil || shot.sourceID == cameraID) && (queueIDs.map { $0.contains(shot.id) } ?? true)
        }.sorted(by: precedes)
        guard !candidates.isEmpty else { return nil }
        let chosen: Shot?
        if let origin, let index = candidates.firstIndex(where: { $0.id == origin }) {
            let next = index + (direction > 0 ? 1 : -1)
            chosen = candidates.indices.contains(next) ? candidates[next] : nil
        } else if let origin, let old = owner.shots.first(where: { $0.id == origin }) {
            chosen = direction > 0 ? candidates.first { precedes(old, $0) } : candidates.last { precedes($0, old) }
        } else { chosen = direction > 0 ? candidates.first : candidates.last }
        guard let chosen else { return nil }
        setTimelineShotSelection([chosen.id], primaryID: chosen.id)
        return chosen.id
    }
}
