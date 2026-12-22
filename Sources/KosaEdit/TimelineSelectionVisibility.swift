import Foundation
import CoreGraphics
import KosaCore

struct TimelineSelectionVisibility {
    let selected: [TimelineSelectedShot]
    let visibleIDs: Set<UUID>
    let hiddenIDs: Set<UUID>
    let songCount: Int
    let requiresWholeSetlist: Bool

    init(project: ShowProject, selectedIDs: Set<UUID>, sceneID: UUID?, wholeSetlist: Bool, cameras: Bool) {
        var selected: [TimelineSelectedShot] = [], visible = Set<UUID>(), songs = Set<UUID>()
        let sources = Set(project.sources.map(\.id))
        for scene in project.scenes {
            for shot in scene.shots where selectedIDs.contains(shot.id) {
                selected.append(.init(sceneID: scene.id, shot: shot)); songs.insert(scene.id)
                // A shot outside its displayed song segment cannot be reached
                // by scrolling. Count it as hidden, even in the selected song.
                let intersectsSegment = shot.startFrame < scene.startFrame + scene.durationFrames && shot.endFrame > scene.startFrame
                if (wholeSetlist || scene.id == sceneID) && intersectsSegment &&
                    (!cameras || sources.contains(shot.sourceID)) &&
                    !project.timelineLanes.isHidden(sourceID: cameras ? shot.sourceID : nil, route: shot.route) {
                    visible.insert(shot.id)
                }
            }
        }
        self.selected = selected; visibleIDs = visible
        hiddenIDs = Set(selected.map(\.shot.id)).subtracting(visible); songCount = songs.count
        requiresWholeSetlist = selected.contains { $0.sceneID != sceneID }
    }
}

@MainActor extension AppStore {
    func timelineSelectionVisibility(wholeSetlist: Bool, cameras: Bool) -> TimelineSelectionVisibility {
        var ids = selectedShotIDs
        if let selectedShotID { ids.insert(selectedShotID) }
        return .init(project: project, selectedIDs: ids, sceneID: sceneID, wholeSetlist: wholeSetlist, cameras: cameras)
    }
    /// Changes selection only: no shot mutation, Undo entry, seek, scene
    /// transition, or hardware command is involved.
    func removeHiddenTimelineSelection(wholeSetlist: Bool, cameras: Bool) {
        let visibility = timelineSelectionVisibility(wholeSetlist: wholeSetlist, cameras: cameras)
        setTimelineShotSelection(visibility.visibleIDs, primaryID: selectedShotID)
    }
    func revealSelectedTimelineLanes(cameras: Bool) {
        var lanes = project.timelineLanes
        for selected in timelineSelectedShots {
            lanes.hiddenLaneIDs.remove(TimelineLaneConfiguration.key(sourceID: nil, route: selected.shot.route))
            if cameras { lanes.hiddenLaneIDs.remove(TimelineLaneConfiguration.key(sourceID: selected.shot.sourceID, route: selected.shot.route)) }
        }
        if lanes != project.timelineLanes { commitTimelineLaneConfiguration(lanes) }
    }
}
