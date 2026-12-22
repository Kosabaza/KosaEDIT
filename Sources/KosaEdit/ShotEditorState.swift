import Foundation
import KosaCore

struct ShotEditorRequest: Identifiable {
    let id = UUID()
    let projectID: UUID
    let sceneID: UUID
    let original: Shot?
    var draft: Shot
    var placement: ShotPlacementMode
}

/// Frame counts are plain integers, independent of macOS's number grouping.
enum ShotDurationInput {
    static func parse(_ text: String) -> Int64? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }),
              let value = Int64(trimmed), value > 0 else { return nil }
        return value
    }
}

extension AppStore {
    func openShotEditor(_ shotID: UUID) {
        guard let scene = project.scenes.first(where: { $0.shots.contains { $0.id == shotID } }), let shot = scene.shots.first(where: { $0.id == shotID }) else { return }
        selectCue(shot.id); selectedSourceID = shot.sourceID
        shotEditorRequest = .init(projectID: project.id, sceneID: scene.id, original: shot, draft: shot, placement: .exact)
    }
    func newShotEditor(sceneID: UUID? = nil, sourceID: Int? = nil, start: Int64? = nil, route: SwitcherRoute = .init()) {
        guard canEdit, let scene = project.scenes.first(where: { $0.id == (sceneID ?? self.sceneID) }), !project.sources.isEmpty else { return }
        let source = sourceID ?? (self.source(selectedSourceID) != nil ? selectedSourceID : project.sources[0].id)
        let begin = max(scene.startFrame, min(scene.startFrame + scene.durationFrames - 1, start ?? playback.sample.displayFrame(at: ProcessInfo.processInfo.systemUptime)))
        let duration = min(scene.startFrame + scene.durationFrames - begin, max(1, Int64((project.frameRate.actual * preferences.configuration.newShotSeconds).rounded())))
        let shot = Shot(sourceID: source, startFrame: begin, durationFrames: duration, transitionFrames: project.frameRate.nominal, route: route, title: "New shot")
        guard canEditTimelineShot(shot) else { errorMessage = tr("Timeline lane locked"); return }
        let occupied = editingNeighbours(sceneID: scene.id).contains { $0.route == route && $0.startFrame < shot.endFrame && $0.endFrame > begin }
        shotEditorRequest = .init(projectID: project.id, sceneID: scene.id, original: nil, draft: shot, placement: occupied ? .replaceRange : .exact)
    }
    func newShotAfterSelection() {
        guard let shot = selectedShot, let scene = project.scenes.first(where: { $0.shots.contains { $0.id == shot.id } }) else { return }
        guard shot.endFrame < scene.startFrame + scene.durationFrames else { errorMessage = tr("There is no room after this shot. Extend the song or choose another position."); return }
        newShotEditor(sceneID: scene.id, sourceID: shot.sourceID, start: shot.endFrame, route: shot.route)
    }
    @discardableResult func saveShotEditor(_ request: ShotEditorRequest, draft: Shot, mode: ShotPlacementMode, untilNextCut: Bool) throws -> Shot {
        guard canEdit, project.id == request.projectID, let index = project.scenes.firstIndex(where: { $0.id == request.sceneID }) else { throw ProjectIOError.invalid("The project changed or editing is locked. Reopen the shot editor.") }
        let scene = project.scenes[index]
        if let original = request.original { guard scene.shots.first(where: { $0.id == original.id }) == original else { throw ProjectIOError.invalid("This shot changed while the editor was open. Reopen it to keep the latest changes.") } }
        try validateTimelineLaneEdits([draft] + (request.original.map { [$0] } ?? []))
        guard source(draft.sourceID) != nil, draft.alternativeSourceID.map({ source($0) != nil }) ?? true else { throw ProjectIOError.invalid("Choose cameras that still exist in this project.") }
        // Automatic duration keeps its existing next-cut/song-end semantics.
        // Nearest-gap placement first looks inside the song if duration fits.
        let needsExtension = !untilNextCut && (mode != .nearestGap || draft.durationFrames > scene.durationFrames)
        let destination = needsExtension ? try sceneForExplicitShotDuration(draft, in: scene) : scene
        let prepared = try ShotPlacement.prepared(draft, scene: destination, neighbours: editingNeighbours(sceneID: scene.id), mode: mode, untilNextCut: untilNextCut)
        let changed = ShotPlacement.applying(prepared, to: destination, mode: mode)
        var candidate = project; candidate.scenes[index] = changed
        try validateTimelineChanges(in: candidate)
        mutate { $0.scenes[index] = changed }
        selectCue(prepared.id); selectedSourceID = prepared.sourceID
        return prepared
    }
}
