import AppKit
import KosaCore

@MainActor extension AppStore {
    /// Commit once after the operator accepts an edit. The AppStore metadata
    /// path validates against the current project again and preserves ARM.
    @discardableResult func renameSource(_ id: Int, to proposed: String) -> Bool {
        do {
            guard source(id) != nil else { throw SourceEditingError.missingSource }
            let name = try SourceEditing.normalizedName(proposed)
            return mutateSourceName(id, to: name)
        } catch {
            errorMessage = tr(error.localizedDescription)
            return false
        }
    }

    /// Used by camera context menus, including labels in the timeline. Inline
    /// editing in the camera list uses the same atomic commit API.
    func requestRenameSource(_ id: Int) {
        guard let source = source(id) else { return }
        let projectID = project.id
        let alert = NSAlert()
        alert.messageText = String(format: tr("Rename camera %d"), id)
        alert.informativeText = tr("The camera name does not change its input or timeline assignments.")
        alert.addButton(withTitle: tr("Rename"))
        alert.addButton(withTitle: tr("Cancel"))
        let editor = NSTextField(string: source.name)
        editor.frame = NSRect(x: 0, y: 0, width: 320, height: 24)
        editor.placeholderString = tr("Camera name")
        alert.accessoryView = editor
        alert.window.initialFirstResponder = editor
        let complete: (NSApplication.ModalResponse) -> Void = { [weak self] result in
            guard result == .alertFirstButtonReturn, let self, self.project.id == projectID else { return }
            self.renameSource(id, to: editor.stringValue)
        }
        if let window = mainWindow ?? NSApplication.shared.keyWindow, window.attachedSheet == nil {
            alert.beginSheetModal(for: window, completionHandler: complete)
        } else {
            complete(alert.runModal())
        }
    }
}
