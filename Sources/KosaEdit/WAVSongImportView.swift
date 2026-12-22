import SwiftUI
import AppKit
import UniformTypeIdentifiers
import KosaCore

struct WAVSongImportRow: Identifiable {
    let id = UUID()
    let url: URL
    var name: String
    var selectionOrder = 0
    var startTC = ""
    var durationText = ""
    var inspection: WAVLTCInspection?
    var message = ""
}

/// All scan results remain local until the operator accepts one project edit.
@MainActor final class WAVSongImportSession: ObservableObject {
    let projectID: UUID
    let frameRate: FrameRate
    @Published var rows: [WAVSongImportRow] = []
    @Published var channel = -1
    @Published var analyzing = false
    @Published var progress = 0.0
    @Published var message = ""
    private var generation = UUID()
    private var worker: Task<Void, Never>?

    init(project: ShowProject) { projectID = project.id; frameRate = project.frameRate }
    func cancel() { generation = UUID(); worker?.cancel(); worker = nil; analyzing = false }
    func chooseFiles(store: AppStore) {
        guard !analyzing else { return }
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = true; panel.canChooseDirectories = false
        panel.allowedContentTypes = [.wav]
        guard panel.runModal() == .OK else { return }
        guard panel.urls.count <= 128 else { message = store.tr("Import up to 128 LTC WAV files at a time."); return }
        rows = panel.urls.enumerated().map { .init(url: $0.element, name: $0.element.deletingPathExtension().lastPathComponent, selectionOrder: $0.offset) }
        analyze(store: store)
    }
    func analyze(store: AppStore) {
        guard !rows.isEmpty, contextValid(store) else { return }
        cancel(); let token = generation, selectedChannel = channel < 0 ? nil : channel
        message = ""; progress = 0; analyzing = true
        for index in rows.indices { rows[index].inspection = nil; rows[index].message = "" }
        let files = rows.map { ($0.id, $0.url) }, count = Double(files.count)
        worker = Task { [weak self, weak store] in
            defer {
                if let self, self.generation == token { self.analyzing = false; self.worker = nil }
            }
            for (offset, file) in files.enumerated() {
                guard let self, let store, self.generation == token, !Task.isCancelled, self.contextValid(store) else { return }
                do {
                    let inspection = try await WAVLTCFileScanner.inspect(url: file.1, rate: self.frameRate, channel: selectedChannel) { [weak self] value in
                        Task { @MainActor in
                            guard let self, self.generation == token else { return }
                            self.progress = (Double(offset) + value) / count
                        }
                    }
                    guard self.generation == token, !Task.isCancelled, self.contextValid(store),
                          let index = self.rows.firstIndex(where: { $0.id == file.0 }) else { return }
                    self.rows[index].inspection = inspection
                    self.rows[index].startTC = Timecode.format(inspection.detectedStartFrame, rate: self.frameRate)
                    self.rows[index].durationText = String(inspection.durationFrames)
                } catch is CancellationError { return }
                catch {
                    guard self.generation == token, !Task.isCancelled,
                          let index = self.rows.firstIndex(where: { $0.id == file.0 }) else { return }
                    self.rows[index].message = WAVSongImportMessages.text(error, store: store)
                }
                self.progress = Double(offset + 1) / count
            }
            guard let self, self.generation == token else { return }
            self.sortDecodedRows()
            self.analyzing = false; self.worker = nil
        }
    }
    private var rowsInSelectionOrder: [WAVSongImportRow] {
        rows.enumerated().sorted {
            $0.element.selectionOrder == $1.element.selectionOrder
                ? $0.offset < $1.offset : $0.element.selectionOrder < $1.element.selectionOrder
        }.map(\.element)
    }
    func sortDecodedRows() {
        let original = rowsInSelectionOrder
        rows = WAVSongImport.decodedPreviewOrder(original.map(\.inspection)).map { original[$0] }
    }
    func contextValid(_ store: AppStore) -> Bool {
        store.project.id == projectID && store.project.frameRate == frameRate && store.canEdit &&
            !store.recording && !store.projectDocumentActivity.isBusy
    }
    func requests() throws -> [WAVSongImportRequest] {
        guard !rows.isEmpty else { throw WAVSongImportError.emptyBatch }
        // The planner sorts final edited start timecodes, with original file
        // selection as the tie-breaker even after the preview was reordered.
        return try rowsInSelectionOrder.map { row in
            guard let inspection = row.inspection else { throw WAVSongImportError.invalidInspection }
            let start = try Timecode.parse(row.startTC, rate: frameRate)
            guard let duration = ShotDurationInput.parse(row.durationText) else {
                throw ProjectIOError.invalid("Enter a positive whole number of frames without separators.")
            }
            return .init(inspection: inspection, name: row.name, startFrame: start, durationFrames: duration)
        }
    }
    func accept(store: AppStore) -> Bool {
        guard !analyzing, contextValid(store) else { message = store.tr("The project changed or editing is locked. Reopen the WAV importer."); return false }
        do {
            let requests = try requests()
            _ = try store.importWAVSongs(requests, projectID: projectID)
            return true
        } catch { message = WAVSongImportMessages.text(error, store: store); return false }
    }
}

@MainActor enum WAVSongImportMessages {
    static func text(_ error: Error, store: AppStore) -> String {
        if let error = error as? WAVSongImportError {
            switch error {
            case .invalidRange(let name): return String(format: store.tr("Song '%@' has an invalid timecode range or crosses midnight. Change its start or duration before importing."), name)
            case .overlap(let name, let other): return String(format: store.tr("Song '%@' overlaps '%@'. Change its start or duration before importing."), name, other)
            default: break
            }
        }
        if let error = error as? WAVLTCScanError {
            switch error {
            case .ambiguousChannels(let channels): return String(format: store.tr("LTC was found on multiple channels (%@). Select the LTC channel explicitly."), channels.map { String($0 + 1) }.joined(separator: ", "))
            case .invalidChannel(let channel, let count): return String(format: store.tr("LTC channel %d is unavailable; the WAV file has %d channels."), channel + 1, count)
            case .discontinuity(let channel, let sample): return String(format: store.tr("The LTC signal on channel %d jumps, repeats or has a gap near audio sample %lld. Use a continuous LTC recording."), channel + 1, sample)
            case .unreadable(let detail): return store.tr("The WAV file could not be read.") + " " + detail
            default: break
            }
        }
        return store.tr(error.localizedDescription)
    }
}

struct WAVSongImportView: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject var session: WAVSongImportSession
    let close: () -> Void
    private var ready: Bool { !session.analyzing && !session.rows.isEmpty && session.rows.allSatisfy { $0.inspection != nil } && session.contextValid(store) }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Text(store.tr("Import songs from LTC WAV…")).font(.title2); Spacer(); Button(store.tr("Close"), action: close) }
            Text(store.tr("Choose WAV files containing only LTC. Each file creates one song; no LTC file is played. Names come from filenames and remain editable."))
                .font(.callout).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 14) {
                Button(store.tr("Choose WAV files…")) { session.chooseFiles(store: store) }.disabled(session.analyzing || !session.contextValid(store))
                Text(store.tr("Project frame rate") + ": " + session.frameRate.rawValue).monospacedDigit()
                Picker(store.tr("LTC channel"), selection: $session.channel) {
                    Text(store.tr("Auto-detect")).tag(-1)
                    ForEach(0..<64, id: \.self) { Text(String(format: store.tr("Channel %d"), $0 + 1)).tag($0) }
                }.frame(maxWidth: 210).disabled(session.analyzing)
                Button(store.tr("Analyze again")) { session.analyze(store: store) }.disabled(session.rows.isEmpty || session.analyzing || !session.contextValid(store))
            }
            if session.analyzing {
                HStack { ProgressView(value: session.progress).frame(maxWidth: 260); Text(store.tr("Reading LTC…")); Button(store.tr("Cancel analysis")) { session.cancel() } }
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(session.rows) { row in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack { Text(row.url.lastPathComponent).font(.headline).textSelection(.enabled); Spacer(); Button { session.rows.removeAll { $0.id == row.id } } label: { Image(systemName: "trash") }.disabled(session.analyzing) }
                            if let inspection = row.inspection {
                                HStack(spacing: 12) {
                                    field("Song name", id: row.id, path: \.name)
                                    field("Start timecode", id: row.id, path: \.startTC).frame(maxWidth: 160)
                                    field("Duration · frames", id: row.id, path: \.durationText).frame(maxWidth: 160)
                                }.disabled(session.analyzing || !session.contextValid(store))
                                Text(String(format: store.tr("%.2f seconds · LTC channel %d · %@ Hz · %lld decoded frames"), inspection.durationSeconds, inspection.selectedChannel + 1, String(format: "%.0f", inspection.reference.sampleRate), inspection.decodedFrameCount))
                                    .font(.caption).foregroundStyle(Theme.muted)
                                ForEach(Array(inspection.diagnostics.enumerated()), id: \.offset) { _, detail in Text(store.tr(detail)).font(.caption).foregroundStyle(.orange) }
                            } else if !row.message.isEmpty { Text(row.message).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
                            else { Text(store.tr("Waiting for LTC analysis")).foregroundStyle(Theme.muted) }
                        }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Theme.panel, in: RoundedRectangle(cornerRadius: 7))
                    }
                }
            }
            if !session.message.isEmpty { Text(session.message).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            if !session.contextValid(store) { Text(store.tr("The project changed or editing is locked. Reopen the WAV importer.")).foregroundStyle(.orange) }
            Text(store.tr("Start timecodes are based on the LTC frame's position in the file. Overlaps are rejected; edit names and timecodes before importing. The whole batch is one Undo."))
                .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            Text(store.tr("Files are listed by decoded LTC. Imported songs are ordered by their final start timecode, including your edits. Existing setlist order stays unchanged."))
                .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            HStack { Spacer(); Button(store.tr("Cancel"), action: close); Button(store.tr("Import songs")) { if session.accept(store: store) { close() } }.buttonStyle(.borderedProminent).disabled(!ready) }
        }.padding(20).frame(minWidth: 800, minHeight: 540).background(Theme.background)
            .onChange(of: session.channel) { _, _ in if !session.analyzing { for index in session.rows.indices { session.rows[index].inspection = nil }; session.message = store.tr("Analyze again after changing the LTC channel.") } }
            .onChange(of: store.project.id) { _, _ in session.cancel() }
            .onChange(of: store.project.frameRate) { _, _ in session.cancel() }
            .onChange(of: store.canEdit) { _, allowed in if !allowed { session.cancel() } }
            .onChange(of: store.recording) { _, recording in if recording { session.cancel() } }
            .onChange(of: store.projectDocumentActivity.isBusy) { _, busy in if busy { session.cancel() } }
            .onDisappear { session.cancel() }
    }
    private func field(_ key: String, id: UUID, path: WritableKeyPath<WAVSongImportRow, String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(store.tr(key)).font(.caption).foregroundStyle(Theme.muted)
            TextField(store.tr(key), text: Binding(get: { session.rows.first(where: { $0.id == id })?[keyPath: path] ?? "" }, set: { value in
                guard let index = session.rows.firstIndex(where: { $0.id == id }) else { return }; session.rows[index][keyPath: path] = value
            })).textFieldStyle(.roundedBorder)
        }
    }
}

@MainActor final class WAVSongImportPresenter: NSObject, NSWindowDelegate {
    static let shared = WAVSongImportPresenter()
    private var window: NSWindow?
    private var session: WAVSongImportSession?
    func show(store: AppStore) {
        guard store.canEdit, !store.recording, !store.projectDocumentActivity.isBusy else { return }
        if let window, let session, session.contextValid(store) { window.makeKeyAndOrderFront(nil); return }
        close(); let session = WAVSongImportSession(project: store.project)
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 1000, height: 650), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = store.tr("Import songs from LTC WAV…"); window.minSize = .init(width: 840, height: 580)
        window.isReleasedWhenClosed = false; window.delegate = self
        window.contentView = NSHostingView(rootView: WAVSongImportView(session: session, close: { [weak self] in self?.close() }).environmentObject(store))
        self.session = session; self.window = window; window.center(); window.makeKeyAndOrderFront(nil)
    }
    func close() { session?.cancel(); window?.close(); window = nil; session = nil }
    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing === window else { return }
        session?.cancel(); window = nil; session = nil
    }
}

@MainActor extension AppStore {
    func openWAVSongImport() { WAVSongImportPresenter.shared.show(store: self) }
}
