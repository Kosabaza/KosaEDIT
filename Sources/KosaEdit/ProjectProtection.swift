import Foundation
import KosaCore

enum ProjectPasswordAction: Sendable { case create, unlock, change, remove }

@MainActor extension AppStore {
    var projectHasPassword: Bool { project.editProtection != nil }
    func resetProjectProtectionSession() {
        projectProtectionSession = UUID()
        isProjectLocked = project.editProtection != nil
        projectPasswordBusy = false; showProjectProtection = false; projectProtectionMessage = ""
    }
    func lockProject() {
        guard !projectPasswordBusy else { return }
        guard !recording else { errorMessage = tr("Stop rehearsal REC before locking the project."); return }
        guard projectHasPassword else { showProjectProtection = true; return }
        persistProjectConfiguration(markDirty: false)
        projectProtectionSession = UUID(); isProjectLocked = true
        shotEditorRequest = nil; showShotNameLists = false; showShotDescriptionLists = false; showSetlistEditor = false
        projectProtectionMessage = ""
        publishRemote()
    }
    func requestProjectUnlock() { showProjectProtection = true; projectProtectionMessage = "" }

    /// Derivation is isolated from MainActor, display timers and control queues.
    /// A result from a closed/reopened project can never unlock its successor.
    func performProjectPassword(_ action: ProjectPasswordAction, currentPassword: String = "", newPassword: String = "", confirmation: String = "") {
        guard !projectPasswordBusy, projectDocumentActivity != .opening else { return }
        guard action == .unlock || !isProjectLocked else { projectProtectionMessage = tr("Unlock the project before editing."); return }
        if action == .create || action == .change {
            guard newPassword == confirmation else { projectProtectionMessage = tr("The new passwords do not match."); return }
        }
        let id = project.id, session = projectProtectionSession, expected = project.editProtection
        projectPasswordBusy = true; projectProtectionMessage = ""
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) { () -> Result<ProjectEditProtection?, Error> in
                Result {
                    switch action {
                    case .create:
                        guard expected == nil else { throw ProjectProtectionError.invalidRecord }
                        return try ProjectEditProtection.make(password: newPassword)
                    case .unlock, .change, .remove:
                        guard let expected, try expected.verifies(password: currentPassword) else {
                            throw ProjectIOError.invalid("Incorrect password.")
                        }
                        if action == .change { return try ProjectEditProtection.make(password: newPassword) }
                        return action == .remove ? nil : expected
                    }
                }
            }.value
            guard let self, self.project.id == id, self.projectProtectionSession == session,
                  self.project.editProtection == expected else { return }
            self.projectPasswordBusy = false
            switch result {
            case .success(let protection):
                if action != .unlock {
                    self.project.editProtection = protection
                    self.changed()
                }
                self.isProjectLocked = false
                self.projectProtectionSession = UUID()
                self.projectProtectionMessage = self.tr(action == .remove ? "Project password removed." : action == .unlock ? "Project unlocked." : "Project password saved. Use Lock project when ready.")
                if action == .unlock { self.showProjectProtection = false }
                self.publishRemote()
            case .failure(let error): self.projectProtectionMessage = self.tr(error.localizedDescription)
            }
        }
    }
}
