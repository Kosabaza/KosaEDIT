import Foundation
import KosaCore

extension AppStore {
    /// Deliberate navigation is separate from selecting an editing context.
    /// Internal playback keeps running at its current J/K/L speed after a jump.
    @discardableResult func navigateToSetlistSong(_ id: UUID) -> Bool {
        guard canNavigateTimeline, !recording, !projectDocumentActivity.isBusy,
              let target = project.scenes.first(where: { $0.id == id }) else { return false }
        selectScene(id, seekToStart: false)
        seek(target.startFrame)
        return true
    }

    @discardableResult func updateSetlistSong(_ id: UUID, edit: SetlistSongEdit) -> Bool {
        guard canEdit else { return setlistEditingLocked() }
        do {
            let previous = project.scenes.first { $0.id == id }
            let edited = try SetlistEditing.editing(id, in: project, edit: edit)
            try validateTimelineChanges(in: edited)
            mutate { $0 = edited }
            if id == sceneID, let previous, let next = edited.scenes.first(where: { $0.id == id }),
               previous.startFrame != next.startFrame || previous.durationFrames != next.durationFrames || previous.videoClip != next.videoClip {
                loadMedia()
            }
            return true
        } catch { errorMessage = tr(error.localizedDescription); return false }
    }

    @discardableResult func addSetlistSong(after id: UUID? = nil) -> UUID? {
        guard canEdit else { _ = setlistEditingLocked(); return nil }
        do {
            let day = project.frameRate.framesPerDay
            let lastEnd = project.scenes.compactMap { scene -> Int64? in
                guard scene.startFrame >= 0, scene.durationFrames > 0, scene.startFrame < day,
                      scene.durationFrames <= day - scene.startFrame else { return nil }
                return scene.startFrame + scene.durationFrames
            }.max()
            let start = lastEnd ?? Timecode.normalized(frame, rate: project.frameRate)
            guard start < day else { throw SetlistEditingError.invalidRange }
            let duration = min(Int64((180 * project.frameRate.actual).rounded()), day - start)
            let edited = try SetlistEditing.adding(to: project, name: tr("Song") + " \(project.scenes.count + 1)",
                                                  startFrame: start, durationFrames: duration, after: id)
            let existingIDs = Set(project.scenes.map(\.id))
            let newID = edited.scenes.first { !existingIDs.contains($0.id) }?.id
            mutate { $0 = edited }
            if let newID { selectScene(newID, seekToStart: !playing && !ltcActive) }
            return newID
        } catch { errorMessage = tr(error.localizedDescription); return nil }
    }

    @discardableResult func duplicateSetlistSong(_ id: UUID) -> UUID? {
        guard canEdit else { _ = setlistEditingLocked(); return nil }
        do {
            guard let scene = project.scenes.first(where: { $0.id == id }) else { throw SetlistEditingError.missingSong }
            let day = project.frameRate.framesPerDay
            let start = project.scenes.compactMap { scene -> Int64? in
                guard scene.startFrame >= 0, scene.durationFrames > 0, scene.startFrame < day,
                      scene.durationFrames <= day - scene.startFrame else { return nil }
                return scene.startFrame + scene.durationFrames
            }.max() ?? 0
            let edited = try SetlistEditing.duplicating(id, in: project, startFrame: start, name: scene.name + " · " + tr("Copy"))
            try validateTimelineChanges(in: edited)
            let existingIDs = Set(project.scenes.map(\.id))
            let newID = edited.scenes.first { !existingIDs.contains($0.id) }?.id
            mutate { $0 = edited }
            if let newID { selectScene(newID, seekToStart: !playing && !ltcActive) }
            return newID
        } catch { errorMessage = tr(error.localizedDescription); return nil }
    }

    @discardableResult func removeSetlistSong(_ id: UUID) -> Bool {
        guard canEdit else { return setlistEditingLocked() }
        do {
            guard let index = project.scenes.firstIndex(where: { $0.id == id }) else { throw SetlistEditingError.missingSong }
            let removingSelected = sceneID == id
            let edited = try SetlistEditing.removing(id, from: project)
            try validateTimelineChanges(in: edited)
            mutate { $0 = edited }
            if removingSelected {
                selectedShotID = nil
                if !edited.scenes.isEmpty { selectScene(edited.scenes[min(index, edited.scenes.count - 1)].id, seekToStart: false) }
                else { sceneID = nil; loadMedia() }
            }
            return true
        } catch { errorMessage = tr(error.localizedDescription); return false }
    }

    @discardableResult func moveSetlistSong(_ id: UUID, before targetID: UUID?) -> Bool {
        guard canEdit else { return setlistEditingLocked() }
        do { let edited = try SetlistEditing.moving(id, in: project, before: targetID); try validateTimelineChanges(in: edited); mutate { $0 = edited }; return true }
        catch { errorMessage = tr(error.localizedDescription); return false }
    }

    @discardableResult func arrangeSetlistSongs(from startFrame: Int64, gapFrames: Int64) -> Bool {
        guard canEdit else { return setlistEditingLocked() }
        do { let edited = try SetlistEditing.arranging(project, from: startFrame, gapFrames: gapFrames); try validateTimelineChanges(in: edited); mutate { $0 = edited }; loadMedia(); return true }
        catch { errorMessage = tr(error.localizedDescription); return false }
    }

    private func setlistEditingLocked() -> Bool {
        errorMessage = tr("Editing is locked while automation is armed. Disarm or allow live editing in Settings.")
        return false
    }
}
