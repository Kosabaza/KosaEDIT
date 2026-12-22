import AppKit
import SwiftUI
import Combine
import Darwin

/// A deliberately tiny in-memory store. This fixture cannot create the real
/// conductor, audio receiver, media player, network listener or hardware client.
@MainActor final class AppStore: ObservableObject {
    @Published var project: ShowProject
    @Published var documentSessionID = UUID()
    @Published var canEdit = true
    @Published var language = "en"
    var translations: [String: String] = [:]
    init(project: ShowProject) { self.project = project }
    func tr(_ key: String) -> String { translations[key] ?? key }
    func saveShotDescriptionLists(_ lists: [ShotDescriptionList], expectedProjectID: UUID,
                                  expectedLists: [ShotDescriptionList], expectedDocumentSessionID: UUID? = nil) throws {
        guard canEdit, project.id == expectedProjectID, project.shotDescriptionLists == expectedLists,
              expectedDocumentSessionID.map({ $0 == documentSessionID }) ?? true else {
            throw ProjectIOError.invalid("The project changed or editing is locked. Reopen the shot-description lists.")
        }
        project.shotDescriptionLists = try ShotDescriptionCatalog.validated(lists, cameraIDs: Set(project.sources.map(\.id)))
    }
}

@MainActor private final class DescriptionNotesDraft: ObservableObject {
    @Published var text = "Original notes"
    var committed = "Original notes"
    var commits = 0
    var cancels = 0
}
private struct DescriptionQuickEditorFixture: View {
    @ObservedObject var draft: DescriptionNotesDraft
    var body: some View {
        ShotDescriptionField(notes: $draft.text, sourceID: 1, manualEditor: AnyView(
            TimelineQuickShotTextField(text: $draft.text, identifier: "description-native-quick", label: "notes", multiline: true,
                                      commit: { draft.committed = draft.text; draft.commits += 1 }, cancel: { draft.cancels += 1 }).frame(height: 65)
        ))
    }
}

@main @MainActor private enum ShotDescriptionFieldsRegression {
    static func main() throws {
        setbuf(stdout, nil)
        NSApplication.shared.setActivationPolicy(.prohibited)
        guard Bundle.main.bundleIdentifier?.hasPrefix("pl.kosa.KosaEdit.tests.DescriptionFields.") == true else { exit(2) }
        var checks = 0, failures = 0
        func check(_ title: String, _ condition: @autoclosure () -> Bool) {
            checks += 1
            if condition() { print("PASS " + title) } else { failures += 1; print("FAIL " + title) }
        }
        let multiline = "Start na wokalu\nPowolny najazd\n\tZachowaj miejsce po prawej"
        let list = ShotDescriptionList(name: "Kamera 1", descriptions: [multiline, "Refren · szeroko"], cameraIDs: [1], appliesToAllCameras: false)
        let shared = ShotDescriptionList(name: "Wszystkie", descriptions: ["Bądź gotowy"])
        let project = ShowProject(name: "Private description UI", sources: [
            .init(id: 1, inputID: 1, name: "Total"), .init(id: 2, inputID: 2, name: "Wokal")
        ], scenes: [], shotDescriptionLists: [list, shared])
        let store = AppStore(project: project)
        var draft = ShotDescriptionListsDraft(projectID: project.id, documentSessionID: store.documentSessionID, lists: [list, shared])
        check("draft retains project and document session separately", draft.projectID == project.id && draft.documentSessionID == store.documentSessionID)
        check("draft initially selects first complete multiline entry", draft.selectedDescriptionIndex == 0 && draft.description(for: list.id, at: 0) == multiline)
        draft.setDescription("Changed\nSecond line", for: list.id, at: 0)
        check("typing changes only the draft and keeps internal line breaks", draft.lists[0].descriptions[0] == "Changed\nSecond line" && store.project.shotDescriptionLists == [list, shared])
        draft.addDescription()
        check("add creates an independent empty description selected for editing", draft.descriptionSelection == 2 && draft.lists[0].descriptions.count == 3)
        draft.setDescription("Third\nMultiline", for: list.id, at: 2)
        draft.moveDescription(by: -1)
        check("description reorder follows its complete multiline entry", draft.descriptionSelection == 1 && draft.lists[0].descriptions[1] == "Third\nMultiline")
        draft.moveDescription(by: -10)
        check("out of range reorder keeps entries and selection", draft.descriptionSelection == 1 && draft.lists[0].descriptions.count == 3)
        draft.removeDescription()
        check("delete removes the selected description and retains adjacent selection", draft.descriptionSelection == 1 && draft.lists[0].descriptions == ["Changed\nSecond line", "Refren · szeroko"])
        draft.moveSelected(by: 1)
        check("list reorder preserves list identity and entry selection", draft.lists[1].id == list.id && draft.selection == list.id && draft.descriptionSelection == 1)
        draft.duplicateSelected(name: "Copy")
        check("list duplicate has a new identity and copies descriptions and camera assignment", draft.lists.count == 3 && draft.lists[2].id != list.id && draft.lists[2].descriptions == draft.lists[1].descriptions && draft.lists[2].cameraIDs == [1])
        draft.removeSelected()
        check("delete list chooses a surviving list", draft.lists.count == 2 && draft.selection == list.id)
        draft.selectList(shared.id)
        check("switching lists resets entry selection to that list", draft.selectedDescriptionIndex == 0 && draft.description(for: shared.id, at: 0) == "Bądź gotowy")
        draft.removeDescription()
        check("deleting the only description clears the entry selection", draft.selectedDescriptionIndex == nil)
        draft.add(name: "New")
        check("new list starts without a phantom description", draft.lists.last?.descriptions.isEmpty == true && draft.selectedDescriptionIndex == nil)
        check("menu label flattens only its display of newlines", shotDescriptionMenuLabel(multiline).contains(" ↵ ") && !shotDescriptionMenuLabel(multiline).contains("\n") && list.descriptions.first == multiline)
        let long = String(repeating: "Ł", count: 200) + "\nDo końca"
        check("long menu label stays compact while the catalog keeps complete text", shotDescriptionMenuLabel(long).count == 100 && shotDescriptionMenuLabel(long).hasSuffix("…") && long.count > 200)

        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["KOSA_DESCRIPTION_UI_OUTPUT"] ?? "docs/qa/2026-10-16-shot-descriptions/ui/images", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        func pump(_ host: NSView, _ window: NSWindow) {
            for _ in 0..<5 { host.layoutSubtreeIfNeeded(); window.displayIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
        }
        func mounted(_ view: AnyView, width: Double, height: Double, name: String, inspect: (NSHostingView<AnyView>, NSWindow) -> Void) {
            let host = NSHostingView(rootView: AnyView(view.environmentObject(store)))
            host.sizingOptions = []; host.frame = .init(x: 0, y: 0, width: width, height: height)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.appearance = .init(named: .darkAqua); window.contentView = host
            defer { window.contentView = nil; window.close() }
            pump(host, window)
            check("private \(name) window never becomes visible", !window.isVisible)
            check("mounted \(name) preserves requested geometry", host.bounds.width == width && host.bounds.height == height)
            inspect(host, window)
            pump(host, window)
            if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: bitmap)
                if let png = bitmap.representation(using: .png, properties: [:]) { try? png.write(to: folder.appendingPathComponent(name + ".png")) }
            }
        }
        for language in ["en", "pl"] {
            store.translations = (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: URL(fileURLWithPath: "Sources/KosaEdit/Resources/" + language + ".json")))) ?? [:]
            store.language = language
            mounted(AnyView(ShotDescriptionListsView(projectID: project.id, documentSessionID: store.documentSessionID, lists: [list, shared])),
                    width: 820, height: 720, name: "description-lists-" + language) { host, _ in
                let textViews = descendants(host).compactMap { $0 as? NSTextView }
                check("manager mounts a multiline editor in \(language)", textViews.contains { $0.string == multiline && $0.isEditable })
                check("manager draft did not change saved lists in \(language)", store.project.shotDescriptionLists == [list, shared])
            }
        }
        final class NotesDraft { var value = "Manual\nSecond line" }
        let notes = NotesDraft()
        mounted(AnyView(ShotDescriptionField(notes: .init(get: { notes.value }, set: { notes.value = $0 }), sourceID: 1)),
                width: 500, height: 150, name: "description-field-manual") { host, _ in
            let editors = descendants(host).compactMap { $0 as? NSTextView }.filter { $0.isEditable }
            check("manual description field retains the complete multiline value", editors.contains { $0.string == notes.value })
            if let editor = editors.first {
                editor.string = "Ręcznie\nNowa linia J K L"; editor.didChangeText()
                check("native multiline typing writes into the notes draft", notes.value == "Ręcznie\nNowa linia J K L")
            } else { check("native manual description editor is reachable", false) }
        }
        mounted(AnyView(ShotDescriptionField(notes: .constant(multiline), sourceID: 1, inlineEditing: true)),
                width: 500, height: 160, name: "description-field-inline") { host, _ in
            check("inline mode stays read-only until the existing quick editor is invoked", !descendants(host).contains { ($0 as? NSTextView)?.isEditable == true })
        }
        let activeDraft = DescriptionNotesDraft()
        mounted(AnyView(DescriptionQuickEditorFixture(draft: activeDraft)), width: 500, height: 150, name: "description-field-active-quick") { host, window in
            guard let field = descendants(host).compactMap({ $0 as? NSTextField }).first(where: { $0.accessibilityIdentifier() == "description-native-quick" }),
                  let coordinator = field.delegate as? TimelineQuickShotTextField.Coordinator else {
                check("popover description keeps its real native editor", false); return
            }
            _ = window.makeFirstResponder(field)
            let editor = field.currentEditor() as? NSTextView ?? NSTextView()
            field.stringValue = "Old manually typed draft"; editor.string = field.stringValue
            coordinator.controlTextDidChange(.init(name: NSControl.textDidChangeNotification, object: field))
            check("manual popover typing is still an uncommitted shot draft", activeDraft.text == "Old manually typed draft" && activeDraft.commits == 0)
            // The palette action copies into this exact binding; no NSMenu is
            // ordered onto the user's screen by the private regression fixture.
            activeDraft.text = multiline
            pump(host, window)
            let fieldEditor = field.currentEditor() as? NSTextView ?? editor
            if field.currentEditor() == nil { fieldEditor.string = field.stringValue }
            let consumed = coordinator.control(field, textView: fieldEditor, doCommandBy: #selector(NSResponder.insertNewline(_:)))
            check("palette selection followed by Enter keeps full multiline notes instead of restoring an old draft", consumed && activeDraft.committed == multiline && activeDraft.commits == 1)
            let cancelled = coordinator.control(field, textView: fieldEditor, doCommandBy: #selector(NSResponder.cancelOperation(_:)))
            check("Escape retains the popover cancel semantics after a palette choice", cancelled && activeDraft.cancels == 1 && activeDraft.commits == 1)
        }
        store.canEdit = false
        mounted(AnyView(ShotDescriptionListsView(projectID: project.id, documentSessionID: store.documentSessionID, lists: [list, shared])),
                width: 820, height: 720, name: "description-lists-locked") { _, _ in
            check("locked manager keeps the stored project untouched", store.project.shotDescriptionLists == [list, shared])
        }
        print("Shot description fields: \(checks) checks, \(failures) failures")
        if failures > 0 { exit(1) }
    }
}
