import Foundation
import SwiftUI
import AppKit
import Darwin

@MainActor private extension AppStore {
    var cueDescriptionUndoCount: Int { undoHistory.count }
    var cueDescriptionConductor: Conductor { conductor }
    var cueDescriptionRecoveryURL: URL { recoveryURL }
}

/// NSAlert normally orders a sheet even when its owner was never ordered.
/// Intercept only the fixture's sheet presentation; inspect real accessory
/// controls and exercise the completion callback without showing either window.
@MainActor private final class DescriptionCueFixtureWindow: NSWindow {
    private var sheetCompletion: ((NSApplication.ModalResponse) -> Void)?
    private(set) var capturedSheets: [NSWindow] = []
    override func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
        if place == .out { super.order(place, relativeTo: otherWin) }
    }
    override func orderFront(_ sender: Any?) {}
    override func orderFrontRegardless() {}
    override func orderBack(_ sender: Any?) {}
    override func makeKeyAndOrderFront(_ sender: Any?) {}
    override func beginSheet(_ sheetWindow: NSWindow, completionHandler handler: ((NSApplication.ModalResponse) -> Void)? = nil) {
        capturedSheets.append(sheetWindow); sheetCompletion = handler
    }
    func completeSheet(_ response: NSApplication.ModalResponse) {
        let completion = sheetCompletion; sheetCompletion = nil; completion?(response)
    }
}

/// Real CueTable cells, menu actions, native accessory controls and modal
/// completion callbacks; hardware and actual sheet presentation are isolated.
@main @MainActor enum ShotDescriptionCueRegression {
    static func main() {
        setbuf(stdout, nil)
        guard let namespace = Bundle.main.bundleIdentifier, namespace.hasPrefix("pl.kosa.KosaEdit.tests.CueDescriptions.") else {
            print("FAIL private preferences namespace required"); exit(1)
        }
        NSApplication.shared.setActivationPolicy(.prohibited)
        var checks = 0, failures = 0
        func check(_ name: String, _ value: @autoclosure () -> Bool) {
            checks += 1
            if value() { print("PASS " + name) } else { failures += 1; print("FAIL " + name) }
        }
        func settle() { RunLoop.current.run(until: Date().addingTimeInterval(0.12)) }
        func allItems(_ menu: NSMenu) -> [NSMenuItem] { menu.items.flatMap { [$0] + ($0.submenu.map(allItems) ?? []) } }
        let store = AppStore(initialProject: .demo())
        defer {
            store.flushRecovery(); try? FileManager.default.removeItem(at: store.cueDescriptionRecoveryURL)
            UserDefaults.standard.removePersistentDomain(forName: namespace)
        }
        store.language = "en"; store.loadTranslations()
        store.preferences.update { $0.cueFollowActive = false }
        let active = Shot(sourceID: 1, startFrame: 100, durationFrames: 100, title: "Live title", notes: "Live instruction")
        let future = Shot(sourceID: 1, startFrame: 300, durationFrames: 100, route: .init(kind: .aux, index: 2), title: "Future title", notes: "Keep this", alternativeSourceID: 2)
        let cameraTwo = Shot(sourceID: 2, startFrame: 400, durationFrames: 50, title: "Camera two title", notes: "Camera two instruction")
        let multiline = "Keep performer framed · Łódź\n\tWait for the chorus.\nNo zoom during vocals."
        let longText = "First line\n" + String(repeating: "ół", count: 2042) + "!"
        let original = ShowProject(name: "Cue description lists", sources: [.init(id: 1, inputID: 101, name: "CAM 1"), .init(id: 2, inputID: 102, name: "CAM 2")], scenes: [
            .init(name: "Playing", startFrame: 100, durationFrames: 100, shots: [active]),
            .init(name: "Future", startFrame: 300, durationFrames: 200, shots: [future, cameraTwo])
        ], shotNameLists: [.init(name: "Names", titles: ["Wide"], cameraIDs: [1])], shotDescriptionLists: [
            .init(name: "Global", descriptions: ["Watch the conductor", multiline]),
            .init(name: "Camera one", descriptions: ["Vocal instructions", longText], cameraIDs: [1], appliesToAllCameras: false),
            .init(name: "Camera two", descriptions: ["Drums instructions"], cameraIDs: [2], appliesToAllCameras: false),
            .init(name: "Shared", descriptions: ["Audience instructions"], cameraIDs: [1, 2], appliesToAllCameras: false),
            .init(name: "Unassigned", descriptions: ["Hidden instructions"], cameraIDs: [], appliesToAllCameras: false)
        ])
        store.project = original; store.sceneID = original.scenes[0].id; store.frame = 120
        let table = CueEditingTableView(frame: .init(x: 0, y: 0, width: 1100, height: 260))
        let clipboard = NSPasteboard.withUniqueName(); defer { clipboard.releaseGlobally() }
        table.store = store; table.editingPasteboard = clipboard
        let coordinator = CueTable.Coordinator(store: store, preferences: store.preferences)
        coordinator.table = table; table.delegate = coordinator; table.dataSource = coordinator
        let scroll = NSScrollView(frame: table.frame); scroll.documentView = table
        let window = DescriptionCueFixtureWindow(contentRect: table.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = scroll
        defer { coordinator.cancelTitleEditing(); window.close() }
        func update() {
            coordinator.update(wholeSetlist: true, search: "", route: "All outputs")
            window.contentView?.layoutSubtreeIfNeeded()
        }
        func selectFuture() { update(); table.selectRowIndexes([1], byExtendingSelection: false) }
        func descriptionMenu() -> NSMenu { coordinator.makeMenu().items.first { $0.title == "Assign description" }!.submenu! }
        selectFuture()
        let menu = descriptionMenu(), groups = menu.items.filter { $0.submenu != nil }
        check("description menu contains global, assigned camera and shared lists in project order", groups.map(\.title) == ["Global", "Camera one", "Shared"])
        check("irrelevant and unassigned description lists are absent", !allItems(menu).contains { ["Drums instructions", "Hidden instructions"].contains($0.title) })
        check("full title-name catalogs remain independently available", allItems(coordinator.makeMenu()).contains { $0.title == "Wide" && $0.action == #selector(CueTable.Coordinator.assignTitle(_:)) })
        check("manual description editing and list management are available", allItems(menu).contains { $0.action == #selector(CueTable.Coordinator.editDescription(_:)) } && allItems(menu).contains { $0.action == #selector(CueTable.Coordinator.manageDescriptionLists) })
        let multilineItem = allItems(menu).first { ($0.representedObject as? CueTable.Coordinator.DescriptionChoice)?.text == multiline }!
        let longItem = allItems(menu).first { ($0.representedObject as? CueTable.Coordinator.DescriptionChoice)?.text == longText }!
        check("multiline menu labels stay compact while tooltips retain exact text", !multilineItem.title.contains("\n") && multilineItem.toolTip == multiline)
        check("long menu entries are truncated visually without truncating their payload", longItem.title.count == 111 && longItem.title.hasSuffix("…") && longItem.toolTip == longText)
        let beforeConductor = store.cueDescriptionConductor.updates, beforeUndo = store.cueDescriptionUndoCount
        coordinator.assignDescription(multilineItem)
        var changed = future; changed.notes = multiline
        check("description choice changes only notes of the owning cue in a future song", store.project.scenes[0] == original.scenes[0] && store.project.scenes[1].shots == [changed, cameraTwo] && store.project.sources == original.sources)
        check("description choice preserves title catalogs and description catalogs", store.project.shotNameLists == original.shotNameLists && store.project.shotDescriptionLists == original.shotDescriptionLists)
        check("description selection creates exactly one Undo", store.cueDescriptionUndoCount == beforeUndo + 1)
        check("description selection preserves clock, scene and selected future cue", store.frame == 120 && store.sceneID == original.scenes[0].id && store.selectedShotID == future.id)
        check("description selection does not reconfigure playback or the mixer", store.cueDescriptionConductor.updates == beforeConductor && store.cueDescriptionConductor.manualRoutes.isEmpty && store.cueDescriptionConductor.seekRequests.isEmpty)
        store.undo()
        check("single Undo restores exact original cue", store.project.scenes[1].shots[0] == future && store.frame == 120)
        store.redo(); selectFuture()
        check("Redo restores exact multiline description", store.project.scenes[1].shots[0].notes == multiline)
        let selected = allItems(descriptionMenu()).first { ($0.representedObject as? CueTable.Coordinator.DescriptionChoice)?.text == multiline }!
        let noOpUndo = store.cueDescriptionUndoCount; coordinator.assignDescription(selected)
        check("current description is checked and selecting it is a no-op", selected.state == .on && store.cueDescriptionUndoCount == noOpUndo)
        table.selectRowIndexes([2], byExtendingSelection: false)
        check("camera-two cue gets its own list instead of camera-one instructions", descriptionMenu().items.filter { $0.submenu != nil }.map(\.title) == ["Global", "Camera two", "Shared"])
        selectFuture()
        table.menu = coordinator.makeMenu()
        let stableMenu = table.menu!, stableChoice = allItems(stableMenu).first { ($0.representedObject as? CueTable.Coordinator.DescriptionChoice)?.text == multiline }!
        for i in 0..<100 { store.activeShotIDs = i.isMultiple(of: 2) ? [active.id] : [future.id]; store.frame = 120 + Int64(i); update() }
        check("100 active-row updates preserve the existing catalog menu and menu-item identities", table.menu === stableMenu && allItems(stableMenu).contains { $0 === stableChoice })
        store.frame = 120; store.activeShotIDs = []; selectFuture()
        let target = coordinator.descriptionTarget()!
        check("multiline description sheet opens for the captured cue", coordinator.beginDescriptionEditing(target))
        settle()
        let alert = coordinator.descriptionEditor!, text = coordinator.descriptionDraftView!
        check("description editor uses a native plain multiline text view", !text.isRichText && text.isEditable && text.string == multiline && text.accessibilityIdentifier() == "KosaEdit.CueDescriptionEditor")
        let picker = alert.accessoryView!.subviews.compactMap { $0 as? NSPopUpButton }.first!
        let draftChoice = allItems(picker.menu!).first { ($0.representedObject as? CueTable.Coordinator.DescriptionChoice)?.text == longText }!
        let beforeDraft = store.project
        coordinator.chooseDescriptionDraft(draftChoice)
        check("native sheet chooser copies all 4096 characters to a draft without mutating the project", text.string == longText && text.string.count == 4096 && store.project == beforeDraft)
        text.string = "Manual line 1 · J K L\n\tManual line 2 — łódź\n"
        let expectedManual = text.string, manualUndo = store.cueDescriptionUndoCount
        check("description sheet uses native Save and Cancel keyboard equivalents", alert.buttons[0].keyEquivalent == "\r" && alert.buttons[1].keyEquivalent == "\u{1b}")
        window.completeSheet(.alertFirstButtonReturn); settle(); selectFuture()
        check("manual Save preserves exact multiline Unicode including terminal newline", store.project.scenes[1].shots[0].notes == expectedManual)
        check("manual Save dismisses the sheet and creates one Undo", coordinator.descriptionEditor == nil && coordinator.descriptionDraftView == nil && store.cueDescriptionUndoCount == manualUndo + 1)
        check("manual editing never inserts a new entry into the project catalog", store.project.shotDescriptionLists == original.shotDescriptionLists)
        let cancelBefore = store.project, cancelUndo = store.cueDescriptionUndoCount
        _ = coordinator.beginDescriptionEditing(coordinator.descriptionTarget()!); settle()
        coordinator.descriptionDraftView?.string = "Discard\nthis draft"
        window.completeSheet(.alertSecondButtonReturn); settle()
        check("manual Cancel discards the draft without Undo", store.project == cancelBefore && store.cueDescriptionUndoCount == cancelUndo && coordinator.descriptionEditor == nil)
        let row = coordinator.rows.firstIndex { $0.id == future.id }!, notesColumn = table.tableColumns.firstIndex { $0.identifier.rawValue == "notes" }!
        table.scrollRowToVisible(row); settle()
        check("notes double-click path opens its actual inline editor", coordinator.beginInlineText(row: row, column: "notes"))
        let field = table.view(atColumn: notesColumn, row: row, makeIfNecessary: true) as! NSTextField
        guard let editor = field.currentEditor() as? NSTextView, let inlineMenu = editor.menu else { check("inline notes expose native field-editor choices", false); exit(1) }
        let inlineChoice = allItems(inlineMenu).first { ($0.representedObject as? CueTable.Coordinator.DescriptionChoice)?.text == multiline }!
        check("inline description menu retains ordinary native text commands", inlineMenu.items.contains { $0.action == #selector(NSText.copy(_:)) } && inlineMenu.items.contains { $0.action == #selector(NSText.paste(_:)) })
        let beforeInline = store.project, inlineUndo = store.cueDescriptionUndoCount
        coordinator.chooseInlineDescription(inlineChoice)
        check("inline description choice changes only the draft and retains full multiline text", editor.string == multiline && field.stringValue == multiline && store.project == beforeInline && store.cueDescriptionUndoCount == inlineUndo)
        editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        check("inline Return commits full multiline notes once and restores table focus", store.project.scenes[1].shots[0].notes == multiline && store.cueDescriptionUndoCount == inlineUndo + 1 && !field.isEditable && window.firstResponder === table)
        check("ending inline notes restores the prior native context menu", editor.menu !== inlineMenu)
        selectFuture(); table.scrollRowToVisible(row); settle()
        _ = coordinator.beginInlineText(row: row, column: "notes")
        let escapeField = table.view(atColumn: notesColumn, row: row, makeIfNecessary: true) as! NSTextField
        let escapeEditor = escapeField.currentEditor() as! NSTextView
        let escapeChoice = allItems(escapeEditor.menu!).first { ($0.representedObject as? CueTable.Coordinator.DescriptionChoice)?.text == longText }!
        let escapeBefore = store.project, escapeUndo = store.cueDescriptionUndoCount
        coordinator.chooseInlineDescription(escapeChoice)
        escapeEditor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
        check("inline Escape discards a selected description without changing notes or Undo", store.project == escapeBefore && store.cueDescriptionUndoCount == escapeUndo && !escapeField.isEditable)
        selectFuture(); let lockedTarget = coordinator.descriptionTarget()!, lockedProject = store.project
        store.automationState = "Armed"
        let armedMenu = coordinator.makeMenu(), armedChoice = allItems(armedMenu).first { ($0.representedObject as? CueTable.Coordinator.DescriptionChoice)?.text == multiline }!
        check("ARM disables description menu choices and editors", !armedMenu.items.first { $0.title == "Assign description" }!.isEnabled && !coordinator.validateMenuItem(armedChoice) && !coordinator.beginDescriptionEditing(lockedTarget) && !coordinator.beginInlineText(row: row, column: "notes"))
        coordinator.assignDescription(armedChoice)
        check("old native menu actions cannot write notes after ARM", store.project == lockedProject)
        store.automationState = "Disarmed"; store.errorMessage = nil; store.isProjectLocked = true
        check("project lock blocks native description mutations", !coordinator.commitDescription("Blocked", target: lockedTarget) && store.project == lockedProject)
        store.isProjectLocked = false; store.errorMessage = nil
        var changedCamera = store.project.scenes[1].shots[0]; changedCamera.sourceID = 2; store.updateShot(changedCamera)
        let cameraChanged = store.project
        check("camera changes invalidate captured description menus", !coordinator.commitDescription("Wrong camera", target: lockedTarget) && store.project == cameraChanged)
        store.errorMessage = nil; selectFuture(); let concurrentTarget = coordinator.descriptionTarget()!
        _ = store.updateShotNotes("Concurrent editor", shotID: future.id, sceneID: original.scenes[1].id, projectID: store.project.id)
        let concurrent = store.project
        check("stale native menus cannot overwrite a concurrent notes edit", !coordinator.commitDescription("Stale", target: concurrentTarget) && store.project == concurrent)
        store.errorMessage = nil; selectFuture(); let sessionTarget = coordinator.descriptionTarget()!
        store.documentSessionID = UUID(); let reloaded = store.project
        check("same-project reopen invalidates a captured document-session menu", !coordinator.commitDescription("Previous document", target: sessionTarget) && store.project == reloaded)
        check("unrefreshed native rows cannot capture a new document session", coordinator.descriptionTarget() == nil && !coordinator.beginInlineText(row: row, column: "notes"))
        store.errorMessage = nil; store.project = store.project; selectFuture()
        let deletionTarget = coordinator.descriptionTarget()!; store.deleteShot(); let deleted = store.project
        check("deleted cues cannot be recreated by an open description editor", !coordinator.commitDescription("Resurrect", target: deletionTarget) && store.project == deleted)
        store.errorMessage = nil; store.project = original; store.sceneID = original.scenes[0].id; selectFuture()
        let projectTarget = coordinator.descriptionTarget()!; var another = original; another.id = UUID(); store.project = another
        check("project replacement invalidates descriptions even when cue IDs are reused", !coordinator.commitDescription("Wrong project", target: projectTarget) && store.project == another)
        store.errorMessage = nil; store.project.shotDescriptionLists = []; selectFuture()
        let emptyMenu = descriptionMenu()
        check("empty project catalogs retain manual description editing and management", !allItems(emptyMenu).contains { $0.action == #selector(CueTable.Coordinator.assignDescription(_:)) } && allItems(emptyMenu).contains { $0.action == #selector(CueTable.Coordinator.editDescription(_:)) } && allItems(emptyMenu).contains { $0.action == #selector(CueTable.Coordinator.manageDescriptionLists) })
        let beforeManage = store.project; coordinator.manageDescriptionLists()
        check("native Manage opens the project's description-list module without changing cues", store.showShotDescriptionLists && store.project == beforeManage)
        store.showShotDescriptionLists = false
        _ = coordinator.beginDescriptionEditing(coordinator.descriptionTarget()!); settle()
        coordinator.descriptionDraftView?.string = "Disposed draft"
        let beforeDismantle = store.project
        CueTable.dismantleNSView(scroll, coordinator: coordinator); settle()
        check("dismantling Cue view cancels description drafts without saving", coordinator.descriptionEditor == nil && coordinator.descriptionDraftView == nil && store.project == beforeDismantle && table.delegate == nil && table.dataSource == nil)
        print("Transport/window evidence: seeks=\(store.cueDescriptionConductor.seekRequests.count), shuttle=\(store.cueDescriptionConductor.shuttleRequests.count), routes=\(store.cueDescriptionConductor.manualRoutes.count), ownerVisible=\(window.isVisible), childVisible=\(window.capturedSheets.contains(where: \.isVisible))")
        check("all description interactions preserve inert physical controls and private windows", store.cueDescriptionConductor.seekRequests.isEmpty && store.cueDescriptionConductor.shuttleRequests.isEmpty && store.cueDescriptionConductor.manualRoutes.isEmpty && !window.isVisible && window.capturedSheets.allSatisfy { !$0.isVisible })
        print("Cue description regression: \(checks) checks, \(failures) failures")
        if failures > 0 { exit(1) }
    }
}
