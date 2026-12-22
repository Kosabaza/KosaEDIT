import Foundation
import SwiftUI
import AppKit
import Darwin

@MainActor private extension AppStore {
    var cueTitleUndoCount: Int { undoHistory.count }
    var cueTitleConductor: Conductor { conductor }
    var cueTitleRecoveryURL: URL { recoveryURL }
    func cueTitleClockUpdate(_ value: ConductorUpdate) { receive(value) }
}

/// Real native menus, sheet text input, and title mutations. These are software
/// checks in an unordered app, not live production or physical keyboard tests.
@main @MainActor enum ShotTitleCueRegression {
    static func main() {
        setbuf(stdout, nil)
        guard let namespace = Bundle.main.bundleIdentifier, namespace.hasPrefix("pl.kosa.KosaEdit.tests.CueTitles.") else {
            print("FAIL private preferences namespace required"); exit(1)
        }
        NSApplication.shared.setActivationPolicy(.prohibited)
        var checks = 0, failures = 0
        func check(_ name: String, _ value: @autoclosure () -> Bool) {
            checks += 1
            if value() { print("PASS " + name) } else { failures += 1; print("FAIL " + name) }
        }
        func settle() { RunLoop.current.run(until: Date().addingTimeInterval(0.3)) }
        func allItems(_ menu: NSMenu) -> [NSMenuItem] { menu.items.flatMap { [$0] + ($0.submenu.map(allItems) ?? []) } }
        let store = AppStore(initialProject: .demo())
        defer {
            store.flushRecovery()
            try? FileManager.default.removeItem(at: store.cueTitleRecoveryURL)
            UserDefaults.standard.removePersistentDomain(forName: namespace)
        }
        store.language = "en"; store.loadTranslations()
        store.preferences.update { $0.cueFollowActive = false }
        let active = Shot(sourceID: 1, startFrame: 100, durationFrames: 100, title: "Live title")
        let future = Shot(sourceID: 1, startFrame: 300, durationFrames: 100, route: .init(kind: .aux, index: 2), title: "Future title", notes: "Keep this", alternativeSourceID: 2)
        let cameraTwo = Shot(sourceID: 2, startFrame: 400, durationFrames: 50, title: "Camera two title")
        let original = ShowProject(name: "Cue title lists", sources: [.init(id: 1, inputID: 101, name: "CAM 1"), .init(id: 2, inputID: 102, name: "CAM 2")], scenes: [
            .init(name: "Playing", startFrame: 100, durationFrames: 100, shots: [active]),
            .init(name: "Future", startFrame: 300, durationFrames: 200, shots: [future, cameraTwo])
        ], shotNameLists: [
            .init(name: "Global", titles: ["Wide", "Łódź · close-up"]),
            .init(name: "Camera one", titles: ["Vocal", "Wide"], cameraIDs: [1], appliesToAllCameras: false),
            .init(name: "Camera two", titles: ["Drums"], cameraIDs: [2], appliesToAllCameras: false),
            .init(name: "Shared", titles: ["Applause"], cameraIDs: [1, 2], appliesToAllCameras: false),
            .init(name: "Unassigned", titles: ["Hidden"], cameraIDs: [], appliesToAllCameras: false)
        ])
        store.project = original; store.sceneID = original.scenes[0].id; store.frame = 120
        let table = CueEditingTableView(frame: .init(x: 0, y: 0, width: 900, height: 240))
        let clipboard = NSPasteboard.withUniqueName(); defer { clipboard.releaseGlobally() }
        table.store = store; table.editingPasteboard = clipboard
        let coordinator = CueTable.Coordinator(store: store, preferences: store.preferences)
        coordinator.table = table; table.delegate = coordinator; table.dataSource = coordinator
        let scroll = NSScrollView(frame: table.frame); scroll.documentView = table
        let window = NSWindow(contentRect: table.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = scroll
        defer { coordinator.cancelTitleEditing(); window.close() }
        func update() { coordinator.update(wholeSetlist: true, search: "", route: "All outputs"); window.contentView?.layoutSubtreeIfNeeded() }
        update(); table.selectRowIndexes([1], byExtendingSelection: false)
        let menu = coordinator.makeMenu()
        let assign = menu.items.first { $0.submenu != nil }!
        let groups = assign.submenu!.items.filter { $0.submenu != nil }
        check("camera-one Cue menu exposes global and relevant camera lists in project order", groups.map(\.title) == ["Global", "Camera one", "Shared"])
        check("irrelevant and unassigned names stay out of the Cue menu", !allItems(menu).contains { ["Drums", "Hidden"].contains($0.title) })
        check("manual title editing remains available alongside predefined names", allItems(menu).contains { $0.action == #selector(CueTable.Coordinator.editTitle(_:)) })
        check("Cue name selection preserves the selected future cue without seeking", store.selectedShotID == future.id && store.sceneID == original.scenes[0].id && store.frame == 120 && store.cueTitleConductor.seekRequests.isEmpty)
        let vocal = allItems(menu).first { $0.title == "Vocal" }!
        check("native name item has the real action and captured cue target", vocal.target === coordinator && vocal.action == #selector(CueTable.Coordinator.assignTitle(_:)) && coordinator.validateMenuItem(vocal))
        let undoBefore = store.cueTitleUndoCount
        let conductorUpdatesBefore = store.cueTitleConductor.updates
        coordinator.assignTitle(vocal)
        var renamed = future; renamed.title = "Vocal"
        check("chosen name updates only the cue title in its owning future song", store.project.scenes[0] == original.scenes[0] && store.project.scenes[1].shots == [renamed, cameraTwo] && store.project.sources == original.sources && store.project.shotNameLists == original.shotNameLists)
        check("assigning a Cue title creates exactly one Undo", store.cueTitleUndoCount == undoBefore + 1)
        check("assigning a Cue title preserves clock, selection, and mixer routing without reconfiguring the conductor", store.sceneID == original.scenes[0].id && store.frame == 120 && store.selectedShotID == future.id && store.cueTitleConductor.seekRequests.isEmpty && store.cueTitleConductor.manualRoutes.isEmpty && store.cueTitleConductor.updates == conductorUpdatesBefore)
        store.undo()
        check("one Undo restores the title and preserves Cue selection without reconfiguring playback", store.project.scenes[1].shots[0] == future && store.selectedShotID == future.id && store.frame == 120 && store.cueTitleConductor.updates == conductorUpdatesBefore)
        store.redo(); update()
        check("Redo restores the selected title without moving time or reconfiguring playback", store.project.scenes[1].shots[0] == renamed && store.frame == 120 && store.cueTitleConductor.updates == conductorUpdatesBefore)
        let matchingItem = allItems(coordinator.makeMenu()).first { $0.title == "Vocal" }!
        check("current title is checked in the native menu", matchingItem.state == .on)
        let sameUndoCount = store.cueTitleUndoCount
        coordinator.assignTitle(matchingItem)
        check("choosing the existing title creates no Undo", store.cueTitleUndoCount == sameUndoCount)
        var reading = ConductorUpdate(frame: 120, state: store.automationState, clock: store.clockState, snapshot: nil, message: nil, activeShotIDs: [active.id], ltcActive: false, running: true, recording: false)
        store.cueTitleClockUpdate(reading)
        check("future cue selection and edited title survive running clock publications", store.selectedShotID == future.id && store.selectedShot?.title == "Vocal" && store.sceneID == original.scenes[0].id)
        reading.frame = 320; store.cueTitleClockUpdate(reading)
        check("automatic song following retains explicit Cue selection after a title edit", store.selectedShotID == future.id && store.sceneID == original.scenes[1].id)
        store.sceneID = original.scenes[0].id; store.frame = 120
        update(); table.selectRowIndexes([2], byExtendingSelection: false)
        let secondGroups = coordinator.makeMenu().items.first { $0.submenu != nil }!.submenu!.items.filter { $0.submenu != nil }
        check("camera-two cue immediately switches to its own, shared, and global lists", secondGroups.map(\.title) == ["Global", "Camera two", "Shared"])
        table.selectRowIndexes([1], byExtendingSelection: false)
        let target = coordinator.titleTarget()!
        let manualConductorUpdatesBefore = store.cueTitleConductor.updates
        check("native manual title sheet opens for the captured cue", coordinator.beginTitleEditing(target))
        settle()
        let alert = coordinator.titleEditor!, field = coordinator.titleDraftField!
        check("manual Cue title uses normal editable text input", field.isEditable && field.isSelectable && field.stringValue == "Vocal" && field.accessibilityIdentifier() == "KosaEdit.CueTitleEditor")
        let combo = field as? NSComboBox
        check("native title editor also offers stable unique global and camera name choices", combo?.objectValues as? [String] == ["Wide", "Łódź · close-up", "Vocal", "Applause"] && combo?.usesDataSource == false)
        let beforeCombo = store.project
        combo?.selectItem(at: 1)
        check("choosing a native combo item updates only the editable draft before Save", combo?.indexOfSelectedItem == 1 && field.stringValue == "Łódź · close-up" && store.project == beforeCombo)
        check("manual dialog wires the native Enter default button to Save and Escape to Cancel", alert.window.defaultButtonCell === alert.buttons[0].cell && alert.buttons[1].keyEquivalent == "\u{1b}")
        check("manual sheet does not expose a timeline keyboard responder", !String(describing: type(of: field)).contains("Timeline") && store.cueTitleConductor.seekRequests.isEmpty && store.cueTitleConductor.shuttleRequests.isEmpty)
        field.stringValue = "Ręczna nazwa · J K L"
        field.currentEditor()?.string = field.stringValue
        alert.buttons[0].performClick(nil); settle(); update()
        check("manual Save preserves exact Unicode text without adding it to a list", store.project.scenes[1].shots[0].title == "Ręczna nazwa · J K L" && store.project.shotNameLists == original.shotNameLists)
        check("manual Save dismisses its native editor and preserves time and selection without reconfiguring playback", coordinator.titleEditor == nil && coordinator.titleDraftField == nil && store.selectedShotID == future.id && store.frame == 120 && store.cueTitleConductor.seekRequests.isEmpty && store.cueTitleConductor.updates == manualConductorUpdatesBefore)
        let manualTarget = coordinator.titleTarget()!, beforeCancel = store.project, cancelUndoCount = store.cueTitleUndoCount
        _ = coordinator.beginTitleEditing(manualTarget)
        settle(); coordinator.titleDraftField?.stringValue = "Discard"
        coordinator.titleDraftField?.currentEditor()?.string = "Discard"
        coordinator.titleEditor?.buttons[1].performClick(nil); settle()
        check("native Cancel discards manual changes without an Undo", store.project == beforeCancel && store.cueTitleUndoCount == cancelUndoCount && coordinator.titleEditor == nil)
        store.automationState = "Armed"
        let armedMenu = coordinator.makeMenu(), armedChoice = allItems(armedMenu).first { $0.title == "Wide" }!
        check("ARM visibly disables Cue title choices and manual editing", !armedMenu.items.first { $0.submenu != nil }!.isEnabled && !coordinator.validateMenuItem(armedChoice) && !coordinator.beginTitleEditing(manualTarget))
        coordinator.assignTitle(armedChoice)
        check("invoking an old native action while ARM cannot edit the cue", store.project == beforeCancel && store.cueTitleUndoCount == cancelUndoCount)
        store.automationState = "Disarmed"; store.errorMessage = nil
        var changedCamera = store.project.scenes[1].shots[0]; changedCamera.sourceID = 2; store.updateShot(changedCamera)
        let beforeStaleCamera = store.project
        check("captured title target rejects a camera change while its menu was open", !coordinator.commitTitle("Wrong list", target: manualTarget) && store.project == beforeStaleCamera)
        store.errorMessage = nil; update()
        let staleTitle = coordinator.titleTarget()!
        _ = store.updateShotTitle("Other editor", shotID: staleTitle.shotID, sceneID: staleTitle.sceneID, projectID: staleTitle.projectID)
        let beforeConcurrent = store.project
        check("captured title target cannot overwrite a concurrent title edit", !coordinator.commitTitle("Old editor", target: staleTitle) && store.project == beforeConcurrent)
        store.errorMessage = nil; update()
        let deletionTarget = coordinator.titleTarget()!
        store.deleteShot(); let deleted = store.project
        check("deleted cue cannot be resurrected by an open title menu", !coordinator.commitTitle("Resurrect", target: deletionTarget) && store.project == deleted)
        store.errorMessage = nil; store.project = beforeCancel; store.selectCue(future.id); update(); table.selectRowIndexes([1], byExtendingSelection: false)
        let projectTarget = coordinator.titleTarget()!
        var nextProject = store.project; nextProject.id = UUID(); store.project = nextProject
        check("project load invalidates old row and menu identity even when cue UUIDs are reused", coordinator.titleTarget() == nil && !coordinator.commitTitle("Wrong project", target: projectTarget) && store.project == nextProject)
        store.errorMessage = nil; store.selectCue(future.id); update()
        let noListsProject = store.project; store.project.shotNameLists = []; update()
        let noLists = allItems(coordinator.makeMenu())
        check("manual editing remains available when the project has no name lists", noLists.contains { $0.action == #selector(CueTable.Coordinator.editTitle(_:)) } && !noLists.contains { $0.action == #selector(CueTable.Coordinator.assignTitle(_:)) })
        store.project = noListsProject; update()
        store.selectedShotID = future.id
        let nativeRow = coordinator.rows.firstIndex { $0.id == future.id }!
        table.scrollRowToVisible(nativeRow); settle()
        let titleColumn = table.tableColumns.firstIndex { $0.identifier.rawValue == "title" }!
        let notesColumn = table.tableColumns.firstIndex { $0.identifier.rawValue == "notes" }!
        check("inline Cue title begins with the actual editable cell without a sheet", coordinator.beginInlineText(row: nativeRow, column: "title") && coordinator.titleEditor == nil)
        let titleCell = table.view(atColumn: titleColumn, row: nativeRow, makeIfNecessary: true) as! NSTextField
        guard let nativeText = titleCell.currentEditor() as? NSTextView else {
            check("inline title owns the window's actual native field editor", false); exit(1)
        }
        check("inline title owns the window's actual native field editor", window.firstResponder === nativeText && nativeText.isFieldEditor)
        let inlineBefore = store.project, inlineUndo = store.cueTitleUndoCount
        nativeText.string = "Inline title J K L"; nativeText.didChangeText()
        check("typing a Cue title changes a draft, not the project", store.project == inlineBefore && titleCell.isEditable)
        check("inline editor leaves ordinary cursor movement to the native text view", !coordinator.control(titleCell, textView: nativeText, doCommandBy: #selector(NSResponder.moveLeft(_:))))
        nativeText.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        check("native Enter is consumed by the inline title editor", !titleCell.isEditable && window.firstResponder === table)
        check("inline Enter commits one Undo and keeps cue timing, notes and playback", store.project.scenes[1].shots[0].title == "Inline title J K L" && store.project.scenes[1].shots[0].notes == inlineBefore.scenes[1].shots[0].notes && store.project.scenes[1].shots[0].startFrame == inlineBefore.scenes[1].shots[0].startFrame && store.cueTitleUndoCount == inlineUndo + 1 && !titleCell.isEditable && store.cueTitleConductor.seekRequests.isEmpty)
        update(); table.scrollRowToVisible(nativeRow); settle()
        check("inline Cue description opens in its native cell", coordinator.beginInlineText(row: nativeRow, column: "notes"))
        let notesCell = table.view(atColumn: notesColumn, row: nativeRow, makeIfNecessary: true) as! NSTextField
        guard let notesText = notesCell.currentEditor() as? NSTextView else { check("inline description owns an actual field editor", false); exit(1) }
        notesText.string = "Keep performer framed · Łódź"; notesText.didChangeText()
        notesText.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        check("inline description preserves exact Unicode text", store.project.scenes[1].shots[0].notes == "Keep performer framed · Łódź")
        update(); table.scrollRowToVisible(nativeRow); settle()
        _ = coordinator.beginInlineText(row: nativeRow, column: "title")
        let escapeCell = table.view(atColumn: titleColumn, row: nativeRow, makeIfNecessary: true) as! NSTextField
        guard let escapeText = escapeCell.currentEditor() as? NSTextView else { check("Escape fixture owns an actual field editor", false); exit(1) }
        let escapeBefore = store.project, escapeUndo = store.cueTitleUndoCount
        escapeText.string = "Discard inline title"; escapeText.didChangeText()
        escapeText.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
        check("inline Escape is consumed and discards the draft without Undo", store.project == escapeBefore && store.cueTitleUndoCount == escapeUndo && !escapeCell.isEditable && window.firstResponder === table)
        _ = coordinator.beginInlineText(row: nativeRow, column: "notes")
        let staleCell = table.view(atColumn: notesColumn, row: nativeRow, makeIfNecessary: true) as! NSTextField
        guard let staleText = staleCell.currentEditor() as? NSTextView else { check("concurrent-note fixture owns an actual field editor", false); exit(1) }
        _ = store.updateShotNotes("Concurrent note", shotID: future.id, sceneID: store.project.scenes[1].id, projectID: store.project.id)
        staleText.string = "Stale note"; staleText.didChangeText()
        staleText.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        check("an old inline description cannot overwrite a concurrent edit", store.project.scenes[1].shots[0].notes == "Concurrent note")
        update(); table.scrollRowToVisible(nativeRow); settle()
        check("focus-loss description editing opens a native cell", coordinator.beginInlineText(row: nativeRow, column: "notes"))
        let focusCell = table.view(atColumn: notesColumn, row: nativeRow, makeIfNecessary: true) as! NSTextField
        guard let focusText = focusCell.currentEditor() as? NSTextView else { check("focus-loss fixture owns an actual field editor", false); exit(1) }
        let focusUndo = store.cueTitleUndoCount
        focusText.string = "Saved when focus leaves · Unicode"; focusText.didChangeText()
        _ = window.makeFirstResponder(table); settle()
        check("moving focus commits an exact description once", store.project.scenes[1].shots[0].notes == "Saved when focus leaves · Unicode" && store.cueTitleUndoCount == focusUndo + 1 && !focusCell.isEditable)
        update(); table.scrollRowToVisible(nativeRow); settle()
        check("live-lock fixture opens its native title editor", coordinator.beginInlineText(row: nativeRow, column: "title"))
        let lockingCell = table.view(atColumn: titleColumn, row: nativeRow, makeIfNecessary: true) as! NSTextField
        guard let lockingText = lockingCell.currentEditor() as? NSTextView else { check("live-lock fixture owns an actual field editor", false); exit(1) }
        let lockBefore = store.project, lockUndo = store.cueTitleUndoCount
        lockingText.string = "Blocked while editing"; lockingText.didChangeText(); store.isProjectLocked = true
        lockingText.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        check("locking a project during native text editing rejects the pending commit", store.project == lockBefore && store.cueTitleUndoCount == lockUndo && !lockingCell.isEditable)
        check("project editing lock prevents native cell editing", !coordinator.beginInlineText(row: nativeRow, column: "title"))
        store.isProjectLocked = false; store.errorMessage = nil; update()
        check("non-text Cue columns reject inline text editing", !coordinator.beginInlineText(row: nativeRow, column: "camera"))
        store.sceneID = store.project.scenes[1].id; store.frame = 400; store.selectedShotID = future.id
        let copied = store.selectedShot!, copyBefore = store.project
        _ = window.makeFirstResponder(table)
        check("table Copy is a native selector action", NSApplication.shared.sendAction(#selector(CueEditingTableView.copy(_:)), to: table, from: nil))
        let payload = clipboard.data(forType: AppStore.timelineShotPasteboardType).flatMap { try? JSONDecoder().decode(TimelineShotClipboard.self, from: $0) }
        check("Cue Copy uses a private typed shot payload and preserves the project", payload?.shot == copied && store.project == copyBefore)
        check("table Paste is a native selector action", NSApplication.shared.sendAction(#selector(CueEditingTableView.paste(_:)), to: table, from: nil))
        let pasted = store.project.scenes[1].shots.first { $0.id == store.selectedShotID }
        check("Cue Paste creates a new cue at playhead with title, notes, camera and route", pasted?.id != copied.id && pasted?.startFrame == 400 && pasted?.title == copied.title && pasted?.notes == copied.notes && pasted?.sourceID == copied.sourceID && pasted?.route == copied.route)
        store.undo(); store.sceneID = original.scenes[0].id; store.frame = 120; store.selectCue(future.id); update()
        let closingTarget = coordinator.titleTarget()
        check("Cue selection and title target recover after pasted-shot Undo", closingTarget?.shotID == future.id && store.selectedShotID == future.id)
        if let closingTarget { _ = coordinator.beginTitleEditing(closingTarget); settle() }
        coordinator.titleDraftField?.stringValue = "Disposed"
        let beforeDismantle = store.project
        CueTable.dismantleNSView(scroll, coordinator: coordinator); settle()
        check("dismantling Cue view cancels an open editor without committing", coordinator.titleEditor == nil && coordinator.titleDraftField == nil && store.project == beforeDismantle && table.delegate == nil && table.dataSource == nil)
        check("all Cue title interactions leave live transport and physical routes untouched", store.cueTitleConductor.seekRequests.isEmpty && store.cueTitleConductor.shuttleRequests.isEmpty && store.cueTitleConductor.manualRoutes.isEmpty)
        print("Cue title regression: \(checks) checks, \(failures) failures")
        if failures > 0 { exit(1) }
    }
}
