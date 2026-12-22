import Foundation
import KosaCore

@MainActor extension AppStore {
    /// Companion uses the same timeline navigation and metadata commit paths as
    /// the local editor. It cannot bypass LTC, REC, ARM editing or document locks.
    func performTimelineCompanionCommand(_ command: RemoteCommand) -> RemoteCommandResult {
        switch command {
        case let .navigateTimeline(direction, wholeSetlist):
            guard canNavigateTimeline else { return .conflict("Stop following LTC and switch recording before navigating the timeline.") }
            guard navigateTimeline(direction.timelineDirection, wholeSetlist: wholeSetlist) != nil else {
                return .conflict("No frame or cut in this direction.")
            }
        case .editCue(let edit):
            guard edit.projectID == project.id, edit.documentSessionID == documentSessionID else {
                return .conflict("The project changed or was reopened. Refresh Companion feedback before editing.")
            }
            guard canEdit, !projectDocumentActivity.isBusy else {
                return .conflict("Editing is locked or the project is busy. Enable editing locally first.")
            }
            guard let owner = project.scenes.first(where: { $0.shots.contains { $0.id == edit.cueID } }),
                  let shot = owner.shots.first(where: { $0.id == edit.cueID }) else { return .rejected("Cue does not exist.") }
            guard edit.title != nil || edit.notes != nil,
                  (edit.title != nil) == (edit.expectedTitle != nil), (edit.notes != nil) == (edit.expectedNotes != nil),
                  [edit.title, edit.notes, edit.expectedTitle, edit.expectedNotes].allSatisfy({ ($0?.utf8.count ?? 0) <= 65_536 }) else {
                return .rejected("Provide title/expectedTitle and/or notes/expectedNotes, at most 65536 UTF-8 bytes each.")
            }
            guard edit.expectedTitle == nil || edit.expectedTitle == shot.title,
                  edit.expectedNotes == nil || edit.expectedNotes == shot.notes else {
                return .conflict("Cue metadata changed. Refresh Companion feedback before replacing it.")
            }
            guard updateShotText(edit.title, notes: edit.notes, shotID: edit.cueID, sceneID: owner.id,
                projectID: edit.projectID, expectedTitle: edit.expectedTitle, expectedNotes: edit.expectedNotes,
                expectedDocumentSessionID: edit.documentSessionID) else { return .conflict("Cue metadata could not be updated.") }
        case .cameraDefaultTitle(let edit):
            guard edit.projectID == project.id, edit.documentSessionID == documentSessionID else {
                return .conflict("The project changed or was reopened. Refresh Companion feedback before editing.")
            }
            guard canEdit, !projectDocumentActivity.isBusy else { return .conflict("Editing is locked or the project is busy. Enable editing locally first.") }
            guard let camera = source(edit.sourceID) else { return .rejected("Camera does not exist.") }
            guard camera.defaultShotTitle == edit.expectedTitle else { return .conflict("The camera default changed. Refresh Companion feedback before replacing it.") }
            guard (try? SourceEditing.normalizedDefaultShotTitle(edit.title)) != nil,
                  (try? SourceEditing.normalizedDefaultShotTitle(edit.expectedTitle)) != nil else { return .rejected("Use a single line of at most 4096 UTF-8 bytes for camera default names.") }
            guard updateSourceDefaultShotTitle(edit.sourceID, to: edit.title, projectID: edit.projectID, expectedTitle: edit.expectedTitle) else {
                return .conflict("The camera default could not be updated.")
            }
        case .applyDescriptionFavorite(let edit):
            if let rejection = descriptionCommandGuard(projectID: edit.projectID, sessionID: edit.documentSessionID) { return rejection }
            guard edit.expectedNotes.utf8.count <= 65_536,
                  let target = shotDescriptionTargets([edit.cueID]).first else { return .rejected("Cue does not exist or description comparison exceeds 65536 UTF-8 bytes.") }
            guard target.notes == edit.expectedNotes else { return .conflict("Cue description changed. Refresh Companion feedback.") }
            guard let favorite = project.shotDescriptionWorkspace.favorites.first(where: { $0.id == edit.favoriteID }),
                  favorite.applies(to: target.sourceID) else { return .rejected("Favorite does not exist or is not assigned to this camera.") }
            guard applyFavoriteDescription(edit.favoriteID, to: [target], expectedProjectID: edit.projectID,
                                           expectedDocumentSessionID: edit.documentSessionID) else { return .conflict("Favorite description could not be applied.") }
        case .copyPreviousDescription(let edit):
            if let rejection = descriptionCommandGuard(projectID: edit.projectID, sessionID: edit.documentSessionID) { return rejection }
            guard edit.expectedNotes.utf8.count <= 65_536,
                  let target = shotDescriptionTargets([edit.cueID]).first else { return .rejected("Cue does not exist or description comparison exceeds 65536 UTF-8 bytes.") }
            guard target.notes == edit.expectedNotes else { return .conflict("Cue description changed. Refresh Companion feedback.") }
            guard copyPreviousCameraDescription(shotID: edit.cueID, sceneID: target.sceneID) else { return .conflict("No earlier cue of the same camera with a description in this song, or editing is unavailable.") }
        case .descriptionReview(let edit):
            if let rejection = descriptionCommandGuard(projectID: edit.projectID, sessionID: edit.documentSessionID) { return rejection }
            guard !shotDescriptionTargets([edit.cueID]).isEmpty else { return .rejected("Cue does not exist.") }
            guard project.shotDescriptionWorkspace.reviewShotIDs.contains(edit.cueID) == edit.expectedReview else {
                return .conflict("Cue review flag changed. Refresh Companion feedback.")
            }
            guard setShotDescriptionReview(edit.review, shotIDs: [edit.cueID], expectedProjectID: edit.projectID,
                                           expectedDocumentSessionID: edit.documentSessionID) else { return .conflict("Review flag could not be changed.") }
        case .descriptionQueue(let navigation):
            guard navigation.projectID == project.id, navigation.documentSessionID == documentSessionID,
                  !projectDocumentActivity.isBusy else { return .conflict("The project changed, was reopened, or is busy. Refresh Companion feedback.") }
            guard navigation.expectedSelectedCueID == selectedShotID else { return .conflict("Selected cue changed. Refresh Companion feedback.") }
            let queue = descriptionQueue()
            guard !queue.isEmpty else { return .conflict("All shots have descriptions and no shots require review.") }
            let chosen: ShotDescriptionQueueEntry?
            if let selectedShotID, let index = queue.firstIndex(where: { $0.id == selectedShotID }) {
                let next = index + (navigation.forward ? 1 : -1)
                chosen = queue.indices.contains(next) ? queue[next] : nil
            } else if let selectedShotID, let target = shotDescriptionTargets([selectedShotID]).first {
                let origin = (target.startFrame, target.sceneID.uuidString, target.sourceID, target.shotID.uuidString)
                chosen = navigation.forward
                    ? queue.first { origin < ($0.shot.startFrame, $0.sceneID.uuidString, $0.shot.sourceID, $0.id.uuidString) }
                    : queue.last { ($0.shot.startFrame, $0.sceneID.uuidString, $0.shot.sourceID, $0.id.uuidString) < origin }
            } else { chosen = navigation.forward ? queue.first : queue.last }
            guard let chosen else { return .conflict("No further shot to describe in this direction.") }
            setTimelineShotSelection([chosen.id], primaryID: chosen.id)
        default: return .rejected("Unsupported timeline command.")
        }
        publishRemote()
        return .accepted
    }

    private func descriptionCommandGuard(projectID: UUID, sessionID: UUID) -> RemoteCommandResult? {
        guard projectID == project.id, sessionID == documentSessionID else {
            return .conflict("The project changed or was reopened. Refresh Companion feedback before editing.")
        }
        guard canEdit, !projectDocumentActivity.isBusy else {
            return .conflict("Editing is locked or the project is busy. Enable editing locally first.")
        }
        return nil
    }
}
