import SwiftUI
import AppKit
import KosaCore

struct ProjectHistoryView: View {
    @EnvironmentObject var store: AppStore
    @State private var versions: [ProjectHistoryVersion] = []
    @State private var selected: ProjectHistoryVersion?
    @State private var preview = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.tr("Recovery and version history")).font(.headline)
            if let status = store.recoveryStatus {
                if let date = status.lastSuccessfulSave { LabeledContent(store.tr("Last successful autosave")) { Text(date, format: .dateTime.hour().minute().second()) } }
                if let error = status.error { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange).textSelection(.enabled) }
            } else { Text(store.tr("Autosave begins after the first project change.")).foregroundStyle(Theme.muted) }
            Text(store.tr("Each project keeps up to 30 recovery versions. Restore creates one Undo step and keeps your current file and connection settings.")).font(.caption).foregroundStyle(Theme.muted)
            HStack {
                Button(store.tr("Refresh history")) { refresh() }
                Spacer()
                Button(store.tr("Show history in Finder")) { NSWorkspace.shared.open(store.projectHistoryDirectory.appendingPathComponent(store.project.id.uuidString)) }
            }
            List(versions, selection: Binding(get: { selected?.id }, set: { value in selected = versions.first { $0.id == value } })) { version in
                Text(version.date, format: .dateTime.year().month().day().hour().minute().second()).tag(version.id)
            }.frame(minHeight: 120, maxHeight: 240)
            if !preview.isEmpty { Text(preview).font(.caption) }
            Button(store.tr("Restore selected version as unsaved changes")) { if let selected { store.restoreProjectHistory(selected.url) } }
                .disabled(selected == nil || !store.canEdit || store.recording)
        }.task(id: store.project.id) { refresh() }
            .task(id: selected?.id) {
                preview = ""
                guard let selected else { return }
                let result = await Task.detached(priority: .utility) { try? ProjectIO.load(from: selected.url) }.value
                guard !Task.isCancelled, let result else { return }
                preview = "\(result.name) · \(result.scenes.count) \(store.tr("songs")) · \(result.scenes.reduce(0) { $0 + $1.shots.count }) \(store.tr("shots"))"
            }
    }
    private func refresh() {
        let root = store.projectHistoryDirectory, id = store.project.id
        Task {
            let result = await Task.detached(priority: .utility) { ProjectRecoveryWriter.versions(in: root, projectID: id) }.value
            guard store.project.id == id else { return }; versions = result
        }
    }
}
