import SwiftUI
import AppKit
import KosaCore

/// Keeps the draft local to one row. Typing does not publish project changes or
/// reconfigure automation; Return/focus loss creates a single history entry.
struct SourceNameLabel: View {
    @EnvironmentObject var store: AppStore
    let sourceID: Int
    var fontSize: CGFloat = 11

    var body: some View {
        SourceNameEditor(store: store, sourceID: sourceID, source: store.source(sourceID),
            projectID: store.project.id, documentSessionID: store.documentSessionID, locked: store.isProjectLocked,
            language: store.language, translationRevision: store.translationRevision, fontSize: fontSize)
            .equatable()
    }
}

/// Tally and active-shot publications must not rebuild the text-field/focus
/// subtree of every camera label. Local draft/focus state still updates this
/// view normally; project, source, protection and language changes invalidate
/// its explicit presentation key.
private struct SourceNameEditor: View, Equatable {
    let store: AppStore
    let sourceID: Int
    let source: CameraSource?
    let projectID: UUID
    let documentSessionID: UUID
    let locked: Bool
    let language: String
    let translationRevision: UInt64
    let fontSize: CGFloat

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.store === rhs.store && lhs.sourceID == rhs.sourceID && lhs.source == rhs.source &&
            lhs.projectID == rhs.projectID && lhs.documentSessionID == rhs.documentSessionID &&
            lhs.locked == rhs.locked && lhs.language == rhs.language &&
            lhs.translationRevision == rhs.translationRevision && lhs.fontSize == rhs.fontSize
    }

    @State private var draft = ""
    @State private var editing = false
    @State private var editingProjectID: UUID?
    @State private var editingDocumentSessionID: UUID?
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 4) {
            if editing {
                TextField(store.tr("Camera name"), text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .focused($focused)
                    .accessibilityIdentifier("camera-name-editor-\(sourceID)")
                    .onSubmit(commit)
                    .onExitCommand(perform: cancel)
                    .onAppear { focused = true }
                    .onChange(of: focused) { _, value in
                        if !value && editing { commit() }
                    }
            } else {
                Text(source?.name ?? "")
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .help((source?.name ?? "") + "\n" + store.tr("Double-click to rename camera"))
                    .onTapGesture(count: 2, perform: begin)
                Button(action: begin) { Image(systemName: "pencil").font(.system(size: 9)) }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("camera-name-rename-\(sourceID)")
                    .accessibilityLabel(store.tr("Rename camera…"))
                    .help(store.tr("Rename camera…"))
            }
        }
        .font(.system(size: fontSize))
        .disabled(locked)
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .onChange(of: projectID) { _, _ in cancel() }
        .onChange(of: documentSessionID) { _, _ in cancel() }
        .onChange(of: sourceID) { _, _ in cancel() }
        .onChange(of: locked) { _, locked in if locked { cancel() } }
        .onChange(of: source == nil) { _, missing in if missing { cancel() } }
    }

    private func begin() {
        guard !store.isProjectLocked else { return }
        guard let source = store.source(sourceID) else { return }
        draft = source.name
        editingProjectID = store.project.id
        editingDocumentSessionID = store.documentSessionID
        editing = true
        focused = true
    }
    private func commit() {
        guard editing else { return }
        guard editingProjectID == store.project.id, editingDocumentSessionID == store.documentSessionID else { cancel(); return }
        if store.renameSource(sourceID, to: draft) { cancel() }
        else { focused = true }
    }
    private func cancel() {
        editing = false
        focused = false
        editingProjectID = nil
        editingDocumentSessionID = nil
    }
}

/// Recording reads only the accepted value, never this local typing draft.
/// Reused by camera settings and the rehearsal output-control panel.
struct SourceDefaultShotTitleField: View {
    @EnvironmentObject private var store: AppStore
    let sourceID: Int
    @State private var draft = ""
    @State private var baseline = ""
    @State private var projectID: UUID?
    @State private var message = ""
    private var source: CameraSource? { store.source(sourceID) }
    private var lists: [ShotNameList] { ShotNameCatalog.lists(for: sourceID, in: store.project.shotNameLists) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(store.tr("Default shot name")).font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 5) {
                SourceDefaultShotTitleNativeField(text: $draft, placeholder: source?.name ?? "",
                    label: store.tr("Default shot name"), identifier: "camera-default-shot-editor-\(sourceID)",
                    commit: save, cancel: reset)
                    .frame(minWidth: 60, maxWidth: .infinity).frame(height: 25)
                Menu {
                    if lists.isEmpty { Text(store.tr("No shot name lists for this camera")) }
                    ForEach(lists) { list in
                        Menu(list.name) { ForEach(Array(list.titles.enumerated()), id: \.offset) { _, title in
                            Button(title) { draft = title; message = "" }
                        } }
                    }
                    Divider()
                    Button(store.tr("Use camera name")) { draft = ""; message = "" }
                } label: { Image(systemName: "list.bullet") }
                    .menuStyle(.borderlessButton).fixedSize()
                    .accessibilityLabel(store.tr("Choose a shot name"))
                    .accessibilityIdentifier("camera-default-shot-palette-\(sourceID)")
                    .help(store.tr("Choose a shot name"))
                Button(store.tr("Save"), action: save).buttonStyle(.bordered).controlSize(.small)
                    .disabled(projectID == nil || draft == baseline)
                    .accessibilityIdentifier("camera-default-shot-save-\(sourceID)")
            }
            Text(String(format: store.tr("REC title: %@"), source?.effectiveRecordingShotTitle ?? ""))
                .font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                .help(source?.effectiveRecordingShotTitle ?? "")
                .accessibilityIdentifier("camera-default-shot-effective-\(sourceID)")
            if !message.isEmpty { Text(message).font(.caption2).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
        }
        .help(store.tr("Enter saves; Escape cancels. Empty uses the camera name."))
        .disabled(store.isProjectLocked || source == nil)
        .onAppear(perform: reset)
        .onChange(of: store.project.id) { _, _ in reset() }
        .onChange(of: sourceID) { _, _ in reset() }
        .onChange(of: source == nil) { _, missing in if missing { reset() } }
        .onChange(of: store.isProjectLocked) { _, locked in if locked { reset() } }
        .onChange(of: source?.defaultShotTitle) { _, _ in
            // An untouched row follows imports/history. Preserve an unsaved
            // draft so the store can reject a conflicting external edit.
            if draft == baseline { reset() }
        }
    }

    private func reset() {
        baseline = source?.defaultShotTitle ?? ""; draft = baseline
        projectID = store.project.id; message = ""
    }
    private func save() {
        guard let projectID else { return }
        if store.updateSourceDefaultShotTitle(sourceID, to: draft, projectID: projectID, expectedTitle: baseline) { reset() }
        else { message = store.errorMessage ?? store.tr("The camera's default shot name changed. Reopen the editor.") }
    }
}

/// Native fields consume Return/Escape and leave JKL/clipboard as text input.
struct SourceDefaultShotTitleNativeField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let label: String
    let identifier: String
    let commit: () -> Void
    let cancel: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: text)
        field.isEditable = true; field.isSelectable = true; field.isBezeled = true; field.bezelStyle = .roundedBezel
        field.usesSingleLineMode = true; field.font = .systemFont(ofSize: 11)
        field.delegate = context.coordinator
        return field
    }
    func updateNSView(_ field: NSTextField, context: Context) {
        let modelChanged = context.coordinator.modelText != text
        context.coordinator.parent = self; context.coordinator.modelText = text
        let wasEnabled = field.isEnabled
        field.isEnabled = context.environment.isEnabled
        if wasEnabled && !field.isEnabled { field.abortEditing() }
        field.placeholderString = placeholder
        field.setAccessibilityLabel(label); field.setAccessibilityIdentifier(identifier)
        if let editor = field.currentEditor() as? NSTextView {
            if modelChanged && editor.string != text { editor.string = text; field.stringValue = text }
        } else if field.stringValue != text { field.stringValue = text }
    }
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: SourceDefaultShotTitleNativeField
        var modelText: String
        init(_ parent: SourceDefaultShotTitleNativeField) { self.parent = parent; modelText = parent.text }
        func controlTextDidChange(_ notification: Notification) {
            if let field = notification.object as? NSTextField, field.isEnabled { parent.text = field.stringValue; modelText = field.stringValue }
        }
        func controlTextDidEndEditing(_ notification: Notification) {
            if let field = notification.object as? NSTextField, field.isEnabled { parent.text = field.stringValue; modelText = field.stringValue }
        }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            if command == #selector(NSResponder.cancelOperation(_:)) { parent.cancel(); return true }
            if command == #selector(NSResponder.insertNewline(_:)) {
                parent.text = textView.string; modelText = textView.string; parent.commit(); return true
            }
            return false
        }
    }
}
