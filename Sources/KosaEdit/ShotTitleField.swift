import SwiftUI
import AppKit
import KosaCore

private struct ShotNameListsSheet: Identifiable {
    let id = UUID()
    let projectID: UUID
    let lists: [ShotNameList]
}

/// A title stays editable by hand. Picking a palette value copies its text.
struct ShotTitleField: View {
    @EnvironmentObject private var store: AppStore
    @Binding var title: String
    let sourceID: Int
    var inlineEditing = false
    @State private var sheet: ShotNameListsSheet?
    private var lists: [ShotNameList] { ShotNameCatalog.lists(for: sourceID, in: store.project.shotNameLists) }
    var body: some View {
        HStack(spacing: 6) {
            if inlineEditing { ShotQuickTextField(text: $title, label: "Shot title") }
            else { TextField(store.tr("Shot title"), text: $title).textFieldStyle(.roundedBorder).frame(maxWidth: .infinity) }
            Menu {
                if lists.isEmpty { Text(store.tr("No shot name lists for this camera")) }
                ForEach(lists) { list in
                    Menu(list.name) {
                        ForEach(Array(list.titles.enumerated()), id: \.offset) { _, value in
                            Button { title = value } label: {
                                HStack { Text(value); if title == value { Image(systemName: "checkmark") } }
                            }
                        }
                    }
                }
                Divider()
                Button(store.tr("Manage shot name lists…")) { openLists() }
            } label: { Image(systemName: "list.bullet") }
                .menuStyle(.borderlessButton).fixedSize().help(store.tr("Choose a shot name"))
                .accessibilityLabel(store.tr("Choose a shot name"))
            Button { openLists() } label: { Image(systemName: "square.and.pencil") }
                .buttonStyle(.borderless).help(store.tr("Manage shot name lists…"))
                .accessibilityLabel(store.tr("Manage shot name lists…"))
        }.disabled(!store.canEdit)
            .sheet(item: $sheet) { snapshot in
                ShotNameListsView(projectID: snapshot.projectID, lists: snapshot.lists).environmentObject(store)
            }
    }
    private func openLists() { sheet = .init(projectID: store.project.id, lists: store.project.shotNameLists) }
}

/// A local draft commits once on Return or focus loss, matching camera rename.
struct ShotQuickTextField: View {
    @EnvironmentObject private var store: AppStore
    @Binding var text: String
    var label: String
    var multiline = false
    @State private var editing = false
    @State private var draft = ""
    @State private var baseline = ""
    @State private var projectID: UUID?
    var body: some View {
        HStack(alignment: .top, spacing: 5) {
            if editing {
                ShotQuickNativeEditor(text: $draft, multiline: multiline, label: store.tr(label), commit: commit, cancel: cancel)
                    .frame(minHeight: multiline ? 76 : 25)
            } else {
                Text(text.isEmpty ? store.tr(multiline ? "Double-click to add shot notes" : "Double-click to name this shot") : text)
                    .foregroundStyle(text.isEmpty ? Theme.muted : .primary)
                    .lineLimit(multiline ? 8 : 2).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: multiline ? 48 : 25, alignment: .topLeading)
                    .contentShape(Rectangle()).onTapGesture(count: 2, perform: begin)
                    .help(store.tr("Double-click to edit. Enter saves; Escape cancels."))
                Button(action: begin) { Image(systemName: "pencil") }.buttonStyle(.borderless)
                    .accessibilityLabel(store.tr(label))
            }
        }.disabled(!store.canEdit)
            .onChange(of: store.project.id) { _, _ in cancel() }
            .onChange(of: store.canEdit) { _, allowed in if !allowed { cancel() } }
    }
    private func begin() {
        guard store.canEdit else { return }
        baseline = text; draft = text; projectID = store.project.id; editing = true
    }
    private func commit() {
        guard editing else { return }
        guard store.canEdit, projectID == store.project.id, text == baseline else { cancel(); return }
        if draft != baseline { text = draft }
        cancel()
    }
    private func cancel() { editing = false; projectID = nil }
}

struct ShotQuickNativeEditor: NSViewRepresentable {
    @Binding var text: String
    let multiline: Bool
    let label: String
    let commit: () -> Void
    let cancel: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: text)
        field.isEditable = true; field.isSelectable = true; field.isBezeled = true
        field.bezelStyle = .roundedBezel; field.font = .systemFont(ofSize: 12)
        field.usesSingleLineMode = !multiline; field.maximumNumberOfLines = multiline ? 0 : 1
        field.lineBreakMode = multiline ? .byWordWrapping : .byTruncatingTail
        field.delegate = context.coordinator; field.setAccessibilityLabel(label)
        field.setAccessibilityIdentifier("shot-quick-text-editor")
        DispatchQueue.main.async { [weak field] in if let field, let window = field.window { window.makeFirstResponder(field) } }
        return field
    }
    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.currentEditor() == nil && field.stringValue != text { field.stringValue = text }
    }
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: ShotQuickNativeEditor
        init(_ parent: ShotQuickNativeEditor) { self.parent = parent }
        func controlTextDidChange(_ note: Notification) { if let field = note.object as? NSTextField { parent.text = field.stringValue } }
        func controlTextDidEndEditing(_ note: Notification) { parent.commit() }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            if command == #selector(NSResponder.cancelOperation(_:)) { parent.cancel(); return true }
            if command == #selector(NSResponder.insertNewline(_:)) {
                if parent.multiline && NSApp.currentEvent?.modifierFlags.intersection([.shift, .option]).isEmpty == false {
                    textView.insertNewlineIgnoringFieldEditor(nil); return true
                }
                parent.text = textView.string; parent.commit(); return true
            }
            return false
        }
    }
}
