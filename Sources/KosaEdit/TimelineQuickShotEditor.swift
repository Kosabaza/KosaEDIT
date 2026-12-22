import SwiftUI
import AppKit
import KosaCore

/// A draft belongs to the exact shot that was double-clicked. All fields are
/// committed together through the normal placement/Undo path, never on blur.
struct TimelineQuickShotDraft {
    let request: ShotEditorRequest
    let frameRate: FrameRate
    var shot: Shot
    var startText: String
    var durationText: String

    init(request: ShotEditorRequest, frameRate: FrameRate) {
        self.request = request; self.frameRate = frameRate; shot = request.draft
        startText = Timecode.format(request.draft.startFrame, rate: frameRate)
        durationText = String(request.draft.durationFrames)
    }

    func prepared() throws -> Shot {
        var result = shot
        result.startFrame = try Timecode.parse(startText, rate: frameRate)
        guard let duration = ShotDurationInput.parse(durationText) else {
            throw ProjectIOError.invalid("Enter a positive whole number of frames without separators.")
        }
        guard result.title.utf8.count <= 4096, result.notes.utf8.count <= 65_536 else {
            throw ProjectIOError.invalid("The shot title or notes are too long.")
        }
        result.durationFrames = duration
        return result
    }

    @MainActor @discardableResult func save(to store: AppStore) throws -> Shot {
        guard store.project.frameRate == frameRate else {
            throw ProjectIOError.invalid("The project changed or editing is locked. Reopen the shot editor.")
        }
        return try store.saveShotEditor(request, draft: prepared(), mode: .exact, untilNextCut: false)
    }
}

/// One transient editor per application; native anchors keep it beside the
/// actual shot, including shots represented by the dense timeline overview.
@MainActor final class TimelineQuickShotEditorPresenter: NSObject, NSPopoverDelegate {
    static let shared = TimelineQuickShotEditorPresenter()
    private(set) var activeRequest: ShotEditorRequest?
    private(set) var popover: NSPopover?
    private weak var anchorWindow: NSWindow?
    private weak var priorResponder: NSResponder?

    @discardableResult func show(shotID: UUID, sceneID: UUID, store: AppStore, anchor: NSView, rect: CGRect? = nil) -> Bool {
        guard store.canEdit, anchor.window?.isVisible == true,
              let scene = store.project.scenes.first(where: { $0.id == sceneID }),
              let shot = scene.shots.first(where: { $0.id == shotID }) else { return false }
        close()
        store.selectTimelineShot(shot, sceneID: sceneID)
        let request = ShotEditorRequest(projectID: store.project.id, sceneID: sceneID, original: shot, draft: shot, placement: .exact)
        activeRequest = request; anchorWindow = anchor.window; priorResponder = anchor.window?.firstResponder
        let popover = NSPopover()
        popover.behavior = .transient; popover.animates = false; popover.delegate = self
        popover.contentSize = .init(width: 420, height: 550)
        popover.contentViewController = NSHostingController(rootView: TimelineQuickShotEditor(request: request, frameRate: store.project.frameRate,
            close: { [weak self] in self?.close(requestID: request.id) }, advanced: { [weak self, weak store] draft in
                guard let self, let store else { return }
                guard self.activeRequest?.id == request.id else { return }
                self.close()
                guard store.canEdit, store.project.id == request.projectID,
                      store.project.scenes.first(where: { $0.id == request.sceneID })?.shots.first(where: { $0.id == shotID }) == shot else { return }
                store.shotEditorRequest = .init(projectID: request.projectID, sceneID: request.sceneID, original: shot, draft: draft, placement: .exact)
            }).environmentObject(store))
        self.popover = popover
        let bounds = anchor.bounds
        let proposed = rect ?? bounds
        let target = proposed.intersection(bounds)
        popover.show(relativeTo: target.isNull || target.isEmpty ? bounds : target, of: anchor, preferredEdge: .maxY)
        // A programmatically focused native field does not itself make an
        // NSPopover's window key. Keyboard input must reach the editor first.
        popover.contentViewController?.view.window?.makeKey()
        if let root = popover.contentViewController?.view {
            func titleField(in view: NSView) -> NSTextField? {
                if let field = view as? NSTextField, field.accessibilityIdentifier() == "timeline-quick-title" { return field }
                return view.subviews.lazy.compactMap { titleField(in: $0) }.first
            }
            if let field = titleField(in: root), let window = field.window {
                window.makeFirstResponder(field); field.currentEditor()?.selectAll(nil)
            }
        }
        return popover.isShown
    }

    func close() {
        if let popover { popover.performClose(nil) }
        else { clearSession() }
    }
    func close(requestID: UUID) {
        // AppKit can retain closed hosting views long enough for their queued
        // project/ARM observers to run after another shot editor has opened.
        guard activeRequest?.id == requestID else { return }
        close()
    }
    func popoverDidClose(_ notification: Notification) {
        guard let closed = notification.object as? NSPopover, closed === popover else { return }
        clearSession()
    }
    private func clearSession() {
        let window = anchorWindow, responder = priorResponder
        popover = nil; activeRequest = nil; anchorWindow = nil; priorResponder = nil
        if let window, window.isKeyWindow, responder is TimelineKeyboardResponder,
           window.firstResponder == nil || window.firstResponder === responder {
            window.makeFirstResponder(responder)
        }
    }
}

struct TimelineQuickShotEditor: View {
    @EnvironmentObject private var store: AppStore
    @State private var draft: TimelineQuickShotDraft
    @State private var message = ""
    let close: () -> Void
    let advanced: (Shot) -> Void

    init(request: ShotEditorRequest, frameRate: FrameRate, close: @escaping () -> Void, advanced: @escaping (Shot) -> Void) {
        _draft = State(initialValue: .init(request: request, frameRate: frameRate))
        self.close = close; self.advanced = advanced
    }
    private var scene: ShowScene? { store.project.scenes.first(where: { $0.id == draft.request.sceneID }) }
    private var validContext: Bool {
        store.canEdit && store.project.id == draft.request.projectID && store.project.frameRate == draft.frameRate &&
            scene?.shots.first(where: { $0.id == draft.request.original?.id }) == draft.request.original
    }
    private var lists: [ShotNameList] { ShotNameCatalog.lists(for: draft.shot.sourceID, in: store.project.shotNameLists) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(store.tr("Quick edit shot")).font(.headline)
                Spacer()
                Button(action: close) { Image(systemName: "xmark") }.buttonStyle(.borderless)
                    .accessibilityLabel(store.tr("Cancel")).accessibilityIdentifier("timeline-quick-cancel")
            }
            Text(scene?.name ?? store.tr("No scene")).font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
            field("Shot title") {
                HStack(spacing: 5) {
                    TimelineQuickShotTextField(text: $draft.shot.title, identifier: "timeline-quick-title", label: store.tr("Shot title"), focusInitially: true, commit: save, cancel: close)
                        .frame(height: 27)
                    Menu {
                        if lists.isEmpty { Text(store.tr("No shot name lists for this camera")) }
                        ForEach(lists) { list in
                            Menu(list.name) { ForEach(Array(list.titles.enumerated()), id: \.offset) { _, title in Button(title) { draft.shot.title = title } } }
                        }
                    } label: { Image(systemName: "list.bullet") }
                        .menuStyle(.borderlessButton).fixedSize().help(store.tr("Choose a shot name"))
                        .accessibilityLabel(store.tr("Choose a shot name")).accessibilityIdentifier("timeline-quick-palette")
                }
            }
            field("notes") {
                ShotDescriptionField(notes: $draft.shot.notes, sourceID: draft.shot.sourceID, manualEditor: AnyView(
                    TimelineQuickShotTextField(text: $draft.shot.notes, identifier: "timeline-quick-notes", label: store.tr("notes"),
                                               multiline: true, commit: save, cancel: close).frame(height: 65)
                ), accessibilityIdentifier: "timeline-quick-notes")
            }
            HStack(alignment: .top, spacing: 12) {
                field("Camera") {
                    Picker(store.tr("Camera"), selection: $draft.shot.sourceID) {
                        ForEach(store.project.sources) { Text("CAM \($0.id) · \($0.name)").tag($0.id) }
                    }.labelsHidden().accessibilityIdentifier("timeline-quick-camera")
                }
                field("Output") {
                    Picker(store.tr("Output"), selection: $draft.shot.route.kind) {
                        ForEach(RouteKind.allCases) { Text(store.tr($0.rawValue)).tag($0) }
                    }.labelsHidden().accessibilityIdentifier("timeline-quick-output")
                    Stepper("\(draft.shot.route.kind == .aux ? "AUX" : "M/E") \(draft.shot.route.index + 1)", value: $draft.shot.route.index, in: 0...(draft.shot.route.kind == .aux ? 63 : 3))
                }
            }
            HStack(alignment: .top, spacing: 12) {
                field("Start") {
                    TimelineQuickShotTextField(text: $draft.startText, identifier: "timeline-quick-start", label: store.tr("Start"), monospaced: true, commit: save, cancel: close).frame(height: 27)
                }
                field("Duration · frames") {
                    TimelineQuickShotTextField(text: $draft.durationText, identifier: "timeline-quick-duration", label: store.tr("Duration · frames"), monospaced: true, commit: save, cancel: close).frame(height: 27)
                    if let frames = ShotDurationInput.parse(draft.durationText) {
                        Text(String(format: store.tr("%.2f seconds"), Double(frames) / draft.frameRate.actual)).font(.caption2).foregroundStyle(Theme.muted)
                    }
                }
            }
            if draft.shot.route.kind == .program {
                HStack(alignment: .top, spacing: 12) {
                    field("Alternative camera") {
                        Picker(store.tr("Alternative camera"), selection: $draft.shot.alternativeSourceID) {
                            Text(store.tr("None")).tag(Optional<Int>.none)
                            ForEach(store.project.sources.filter { $0.id != draft.shot.sourceID }) {
                                Text("CAM \($0.id) · \($0.name)").tag(Optional($0.id))
                            }
                        }.labelsHidden().accessibilityIdentifier("timeline-quick-alternative")
                    }
                    field("Ask before transition · seconds") {
                        TextField("5", value: $draft.shot.cameraChoiceLeadSeconds, format: .number)
                            .textFieldStyle(.roundedBorder).accessibilityIdentifier("timeline-quick-alternative-lead")
                    }
                }
            }
            if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            Spacer(minLength: 0)
            Text(store.tr("Enter saves all changes; Escape cancels. Shift+Enter adds a line to notes."))
                .font(.caption2).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(store.tr("Full editor…"), action: openAdvanced).accessibilityIdentifier("timeline-quick-advanced")
                Spacer()
                Button(store.tr("Cancel"), action: close).accessibilityIdentifier("timeline-quick-cancel-button")
                Button(store.tr("Save shot"), action: save).buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("timeline-quick-save")
            }
        }.padding(16).frame(width: 420, height: 550).background(Theme.background).disabled(!validContext)
            .onChange(of: store.projectRevision) { _, _ in if !validContext { close() } }
            .onChange(of: store.canEdit) { _, allowed in if !allowed { close() } }
            .onExitCommand(perform: close)
            .onChange(of: draft.shot.route.kind) { _, kind in
                draft.shot.route.index = 0
                if kind != .program { draft.shot.transition = .cut; draft.shot.alternativeSourceID = nil }
            }
            .onChange(of: draft.shot.sourceID) { _, source in if draft.shot.alternativeSourceID == source { draft.shot.alternativeSourceID = nil } }
    }
    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) { Text(store.tr(title)).font(.caption).foregroundStyle(Theme.muted); content() }
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func save() {
        guard validContext else { close(); return }
        do { _ = try draft.save(to: store); close() }
        catch { message = store.tr(error.localizedDescription) }
    }
    private func openAdvanced() {
        guard validContext else { close(); return }
        do { advanced(try draft.prepared()) }
        catch { message = store.tr(error.localizedDescription) }
    }
}

/// Native fields keep J/K/L, arrows and clipboard commands as text editing.
/// Return saves the entire draft, while changing focus only updates its text.
struct TimelineQuickShotTextField: NSViewRepresentable {
    @Binding var text: String
    let identifier: String
    let label: String
    var multiline = false
    var monospaced = false
    var focusInitially = false
    let commit: () -> Void
    let cancel: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: text)
        field.isEditable = true; field.isSelectable = true; field.isBezeled = true; field.bezelStyle = .roundedBezel
        field.usesSingleLineMode = !multiline; field.maximumNumberOfLines = multiline ? 0 : 1
        field.lineBreakMode = multiline ? .byWordWrapping : .byTruncatingTail
        field.font = monospaced ? .monospacedSystemFont(ofSize: 12, weight: .regular) : .systemFont(ofSize: 12)
        field.setAccessibilityLabel(label); field.setAccessibilityIdentifier(identifier)
        field.delegate = context.coordinator
        if focusInitially { DispatchQueue.main.async { [weak field] in
            guard let field, let window = field.window else { return }
            guard !(window.firstResponder is NSTextView), !(window.firstResponder is NSControl) else { return }
            window.makeFirstResponder(field); field.currentEditor()?.selectAll(nil)
        } }
        return field
    }
    func updateNSView(_ field: NSTextField, context: Context) {
        let modelChanged = context.coordinator.modelText != text
        context.coordinator.parent = self
        context.coordinator.modelText = text
        if let editor = field.currentEditor() as? NSTextView {
            // A palette selection can change the binding while this field
            // still owns the native editor. Keep Enter from restoring old text.
            if modelChanged && editor.string != text {
                let selection = editor.selectedRange()
                editor.string = text; field.stringValue = text
                let length = (text as NSString).length
                editor.setSelectedRange(NSRange(location: min(selection.location, length), length: min(selection.length, max(0, length - min(selection.location, length)))))
            }
        } else if field.stringValue != text { field.stringValue = text }
    }
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: TimelineQuickShotTextField
        var modelText: String
        init(_ parent: TimelineQuickShotTextField) { self.parent = parent; modelText = parent.text }
        func controlTextDidChange(_ notification: Notification) {
            if let field = notification.object as? NSTextField { parent.text = field.stringValue; modelText = field.stringValue }
        }
        func controlTextDidEndEditing(_ notification: Notification) {
            if let field = notification.object as? NSTextField { parent.text = field.stringValue; modelText = field.stringValue }
        }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            if command == #selector(NSResponder.cancelOperation(_:)) { parent.cancel(); return true }
            if command == #selector(NSResponder.insertNewline(_:)) {
                if parent.multiline && NSApp.currentEvent?.modifierFlags.intersection([.shift, .option]).isEmpty == false {
                    textView.insertNewlineIgnoringFieldEditor(nil); return true
                }
                parent.text = textView.string; modelText = textView.string; parent.commit(); return true
            }
            return false
        }
    }
}

/// The overview is a painted aggregate, so retain a real native click anchor
/// and resolve the exact shot from the interval index at the clicked frame.
struct TimelineOverviewHitSurface: NSViewRepresentable {
    let identifier: String
    var onTapWithModifiers: ((Double, Bool, NSView, NSEvent.ModifierFlags) -> Void)? = nil
    let onClick: (Double, Bool, NSView) -> Void
    func makeNSView(context: Context) -> TimelineOverviewHitSurfaceView { TimelineOverviewHitSurfaceView() }
    func updateNSView(_ view: TimelineOverviewHitSurfaceView, context: Context) {
        view.onClick = onClick; view.onTapWithModifiers = onTapWithModifiers; view.setAccessibilityIdentifier(identifier)
        view.setAccessibilityElement(true); view.setAccessibilityRole(.group)
    }
}
final class TimelineOverviewHitSurfaceView: NSView {
    var onClick: ((Double, Bool, NSView) -> Void)?
    var onTapWithModifiers: ((Double, Bool, NSView, NSEvent.ModifierFlags) -> Void)?
    override var acceptsFirstResponder: Bool { false }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        let pixel = convert(event.locationInWindow, from: nil).x
        if let onTapWithModifiers { onTapWithModifiers(pixel, event.clickCount > 1, self, event.modifierFlags) }
        else { onClick?(pixel, event.clickCount > 1, self) }
    }
}
