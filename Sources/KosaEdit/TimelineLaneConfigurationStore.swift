import SwiftUI
import KosaCore

extension AppStore {
    func canEditTimelineShot(_ shot: Shot) -> Bool {
        canEdit && !project.timelineLanes.isLocked(sourceID: shot.sourceID, route: shot.route)
    }
    func validateTimelineLaneEdits(_ shots: [Shot]) throws {
        guard canEdit, shots.allSatisfy({ canEditTimelineShot($0) }) else {
            throw ProjectIOError.invalid("One or more selected timeline lanes are locked. Unlock them before editing.")
        }
    }
    /// Whole-song commands and Replace Range must protect every affected lane,
    /// including a locked neighbouring shot that would be removed implicitly.
    func validateTimelineChanges(in candidate: ShowProject) throws {
        guard !project.timelineLanes.lockedLaneIDs.isEmpty else { return }
        var before: [UUID: TimelineSelectedShot] = [:], after: [UUID: TimelineSelectedShot] = [:]
        for scene in project.scenes { for shot in scene.shots { before[shot.id] = .init(sceneID: scene.id, shot: shot) } }
        for scene in candidate.scenes { for shot in scene.shots { after[shot.id] = .init(sceneID: scene.id, shot: shot) } }
        for original in before.values where project.timelineLanes.isLocked(sourceID: original.shot.sourceID, route: original.shot.route) {
            guard after[original.shot.id] == original else { throw ProjectIOError.invalid("One or more selected timeline lanes are locked. Unlock them before editing.") }
        }
        for changed in after.values where project.timelineLanes.isLocked(sourceID: changed.shot.sourceID, route: changed.shot.route) {
            guard before[changed.shot.id] == changed else { throw ProjectIOError.invalid("One or more selected timeline lanes are locked. Unlock them before editing.") }
        }
    }
    func setTimelineLaneLocked(_ locked: Bool, sourceID: Int?, route: SwitcherRoute) {
        guard canEdit else { return }
        let key = TimelineLaneConfiguration.key(sourceID: sourceID, route: route)
        var configuration = project.timelineLanes
        if locked { configuration.lockedLaneIDs.insert(key) }
        else { configuration.lockedLaneIDs.remove(key) }
        commitTimelineLaneConfiguration(configuration)
    }
    func setTimelineLaneHidden(_ hidden: Bool, sourceID: Int?, route: SwitcherRoute) {
        guard canEdit else { return }
        let key = TimelineLaneConfiguration.key(sourceID: sourceID, route: route)
        var configuration = project.timelineLanes
        if hidden { configuration.hiddenLaneIDs.insert(key) }
        else { configuration.hiddenLaneIDs.remove(key) }
        commitTimelineLaneConfiguration(configuration)
    }
    var timelineSelectedShots: [TimelineSelectedShot] {
        var ids = selectedShotIDs
        if let selectedShotID { ids.insert(selectedShotID) }
        var result: [TimelineSelectedShot] = []
        for scene in project.scenes {
            for shot in scene.shots where ids.contains(shot.id) {
                result.append(.init(sceneID: scene.id, shot: shot))
            }
        }
        return result.sorted { left, right in
            if left.shot.startFrame != right.shot.startFrame { return left.shot.startFrame < right.shot.startFrame }
            return left.shot.id.uuidString < right.shot.id.uuidString
        }
    }
}

