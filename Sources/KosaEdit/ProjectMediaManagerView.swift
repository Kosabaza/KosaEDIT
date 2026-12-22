import SwiftUI
import AppKit
import KosaCore

private actor ProjectMediaScanner {
    func scan(_ project: ShowProject) -> ([ProjectMediaEntry], Set<String>)? {
        guard !Task.isCancelled else { return nil }
        let entries = ProjectMediaCatalog.entries(in: project)
        var readable = Set<String>()
        for entry in entries {
            guard !Task.isCancelled else { return nil }
            if FileManager.default.isReadableFile(atPath: entry.path) { readable.insert(entry.path) }
        }
        return (entries, readable)
    }
}

struct ProjectMediaManagerView: View {
    @EnvironmentObject private var store: AppStore
    @State private var entries: [ProjectMediaEntry] = []
    @State private var available: Set<String> = []
    @State private var busy = false
    @State private var scanner = ProjectMediaScanner()
    @State private var refreshTask: Task<Void, Never>?
    @State private var message = ""
    @State private var operationTask: Task<Void, Never>?
    @State private var operationID = UUID()
    @State private var operationRevision: UInt64?
    @State private var copyProgress: ProjectMediaCopyProgress?
    @State private var proposals: [String: String] = [:]
    @State private var proposalContext: (UUID, UUID, UInt64)?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(store.tr("Project media manager")).font(.title2)
                Text(store.tr("Relink shared media once for every song. Source In/Out and timeline timecodes are preserved.")).font(.caption).foregroundStyle(Theme.muted)
                HStack {
                    Button(store.tr("Refresh")) { refresh() }.disabled(busy)
                    Button(store.tr("Find missing media in folder…")) { findMissing() }.disabled(busy || !store.canEdit)
                    Button(store.tr("Collect portable project…")) { collect() }.disabled(busy || !store.canEdit)
                    if busy {
                        ProgressView().controlSize(.small)
                        Button(store.tr("Cancel")) { cancelOperation() }
                    }
                }.controlSize(.small)
                if let progress = copyProgress {
                    ProgressView(value: Double(progress.copiedBytes), total: Double(max(1, progress.totalBytes)))
                    Text("\(progress.completedFiles)/\(progress.totalFiles) " + store.tr("files") + " · " + ByteCountFormatter.string(fromByteCount: progress.copiedBytes, countStyle: .file) + "/" + ByteCountFormatter.string(fromByteCount: progress.totalBytes, countStyle: .file)).font(.caption).monospacedDigit()
                    if let filename = progress.filename { Text(filename).font(.caption).lineLimit(1) }
                }
                if !message.isEmpty { Text(message).font(.caption).textSelection(.enabled) }
                if !proposals.isEmpty {
                    GroupBox(store.tr("Review proposed relinks")) {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(proposals.keys.sorted(), id: \.self) { path in
                                Text("\(URL(fileURLWithPath: path).lastPathComponent) → \(proposals[path]!)").font(.caption).textSelection(.enabled)
                            }
                            Text(store.tr("Matches use unique filenames. Verify these are the correct recordings before applying.")).font(.caption).foregroundStyle(.orange)
                            HStack {
                                Button(store.tr("Apply relinks")) { applyProposals() }.disabled(!store.canEdit)
                                Button(store.tr("Cancel")) { proposals = [:]; proposalContext = nil }
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if entries.isEmpty { Text(store.tr("This project has no linked media.")).foregroundStyle(Theme.muted) }
                ForEach(entries) { entry in
                    GroupBox {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Image(systemName: available.contains(entry.path) ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").foregroundStyle(available.contains(entry.path) ? Theme.green : .orange)
                                Text(entry.filename).font(.headline).lineLimit(2)
                                Spacer()
                                Button(store.tr("Relink…")) { relink(entry) }.disabled(busy || !store.canEdit)
                                Button(store.tr("Finder")) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: entry.path)]) }.disabled(!available.contains(entry.path))
                            }.controlSize(.small)
                            Text(entry.roles.map(store.tr).joined(separator: " · ") + " · " + entry.songNames.joined(separator: ", ")).font(.caption)
                            Text(entry.path).font(.system(size: 10)).foregroundStyle(Theme.muted).textSelection(.enabled)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
        }.task(id: store.projectRevision) { refresh() }
            .onDisappear { refreshTask?.cancel(); cancelOperation() }
            .onChange(of: store.documentSessionID) { _, _ in cancelOperation(); proposals = [:]; proposalContext = nil; refresh() }
            .onChange(of: store.projectRevision) { _, value in if busy && operationRevision != value { cancelOperation() } }
    }
    private func refresh() {
        let project = store.project, session = store.documentSessionID, revision = store.projectRevision
        refreshTask?.cancel()
        refreshTask = Task {
            guard let result = await scanner.scan(project), !Task.isCancelled,
                  store.documentSessionID == session, store.projectRevision == revision else { return }
            entries = result.0; available = result.1
        }
    }

    private func relink(_ entry: ProjectMediaEntry) {
        let panel = NSOpenPanel(); panel.canChooseDirectories = false; panel.allowsMultipleSelection = false
        panel.message = store.tr("Select the same source recording. Existing Source In/Out and LTC metadata are retained.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        proposals = [entry.path: url.path]; proposalContext = (store.project.id, store.documentSessionID, store.projectRevision)
    }
    private func cancelOperation() {
        operationID = UUID(); operationTask?.cancel(); operationTask = nil
        if busy { message = store.tr("Media operation cancelled.") }
        busy = false; copyProgress = nil; operationRevision = nil
    }
    private func findMissing() {
        let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        let project = store.project, session = store.documentSessionID, revision = store.projectRevision
        let token = UUID(); operationID = token; operationRevision = revision
        proposals = [:]; proposalContext = nil
        busy = true; copyProgress = nil; message = store.tr("Searching for missing media…")
        operationTask = Task {
            let worker = Task.detached(priority: .utility) { Result { try ProjectMediaCatalog.relinkCandidates(project, searching: folder) } }
            let result = await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
            guard !Task.isCancelled, operationID == token else { return }
            operationTask = nil
            busy = false
            guard store.documentSessionID == session, store.projectRevision == revision else { message = store.tr("The project changed. Repeat the operation."); return }
            do {
                proposals = try result.get(); proposalContext = (project.id, session, revision)
                message = proposals.isEmpty ? store.tr("No unambiguous matches found.") : store.tr("Review the proposed media paths before applying.")
            } catch { message = store.tr(error.localizedDescription) }
        }
    }
    private func applyProposals() {
        guard let context = proposalContext else { return }
        if store.applyMediaRelinks(proposals, projectID: context.0, session: context.1, revision: context.2) {
            proposals = [:]; proposalContext = nil; message = store.tr("Media relinked."); refresh()
        } else { message = store.tr("The project changed. Repeat the operation.") }
    }
    private func collect() {
        let panel = NSSavePanel(); panel.nameFieldStringValue = "KosaEdit-Collected-Project"
        panel.message = store.tr("Choose a new folder. Media is copied once; the collected project can be moved to another Mac.")
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        store.persistProjectConfiguration(markDirty: false)
        let project = store.project, session = store.documentSessionID, token = UUID(); operationID = token; operationRevision = store.projectRevision
        busy = true; copyProgress = nil; message = store.tr("Collecting project media…")
        operationTask = Task {
            let worker = Task.detached(priority: .utility) { Result {
                try ProjectMediaCatalog.collect(project, to: folder, progress: { progress in
                    Task { @MainActor in
                        guard operationID == token, busy, store.documentSessionID == session else { return }
                        copyProgress = progress
                    }
                })
            } }
            let result = await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
            guard !Task.isCancelled, operationID == token, store.documentSessionID == session else { return }
            operationTask = nil
            busy = false
            do { let url = try result.get(); message = store.tr("Portable project ready."); NSWorkspace.shared.activateFileViewerSelecting([url]) }
            catch { message = store.tr(error.localizedDescription) }
        }
    }
}
