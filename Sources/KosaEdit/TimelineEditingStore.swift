import SwiftUI
import KosaCore

extension AppStore {
    /// A typed duration is an exact edit. Extend only its owner song; mouse
    /// resizing retains the separate snapping/clamping behavior below.
    func sceneForExplicitShotDuration(_ shot: Shot, in scene: ShowScene) throws -> ShowScene {
        let dayEnd = project.frameRate.framesPerDay
        guard scene.startFrame >= 0, scene.durationFrames > 0,
              scene.durationFrames <= dayEnd - scene.startFrame,
              shot.startFrame >= scene.startFrame, shot.startFrame < scene.startFrame + scene.durationFrames,
              shot.durationFrames > 0, shot.durationFrames <= dayEnd - shot.startFrame else {
            throw ProjectIOError.invalid("Use a positive shot duration that ends within the timecode day.")
        }
        let end = shot.startFrame + shot.durationFrames
        guard end > scene.startFrame + scene.durationFrames else { return scene }
        if project.settings.autoScene,
           let next = project.scenes.filter({ $0.id != scene.id && $0.startFrame > scene.startFrame }).min(by: { $0.startFrame < $1.startFrame }),
           end > next.startFrame {
            throw ProjectIOError.invalid("The requested duration reaches the next song. Change the song boundaries first; later songs are not moved automatically.")
        }
        var extended = scene; extended.durationFrames = end - scene.startFrame
        return extended
    }
    @discardableResult
    func saveShotDuration(_ duration: Int64, shotID: UUID, sceneID: UUID, projectID: UUID, expectedShot: Shot) throws -> Shot {
        guard canEdit, project.id == projectID,
              let sceneIndex = project.scenes.firstIndex(where: { $0.id == sceneID }),
              let shotIndex = project.scenes[sceneIndex].shots.firstIndex(where: { $0.id == shotID }),
              project.scenes[sceneIndex].shots[shotIndex] == expectedShot else {
            throw ProjectIOError.invalid("This shot changed or editing is locked. Re-select it before changing its duration.")
        }
        let current = project.scenes[sceneIndex].shots[shotIndex]
        try validateTimelineLaneEdits([current])
        var requested = current; requested.durationFrames = duration
        let scene = try sceneForExplicitShotDuration(requested, in: project.scenes[sceneIndex])
        let prepared = try ShotPlacement.prepared(requested, scene: scene, neighbours: editingNeighbours(sceneID: sceneID), mode: .exact)
        var changed = scene; changed.shots[shotIndex] = prepared
        mutate { $0.scenes[sceneIndex] = changed }
        return prepared
    }
    @discardableResult
    func updateShotDuration(_ durationFrames: Int64, shotID: UUID, sceneID: UUID, projectID: UUID) -> Bool {
        guard let current = project.scenes.first(where: { $0.id == sceneID })?.shots.first(where: { $0.id == shotID }) else { return false }
        do {
            _ = try saveShotDuration(durationFrames, shotID: shotID, sceneID: sceneID, projectID: projectID, expectedShot: current)
            return true
        } catch { errorMessage = tr(error.localizedDescription); return false }
    }
    func editingNeighbours(sceneID: UUID) -> [Shot] {
        project.settings.autoScene ? project.scenes.flatMap(\.shots) : project.scenes.first(where: { $0.id == sceneID })?.shots ?? []
    }
    func previewShot(_ shot: Shot, sceneID: UUID, delta: Int64, resize: Bool, snapFrames: Int64) -> Shot {
        guard canEditTimelineShot(shot), let scene = project.scenes.first(where: { $0.id == sceneID }) else { return shot }
        let bounds = scene.startFrame..<(scene.startFrame + scene.durationFrames)
        let neighbours = editingNeighbours(sceneID: sceneID)
        return (resize ? TimelineEditing.resizeEnd(shot, to: shot.endFrame + delta, within: bounds, neighbours: neighbours, snapFrames: snapFrames) : TimelineEditing.move(shot, to: shot.startFrame + delta, within: bounds, neighbours: neighbours, snapFrames: snapFrames)) ?? shot
    }
    func commitShot(_ shot: Shot, sceneID: UUID) {
        guard canEditTimelineShot(shot), let current = scheduledShot(shot.id, sceneID: sceneID), canEditTimelineShot(current) else { return }
        mutate { p in guard let i = p.scenes.firstIndex(where: { $0.id == sceneID }), let j = p.scenes[i].shots.firstIndex(where: { $0.id == shot.id }) else { return }; p.scenes[i].shots[j] = shot }
    }
    /// Preview is local to the gesture. Revalidate once at release, because a
    /// remote edit, project load or ARM change can invalidate the captured plan.
    @discardableResult
    func commitTimelineDrag(_ session: TimelineShotDragSession, delta: Double, verticalDelta: Double = 0) -> Bool {
        guard canEdit, session.documentSessionID.map({ $0 == documentSessionID }) ?? true else { return false }
        guard project.id == session.projectID, project.frameRate == session.rate,
              let index = project.scenes.firstIndex(where: { $0.id == session.sceneID }),
              let shotIndex = project.scenes[index].shots.firstIndex(where: { $0.id == session.plan.shot.id }),
              project.scenes[index].shots[shotIndex] == session.plan.shot,
              project.scenes[index].startFrame == session.plan.bounds.lowerBound,
              project.scenes[index].startFrame + project.scenes[index].durationFrames == session.plan.bounds.upperBound else {
            errorMessage = tr("The shot or song changed during dragging. Try the edit again."); return false
        }
        let preview = session.preview(delta: delta, verticalDelta: verticalDelta)
        guard source(preview.sourceID) != nil else { errorMessage = tr("Choose cameras that still exist in this project."); return false }
        guard preview != session.plan.shot else { return true }
        do {
            if session.groupPlan != nil || session.rollingPartner != nil {
                let changes = session.previews(delta: delta, verticalDelta: verticalDelta)
                let originals = session.groupPlan?.selection ?? [TimelineSelectedShot(sceneID: session.sceneID, shot: session.plan.shot)] +
                    (session.rollingPartner.map { [TimelineSelectedShot(sceneID: session.sceneID, shot: $0)] } ?? [])
                for original in originals {
                    guard scheduledShot(original.shot.id, sceneID: original.sceneID) == original.shot else {
                        throw ProjectIOError.invalid("The shot or song changed during dragging. Try the edit again.")
                    }
                }
                try validateTimelineLaneEdits(originals.map(\.shot))
                try validateTimelineLaneEdits(changes.map(\.shot))
                var candidate = project
                let replacements = Dictionary(changes.map { ($0.shot.id, $0) }, uniquingKeysWith: { first, _ in first })
                var replaced = 0
                for sceneIndex in candidate.scenes.indices {
                    for shotIndex in candidate.scenes[sceneIndex].shots.indices {
                        guard let change = replacements[candidate.scenes[sceneIndex].shots[shotIndex].id] else { continue }
                        guard candidate.scenes[sceneIndex].id == change.sceneID else { return false }
                        candidate.scenes[sceneIndex].shots[shotIndex] = change.shot
                        replaced += 1
                    }
                }
                guard replaced == changes.count else { return false }
                let issues = ProjectIO.validate(candidate).filter { $0.severity == .error }
                guard issues.isEmpty else { throw ProjectIOError.invalid(issues.map(\.message).joined(separator: "\n")) }
                if candidate != project { mutate { $0 = candidate } }
                return true
            }
            try validateTimelineLaneEdits([session.plan.shot, preview])
            let exact = try ShotPlacement.prepared(preview, scene: project.scenes[index],
                neighbours: editingNeighbours(sceneID: session.sceneID), mode: .exact)
            mutate { $0.scenes[index].shots[shotIndex] = exact }
            selectedSourceID = exact.sourceID
            return true
        } catch { errorMessage = tr(error.localizedDescription); return false }
    }
    func selectTimelineShot(_ shot: Shot, sceneID: UUID, extending: Bool = false) {
        guard scheduledShot(shot.id, sceneID: sceneID) != nil else { return }
        // Selection belongs to the clicked shot, even if automatic song
        // following moves the cursor back into another setlist segment.
        if extending {
            var ids = selectedShotIDs
            if ids.contains(shot.id) { ids.remove(shot.id) }
            else { ids.insert(shot.id) }
            setTimelineShotSelection(ids, primaryID: ids.contains(shot.id) ? shot.id : nil)
        } else { setTimelineShotSelection([shot.id], primaryID: shot.id) }
    }
    func moveMarker(_ marker: TimelineMarker, sceneID: UUID, frame: Int64, snapFrames: Int64) {
        guard let scene = project.scenes.first(where: { $0.id == sceneID }) else { return }
        let edited = TimelineEditing.moveMarker(marker, to: frame, within: scene.startFrame..<(scene.startFrame + scene.durationFrames), edges: scene.shots.flatMap { [$0.startFrame, $0.endFrame] }, snapFrames: snapFrames)
        mutate { p in guard let i = p.scenes.firstIndex(where: { $0.id == sceneID }), let j = p.scenes[i].markers.firstIndex(where: { $0.id == marker.id }) else { return }; p.scenes[i].markers[j] = edited }
    }
}

extension AppStore {
    static let timelineShotPasteboardType = NSPasteboard.PasteboardType("pl.kosa.KosaEdit.timeline-shot.v1")
    static let timelineGroupPasteboardType = NSPasteboard.PasteboardType("pl.kosa.KosaEdit.timeline-shots.v2")
    var timelineRippleScope: TimelineRippleScope {
        get { TimelineRippleScope(rawValue: UserDefaults.standard.string(forKey: "timeline.rippleScope") ?? "") ?? .song }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "timeline.rippleScope"); persistProjectConfiguration(markDirty: true) }
    }
    @discardableResult func copyTimelineShot(to pasteboard: NSPasteboard = .general) -> Bool {
        let selection = timelineSelectedShots
        guard let shot = selectedShot ?? selection.first?.shot else { return false }
        if selection.count > 1 {
            let payload = TimelineGroupClipboard(projectID: project.id, frameRate: project.frameRate, shots: selection.map(\.shot))
            guard let data = try? JSONEncoder().encode(payload), data.count <= 16_777_216 else { return false }
            pasteboard.clearContents()
            return pasteboard.setData(data, forType: Self.timelineGroupPasteboardType)
        }
        let payload = TimelineShotClipboard(projectID: project.id, frameRate: project.frameRate, shot: shot)
        guard let data = try? JSONEncoder().encode(payload) else { return false }
        pasteboard.clearContents()
        return pasteboard.setData(data, forType: Self.timelineShotPasteboardType)
    }
    @discardableResult func pasteTimelineShot(from pasteboard: NSPasteboard = .general) -> Bool {
        guard canEdit, let scene else { return false }
        if let data = pasteboard.data(forType: Self.timelineGroupPasteboardType) {
            guard data.count <= 16_777_216, let payload = try? JSONDecoder().decode(TimelineGroupClipboard.self, from: data) else { return false }
            do {
                let at = playback.sample.displayFrame(at: ProcessInfo.processInfo.systemUptime)
                let changes = try payload.pasted(in: project, scene: scene, at: at)
                try validateTimelineLaneEdits(changes.map(\.shot))
                mutate { project in
                    for change in changes {
                        if let index = project.scenes.firstIndex(where: { $0.id == change.sceneID }) { project.scenes[index].shots.append(change.shot) }
                    }
                }
                setTimelineShotSelection(Set(changes.map { $0.shot.id }), primaryID: changes.first?.shot.id)
                return true
            } catch { errorMessage = tr(error.localizedDescription); return false }
        }
        guard let data = pasteboard.data(forType: Self.timelineShotPasteboardType), data.count < 1_048_576,
              let payload = try? JSONDecoder().decode(TimelineShotClipboard.self, from: data) else { return false }
        do {
            let at = playback.sample.displayFrame(at: ProcessInfo.processInfo.systemUptime)
            let pasted = try payload.pasted(in: project, scene: scene, at: at, neighbours: editingNeighbours(sceneID: scene.id))
            try validateTimelineLaneEdits([pasted])
            guard let index = project.scenes.firstIndex(where: { $0.id == scene.id }) else { return false }
            mutate { $0.scenes[index].shots.append(pasted) }
            selectCue(pasted.id); selectedSourceID = pasted.sourceID
            return true
        } catch { errorMessage = tr(error.localizedDescription); return false }
    }
    @discardableResult func rippleTrimTimeline(_ direction: TimelineRippleDirection, scope: TimelineRippleScope? = nil) -> Bool {
        guard canEdit, canNavigateTimeline, let scene else { return false }
        do {
            let frame = playback.sample.displayFrame(at: ProcessInfo.processInfo.systemUptime)
            let selectedRoute = selectedShot?.route
            let result = try TimelineRippleEdit.prepare(scene: scene, playhead: frame, direction: direction,
                scope: scope ?? timelineRippleScope, route: selectedRoute, rate: project.frameRate)
            guard let index = project.scenes.firstIndex(where: { $0.id == scene.id }) else { return false }
            // Validate each resulting cue against every active song before one
            // undoable commit. Repeated timecodes are independent in manual mode.
            var candidate = project; candidate.scenes[index] = result.scene
            let newByID = Dictionary(result.scene.shots.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            try validateTimelineLaneEdits(scene.shots.filter { newByID[$0.id] != $0 })
            // Project validation sorts each output once. Performing one full
            // neighbour scan per changed cue would make ripple edits quadratic.
            let issues = ProjectIO.validate(candidate).filter { $0.severity == .error }
            guard issues.isEmpty else { throw ProjectIOError.invalid(issues.map(\.message).joined(separator: "\n")) }
            shuttleTimeline(.pause)
            mutate { $0.scenes[index] = result.scene }
            seek(result.playhead)
            return true
        } catch { errorMessage = tr(error.localizedDescription); return false }
    }
    /// Option-Q / Option-W trim just the selected cue; downstream outputs,
    /// markers, reference files and song boundaries retain their timecodes.
    @discardableResult func regularTrimTimeline(_ direction: TimelineRippleDirection) -> Bool {
        guard canEdit, canNavigateTimeline, let original = selectedShot, canEditTimelineShot(original),
              let sceneIndex = project.scenes.firstIndex(where: { $0.shots.contains(where: { $0.id == original.id }) }),
              let shotIndex = project.scenes[sceneIndex].shots.firstIndex(where: { $0.id == original.id }) else { return false }
        let frame = playback.sample.displayFrame(at: ProcessInfo.processInfo.systemUptime)
        guard frame > original.startFrame, frame < original.endFrame else {
            errorMessage = tr("Move the playhead inside the selected shot before trimming."); return false
        }
        var trimmed = original
        if direction == .previous { trimmed.startFrame = frame; trimmed.durationFrames = original.endFrame - frame }
        else { trimmed.durationFrames = frame - original.startFrame }
        do {
            let valid = try ShotPlacement.prepared(trimmed, scene: project.scenes[sceneIndex], neighbours: editingNeighbours(sceneID: project.scenes[sceneIndex].id), mode: .exact)
            shuttleTimeline(.pause); mutate { $0.scenes[sceneIndex].shots[shotIndex] = valid }
            return true
        } catch { errorMessage = tr(error.localizedDescription); return false }
    }

    @discardableResult func splitTimelineShotAtPlayhead() -> Bool {
        guard canNavigateTimeline, let original = selectedShot, canEditTimelineShot(original),
              let sceneIndex = project.scenes.firstIndex(where: { $0.shots.contains(where: { $0.id == original.id }) }),
              let index = project.scenes[sceneIndex].shots.firstIndex(where: { $0.id == original.id }) else { return false }
        do {
            let split = try TimelineBoundaryEditing.split(original, at: playback.sample.displayFrame(at: ProcessInfo.processInfo.systemUptime))
            mutate { project in
                project.scenes[sceneIndex].shots[index] = split.left
                project.scenes[sceneIndex].shots.append(split.right)
            }
            setTimelineShotSelection([split.left.id, split.right.id], primaryID: split.right.id)
            return true
        } catch { errorMessage = tr(error.localizedDescription); return false }
    }
    /// The end of the primary shot is the selected cut. This command never
    /// changes later timecodes; use Q/W for ripple edits instead.
    @discardableResult func nudgeTimelineBoundary(_ frames: Int64) -> Bool {
        guard let original = selectedShot, canEditTimelineShot(original),
              let sceneIndex = project.scenes.firstIndex(where: { $0.shots.contains(where: { $0.id == original.id }) }),
              let leftIndex = project.scenes[sceneIndex].shots.firstIndex(where: { $0.id == original.id }),
              let rightIndex = project.scenes[sceneIndex].shots.firstIndex(where: { $0.id != original.id && $0.route == original.route && $0.startFrame == original.endFrame }) else {
            errorMessage = tr("Select the shot before a shared cut to move that boundary."); return false
        }
        do {
            let right = project.scenes[sceneIndex].shots[rightIndex]
            try validateTimelineLaneEdits([original, right])
            let target = original.endFrame.addingReportingOverflow(frames)
            guard !target.overflow else { return false }
            let rolled = try TimelineBoundaryEditing.roll(left: original, right: right, to: target.partialValue)
            mutate { project in
                project.scenes[sceneIndex].shots[leftIndex] = rolled.left
                project.scenes[sceneIndex].shots[rightIndex] = rolled.right
            }
            return true
        } catch { errorMessage = tr(error.localizedDescription); return false }
    }
}

/// Field-only clipboard actions intentionally target the context-menu shot,
/// even when several shots are selected. Full-shot Cmd-C/Cmd-V is unchanged.
enum TimelineShotTextComponent { case title, notes, titleAndNotes }

private struct TimelineShotTextClipboard: Codable {
    let version: Int
    let title: String
    let notes: String
    var isValid: Bool { version == 1 && title.utf8.count <= 65_536 && notes.utf8.count <= 65_536 }
}

extension AppStore {
    static let timelineShotTextPasteboardType = NSPasteboard.PasteboardType("pl.kosa.KosaEdit.timeline-shot-text.v1")

    @discardableResult
    func copyTimelineShotText(_ component: TimelineShotTextComponent, shotID: UUID, sceneID: UUID,
                              expectedProjectID: UUID? = nil, expectedDocumentSessionID: UUID? = nil,
                              to pasteboard: NSPasteboard = .general) -> Bool {
        guard expectedProjectID.map({ $0 == project.id }) ?? true,
              expectedDocumentSessionID.map({ $0 == documentSessionID }) ?? true,
              let shot = scheduledShot(shotID, sceneID: sceneID) else { return false }
        switch component {
        case .title, .notes:
            let text = component == .title ? shot.title : shot.notes
            guard text.utf8.count <= 65_536 else { return false }
            pasteboard.clearContents()
            return pasteboard.setString(text, forType: .string)
        case .titleAndNotes:
            let payload = TimelineShotTextClipboard(version: 1, title: shot.title, notes: shot.notes)
            guard payload.isValid, let data = try? JSONEncoder().encode(payload) else { return false }
            let item = NSPasteboardItem()
            guard item.setData(data, forType: Self.timelineShotTextPasteboardType),
                  item.setString(shot.title + "\n" + shot.notes, forType: .string) else { return false }
            pasteboard.clearContents()
            return pasteboard.writeObjects([item])
        }
    }

    func canPasteTimelineShotText(_ component: TimelineShotTextComponent, from pasteboard: NSPasteboard = .general) -> Bool {
        timelineShotText(component, from: pasteboard) != nil
    }

    @discardableResult
    func pasteTimelineShotText(_ component: TimelineShotTextComponent, shotID: UUID, sceneID: UUID,
                               expectedProjectID: UUID? = nil, expectedDocumentSessionID: UUID? = nil,
                               from pasteboard: NSPasteboard = .general) -> Bool {
        guard expectedProjectID.map({ $0 == project.id }) ?? true,
              expectedDocumentSessionID.map({ $0 == documentSessionID }) ?? true,
              let text = timelineShotText(component, from: pasteboard) else { return false }
        return updateShotText(text.title, notes: text.notes, shotID: shotID, sceneID: sceneID,
                              projectID: project.id, expectedDocumentSessionID: expectedDocumentSessionID)
    }

    private func timelineShotText(_ component: TimelineShotTextComponent, from pasteboard: NSPasteboard) -> (title: String?, notes: String?)? {
        // Typed pairs preserve exact boundaries, newlines and empty values.
        // Plain text remains interoperable with text editors for either field.
        if let data = pasteboard.data(forType: Self.timelineShotTextPasteboardType) {
            guard data.count <= 1_048_576,
                  let payload = try? JSONDecoder().decode(TimelineShotTextClipboard.self, from: data),
                  payload.isValid else { return nil }
            switch component {
            case .title: return (payload.title, nil)
            case .notes: return (nil, payload.notes)
            case .titleAndNotes: return (payload.title, payload.notes)
            }
        }
        guard component != .titleAndNotes, let text = pasteboard.string(forType: .string),
              text.utf8.count <= 65_536 else { return nil }
        return component == .title ? (text, nil) : (nil, text)
    }
}
