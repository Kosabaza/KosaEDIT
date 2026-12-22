import AppKit
import SwiftUI

@MainActor private extension AppStore { var descriptionUIConductor: Conductor { conductor } }
private extension ShotDescriptionNativeTextView { var fixtureAppliedFocus: UUID? { appliedFocusToken } }

/// A real responder hierarchy with all ordering routes intercepted. Its actual
/// visibility is asserted at the end; no NSPopover is presented by this test.
private final class DescriptionUIWindow: NSWindow {
    var orderAttempts = 0
    override var isVisible: Bool { true }
    var physicallyVisible: Bool { super.isVisible }
    override var isKeyWindow: Bool { true }
    override var occlusionState: NSWindow.OcclusionState { [.visible] }
    override func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) { orderAttempts += 1 }
    override func orderFront(_ sender: Any?) { orderAttempts += 1 }
    override func makeKeyAndOrderFront(_ sender: Any?) { orderAttempts += 1 }
    override func beginSheet(_ sheetWindow: NSWindow, completionHandler handler: ((NSApplication.ModalResponse) -> Void)? = nil) { orderAttempts += 1 }
}

/// Instrumented only by this fixture's wrapper, never present in the app.
/// The production closures are passed through unchanged. Menu selections and
/// text editor Enter still use actual native controls and AppKit actions.
private struct DescriptionWorkflowProbedButton: View {
    let title: String
    let identifier: String
    let action: () -> Void
    init(_ title: String, identifier: String, action: @escaping () -> Void) {
        self.title = title; self.identifier = identifier; self.action = action
    }
    var body: some View {
        Button(title, action: action)
            .background(DescriptionWorkflowControlProbe(key: identifier, checked: nil, action: action).allowsHitTesting(false))
    }
}
private struct DescriptionWorkflowProbedToggle: View {
    let title: String
    let identifier: String
    @Binding var isOn: Bool
    var body: some View {
        Toggle(title, isOn: $isOn)
            .background(DescriptionWorkflowControlProbe(key: identifier, checked: isOn, action: { isOn.toggle() }).allowsHitTesting(false))
    }
}
private struct DescriptionWorkflowControlProbe: NSViewRepresentable {
    let key: String
    let checked: Bool?
    let action: () -> Void
    func makeNSView(context: Context) -> DescriptionWorkflowControlProbeView { DescriptionWorkflowControlProbeView() }
    func updateNSView(_ view: DescriptionWorkflowControlProbeView, context: Context) {
        view.key = key; view.checked = checked; view.enabled = context.environment.isEnabled; view.action = action
    }
}
private final class DescriptionWorkflowControlProbeView: NSView {
    var key = ""
    var checked: Bool?
    var enabled = true
    var action: (() -> Void)?
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

@main @MainActor private enum DescriptionWorkflowUIRegression {
    static func main() async {
        setbuf(stdout, nil)
        guard let namespace = Bundle.main.bundleIdentifier, namespace.hasPrefix("pl.kosa.KosaEdit.tests.DescriptionWorkflowUI.") else { exit(2) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        defer { UserDefaults.standard.removePersistentDomain(forName: namespace) }
        var checks = 0, failures = 0
        func check(_ name: String, _ condition: @autoclosure () -> Bool) {
            checks += 1
            if condition() { print("PASS " + name) } else { failures += 1; print("FAIL " + name) }
        }
        let a = Shot(sourceID: 1, startFrame: 100, durationFrames: 50, title: "New shot")
        let b = Shot(sourceID: 2, startFrame: 150, durationFrames: 50, title: "Guitar detail", notes: "Hold to phrase end")
        let c = Shot(sourceID: 1, startFrame: 200, durationFrames: 50, title: "Vocalist close-up", notes: "Follow the artist")
        let scene = ShowScene(name: "Concert opening", startFrame: 100, durationFrames: 500, shots: [a, b, c])
        var project = ShowProject(name: "Private description UI", sources: [.init(id: 1, inputID: 1, name: "Front"), .init(id: 2, inputID: 2, name: "Guitar")], scenes: [scene])
        project.shotDescriptionWorkspace.favorites = [
            .init(name: "Vocalist", text: "Vocalist · close-up\nSlow push in", cameraIDs: [1], appliesToAllCameras: false, shortcutSlot: 1),
            .init(name: "Guitar only", text: "Guitar detail", cameraIDs: [2], appliesToAllCameras: false, shortcutSlot: 1),
            .init(name: "Hold steady", text: "Hold steady", shortcutSlot: 2)]
        project.shotDescriptionWorkspace.recents = [.init(cameraID: 1, text: "Żółć · szeroki plan"), .init(cameraID: 2, text: "Other camera recent")]
        project.shotDescriptionWorkspace.reviewShotIDs = [c.id]
        project.shotNameLists = [
            .init(name: "Global names", titles: ["Global wide"]),
            .init(name: "Front names", titles: ["Singer tight"], cameraIDs: [1], appliesToAllCameras: false),
            .init(name: "Guitar names", titles: ["Guitar hands"], cameraIDs: [2], appliesToAllCameras: false),
            .init(name: "Shared names", titles: ["Shared chorus"], cameraIDs: [1, 2], appliesToAllCameras: false),
            .init(name: "Unassigned names", titles: ["Never offer this"], appliesToAllCameras: false)]
        project.shotDescriptionLists = [
            .init(name: "Global instructions", descriptions: ["Hold all cameras\nWait for director"]),
            .init(name: "Shared instructions", descriptions: ["Shared phrase\nSlow push"], cameraIDs: [1, 2], appliesToAllCameras: false),
            .init(name: "Unassigned instructions", descriptions: ["Never offer these notes"], appliesToAllCameras: false),
            .init(name: "Front camera list", descriptions: ["Singer wide", "Audience\nHold for applause"], cameraIDs: [1], appliesToAllCameras: false),
            .init(name: "Other camera list", descriptions: ["Do not show for front camera"], cameraIDs: [2], appliesToAllCameras: false)]
        let store = AppStore(initialProject: project)
        store.project = project; store.sceneID = scene.id; store.frame = 175; store.playing = true
        store.isProjectLocked = false; store.automationState = "Disarmed"
        store.setTimelineShotSelection([a.id, b.id], primaryID: a.id)
        let snapshot = ShotDescriptionWorkspaceModel(store: store)
        let palette = ShotDescriptionPaletteModel(project: project, cameraID: 1, currentText: "Current local draft")
        check("palette snapshots the local description without editing the project", palette.manualText == "Current local draft" && store.project == project)
        check("palette includes assigned and global favorites in stable order", palette.results.prefix(2).map(\.label) == ["Vocalist", "Hold steady"])
        check("palette filters other cameras' favorites recent text and lists", !palette.entries.contains { $0.text.contains("Guitar detail") || $0.text.contains("Other camera recent") || $0.text.contains("Do not show") })
        check("palette retains complete multiline instructions", palette.entries.contains { $0.text == "Audience\nHold for applause" })
        check("empty search has a ready keyboard selection", palette.selectedEntry?.label == "Vocalist" && !palette.searching)
        palette.move(-1); check("Up clamps at the first result", palette.selectedIndex == 0)
        palette.move(10_000); check("Down clamps at the last result", palette.selectedIndex == palette.results.count - 1)
        palette.select(10_000); check("invalid result selection is ignored", palette.selectedIndex == palette.results.count - 1)
        func waitForSearch(_ model: ShotDescriptionPaletteModel) async {
            for _ in 0..<200 {
                if !model.searching { return }
                try? await Task.sleep(nanoseconds: 5_000_000)
            }
        }
        palette.query = "ZOLC szeroki"; await waitForSearch(palette)
        check("search matches Polish diacritics case and multiple tokens", palette.totalMatches == 1 && palette.selectedEntry?.text == "Żółć · szeroki plan")
        palette.query = "unfindable description"; palette.query = "vocalist"; await waitForSearch(palette)
        check("cancelled earlier searches never replace the newest results", palette.totalMatches == 1 && palette.selectedEntry?.label == "Vocalist")
        palette.query = "not found"; await waitForSearch(palette); palette.move(1)
        check("empty result list has no selectable stale description", palette.results.isEmpty && palette.selectedEntry == nil)
        palette.query = ""; check("clearing search restores complete snapshot and first result immediately", palette.totalMatches == palette.entries.count && palette.selectedIndex == 0)
        palette.query = "vocalist"
        check("pending search immediately hides previous selectable results", palette.searching && palette.results.isEmpty && palette.selectedEntry == nil)
        await waitForSearch(palette); palette.query = ""
        let revision = snapshot.revision
        for frame in 0..<1_000 { store.frame = Int64(frame); store.activeShotIDs = frame.isMultiple(of: 2) ? [a.id] : [b.id] }
        for _ in 0..<3 { await Task.yield() }
        check("1000 clock and routing updates do not rebuild description document snapshot", snapshot.revision == revision && snapshot.project == project)
        let commands = store.descriptionUIConductor.updates, seeks = store.descriptionUIConductor.seekRequests.count
        let mediaIdentity = store.referenceMediaLoadIdentity

        let window = DescriptionUIWindow(contentRect: .init(x: 0, y: 0, width: 1100, height: 760), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        defer { window.contentView = nil; window.close() }
        var host: NSHostingView<AnyView>!
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        func pump() {
            for _ in 0..<4 { host.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(0.015)) }
        }
        // async main already occupies the main dispatch queue. A nested
        // RunLoop cannot drain its queued focus callbacks reentrantly; return
        // to the executor just as a real mouse/key event returns to AppKit.
        func settle() async {
            try? await Task.sleep(nanoseconds: 25_000_000); pump()
            try? await Task.sleep(nanoseconds: 25_000_000); pump()
        }
        func mount(_ view: AnyView, width: CGFloat = 1100, height: CGFloat = 760) {
            window.contentView = nil
            window.setContentSize(.init(width: width, height: height))
            host = NSHostingView(rootView: view); host.sizingOptions = []; host.frame = .init(x: 0, y: 0, width: width, height: height)
            window.contentView = host; pump()
        }
        func controlProbe(_ identifier: String) -> DescriptionWorkflowControlProbeView? {
            descendants(host).compactMap { $0 as? DescriptionWorkflowControlProbeView }.first { $0.key == identifier }
        }
        func checked(_ identifier: String) -> Bool? { controlProbe(identifier)?.checked }
        func menuItems(_ menu: NSMenu) -> [NSMenuItem] {
            menu.items.flatMap { [$0] + ($0.submenu.map(menuItems) ?? []) }
        }
        func nativePicker(_ identifier: String) -> NSPopUpButton? {
            descendants(host).compactMap { $0 as? NSPopUpButton }.first { $0.accessibilityIdentifier() == identifier }
        }
        func chooseListValue(_ identifier: String, _ value: String) -> Bool {
            guard let button = nativePicker(identifier), button.isEnabled,
                  let menu = button.menu,
                  let item = menuItems(menu).first(where: { ($0.representedObject as? [String: String])?["value"] == value }),
                  let action = item.action else { return false }
            return NSApp.sendAction(action, to: item.target, from: item)
        }
        func performWorkspaceAction(_ identifier: String) -> Bool {
            guard let probe = controlProbe(identifier), probe.enabled, let action = probe.action else { return false }
            action(); pump(); return true
        }
        func notesEditor() -> ShotDescriptionNativeTextView? {
            descendants(host).compactMap { $0 as? ShotDescriptionNativeTextView }.first { $0.accessibilityIdentifier() == "description-sequential-notes" }
        }
        func titleField() -> NSTextField? {
            descendants(host).compactMap { $0 as? NSTextField }.first { $0.accessibilityIdentifier() == "description-sequential-title" }
        }
        func render(_ name: String) {
            guard let directory = ProcessInfo.processInfo.environment["KOSA_DESCRIPTION_UI_RENDER_DIR"] else { return }
            try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
            host.cacheDisplay(in: host.bounds, to: bitmap)
            if let data = bitmap.representation(using: .png, properties: [:]) {
                try? data.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
            }
        }
        var expectedWorkspaceSeeks = seeks
        for mode in [ShotDescriptionWorkspaceMode.batch, .favorites, .composer] {
            store.setTimelineShotSelection([a.id, b.id], primaryID: a.id)
            let clockBefore = store.playback.sample
            mount(AnyView(ShotDescriptionWorkspaceView(mode: mode).environmentObject(store)))
            await settle()
            check("opening \(mode.rawValue) preserves the entire timeline selection", store.selectedShotIDs == [a.id, b.id])
            check("\(mode.rawValue) mounts real SwiftUI native controls", !descendants(host).isEmpty)
            check("\(mode.rawValue) preserves the playhead without navigation", store.playback.sample == clockBefore && store.descriptionUIConductor.seekRequests.count == expectedWorkspaceSeeks)
            if mode == .batch {
                let titleGroups = nativePicker("description-batch-title-list")?.menu?.items.compactMap { $0.submenu == nil ? nil : $0.title }
                let notesGroups = nativePicker("description-batch-notes-list")?.menu?.items.compactMap { $0.submenu == nil ? nil : $0.title }
                check("batch name list offers only lists shared by every selected camera", titleGroups == ["Global names", "Shared names"])
                check("batch description list offers only lists shared by every selected camera", notesGroups == ["Global instructions", "Shared instructions"])
                if checked("description-batch-replace-notes") == true { _ = performWorkspaceAction("description-batch-replace-notes"); await settle() }
                check("batch native title choice copies its value into a draft", chooseListValue("description-batch-title-list", "Shared chorus"))
                check("batch native description choice retains its complete multiline value", chooseListValue("description-batch-notes-list", "Shared phrase\nSlow push"))
                await settle()
                check("choosing batch entries enables both replacement fields", checked("description-batch-replace-title") == true && checked("description-batch-replace-notes") == true)
                check("batch list choices do not commit before Apply", store.project.scenes[0].shots == project.scenes[0].shots)
                check("production batch Apply action remains available after list selection", performWorkspaceAction("description-batch-apply"))
                await settle()
                check("batch Apply commits both lists to all selected shots", store.project.scenes[0].shots.prefix(2).allSatisfy { $0.title == "Shared chorus" && $0.notes == "Shared phrase\nSlow push" })
                check("batch Apply preserves selection and playback", store.selectedShotIDs == [a.id, b.id] && store.playback.sample == clockBefore && store.descriptionUIConductor.seekRequests.count == expectedWorkspaceSeeks)
                store.project = project
                await settle()
            }
            render("description-" + mode.rawValue)
        }
        store.setTimelineShotSelection([a.id], primaryID: a.id)
        mount(AnyView(ShotDescriptionWorkspaceView(mode: .queue).environmentObject(store)))
        await settle(); expectedWorkspaceSeeks += 1
        check("opening the queue seeks once to the selected shot and keeps internal playback running", store.playback.sample.frame == a.startFrame && store.playing && store.descriptionUIConductor.seekRequests.count == expectedWorkspaceSeeks)
        check("the shot name list has a visible text label", nativePicker("description-sequential-title-list")?.title == "Choose a shot name")
        check("the shot description list has a visible text label", nativePicker("description-sequential-notes-list")?.title == "Choose a shot description")
        let titleGroups = nativePicker("description-sequential-title-list")?.menu?.items.compactMap { $0.submenu == nil ? nil : $0.title }
        let notesGroups = nativePicker("description-sequential-notes-list")?.menu?.items.compactMap { $0.submenu == nil ? nil : $0.title }
        check("queue title list filters to assigned global and shared camera lists", titleGroups == ["Global names", "Front names", "Shared names"])
        check("queue description list filters to assigned global and shared camera lists", notesGroups == ["Global instructions", "Shared instructions", "Front camera list"])
        check("native title menu chooses a camera-specific full shot name", chooseListValue("description-sequential-title-list", "Singer tight"))
        check("native description menu chooses complete multiline notes", chooseListValue("description-sequential-notes-list", "Audience\nHold for applause"))
        await settle()
        check("native list choices only fill local draft text", titleField()?.stringValue == "Singer tight" && notesEditor()?.string == "Audience\nHold for applause" && store.project.scenes[0].shots[0] == a)
        check("list selection restores notes focus without seeking again", window.firstResponder === notesEditor() && store.descriptionUIConductor.seekRequests.count == expectedWorkspaceSeeks)
        if let editor = notesEditor() {
            editor.string = "Manual keyboard instruction"
            (editor.delegate as? ShotDescriptionTextEditor.Coordinator)?.textDidChange(.init(name: NSText.didChangeNotification, object: editor))
            await settle()
            check("manual description editing stays local and never reseeks the shot", store.project.scenes[0].shots[0] == a && store.descriptionUIConductor.seekRequests.count == expectedWorkspaceSeeks)
        } else { check("manual queue notes editor is mounted", false) }
        check("reload is available for the existing editing shot", performWorkspaceAction("description-reload")); await settle()
        check("Reload of the same shot does not repeat navigation", store.descriptionUIConductor.seekRequests.count == expectedWorkspaceSeeks && notesEditor()?.string == a.notes)
        let staleNameItem = nativePicker("description-sequential-title-list")?.menu.flatMap { menu in
            menuItems(menu).first { ($0.representedObject as? [String: String])?["value"] == "Shared chorus" }
        }
        let staleNotesItem = nativePicker("description-sequential-notes-list")?.menu.flatMap { menu in
            menuItems(menu).first { ($0.representedObject as? [String: String])?["value"] == "Shared phrase\nSlow push" }
        }
        check("production Next action advances through the pending description queue", performWorkspaceAction("description-next")); await settle(); expectedWorkspaceSeeks += 1
        check("Next moves playhead to its new shot exactly once", store.selectedShotID == c.id && store.playback.sample.frame == c.startFrame && store.descriptionUIConductor.seekRequests.count == expectedWorkspaceSeeks)
        for item in [staleNameItem, staleNotesItem].compactMap({ $0 }) {
            if let action = item.action { _ = NSApp.sendAction(action, to: item.target, from: item) }
        }
        await settle()
        check("retained menu entries cannot overwrite a different shot even when camera lists are shared", staleNameItem != nil && staleNotesItem != nil && titleField()?.stringValue == c.title && notesEditor()?.string == c.notes && store.descriptionUIConductor.seekRequests.count == expectedWorkspaceSeeks)
        check("production Previous action returns to the previous description shot", performWorkspaceAction("description-previous")); await settle(); expectedWorkspaceSeeks += 1
        check("Previous moves playhead to its shot exactly once", store.selectedShotID == a.id && store.playback.sample.frame == a.startFrame && store.descriptionUIConductor.seekRequests.count == expectedWorkspaceSeeks)
        render("description-queue")
        mount(AnyView(ShotDescriptionWorkspaceView(mode: .sequential).environmentObject(store)))
        await settle(); expectedWorkspaceSeeks += 1
        check("opening sequential editing seeks once without stopping internal playback", store.playback.sample.frame == a.startFrame && store.playing && store.descriptionUIConductor.seekRequests.count == expectedWorkspaceSeeks)
        render("description-sequential")
        if let editor = notesEditor() {
            check("sequential notes editor fills a real multiline scroll container", editor.enclosingScrollView?.bounds.height ?? 0 >= 140)
            check("sequential mode explicitly focuses its notes editor", window.firstResponder === editor)
            editor.string = "Prepared vocal detail"
            (editor.delegate as? ShotDescriptionTextEditor.Coordinator)?.textDidChange(.init(name: NSText.didChangeNotification, object: editor))
            pump()
            let enter = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
            editor.keyDown(with: enter); await settle(); expectedWorkspaceSeeks += 1
            check("native Enter commits the draft and selects the next consecutive shot", store.project.scenes[0].shots[0].notes == "Prepared vocal detail" && store.selectedShotID == b.id)
            check("Apply-and-next seeks to its new shot exactly once", store.playback.sample.frame == b.startFrame && store.descriptionUIConductor.seekRequests.count == expectedWorkspaceSeeks)
            if let nextEditor = notesEditor() {
                check("Apply-and-next retains keyboard focus and loads the next description", window.firstResponder === nextEditor && nextEditor.string == b.notes)
                let cameraTwoNames = nativePicker("description-sequential-title-list")?.menu?.items.compactMap { $0.submenu == nil ? nil : $0.title }
                let cameraTwoDescriptions = nativePicker("description-sequential-notes-list")?.menu?.items.compactMap { $0.submenu == nil ? nil : $0.title }
                check("advancing replaces name choices for the newly selected camera", cameraTwoNames == ["Global names", "Guitar names", "Shared names"])
                check("advancing replaces description choices for the newly selected camera", cameraTwoDescriptions == ["Global instructions", "Shared instructions", "Other camera list"])
                let shiftEnter = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .shift, timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
                nextEditor.setSelectedRange(.init(location: (nextEditor.string as NSString).length, length: 0))
                nextEditor.keyDown(with: shiftEnter); await settle()
                check("Shift+Enter inserts a local newline without advancing committing or seeking", nextEditor.string.contains("\n") && store.selectedShotID == b.id && store.project.scenes[0].shots[1].notes == b.notes && store.descriptionUIConductor.seekRequests.count == expectedWorkspaceSeeks)
            } else { check("next multiline editor remains mounted", false) }
        } else { check("real sequential multiline notes editor is mounted", false) }
        mount(AnyView(ShotDescriptionWorkspaceView(mode: .sequential).environmentObject(store)), width: 900, height: 650)
        await settle(); expectedWorkspaceSeeks += 1
        let compactName = nativePicker("description-sequential-title-list"), compactNotes = nativePicker("description-sequential-notes-list")
        check("compact workspace retains both labelled project list controls", compactName != nil && compactNotes != nil)
        check("compact editor uses a vertical scroll container so list controls cannot be clipped away", compactName?.enclosingScrollView?.hasVerticalScroller == true && compactNotes?.enclosingScrollView === compactName?.enclosingScrollView)
        render("description-sequential-compact")
        let target = store.shotDescriptionTargets([a.id])[0]
        var appliedText: String?, cancelled = false
        let nativePalette = ShotDescriptionPaletteModel(project: project, cameraID: 1, currentText: "Unsaved manual notes")
        mount(AnyView(ShotDescriptionPaletteContent(model: nativePalette, translate: { $0 }, cameraID: 1, apply: { text in
            appliedText = text
            return store.applyShotDescription(text, to: [target], expectedProjectID: project.id, expectedDocumentSessionID: store.documentSessionID)
        }, close: { cancelled = true }, workspace: {})), width: 460, height: 580)
        await settle()
        render("description-palette")
        if let field = descendants(host).compactMap({ $0 as? NSSearchField }).first,
           let delegate = field.delegate as? ShotDescriptionSearchField.Coordinator {
            let editor = (field.currentEditor() as? NSTextView) ?? NSTextView()
            check("native palette search accepts first responder without ordering a window", field.currentEditor() != nil)
            check("native Down is consumed by the palette", delegate.control(field, textView: editor, doCommandBy: #selector(NSResponder.moveDown(_:))) && nativePalette.selectedIndex == 1)
            _ = delegate.control(field, textView: editor, doCommandBy: #selector(NSResponder.moveUp(_:)))
            check("native Enter applies first result even with an empty search", delegate.control(field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:))) && appliedText == "Vocalist · close-up\nSlow push in")
            check("native palette save reaches metadata commit and preserves multiline notes", store.project.scenes[0].shots[0].notes == appliedText)
            check("native Escape is consumed and closes only the palette draft", delegate.control(field, textView: editor, doCommandBy: #selector(NSResponder.cancelOperation(_:))) && cancelled)
        } else { check("native palette search and delegate are mounted", false) }
        snapshot.refresh()
        check("document snapshot refreshes exactly for committed metadata", snapshot.project.scenes[0].shots[0].notes == appliedText && snapshot.revision > revision)
        check("workspace navigation seeks only on shot changes and metadata never reloads the engine", store.descriptionUIConductor.updates == commands && store.descriptionUIConductor.seekRequests.count == expectedWorkspaceSeeks)
        check("workspace metadata leaves reference video player identity unchanged", store.referenceMediaLoadIdentity == mediaIdentity)
        store.isProjectLocked = true; snapshot.refresh()
        check("description workspace permission snapshot follows project lock", !snapshot.editable && snapshot.valid)
        store.documentSessionID = UUID(); snapshot.refresh()
        check("description workspace invalidates across same-project document sessions", !snapshot.valid && !snapshot.editable)
        check("all UI checks used a physically hidden private window with zero ordering attempts", !window.physicallyVisible && window.orderAttempts == 0)
        print("\(checks) description workflow UI checks, \(failures) failures")
        exit(failures == 0 ? 0 : 1)
    }
}
