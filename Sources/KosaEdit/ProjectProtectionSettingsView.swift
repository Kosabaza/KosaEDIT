import SwiftUI

struct ProjectProtectionSettingsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var confirmation = ""
    @State private var showChange = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(store.tr(store.isProjectLocked ? "Project locked" : "Project unlocked"), systemImage: store.isProjectLocked ? "lock.fill" : "lock.open")
                .font(.headline)
            Text(store.tr("Password protection locks project editing. Playback, LTC, operator views and switcher control keep running. The project file is not encrypted."))
                .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            if store.projectHasPassword {
                if store.isProjectLocked {
                    SecureField(store.tr("Project password"), text: $currentPassword).onSubmit { submit(.unlock) }
                    Button(store.tr("Unlock project")) { submit(.unlock) }.disabled(currentPassword.isEmpty)
                } else {
                    Button(store.tr("Lock project")) { store.lockProject() }.disabled(store.recording)
                    DisclosureGroup(store.tr("Change or remove password"), isExpanded: $showChange) {
                        VStack(alignment: .leading, spacing: 10) {
                            SecureField(store.tr("Current password"), text: $currentPassword)
                            passwordFields
                            HStack {
                                Button(store.tr("Change password")) { submit(.change) }.disabled(currentPassword.isEmpty || newPassword.isEmpty)
                                Button(store.tr("Remove password"), role: .destructive) { submit(.remove) }.disabled(currentPassword.isEmpty)
                            }
                        }.padding(.top, 8)
                    }
                }
            } else {
                passwordFields
                Button(store.tr("Set project password")) { submit(.create) }.disabled(newPassword.isEmpty)
            }
            if store.projectPasswordBusy { ProgressView(store.tr("Checking password…")) }
            if !store.projectProtectionMessage.isEmpty {
                Text(store.projectProtectionMessage).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            Text(store.tr("Protected projects reopen locked. Keep your password: there is no password recovery inside the application."))
                .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }.textFieldStyle(.roundedBorder).disabled(store.projectPasswordBusy)
            .onChange(of: store.project.id) { _, _ in clear() }
            .onChange(of: store.isProjectLocked) { _, _ in clear() }
            .onDisappear(perform: clear)
    }
    private var passwordFields: some View {
        VStack(spacing: 10) {
            SecureField(store.tr("New password · at least 8 characters"), text: $newPassword)
            SecureField(store.tr("Confirm new password"), text: $confirmation)
        }
    }
    private func submit(_ action: ProjectPasswordAction) {
        store.performProjectPassword(action, currentPassword: currentPassword, newPassword: newPassword, confirmation: confirmation)
        clear()
    }
    private func clear() { currentPassword = ""; newPassword = ""; confirmation = "" }
}

struct ProjectProtectionSheet: View {
    @EnvironmentObject private var store: AppStore
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack { Text(store.tr("Project protection")).font(.title2.bold()); Spacer(); Button(store.tr("Close")) { store.showProjectProtection = false }.keyboardShortcut(.cancelAction) }
            ProjectProtectionSettingsView()
        }.padding(22).frame(width: 480)
    }
}
