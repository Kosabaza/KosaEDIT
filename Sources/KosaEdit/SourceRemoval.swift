import AppKit
import KosaCore

@MainActor extension AppStore {
    func requestDeleteSource(_ id: Int) {
        guard !recording else { errorMessage = tr("Stop REC before deleting a camera so the current take can be closed."); return }
        guard canEdit, source(id) != nil else { return }
        let requestedProjectID = project.id
        let usage = SourceEditing.usage(of: id, in: project)
        let alert = NSAlert()
        alert.messageText = String(format: tr("Delete camera %d?"), id)
        alert.alertStyle = .warning
        let alternatives = project.sources.filter { $0.id != id }
        let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 310, height: 28))
        if usage.isEmpty {
            alert.informativeText = tr("This camera is not used in any song. You can restore it with Undo.")
            alert.addButton(withTitle: tr("Delete camera")); alert.addButton(withTitle: tr("Cancel"))
            if alert.runModal() == .alertFirstButtonReturn { removeSource(id, expectedProjectID: requestedProjectID) }
            return
        }
        let count = usage.reduce(0) { $0 + $1.shotCount }
        let details = usage.map { "\($0.sceneName): \($0.shotCount) · \($0.routes.map(\.label).joined(separator: ", "))" }.joined(separator: "\n")
        alert.informativeText = String(format: tr("Used in %d shots across %d songs, including disabled shots."), count, usage.count) + "\n\n" + details + "\n\n" + tr("Reassign the shots to another camera or delete the camera together with its shots. Undo restores the complete change.") + "\n" + tr("Camera deletion also clears its alternative assignments. Shots using other planned cameras are kept.")
        if !alternatives.isEmpty {
            picker.addItems(withTitles: alternatives.map { "CAM \($0.id) · \($0.name)" })
            alert.accessoryView = picker
            alert.addButton(withTitle: tr("Reassign and delete camera"))
        }
        alert.addButton(withTitle: tr("Delete camera and its shots"))
        alert.addButton(withTitle: tr("Cancel"))
        let result = alert.runModal()
        if !alternatives.isEmpty, result == .alertFirstButtonReturn {
            removeSource(id, replacementID: alternatives[picker.indexOfSelectedItem].id, expectedProjectID: requestedProjectID)
        } else if result == (alternatives.isEmpty ? .alertFirstButtonReturn : .alertSecondButtonReturn) {
            removeSource(id, removeShots: true, expectedProjectID: requestedProjectID)
        }
    }

    func removeSource(_ id: Int, replacementID: Int? = nil, removeShots: Bool = false, expectedProjectID: UUID? = nil) {
        guard expectedProjectID == nil || expectedProjectID == project.id else { return }
        guard !recording else { errorMessage = tr("Stop REC before deleting a camera so the current take can be closed."); return }
        guard canEdit else { return }
        do {
            let updated = try SourceEditing.removing(id, from: project, replacementID: replacementID, removeShots: removeShots)
            try validateTimelineChanges(in: updated)
            mutate { $0 = updated }
            if selectedSourceID == id { selectedSourceID = replacementID ?? project.sources.first?.id ?? 0 }
            if let selectedShotID, !project.scenes.contains(where: { $0.shots.contains(where: { $0.id == selectedShotID }) }) { self.selectedShotID = nil }
            log(String(format: tr("Camera %d removed. Undo can restore it."), id))
        } catch { errorMessage = tr(error.localizedDescription) }
    }
}
