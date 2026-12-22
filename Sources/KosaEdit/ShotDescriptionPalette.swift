import SwiftUI
import AppKit
import Combine
import KosaCore

struct ShotDescriptionPaletteEntry: Identifiable, Equatable, Sendable {
    let id: String
    let label: String
    let text: String
    let group: String
    let symbol: String
    let searchText: String
}

/// Entries are indexed once from an immutable project snapshot. Typing filters
/// that snapshot off the main thread; no clock or routing update enters here.
@MainActor final class ShotDescriptionPaletteModel: ObservableObject {
    @Published var query = "" { didSet { if query != oldValue { search() } } }
    @Published var manualText: String
    @Published private(set) var results: [ShotDescriptionPaletteEntry] = []
    @Published private(set) var totalMatches = 0
    @Published private(set) var selectedIndex = 0
    @Published private(set) var searching = false
    private(set) var entries: [ShotDescriptionPaletteEntry]
    private var searchTask: Task<Void, Never>?
    private var filterTask: Task<([ShotDescriptionPaletteEntry], Int), Never>?
    private var searchID = UUID()

    init(project: ShowProject, cameraID: Int, currentText: String) {
        manualText = currentText
        var indexed: [ShotDescriptionPaletteEntry] = []
        func append(id: String, label: String, text: String, group: String, symbol: String) {
            indexed.append(.init(id: id, label: label, text: text, group: group, symbol: symbol,
                searchText: Self.fold(label + " " + text + " " + group)))
        }
        for favorite in project.shotDescriptionWorkspace.favorites where favorite.applies(to: cameraID) {
            append(id: "favorite-\(favorite.id)", label: favorite.name, text: favorite.text, group: "Favorites", symbol: "star.fill")
        }
        for recent in project.shotDescriptionWorkspace.recents where recent.cameraID == cameraID {
            append(id: "recent-\(recent.id)", label: shotDescriptionMenuLabel(recent.text), text: recent.text, group: "Recent descriptions", symbol: "clock")
        }
        for list in ShotDescriptionCatalog.lists(for: cameraID, in: project.shotDescriptionLists) {
            for (index, text) in list.descriptions.enumerated() {
                append(id: "list-\(list.id)-\(index)", label: shotDescriptionMenuLabel(text), text: text, group: list.name, symbol: "list.bullet")
            }
        }
        entries = indexed; results = Array(indexed.prefix(120)); totalMatches = indexed.count
    }
    deinit { searchTask?.cancel(); filterTask?.cancel() }
    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .replacingOccurrences(of: "ł", with: "l").replacingOccurrences(of: "Ł", with: "l")
    }
    var selectedEntry: ShotDescriptionPaletteEntry? { !searching && results.indices.contains(selectedIndex) ? results[selectedIndex] : nil }
    func select(_ index: Int) { guard results.indices.contains(index) else { return }; selectedIndex = index }
    func move(_ offset: Int) { guard !results.isEmpty else { return }; selectedIndex = min(results.count - 1, max(0, selectedIndex + offset)) }
    func search() {
        searchTask?.cancel()
        filterTask?.cancel()
        let token = UUID(); searchID = token
        let tokens = Self.fold(query).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !tokens.isEmpty else {
            results = Array(entries.prefix(120)); totalMatches = entries.count; selectedIndex = 0; searching = false; return
        }
        searching = true
        results = []; totalMatches = 0; selectedIndex = 0
        let index = entries
        let worker = Task.detached(priority: .userInitiated) { () -> ([ShotDescriptionPaletteEntry], Int) in
                var shown: [ShotDescriptionPaletteEntry] = [], count = 0
                for (position, entry) in index.enumerated() {
                    if position.isMultiple(of: 128), Task.isCancelled { return ([], 0) }
                    guard tokens.allSatisfy({ entry.searchText.contains($0) }) else { continue }
                    count += 1
                    if shown.count < 120 { shown.append(entry) }
                }
                return (shown, count)
            }
        filterTask = worker
        searchTask = Task { [weak self] in
            let result = await worker.value
            guard !Task.isCancelled, let self, self.searchID == token else { return }
            self.results = result.0; self.totalMatches = result.1; self.selectedIndex = 0; self.searching = false; self.filterTask = nil
        }
    }
}

@MainActor final class ShotDescriptionPalettePresenter: NSObject, NSPopoverDelegate {
    static let shared = ShotDescriptionPalettePresenter()
    private(set) var popover: NSPopover?
    private(set) var activeShotID: UUID?
    private var requestID: UUID?
    private weak var priorWindow: NSWindow?
    private weak var priorResponder: NSResponder?

    @discardableResult func show(shotID: UUID, sceneID: UUID, store: AppStore, anchor: NSView, rect: CGRect? = nil) -> Bool {
        guard store.canEdit, !store.projectDocumentActivity.isBusy, anchor.window?.isVisible == true,
              let target = store.shotDescriptionTargets([shotID]).first, target.sceneID == sceneID else { return false }
        close()
        let id = UUID(), projectID = store.project.id, sessionID = store.documentSessionID
        requestID = id; activeShotID = shotID; priorWindow = anchor.window; priorResponder = anchor.window?.firstResponder
        let model = ShotDescriptionPaletteModel(project: store.project, cameraID: target.sourceID, currentText: target.notes)
        let popover = NSPopover(); popover.animates = false; popover.behavior = .transient; popover.delegate = self
        popover.contentSize = .init(width: 460, height: 580)
        let content = ShotDescriptionPaletteContent(model: model, translate: store.tr, cameraID: target.sourceID,
            apply: { [weak self, weak store] text in
                guard let self, self.requestID == id, let store else { return false }
                let applied = store.applyShotDescription(text, to: [target], expectedProjectID: projectID, expectedDocumentSessionID: sessionID)
                if applied { self.close(requestID: id) }
                return applied
            }, close: { [weak self] in self?.close(requestID: id) },
            workspace: { [weak self, weak store] in
                self?.close(requestID: id)
                guard let store, store.project.id == projectID, store.documentSessionID == sessionID else { return }
                store.openDescriptionWorkspace(.composer)
            })
        popover.contentViewController = NSHostingController(rootView: content)
        self.popover = popover
        let proposed = (rect ?? anchor.bounds).intersection(anchor.bounds)
        popover.show(relativeTo: proposed.isNull || proposed.isEmpty ? anchor.bounds : proposed, of: anchor, preferredEdge: .maxY)
        popover.contentViewController?.view.window?.makeKey()
        return popover.isShown
    }
    func close() { if let popover { popover.performClose(nil) } else { clear() } }
    private func close(requestID: UUID) { guard self.requestID == requestID else { return }; close() }
    func popoverDidClose(_ notification: Notification) {
        guard let closed = notification.object as? NSPopover, closed === popover else { return }; clear()
    }
    private func clear() {
        let window = priorWindow, responder = priorResponder
        popover = nil; requestID = nil; activeShotID = nil; priorWindow = nil; priorResponder = nil
        if let window, window.isKeyWindow, responder is TimelineKeyboardResponder,
           window.firstResponder == nil || window.firstResponder === responder { window.makeFirstResponder(responder) }
    }
}

struct ShotDescriptionPaletteContent: View {
    @ObservedObject var model: ShotDescriptionPaletteModel
    let translate: (String) -> String
    let cameraID: Int
    let apply: (String) -> Bool
    let close: () -> Void
    var workspace: (() -> Void)?
    @State private var message = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(translate("Quick description")).font(.headline)
                Text("CAM \(cameraID)").font(.caption.bold()).foregroundStyle(Theme.accent)
                Spacer()
                Button(action: close) { Image(systemName: "xmark") }.buttonStyle(.borderless).accessibilityLabel(translate("Cancel"))
            }
            ShotDescriptionSearchField(text: $model.query, placeholder: translate("Search descriptions…"),
                move: model.move, commit: applySelection, cancel: close).frame(height: 30)
                .accessibilityIdentifier("description-palette-search")
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(model.results.enumerated()), id: \.element.id) { index, entry in
                            Button { guard !model.searching else { return }; model.select(index); applySelection() } label: {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: entry.symbol).frame(width: 16).foregroundStyle(Theme.accent)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(entry.label).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                                        Text(translate(entry.group)).font(.caption2).foregroundStyle(Theme.muted)
                                    }
                                    if model.selectedIndex == index { Image(systemName: "return").foregroundStyle(Theme.muted) }
                                }.font(.system(size: 12)).padding(8).background(model.selectedIndex == index ? Theme.accent.opacity(0.2) : Theme.inset,
                                    in: RoundedRectangle(cornerRadius: 5))
                            }.buttonStyle(.plain).id(entry.id).help(entry.text)
                                .accessibilityIdentifier("description-palette-result-\(index)")
                        }
                    }
                }.onChange(of: model.selectedIndex) { _, _ in if let entry = model.selectedEntry { proxy.scrollTo(entry.id, anchor: .center) } }
            }.frame(minHeight: 180, maxHeight: .infinity).overlay {
                if model.results.isEmpty { Text(translate(model.searching ? "Searching…" : "No matching descriptions. Enter your own text below.")).font(.caption).foregroundStyle(Theme.muted) }
            }
            HStack {
                Text(String(format: translate("%d matches · showing up to 120"), model.totalMatches)).font(.caption2).foregroundStyle(Theme.muted)
                Spacer()
                if model.searching { ProgressView().controlSize(.small) }
            }
            Text(translate("Manual description")).font(.caption).foregroundStyle(Theme.muted)
            ShotDescriptionTextEditor(text: $model.manualText, identifier: "description-palette-manual", label: translate("Manual description"),
                commit: applyManual, cancel: close).frame(height: 80)
            Text(translate("↑/↓ chooses; Enter applies the selected description. Shift+Enter adds a line in manual text."))
                .font(.caption2).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.orange) }
            HStack {
                if let workspace { Button(translate("Composer…"), action: workspace) }
                Spacer()
                Button(translate("Use manual text"), action: applyManual).accessibilityIdentifier("description-palette-apply-manual")
                Button(translate("Apply selected"), action: applySelection).buttonStyle(.borderedProminent)
                    .disabled(model.selectedEntry == nil).accessibilityIdentifier("description-palette-apply-selected")
            }
        }.padding(14).frame(width: 460, height: 580).background(Theme.background)
            .onExitCommand(perform: close)
    }
    private func applySelection() { if let entry = model.selectedEntry { finish(entry.text) } }
    private func applyManual() { finish(model.manualText) }
    private func finish(_ text: String) {
        if !apply(text) { message = translate("A shot or project changed, or editing is locked. Reload the shot or selection before applying.") }
    }
}

/// Native search keeps its field editor in charge of text input while giving
/// the palette predictable Up/Down/Enter/Escape behavior.
struct ShotDescriptionSearchField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let move: (Int) -> Void
    let commit: () -> Void
    let cancel: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField(); field.delegate = context.coordinator; field.stringValue = text
        field.placeholderString = placeholder; field.sendsSearchStringImmediately = true
        field.setAccessibilityIdentifier("description-palette-search")
        DispatchQueue.main.async { [weak field] in
            guard let field, let window = field.window, window.isVisible else { return }
            window.makeFirstResponder(field)
        }
        return field
    }
    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.parent = self; field.placeholderString = placeholder
        if field.currentEditor() == nil, field.stringValue != text { field.stringValue = text }
    }
    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var parent: ShotDescriptionSearchField
        init(_ parent: ShotDescriptionSearchField) { self.parent = parent }
        func controlTextDidChange(_ notification: Notification) {
            if let field = notification.object as? NSSearchField { parent.text = field.stringValue }
        }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            switch command {
            case #selector(NSResponder.moveUp(_:)): parent.move(-1); return true
            case #selector(NSResponder.moveDown(_:)): parent.move(1); return true
            case #selector(NSResponder.insertNewline(_:)): parent.commit(); return true
            case #selector(NSResponder.cancelOperation(_:)): parent.cancel(); return true
            default: return false
            }
        }
    }
}
