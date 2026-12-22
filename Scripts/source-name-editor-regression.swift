import AppKit
import SwiftUI
import Darwin
import Vision

/// Inert model: the view is production SwiftUI, while the real AppStore commit
/// path is exercised separately by source-naming-store-regression.swift.
@MainActor final class AppStore: ObservableObject {
    @Published var isProjectLocked = false
    @Published var documentSessionID = UUID()
    @Published var project = ShowProject(sources: [.init(id: 1, inputID: 101, name: "Wide"), .init(id: 2, inputID: 202, name: "Close")], scenes: [])
    var commits: [(Int, String)] = []
    var defaultTitleCommits: [(Int, String)] = []
    var defaultTitleUndo: [ShowProject] = []
    var errorMessage: String?
    @Published var language = "en"
    var translations: [String: String] = [:] { didSet { if translations != oldValue { translationRevision &+= 1 } } }
    private(set) var translationRevision: UInt64 = 0
    func source(_ id: Int) -> CameraSource? { project.sources.first { $0.id == id } }
    func tr(_ value: String) -> String { language == "en" ? value : translations[value] ?? value }
    func loadTranslations() {
        guard let url = Bundle.main.url(forResource: language, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: String].self, from: data) else { return }
        translations = decoded
    }
    func renameSource(_ id: Int, to proposed: String) -> Bool {
        guard let i = project.sources.firstIndex(where: { $0.id == id }), let name = try? SourceEditing.normalizedName(proposed) else { return false }
        if project.sources[i].name != name { commits.append((id, name)); project.sources[i].name = name }
        return true
    }
    /// Inert commit boundary. Real production history/persistence/REC invariants
    /// are tested independently by source-default-title-store-regression.swift.
    func updateSourceDefaultShotTitle(_ id: Int, to proposed: String, projectID: UUID, expectedTitle: String? = nil) -> Bool {
        guard project.id == projectID else { return false }
        guard !isProjectLocked else { errorMessage = tr("Unlock the project before editing."); return false }
        guard let index = project.sources.firstIndex(where: { $0.id == id }) else { errorMessage = SourceEditingError.missingSource.localizedDescription; return false }
        guard expectedTitle == nil || project.sources[index].defaultShotTitle == expectedTitle else {
            errorMessage = tr("The camera's default shot name changed. Reopen the editor."); return false
        }
        do {
            let value = try SourceEditing.normalizedDefaultShotTitle(proposed)
            if value != project.sources[index].defaultShotTitle {
                defaultTitleUndo.append(project); defaultTitleCommits.append((id, value)); project.sources[index].defaultShotTitle = value
            }
            errorMessage = nil; return true
        } catch { errorMessage = tr(error.localizedDescription); return false }
    }
}

private final class SourceNameTestWindow: NSWindow {
    override var isKeyWindow: Bool { true }
}

@main @MainActor enum SourceNameEditorRegression {
    static func main() {
        setbuf(stdout, nil)
        guard let namespace = Bundle.main.bundleIdentifier, namespace.hasPrefix("pl.kosa.KosaEdit.tests.SourceNameEditor.") else { exit(1) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        defer { UserDefaults.standard.removePersistentDomain(forName: namespace) }
        var checks = 0, failures = 0
        func check(_ name: String, _ value: @autoclosure () -> Bool) {
            checks += 1
            if value() { print("PASS " + name) } else { failures += 1; print("FAIL " + name) }
        }
        let store = AppStore()
        let host = NSHostingView(rootView: SourceNameLabel(sourceID: 1).environmentObject(store).padding(8))
        let window = SourceNameTestWindow(contentRect: .init(x: 0, y: 0, width: 260, height: 70), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        func settle() { host.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.08)); host.layoutSubtreeIfNeeded() }
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        func field() -> NSTextField? { descendants(host).compactMap { $0 as? NSTextField }.first { $0.isEditable } }
        func open() {
            settle()
            let buttons = descendants(host).compactMap { $0 as? NSButton }
            buttons.first?.performClick(nil)
            settle()
        }
        func type(_ text: String) -> NSTextView? {
            guard let field = field() else { return nil }
            window.makeFirstResponder(field)
            guard let editor = field.currentEditor() as? NSTextView else { return nil }
            editor.selectAll(nil); editor.insertText(text, replacementRange: editor.selectedRange())
            settle(); return editor
        }
        settle()
        check("camera label starts without an editable text field", field() == nil)
        check("camera label exposes a native rename button", descendants(host).contains { $0 is NSButton })
        open()
        check("rename button opens a native text field with current name", field()?.stringValue == "Wide")
        let editor = type("  New wide 🎥  ")
        check("typing keeps the camera name unchanged until commit", store.source(1)?.name == "Wide" && store.commits.isEmpty)
        editor?.doCommand(by: #selector(NSResponder.insertNewline(_:))); settle()
        check("Return commits one trimmed camera name", store.source(1)?.name == "New wide 🎥" && store.commits.count == 1)
        check("Return closes the inline editor", field() == nil)
        open(); let cancelled = type("Cancelled draft")
        cancelled?.doCommand(by: #selector(NSResponder.cancelOperation(_:))); settle()
        check("Escape cancels without an extra commit", store.source(1)?.name == "New wide 🎥" && store.commits.count == 1 && field() == nil)
        open(); let empty = type("   ")
        empty?.doCommand(by: #selector(NSResponder.insertNewline(_:))); settle()
        check("empty accepted draft keeps the editor open without changing metadata", field() != nil && store.source(1)?.name == "New wide 🎥" && store.commits.count == 1)
        (field()?.currentEditor() as? NSTextView)?.doCommand(by: #selector(NSResponder.cancelOperation(_:))); settle()
        check("Escape still cancels an invalid empty draft", field() == nil && store.commits.count == 1)
        open(); _ = type("Focus accepted")
        window.makeFirstResponder(host); settle()
        check("focus loss commits once", store.source(1)?.name == "Focus accepted" && store.commits.count == 2 && field() == nil)
        open(); _ = type("Stale camera")
        store.project.sources.removeAll { $0.id == 1 }; settle()
        check("removing a camera cancels its local draft", field() == nil && store.source(2)?.name == "Close" && store.commits.count == 2)
        store.project.sources.append(.init(id: 1, inputID: 303, name: "Replacement")); settle()
        open(); _ = type("Stale project")
        store.project = .init(sources: [.init(id: 1, inputID: 404, name: "Other show")], scenes: []); settle()
        check("changing projects cancels drafts instead of renaming a reused ID", field() == nil && store.source(1)?.name == "Other show" && store.commits.count == 2)
        open(); _ = type("Stale reopened document")
        store.documentSessionID = UUID(); settle()
        check("reopening the same project cancels drafts from its previous document session", field() == nil && store.source(1)?.name == "Other show" && store.commits.count == 2)
        check("all name-editing checks use a never-visible window", !window.isVisible)
        runDefaultTitleEditorRegression(check: check)
        print("Source-name editor regressions: \(checks) checks, \(failures) failures")
        if failures > 0 { exit(1) }
    }
}

@MainActor private final class DefaultTitleBindingFixture: ObservableObject {
    @Published var text = "Old title"
    var accepted: [String] = []
}

private struct DefaultTitleScreenshotRows: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(store.tr("Recorded shot names")).font(.title3.bold())
            VStack(alignment: .leading, spacing: 7) {
                Text("CAM 1 · Wide").font(.headline)
                SourceDefaultShotTitleField(sourceID: 1)
            }.padding(12).background(Color(red: 0.13, green: 0.14, blue: 0.17)).clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 7) {
                Text("CAM 2 · Close").font(.headline)
                SourceDefaultShotTitleField(sourceID: 2)
            }.padding(12).background(Color(red: 0.13, green: 0.14, blue: 0.17)).clipShape(RoundedRectangle(cornerRadius: 8))
            Text(store.tr("Enter saves; Escape cancels. Empty uses the camera name."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.padding(18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(red: 0.08, green: 0.09, blue: 0.11))
    }
}

@MainActor private func runDefaultTitleEditorRegression(check: (String, @autoclosure () -> Bool) -> Void) {
    let store = AppStore()
    let baseline = ShowProject(sources: [.init(id: 1, inputID: 101, name: "Wide", defaultShotTitle: "Wide stage"),
                                          .init(id: 2, inputID: 202, name: "Close")], scenes: [])
    store.project = baseline
    store.project.shotNameLists = [.init(name: "Stage", titles: ["Audience", "Band portrait"], cameraIDs: [1], appliesToAllCameras: false)]
    let host = NSHostingView(rootView: DefaultTitleScreenshotRows().environmentObject(store).preferredColorScheme(.dark))
    host.sizingOptions = []
    let window = SourceNameTestWindow(contentRect: .init(x: 0, y: 0, width: 500, height: 340), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.appearance = .init(named: .darkAqua); window.contentView = host
    defer { window.contentView = nil; window.close() }
    func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    func settle() { for _ in 0..<3 { host.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.04)) }; host.layoutSubtreeIfNeeded() }
    func field(_ id: Int = 1) -> NSTextField? {
        descendants(host).compactMap { $0 as? NSTextField }.first { $0.accessibilityIdentifier() == "camera-default-shot-editor-\(id)" }
    }
    func type(_ text: String, id: Int = 1) -> NSTextView? {
        guard let value = field(id) else { return nil }
        window.makeFirstResponder(value)
        guard let editor = value.currentEditor() as? NSTextView else { return nil }
        editor.selectAll(nil); editor.insertText(text, replacementRange: editor.selectedRange()); settle(); return editor
    }
    func enter(_ editor: NSTextView?) { editor?.doCommand(by: #selector(NSResponder.insertNewline(_:))); settle() }
    func escape(_ editor: NSTextView?) { editor?.doCommand(by: #selector(NSResponder.cancelOperation(_:))); settle() }
    func labels() -> String {
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return "" }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard let image = bitmap.cgImage else { return "" }
        let request = VNRecognizeTextRequest(); request.recognitionLevel = .accurate; request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-US", "pl-PL"]
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
    func normalized(_ value: String) -> String { String(value.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }).lowercased() }
    func sees(_ value: String) -> Bool { normalized(labels()).contains(normalized(value)) }
    func cancelToBaseline() { escape(field()?.currentEditor() as? NSTextView) }
    settle()
    check("REC rows expose two native fields with distinct camera identifiers", field(1) != nil && field(2) != nil && field(1) !== field(2))
    check("custom REC title and empty camera-name fallback are represented distinctly", field(1)?.stringValue == "Wide stage" && field(2)?.stringValue == "" && field(2)?.placeholderString == "Close")
    check("REC rows display accepted custom and fallback names", sees("REC title: Wide stage") && sees("REC title: Close"))
    let editor = type("  Łódź · solo 🎥  ")
    check("REC typing uses the real native field editor and remains a local draft", editor != nil && store.source(1)?.defaultShotTitle == "Wide stage" && store.defaultTitleCommits.isEmpty && store.defaultTitleUndo.isEmpty)
    enter(editor)
    check("REC Return trims a Unicode draft in exactly one commit", store.source(1)?.defaultShotTitle == "Łódź · solo 🎥" && store.defaultTitleCommits.count == 1 && store.defaultTitleUndo.count == 1)
    check("REC accepted title refreshes both field and visible recording label", field(1)?.stringValue == "Łódź · solo 🎥" && sees("REC title:") && sees("solo"))
    enter(field()?.currentEditor() as? NSTextView)
    check("REC Return without a metadata change creates no additional history entry", store.defaultTitleCommits.count == 1 && store.defaultTitleUndo.count == 1)
    let cancelled = type("Discarded")
    escape(cancelled)
    check("REC Escape restores the accepted title without committing", field()?.stringValue == "Łódź · solo 🎥" && store.source(1)?.defaultShotTitle == "Łódź · solo 🎥" && store.defaultTitleCommits.count == 1)
    _ = type("Unsaved focus loss")
    window.makeFirstResponder(host); settle()
    check("REC focus loss keeps the draft without saving metadata", field()?.stringValue == "Unsaved focus loss" && store.source(1)?.defaultShotTitle == "Łódź · solo 🎥" && store.defaultTitleCommits.count == 1)
    cancelToBaseline()
    let current = type("   "); enter(current)
    check("empty REC title intentionally restores current camera-name fallback", store.source(1)?.defaultShotTitle == "" && field()?.placeholderString == "Wide" && sees("REC title: Wide") && store.defaultTitleCommits.count == 2)
    store.project.sources[0].name = "Renamed wide"; settle()
    check("empty REC fallback follows a camera rename without storing a copied title", field()?.placeholderString == "Renamed wide" && field()?.stringValue == "" && sees("REC title: Renamed wide"))
    let unicodeLimit = type(String(repeating: "🎥", count: 1024)); enter(unicodeLimit)
    check("REC native field accepts exactly 4096 UTF-8 bytes", store.source(1)?.defaultShotTitle.utf8.count == 4096 && store.defaultTitleCommits.count == 3)
    let tooLong = type(String(repeating: "🎥", count: 1025)); enter(tooLong)
    check("REC byte-limit rejection retains draft without a partial commit", field()?.stringValue.utf8.count == 4100 && store.source(1)?.defaultShotTitle.utf8.count == 4096 && store.defaultTitleCommits.count == 3 && sees("Use no more than 4096 UTF-8 bytes for the default shot name."))
    escape(tooLong)
    check("REC Escape recovers from an invalid long draft", field()?.stringValue.utf8.count == 4096 && store.defaultTitleCommits.count == 3)
    let invalid = type("Internal\u{0001}control"); enter(invalid)
    check("REC single-line error is visible and leaves accepted metadata intact", store.source(1)?.defaultShotTitle.utf8.count == 4096 && store.defaultTitleCommits.count == 3 && sees("Use a single line for the default shot name."))
    escape(invalid)
    let beforeText = store.defaultTitleCommits.count
    let textEditor = type("jkl")
    let clipboard = NSPasteboard(name: .init("pl.kosa.KosaEdit.tests.RECTitleClipboard." + UUID().uuidString))
    clipboard.clearContents(); clipboard.setString(" + clipboard", forType: .string)
    textEditor?.setSelectedRange(.init(location: textEditor?.string.utf16.count ?? 0, length: 0))
    let read = textEditor?.readSelection(from: clipboard) ?? false; settle()
    check("REC JKL and private clipboard input remain editable text", read && field()?.stringValue == "jkl + clipboard" && store.defaultTitleCommits.count == beforeText)
    clipboard.clearContents(); escape(textEditor)
    _ = type("Protected draft"); store.isProjectLocked = true; settle()
    check("password locking discards the local REC draft", field()?.stringValue == store.source(1)?.defaultShotTitle && store.defaultTitleCommits.count == beforeText)
    check("password lock disables the native REC text field", field()?.isEnabled == false)
    store.isProjectLocked = false; settle()
    check("unlock restores native REC editing", field()?.isEnabled == true)
    let stale = type("My unsaved title"); store.project.sources[0].defaultShotTitle = "External title"; settle(); enter(stale)
    check("external title change cannot be overwritten by an old local draft", store.source(1)?.defaultShotTitle == "External title" && field()?.stringValue == "My unsaved title" && store.defaultTitleCommits.count == beforeText && sees("The camera's default shot name changed. Reopen the editor."))
    escape(stale)
    check("REC Escape reloads the current external title", field()?.stringValue == "External title")
    _ = type("Previous project draft")
    store.project = .init(sources: [.init(id: 1, inputID: 303, name: "Other show", defaultShotTitle: "Other default"), .init(id: 2, inputID: 404, name: "Other close")], scenes: [])
    settle()
    check("project replacement cancels a REC draft for a reused camera ID", field()?.stringValue == "Other default" && store.defaultTitleCommits.count == beforeText)
    _ = type("Removed camera draft"); store.project.sources.removeAll { $0.id == 1 }; settle()
    check("camera removal cancels a REC draft without touching another camera", field()?.stringValue == "" && store.source(2)?.defaultShotTitle == "" && store.defaultTitleCommits.count == beforeText)
    check("missing-camera row disables its native REC field", field()?.isEnabled == false)
    check("all REC metadata UI checks use a never-visible window", !window.isVisible)

    // The actual palette uses a binding assignment. Exercise that exact update
    // through the production representable while AppKit's field editor is live,
    // without presenting a menu on the user's desktop.
    let binding = DefaultTitleBindingFixture()
    let paletteHost = NSHostingView(rootView: SourceDefaultShotTitleNativeField(text: Binding(get: { binding.text }, set: { binding.text = $0 }),
        placeholder: "Wide", label: "Default shot name", identifier: "palette-native-title", commit: { binding.accepted.append(binding.text) }, cancel: { binding.text = "Old title" })
        .frame(width: 330, height: 25).padding(12))
    let paletteWindow = SourceNameTestWindow(contentRect: .init(x: 0, y: 0, width: 360, height: 55), styleMask: [.titled], backing: .buffered, defer: false)
    paletteWindow.isReleasedWhenClosed = false; paletteWindow.contentView = paletteHost
    defer { paletteWindow.contentView = nil; paletteWindow.close() }
    func settlePalette() { for _ in 0..<3 { paletteHost.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.04)) } }
    settlePalette()
    let paletteField = descendants(paletteHost).compactMap { $0 as? NSTextField }.first { $0.isEditable }
    paletteWindow.makeFirstResponder(paletteField)
    let paletteEditor = paletteField?.currentEditor() as? NSTextView
    paletteEditor?.selectAll(nil); paletteEditor?.insertText("Old local draft", replacementRange: paletteEditor?.selectedRange() ?? .init(location: 0, length: 0)); settlePalette()
    binding.text = "Audience"; paletteHost.rootView = SourceDefaultShotTitleNativeField(text: Binding(get: { binding.text }, set: { binding.text = $0 }),
        placeholder: "Wide", label: "Default shot name", identifier: "palette-native-title", commit: { binding.accepted.append(binding.text) }, cancel: { binding.text = "Old title" })
        .frame(width: 330, height: 25).padding(12)
    settlePalette()
    check("palette binding replaces the live native field-editor draft", paletteEditor != nil && paletteEditor?.string == "Audience" && paletteField?.stringValue == "Audience")
    paletteEditor?.doCommand(by: #selector(NSResponder.insertNewline(_:))); settlePalette()
    check("Return after palette selection accepts the selected title rather than stale typed text", binding.accepted == ["Audience"] && binding.text == "Audience")
    check("palette synchronization test never presents a native menu or window", !paletteWindow.isVisible)

    // Render the production per-camera title fields for the documentation.
    store.project = baseline; store.language = "en"; store.loadTranslations(); store.isProjectLocked = false; settle()
    if let folderPath = ProcessInfo.processInfo.environment["KOSA_SOURCE_NAME_EDITOR_IMAGES"] {
        let folder = URL(fileURLWithPath: folderPath); try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for language in ["en", "pl"] {
            store.language = language; store.loadTranslations(); settle()
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { check("REC screenshot \(language) renders", false); continue }
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let data = bitmap.representation(using: .png, properties: [:])
            try? data?.write(to: folder.appendingPathComponent("camera-default-shot-titles-\(language).png"))
            check("REC screenshot \(language) renders both camera rows without clipping", data != nil && field(1)?.frame.width ?? 0 > 100 && field(2)?.frame.width ?? 0 > 100)
        }
    }
}
