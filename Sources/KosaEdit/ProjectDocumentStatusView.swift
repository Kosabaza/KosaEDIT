import SwiftUI
import AppKit

struct ProjectDocumentStatusView: View {
    @EnvironmentObject private var store: AppStore
    @State private var showDetails = false
    private var icon: String {
        switch store.projectDocumentActivity {
        case .opening, .saving: "hourglass"
        case .failed: "exclamationmark.triangle.fill"
        case .opened, .saved: "checkmark.circle.fill"
        case .idle: "doc"
        }
    }
    var body: some View {
        HStack(spacing: 10) {
            if store.projectDocumentActivity.isBusy { ProgressView().controlSize(.small) }
            else { Image(systemName: icon).foregroundStyle(store.projectDocumentActivity == .failed ? .orange : Theme.green) }
            VStack(alignment: .leading, spacing: 2) {
                Text(store.projectDocumentActivity.isBusy ? store.projectDocumentMessage : store.documentDisplayName)
                    .font(.system(size: 11, weight: .semibold)).lineLimit(1).help(store.documentURL?.path ?? store.tr("Unsaved project"))
                Text(store.projectDocumentActivity.isBusy ? store.tr("The current project stays active until the operation finishes.") : store.projectDocumentMessage.isEmpty ? store.documentSummary : store.projectDocumentMessage)
                    .font(.system(size: 10)).foregroundStyle(Theme.muted).lineLimit(2)
            }.frame(maxWidth: .infinity, alignment: .leading)
            if let status = store.recoveryStatus, status.error != nil {
                Image(systemName: "exclamationmark.arrow.triangle.2.circlepath").foregroundStyle(.orange)
                    .help(store.tr("Autosave failed") + ": " + (status.error ?? ""))
            } else if let date = store.recoveryStatus?.lastSuccessfulSave {
                Image(systemName: "checkmark.icloud").foregroundStyle(Theme.muted)
                    .help(store.tr("Last successful autosave") + ": " + date.formatted(date: .omitted, time: .standard))
            }
            if store.dirty { Text(store.tr("Unsaved changes")).font(.caption).foregroundStyle(.orange) }
            if store.projectDocumentActivity == .opening { Button(store.tr("Cancel")) { store.cancelProjectOpening() } }
            Button { store.save() } label: { Image(systemName: "square.and.arrow.down") }.disabled(store.projectDocumentActivity.isBusy).help(store.tr("save"))
            Button { showDetails = true } label: { Image(systemName: "info.circle") }.help(store.tr("Project file details"))
            if !store.projectDocumentActivity.isBusy {
                Button { store.projectDocumentBannerVisible = false } label: { Image(systemName: "xmark") }.help(store.tr("Hide project confirmation"))
            }
        }.controlSize(.small).padding(.horizontal, 14).padding(.vertical, 7).background(Theme.panel)
            .popover(isPresented: $showDetails) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(store.project.name).font(.headline)
                    Text(store.documentDisplayName).font(.subheadline)
                    Text(store.documentURL?.path ?? store.tr("Save this project to create a .kosaedit file.")).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    Text(store.documentSummary)
                    ProjectHistoryView()
                    Text(store.tr("Project loaded with its settings. Reference media opens separately and may still be loading."))
                        .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                    if store.mediaInspecting { Label(store.tr("Loading reference media…"), systemImage: "hourglass") }
                    if !store.mediaMessage.isEmpty { Text(store.tr(store.mediaMessage)).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
                    if let url = store.documentURL { Button(store.tr("Show project in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([url]) } }
                }.padding(18).frame(width: 420)
            }
    }
}
