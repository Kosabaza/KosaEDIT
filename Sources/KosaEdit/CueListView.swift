import SwiftUI
import AppKit
import KosaCore
import KosaHardware

struct CueListView: View {
    @EnvironmentObject private var store: AppStore
    @AppStorage("timeline.wholeSetlist") private var wholeSetlist = false
    @AppStorage("cue.search") private var search = ""
    @AppStorage("cue.route") private var route = "All outputs"
    var body: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack { scope; filters; actions }
                VStack { scope; HStack { filters; actions } }
            }.controlSize(.small).padding(8)
            CueTable(store: store, preferences: store.preferences, wholeSetlist: wholeSetlist, search: search, route: route)
        }
    }
    private var scope: some View {
        Picker(store.tr("Timeline scope"), selection: $wholeSetlist) { Text(store.tr("Selected song")).tag(false); Text(store.tr("Whole setlist")).tag(true) }.pickerStyle(.segmented).frame(maxWidth: 260)
    }
    private var filters: some View {
        HStack {
            TextField(store.tr("Search cues…"), text: $search).textFieldStyle(.roundedBorder).frame(minWidth: 100, maxWidth: 240)
            Picker(store.tr("Route"), selection: $route) {
                Text(store.tr("All outputs")).tag("All outputs")
                ForEach(RouteKind.allCases) { Text($0.rawValue).tag($0.rawValue) }
            }.frame(maxWidth: 120)
        }
    }
    private var actions: some View {
        HStack {
            Button { store.goToSelectedCue() } label: { Image(systemName: "location.fill") }.disabled(store.selectedShotID == nil || !store.canAdjustPlaybackSpeed).help(store.tr("Go to selected cue"))
            Button { store.showUserPreferences = true } label: { Image(systemName: "slider.horizontal.3") }.help(store.tr("Cue view options"))
        }
    }
}

/// NSTableView virtualizes a long cue list and colors whole rows. Clock samples
/// do not reload it; only changed cue IDs and physical tallies redraw live cells.
struct CueTable: NSViewRepresentable {
    let store: AppStore
    @ObservedObject var preferences: UserPreferencesStore
    let wholeSetlist: Bool
    let search: String
    let route: String
    func makeCoordinator() -> Coordinator { Coordinator(store: store, preferences: preferences) }
    func makeNSView(context: Context) -> NSScrollView {
        let table = CueEditingTableView()
        table.store = store
        table.identifier = .init("KosaEdit.CueTable")
        table.delegate = context.coordinator; table.dataSource = context.coordinator
        table.allowsMultipleSelection = false; table.allowsColumnReordering = true; table.allowsColumnResizing = true
        table.columnAutoresizingStyle = .noColumnAutoresizing; table.backgroundColor = .init(Theme.inset)
        table.selectionHighlightStyle = .regular; table.usesAlternatingRowBackgroundColors = false
        table.target = context.coordinator; table.doubleAction = #selector(Coordinator.doubleClickCue)
        table.menu = context.coordinator.makeMenu()
        let scroll = NSScrollView(); scroll.documentView = table
        scroll.hasVerticalScroller = true; scroll.hasHorizontalScroller = true; scroll.autohidesScrollers = true
        scroll.drawsBackground = true; scroll.backgroundColor = table.backgroundColor
        context.coordinator.table = table
        context.coordinator.update(wholeSetlist: wholeSetlist, search: search, route: route)
        return scroll
    }
    func updateNSView(_ view: NSScrollView, context: Context) { context.coordinator.update(wholeSetlist: wholeSetlist, search: search, route: route) }
    static func dismantleNSView(_ view: NSScrollView, coordinator: Coordinator) {
        coordinator.cancelTitleEditing()
        coordinator.table?.delegate = nil; coordinator.table?.dataSource = nil
    }

    @MainActor final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate, NSMenuItemValidation, NSTextFieldDelegate {
        weak var store: AppStore?
        weak var preferences: UserPreferencesStore?
        weak var table: NSTableView?
        private(set) var rows: [Shot] = []
        private var rowIndex: [UUID: Int] = [:]
        private var songNames: [UUID: String] = [:]
        private var songIDs: [UUID: UUID] = [:]
        private var rowsProjectID: UUID?
        private var rowsDocumentSessionID: UUID?
        private var revision: UInt64?
        private var sceneID: UUID?
        private var scope: Bool?
        private var search = "", route = ""
        private var activeIDs: Set<UUID> = []
        private var choices: [UUID: Int] = [:]
        private var displayedSources: [UUID: Int] = [:]
        private var previousConfiguration: UserPreferences?
        private var updating = false
        private var autoFollow = true
        private var language = ""
        private var translatedValues: [String] = []
        /// Menus and sheets retain the cue that was actually shown. A later
        /// selection, camera edit, or project load cannot redirect their save.
        struct TitleTarget: Equatable {
            let projectID: UUID
            let sceneID: UUID
            let shotID: UUID
            let expectedTitle: String
            let expectedSourceID: Int
        }
        struct TitleChoice {
            let target: TitleTarget
            let title: String
        }
        struct DescriptionTarget: Equatable {
            let projectID: UUID
            let documentSessionID: UUID
            let sceneID: UUID
            let shotID: UUID
            let expectedNotes: String
            let expectedSourceID: Int
        }
        struct DescriptionChoice {
            let target: DescriptionTarget
            let text: String
        }
        private(set) var titleEditor: NSAlert?
        private(set) var titleDraftField: NSTextField?
        private var titleDraftTarget: TitleTarget?
        private var titleEditorID: UUID?
        private(set) var descriptionEditor: NSAlert?
        private(set) var descriptionDraftView: NSTextView?
        private var descriptionDraftTarget: DescriptionTarget?
        private var descriptionEditorID: UUID?
        private struct InlineTextTarget {
            let projectID: UUID; let documentSessionID: UUID; let sceneID: UUID; let shotID: UUID; let sourceID: Int
            let column: String; let expectedText: String
        }
        private var inlineTarget: InlineTextTarget?
        private weak var inlineField: NSTextField?
        private weak var inlineMenuEditor: NSTextView?
        private var inlineDescriptionMenu: NSMenu?
        private var previousInlineEditorMenu: NSMenu?
        private static let titles = ["status": "Status", "song": "Song", "timecode": "Timecode", "camera": "Camera", "title": "Title", "notes": "Notes", "route": "Route", "transition": "Transition", "duration": "Duration"]
        private static let widths: [String: Double] = ["status": 80, "song": 130, "timecode": 120, "camera": 190, "title": 180, "notes": 260, "route": 160, "transition": 100, "duration": 120]
        init(store: AppStore, preferences: UserPreferencesStore) { self.store = store; self.preferences = preferences }
        func update(wholeSetlist: Bool, search: String, route: String) {
            guard let store, let preferences, let table else { return }
            updating = true; defer { updating = false }
            let config = preferences.configuration
            let visibleSceneID = wholeSetlist ? nil : store.sceneID
            let rebuild = revision != store.projectRevision || sceneID != visibleSceneID || scope != wholeSetlist || self.search != search || self.route != route
            if rebuild {
                cancelInlineText()
                let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
                songNames = [:]; songIDs = [:]
                for song in store.project.scenes { for shot in song.shots { songNames[shot.id] = song.name; songIDs[shot.id] = song.id } }
                rows = (wholeSetlist ? store.allShots : store.shots).filter { shot in
                    (route == "All outputs" || shot.route.kind.rawValue == route) &&
                    (query.isEmpty || [shot.title, shot.notes, songNames[shot.id] ?? "", store.source(shot.sourceID)?.name ?? "", "CAM \(shot.sourceID)", store.tc(shot.startFrame)].contains { $0.localizedCaseInsensitiveContains(query) })
                }
                rowIndex = Dictionary(rows.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
                rowsProjectID = store.project.id
                rowsDocumentSessionID = store.documentSessionID
                revision = store.projectRevision; sceneID = visibleSceneID; scope = wholeSetlist; self.search = search; self.route = route
            }
            let changedColumns = table.tableColumns.map { $0.identifier.rawValue } != config.cueVisibleColumns
            if changedColumns {
                table.tableColumns.forEach(table.removeTableColumn)
                for key in config.cueVisibleColumns {
                    let column = NSTableColumn(identifier: .init(key)); column.minWidth = 60; column.maxWidth = 900
                    column.title = store.tr(Self.titles[key] ?? key)
                    column.width = config.cueColumnWidths[key] ?? Self.widths[key] ?? 140
                    table.addTableColumn(column)
                }
            } else {
                for column in table.tableColumns {
                    let title = store.tr(Self.titles[column.identifier.rawValue] ?? column.identifier.rawValue)
                    if column.title != title { column.title = title }
                    if let width = config.cueColumnWidths[column.identifier.rawValue], abs(column.width - width) > 0.5 { column.width = width }
                }
            }
            if table.rowHeight != config.cueRowHeight { table.rowHeight = config.cueRowHeight }
            let translations = ["Disabled", "ACTIVE", "Unmapped", "Go to selected cue", "Assign title", "Edit title…", "Assign description", "Edit description…", "Shot description lists…", "Duplicate", "Delete"].map(store.tr)
            let translationChanged = translatedValues != translations
            let visualChange = previousConfiguration?.cueFontSize != config.cueFontSize || previousConfiguration?.cueStrongHighlight != config.cueStrongHighlight || language != store.language || translationChanged
            if language != store.language || translationChanged { language = store.language; table.menu = makeMenu() }
            translatedValues = translations
            let liveIDs = store.activeShotIDs.union(store.cameraChoiceSelections.keys)
            let candidates = activeIDs.union(liveIDs).union(choices.keys)
            var touched = activeIDs.symmetricDifference(store.activeShotIDs)
            var nextDisplayedSources: [UUID: Int] = [:]
            for id in candidates {
                guard let index = rowIndex[id] else { continue }
                let shot = rows[index], source = store.displayedShot(shot).sourceID
                if source != (displayedSources[id] ?? shot.sourceID) { touched.insert(id) }
                if liveIDs.contains(id) { nextDisplayedSources[id] = source }
            }
            if rebuild || changedColumns || visualChange { table.reloadData() }
            else if !touched.isEmpty {
                let indexes = IndexSet(touched.compactMap { rowIndex[$0] })
                table.reloadData(forRowIndexes: indexes, columnIndexes: IndexSet(table.tableColumns.indices))
            }
            let highlightRows = visualChange ? touched.union(store.activeShotIDs) : touched
            for id in highlightRows {
                if let index = rowIndex[id], let view = table.rowView(atRow: index, makeIfNecessary: false) as? CueRowView {
                    view.active = store.activeShotIDs.contains(id); view.strong = config.cueStrongHighlight; view.needsDisplay = true
                }
            }
            let activeChanged = activeIDs != store.activeShotIDs
            let newActive = store.activeShotIDs.subtracting(activeIDs)
            activeIDs = store.activeShotIDs; choices = store.cameraChoiceSelections; displayedSources = nextDisplayedSources
            if let id = store.selectedShotID, let index = rowIndex[id] { if table.selectedRow != index { table.selectRowIndexes([index], byExtendingSelection: false) } }
            else if table.selectedRow >= 0 { table.deselectAll(nil) }
            if config.cueFollowActive && (activeChanged || rebuild || !autoFollow) {
                let candidates = (newActive.isEmpty ? store.activeShotIDs : newActive).compactMap { rowIndex[$0] }
                let program = candidates.filter { rows[$0].route.kind == .program }
                if let index = (program.isEmpty ? candidates : program).min() { table.scrollRowToVisible(index) }
            }
            autoFollow = config.cueFollowActive; previousConfiguration = config
        }
        func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
        @objc func doubleClickCue() {
            guard let table, rows.indices.contains(table.clickedRow), table.tableColumns.indices.contains(table.clickedColumn) else { goToCue(); return }
            let column = table.tableColumns[table.clickedColumn].identifier.rawValue
            guard column == "title" || column == "notes" else { goToCue(); return }
            beginInlineText(row: table.clickedRow, column: column)
        }
        @discardableResult func beginInlineText(row: Int, column: String) -> Bool {
            guard column == "title" || column == "notes",
                  let store, store.canEdit, store.project.id == rowsProjectID, store.documentSessionID == rowsDocumentSessionID, let table, rows.indices.contains(row),
                  let index = table.tableColumns.firstIndex(where: { $0.identifier.rawValue == column }),
                  let field = table.view(atColumn: index, row: row, makeIfNecessary: true) as? NSTextField,
                  let sceneID = songIDs[rows[row].id] else { return false }
            cancelInlineText()
            let shot = rows[row]
            inlineTarget = .init(projectID: store.project.id, documentSessionID: store.documentSessionID, sceneID: sceneID, shotID: shot.id, sourceID: shot.sourceID,
                                 column: column, expectedText: column == "title" ? shot.title : shot.notes)
            inlineField = field; field.isEditable = true; field.isSelectable = true; field.isBezeled = true
            field.bezelStyle = .roundedBezel; field.delegate = self
            // selectText makes the field's native editor first responder. Doing
            // makeFirstResponder first starts two editing sessions and ends the
            // newly opened draft before the user has entered any text.
            field.selectText(nil)
            guard field.currentEditor() != nil else { cancelInlineText(); return false }
            if column == "notes", let editor = field.currentEditor() as? NSTextView {
                previousInlineEditorMenu = editor.menu
                let menu = (editor.menu?.copy() as? NSMenu) ?? NSMenu()
                inlineDescriptionMenu = menu; inlineMenuEditor = editor; menu.delegate = self
                populateInlineDescriptionMenu(menu)
                editor.menu = menu
                field.toolTip = store.tr("Right-click to choose a camera description. Enter saves; Escape cancels.")
            }
            return inlineTarget != nil && field.isEditable
        }
        func controlTextDidEndEditing(_ note: Notification) {
            guard let field = inlineField, note.object as? NSTextField === field else { return }
            commitInlineText()
        }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            guard control === inlineField, inlineTarget != nil else { return false }
            if command == #selector(NSResponder.cancelOperation(_:)) { cancelInlineText(restoreTableFocus: true); return true }
            if command == #selector(NSResponder.insertNewline(_:)) {
                inlineField?.stringValue = textView.string; commitInlineText(restoreTableFocus: true); return true
            }
            return false
        }
        private func commitInlineText(restoreTableFocus: Bool = false) {
            guard let target = inlineTarget, let field = inlineField, let store else { cancelInlineText(); return }
            let value = field.stringValue
            cancelInlineText(restoreTableFocus: restoreTableFocus)
            guard target.documentSessionID == store.documentSessionID else { return }
            let saved: Bool
            if target.column == "title" {
                saved = store.updateShotTitle(value, shotID: target.shotID, sceneID: target.sceneID, projectID: target.projectID,
                    expectedTitle: target.expectedText, expectedSourceID: target.sourceID)
            } else {
                saved = store.updateShotNotes(value, shotID: target.shotID, sceneID: target.sceneID, projectID: target.projectID,
                    expectedNotes: target.expectedText, expectedSourceID: target.sourceID, expectedDocumentSessionID: target.documentSessionID)
            }
            if !saved { store.errorMessage = store.tr(target.column == "notes" ? "The cue changed or editing is locked. Reopen the description editor." : "The cue changed or editing is locked. Reopen the title editor.") }
        }
        private func cancelInlineText(restoreTableFocus: Bool = false) {
            let field = inlineField, previous = inlineTarget
            inlineField = nil; inlineTarget = nil
            if let editor = inlineMenuEditor, editor.menu === inlineDescriptionMenu { editor.menu = previousInlineEditorMenu }
            inlineDescriptionMenu?.delegate = nil
            inlineMenuEditor = nil; inlineDescriptionMenu = nil; previousInlineEditorMenu = nil
            if let field {
                field.delegate = nil; _ = field.abortEditing()
                field.isEditable = false; field.isSelectable = false; field.isBezeled = false
                if let previous { field.stringValue = previous.expectedText; field.toolTip = previous.expectedText }
                if restoreTableFocus, let table { field.window?.makeFirstResponder(table) }
            }
        }
        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            guard let store, let preferences, rows.indices.contains(row), let key = tableColumn?.identifier.rawValue else { return nil }
            let raw = rows[row], shot = store.displayedShot(raw), active = store.activeShotIDs.contains(raw.id)
            let field = (tableView.makeView(withIdentifier: .init(key), owner: self) as? NSTextField) ?? NSTextField(labelWithString: "")
            field.identifier = .init(key); field.lineBreakMode = .byTruncatingTail
            let value: String
            switch key {
            case "status": value = !raw.enabled ? store.tr("Disabled") : active ? store.tr("ACTIVE") : ""
            case "song": value = songNames[raw.id] ?? ""
            case "timecode": value = store.tc(raw.startFrame)
            case "camera": value = "CAM \(shot.sourceID) · \(store.source(shot.sourceID)?.name ?? store.tr("Unmapped"))"
            case "title": value = raw.title
            case "notes": value = raw.notes
            case "route": value = raw.route.label
            case "transition": value = raw.transition.rawValue
            case "duration": value = store.tc(raw.durationFrames)
            default: value = ""
            }
            field.stringValue = value; field.toolTip = value
            let size = preferences.configuration.cueFontSize
            field.font = key == "timecode" || key == "duration" ? .monospacedSystemFont(ofSize: size, weight: active ? .semibold : .regular) : .systemFont(ofSize: size, weight: active ? .semibold : .regular)
            field.textColor = !raw.enabled ? .secondaryLabelColor : active ? .white : .labelColor
            return field
        }
        func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
            guard let store, rows.indices.contains(row) else { return nil }
            let view = CueRowView(), shot = rows[row]
            view.active = store.activeShotIDs.contains(shot.id)
            view.strong = preferences?.configuration.cueStrongHighlight ?? true
            view.color = NSColor(shot.route.kind == .program ? Theme.red : shot.route.kind == .preview ? Theme.green : Theme.accent)
            view.setAccessibilityLabel((view.active ? store.tr("ACTIVE") + " · " : "") + store.tc(shot.startFrame) + " · CAM \(store.displayedShot(shot).sourceID)")
            return view
        }
        func tableViewSelectionDidChange(_ notification: Notification) {
            guard !updating, let store, let table else { return }
            if rows.indices.contains(table.selectedRow) {
                let shot = rows[table.selectedRow]
                store.selectCue(shot.id)
            } else if store.selectedShotID != nil { store.selectedShotID = nil }
        }
        func tableViewColumnDidResize(_ notification: Notification) { saveColumns() }
        func tableViewColumnDidMove(_ notification: Notification) { saveColumns() }
        private func saveColumns() {
            guard !updating, let table, let preferences else { return }
            let order = table.tableColumns.map { $0.identifier.rawValue }
            let widths = Dictionary(table.tableColumns.map { ($0.identifier.rawValue, Double($0.width)) }, uniquingKeysWith: { first, _ in first })
            preferences.update { p in
                p.cueVisibleColumns = order; p.cueColumnWidths = widths
            }
        }
        @objc func goToCue() {
            guard let table else { return }
            let row = table.clickedRow >= 0 ? table.clickedRow : table.selectedRow
            guard rows.indices.contains(row) else { return }
            store?.selectCue(rows[row].id); store?.goToSelectedCue()
        }
        func menuWillOpen(_ menu: NSMenu) {
            if menu === inlineDescriptionMenu { populateInlineDescriptionMenu(menu); return }
            if let table, rows.indices.contains(table.clickedRow) {
                table.selectRowIndexes([table.clickedRow], byExtendingSelection: false)
            }
            populateMenu(menu)
        }
        func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
            if menuItem.action == #selector(assignDescription(_:)), let choice = menuItem.representedObject as? DescriptionChoice {
                return descriptionTargetIsCurrent(choice.target)
            }
            if menuItem.action == #selector(chooseInlineDescription(_:)), let choice = menuItem.representedObject as? DescriptionChoice {
                return inlineDescriptionTarget() == choice.target && descriptionTargetIsCurrent(choice.target)
            }
            if menuItem.action == #selector(chooseDescriptionDraft(_:)), let choice = menuItem.representedObject as? DescriptionChoice {
                return descriptionDraftTarget == choice.target && descriptionTargetIsCurrent(choice.target)
            }
            if menuItem.action == #selector(editDescription(_:)), let target = menuItem.representedObject as? DescriptionTarget {
                return descriptionTargetIsCurrent(target) && descriptionEditor == nil && titleEditor == nil
            }
            if menuItem.action == #selector(manageDescriptionLists) { return store != nil }
            if menuItem.action == #selector(assignTitle(_:)), let choice = menuItem.representedObject as? TitleChoice {
                return titleTargetIsCurrent(choice.target)
            }
            if menuItem.action == #selector(editTitle(_:)), let target = menuItem.representedObject as? TitleTarget {
                return titleTargetIsCurrent(target) && titleEditor == nil
            }
            guard let store, store.selectedShot != nil else { return false }
            return menuItem.action == #selector(goToCue) ? store.canAdjustPlaybackSpeed : store.canEdit
        }
        @objc private func duplicateCue() { store?.duplicateShot() }
        @objc private func deleteCue() { store?.deleteShot() }
        func makeMenu() -> NSMenu {
            let menu = NSMenu(); menu.delegate = self
            populateMenu(menu)
            return menu
        }
        private func populateMenu(_ menu: NSMenu) {
            menu.removeAllItems()
            for (title, action) in [("Go to selected cue", #selector(goToCue)), ("Duplicate", #selector(duplicateCue)), ("Delete", #selector(deleteCue))] {
                let item = NSMenuItem(title: store?.tr(title) ?? title, action: action, keyEquivalent: ""); item.target = self; menu.addItem(item)
            }
            menu.insertItem(.separator(), at: 1)
            let names = NSMenuItem(title: store?.tr("Assign title") ?? "Assign title", action: nil, keyEquivalent: "")
            let choices = NSMenu()
            if let target = titleTarget(), let store {
                for list in ShotNameCatalog.lists(for: target.expectedSourceID, in: store.project.shotNameLists) {
                    let group = NSMenuItem(title: list.name, action: nil, keyEquivalent: "")
                    let titles = NSMenu()
                    for title in list.titles {
                        let item = NSMenuItem(title: title, action: #selector(assignTitle(_:)), keyEquivalent: "")
                        item.target = self; item.representedObject = TitleChoice(target: target, title: title)
                        item.state = title == target.expectedTitle ? .on : .off
                        titles.addItem(item)
                    }
                    group.submenu = titles; group.isEnabled = store.canEdit && !list.titles.isEmpty
                    choices.addItem(group)
                }
                if !choices.items.isEmpty { choices.addItem(.separator()) }
                let manual = NSMenuItem(title: store.tr("Edit title…"), action: #selector(editTitle(_:)), keyEquivalent: "")
                manual.target = self; manual.representedObject = target; choices.addItem(manual)
                names.isEnabled = store.canEdit
            } else { names.isEnabled = false }
            names.submenu = choices; menu.insertItem(names, at: 2)
            let descriptions = NSMenuItem(title: store?.tr("Assign description") ?? "Assign description", action: nil, keyEquivalent: "")
            if let target = descriptionTarget() {
                descriptions.submenu = descriptionChoices(target: target, action: #selector(assignDescription(_:)), current: target.expectedNotes, includeManual: true)
                descriptions.isEnabled = store?.canEdit == true
            } else { descriptions.isEnabled = false }
            menu.insertItem(descriptions, at: 3)
            menu.insertItem(.separator(), at: 4)
        }
        /// Catalog menus are assembled when opened or when editing begins, never
        /// during a clock sample or an active-row repaint.
        private func descriptionChoices(target: DescriptionTarget, action: Selector, current: String, includeManual: Bool) -> NSMenu {
            let menu = NSMenu()
            guard let store else { return menu }
            for list in ShotDescriptionCatalog.lists(for: target.expectedSourceID, in: store.project.shotDescriptionLists) {
                let group = NSMenuItem(title: list.name, action: nil, keyEquivalent: "")
                let entries = NSMenu()
                for text in list.descriptions {
                    let compact = text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
                    let item = NSMenuItem(title: String(compact.prefix(110)) + (compact.count > 110 ? "…" : ""), action: action, keyEquivalent: "")
                    item.target = self; item.representedObject = DescriptionChoice(target: target, text: text)
                    item.toolTip = text; item.state = text == current ? .on : .off
                    entries.addItem(item)
                }
                group.submenu = entries; group.isEnabled = store.canEdit && !list.descriptions.isEmpty
                menu.addItem(group)
            }
            if !menu.items.isEmpty { menu.addItem(.separator()) }
            if includeManual {
                let manual = NSMenuItem(title: store.tr("Edit description…"), action: #selector(editDescription(_:)), keyEquivalent: "")
                manual.target = self; manual.representedObject = target; menu.addItem(manual)
            }
            let manage = NSMenuItem(title: store.tr("Shot description lists…"), action: #selector(manageDescriptionLists), keyEquivalent: "")
            manage.target = self; menu.addItem(manage)
            return menu
        }
        func descriptionTarget() -> DescriptionTarget? {
            guard let store, let table, store.project.id == rowsProjectID, store.documentSessionID == rowsDocumentSessionID,
                  rows.indices.contains(table.selectedRow) else { return nil }
            let shot = rows[table.selectedRow]
            guard let ownerID = songIDs[shot.id] else { return nil }
            return .init(projectID: store.project.id, documentSessionID: store.documentSessionID, sceneID: ownerID, shotID: shot.id,
                         expectedNotes: shot.notes, expectedSourceID: shot.sourceID)
        }
        func descriptionTargetIsCurrent(_ target: DescriptionTarget) -> Bool {
            guard let store, store.canEdit, store.project.id == target.projectID, store.documentSessionID == target.documentSessionID,
                  let song = store.project.scenes.first(where: { $0.id == target.sceneID }),
                  let shot = song.shots.first(where: { $0.id == target.shotID }) else { return false }
            return shot.notes == target.expectedNotes && shot.sourceID == target.expectedSourceID
        }
        @discardableResult func commitDescription(_ text: String, target: DescriptionTarget) -> Bool {
            guard let store else { return false }
            let saved = store.updateShotNotes(text, shotID: target.shotID, sceneID: target.sceneID, projectID: target.projectID,
                expectedNotes: target.expectedNotes, expectedSourceID: target.expectedSourceID, expectedDocumentSessionID: target.documentSessionID)
            if !saved { store.errorMessage = store.tr("The cue changed or editing is locked. Reopen the description editor.") }
            return saved
        }
        @objc func assignDescription(_ sender: NSMenuItem) {
            guard let choice = sender.representedObject as? DescriptionChoice else { return }
            commitDescription(choice.text, target: choice.target)
        }
        private func inlineDescriptionTarget() -> DescriptionTarget? {
            guard let target = inlineTarget, target.column == "notes" else { return nil }
            return .init(projectID: target.projectID, documentSessionID: target.documentSessionID, sceneID: target.sceneID, shotID: target.shotID,
                         expectedNotes: target.expectedText, expectedSourceID: target.sourceID)
        }
        private func populateInlineDescriptionMenu(_ menu: NSMenu) {
            guard let target = inlineDescriptionTarget(), let store else { return }
            // Preserve AppKit's supplied editing commands. If no explicit menu
            // exists, provide the standard responder-chain text actions.
            menu.items.filter { $0.identifier?.rawValue == "KosaEdit.DescriptionChoices" || $0.identifier?.rawValue == "KosaEdit.DescriptionSeparator" }.forEach(menu.removeItem)
            if menu.items.isEmpty {
                for (title, action) in [("Cut", #selector(NSText.cut(_:))), ("Copy", #selector(NSText.copy(_:))), ("Paste", #selector(NSText.paste(_:))), ("Select All", #selector(NSText.selectAll(_:)))] {
                    menu.addItem(NSMenuItem(title: store.tr(title), action: action, keyEquivalent: ""))
                }
            }
            let choices = NSMenuItem(title: store.tr("Choose description"), action: nil, keyEquivalent: "")
            choices.identifier = .init("KosaEdit.DescriptionChoices")
            choices.submenu = descriptionChoices(target: target, action: #selector(chooseInlineDescription(_:)), current: inlineField?.stringValue ?? target.expectedNotes, includeManual: false)
            choices.isEnabled = descriptionTargetIsCurrent(target)
            menu.insertItem(choices, at: 0)
            let separator = NSMenuItem.separator(); separator.identifier = .init("KosaEdit.DescriptionSeparator"); menu.insertItem(separator, at: 1)
        }
        @objc func chooseInlineDescription(_ sender: NSMenuItem) {
            guard let choice = sender.representedObject as? DescriptionChoice,
                  inlineDescriptionTarget() == choice.target, descriptionTargetIsCurrent(choice.target), let field = inlineField else { return }
            field.stringValue = choice.text
            if let editor = field.currentEditor() as? NSTextView { editor.string = choice.text; editor.didChangeText() }
        }
        @objc func editDescription(_ sender: NSMenuItem) {
            guard let target = sender.representedObject as? DescriptionTarget else { return }
            beginDescriptionEditing(target)
        }
        @discardableResult func beginDescriptionEditing(_ target: DescriptionTarget) -> Bool {
            guard descriptionEditor == nil, titleEditor == nil, descriptionTargetIsCurrent(target), let store, let window = table?.window else { return false }
            cancelInlineText()
            let alert = NSAlert(); alert.messageText = store.tr("Edit description…")
            let accessory = NSView(frame: .init(x: 0, y: 0, width: 420, height: 204))
            let picker = NSPopUpButton(frame: .init(x: 0, y: 176, width: 420, height: 26), pullsDown: true)
            let menu = descriptionChoices(target: target, action: #selector(chooseDescriptionDraft(_:)), current: target.expectedNotes, includeManual: false)
            menu.insertItem(withTitle: store.tr("Choose description"), action: nil, keyEquivalent: "", at: 0)
            picker.menu = menu; accessory.addSubview(picker)
            let scroll = NSScrollView(frame: .init(x: 0, y: 0, width: 420, height: 168))
            scroll.borderType = .bezelBorder; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
            let text = NSTextView(frame: scroll.contentView.bounds)
            text.isRichText = false; text.importsGraphics = false; text.allowsUndo = true
            text.font = .systemFont(ofSize: 13); text.textContainerInset = .init(width: 6, height: 6)
            text.isVerticallyResizable = true; text.isHorizontallyResizable = false
            text.textContainer?.widthTracksTextView = true; text.autoresizingMask = .width
            text.string = target.expectedNotes; text.setAccessibilityIdentifier("KosaEdit.CueDescriptionEditor")
            scroll.documentView = text; accessory.addSubview(scroll); alert.accessoryView = accessory
            alert.addButton(withTitle: store.tr("Save")).keyEquivalent = "\r"
            alert.addButton(withTitle: store.tr("Cancel")).keyEquivalent = "\u{1b}"
            alert.window.initialFirstResponder = text
            let editorID = UUID()
            descriptionEditor = alert; descriptionDraftView = text; descriptionDraftTarget = target; descriptionEditorID = editorID
            alert.beginSheetModal(for: window) { [weak self] response in self?.finishDescriptionEditing(response, editorID: editorID) }
            return true
        }
        @objc func chooseDescriptionDraft(_ sender: NSMenuItem) {
            guard let choice = sender.representedObject as? DescriptionChoice,
                  descriptionDraftTarget == choice.target, descriptionTargetIsCurrent(choice.target) else { return }
            descriptionDraftView?.string = choice.text
        }
        private func finishDescriptionEditing(_ response: NSApplication.ModalResponse, editorID: UUID) {
            guard descriptionEditorID == editorID else { return }
            let target = descriptionDraftTarget, text = descriptionDraftView?.string
            descriptionEditor = nil; descriptionDraftView = nil; descriptionDraftTarget = nil; descriptionEditorID = nil
            if response == .alertFirstButtonReturn, let target, let text { commitDescription(text, target: target) }
        }
        @objc func manageDescriptionLists() {
            cancelTitleEditing(); store?.openShotDescriptionLists()
        }
        func titleTarget() -> TitleTarget? {
            guard let store, let table, store.project.id == rowsProjectID,
                  rows.indices.contains(table.selectedRow) else { return nil }
            let shot = rows[table.selectedRow]
            guard let ownerID = songIDs[shot.id] else { return nil }
            return .init(projectID: store.project.id, sceneID: ownerID, shotID: shot.id,
                         expectedTitle: shot.title, expectedSourceID: shot.sourceID)
        }
        func titleTargetIsCurrent(_ target: TitleTarget) -> Bool {
            guard let store, store.canEdit, store.project.id == target.projectID,
                  let scene = store.project.scenes.first(where: { $0.id == target.sceneID }),
                  let shot = scene.shots.first(where: { $0.id == target.shotID }) else { return false }
            return shot.title == target.expectedTitle && shot.sourceID == target.expectedSourceID
        }
        @discardableResult func commitTitle(_ title: String, target: TitleTarget) -> Bool {
            guard let store else { return false }
            let saved = store.updateShotTitle(title, shotID: target.shotID, sceneID: target.sceneID, projectID: target.projectID,
                                              expectedTitle: target.expectedTitle, expectedSourceID: target.expectedSourceID)
            if !saved { store.errorMessage = store.tr("The cue changed or editing is locked. Reopen the title editor.") }
            return saved
        }
        @objc func assignTitle(_ sender: NSMenuItem) {
            guard let choice = sender.representedObject as? TitleChoice else { return }
            commitTitle(choice.title, target: choice.target)
        }
        @objc func editTitle(_ sender: NSMenuItem) {
            guard let target = sender.representedObject as? TitleTarget else { return }
            beginTitleEditing(target)
        }
        @discardableResult func beginTitleEditing(_ target: TitleTarget) -> Bool {
            guard titleEditor == nil, descriptionEditor == nil, titleTargetIsCurrent(target), let store, let window = table?.window else { return false }
            let alert = NSAlert()
            alert.messageText = store.tr("Edit title…")
            let field = NSComboBox(frame: .init(x: 0, y: 0, width: 360, height: 26))
            field.usesDataSource = false; field.isEditable = true; field.completes = false
            field.addItems(withObjectValues: ShotNameCatalog.titles(for: target.expectedSourceID, in: store.project.shotNameLists))
            field.numberOfVisibleItems = 12
            field.stringValue = target.expectedTitle
            field.placeholderString = store.tr("Title")
            field.setAccessibilityIdentifier("KosaEdit.CueTitleEditor")
            alert.accessoryView = field
            alert.addButton(withTitle: store.tr("Save")).keyEquivalent = "\r"
            alert.addButton(withTitle: store.tr("Cancel")).keyEquivalent = "\u{1b}"
            alert.window.initialFirstResponder = field
            let editorID = UUID()
            titleEditor = alert; titleDraftField = field; titleDraftTarget = target; titleEditorID = editorID
            alert.beginSheetModal(for: window) { [weak self] response in
                self?.finishTitleEditing(response, editorID: editorID)
            }
            return true
        }
        private func finishTitleEditing(_ response: NSApplication.ModalResponse, editorID: UUID) {
            guard titleEditorID == editorID else { return }
            if response == .alertFirstButtonReturn { titleEditor?.window.makeFirstResponder(nil) }
            let target = titleDraftTarget, title = titleDraftField?.stringValue
            titleEditor = nil; titleDraftField = nil; titleDraftTarget = nil; titleEditorID = nil
            if response == .alertFirstButtonReturn, let target, let title { commitTitle(title, target: target) }
        }
        func cancelTitleEditing() {
            cancelInlineText()
            if let alert = descriptionEditor {
                descriptionEditor = nil; descriptionDraftView = nil; descriptionDraftTarget = nil; descriptionEditorID = nil
                alert.window.sheetParent?.endSheet(alert.window, returnCode: .cancel)
                alert.window.orderOut(nil)
            }
            guard let alert = titleEditor else { return }
            titleEditor = nil; titleDraftField = nil; titleDraftTarget = nil; titleEditorID = nil
            alert.window.sheetParent?.endSheet(alert.window, returnCode: .cancel)
            alert.window.orderOut(nil)
        }
    }
}

/// Native text editors keep their usual responder priority; table focus copies
/// a typed shot rather than cell text. Tests inject an isolated pasteboard.
@MainActor final class CueEditingTableView: NSTableView {
    weak var store: AppStore?
    var editingPasteboard: NSPasteboard = .general
    @objc func copy(_ sender: Any?) { store?.copyTimelineShot(to: editingPasteboard) }
    @objc func paste(_ sender: Any?) { store?.pasteTimelineShot(from: editingPasteboard) }
    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(copy(_:)) { return store?.selectedShot != nil }
        if item.action == #selector(paste(_:)) { return store?.canEdit == true && editingPasteboard.data(forType: AppStore.timelineShotPasteboardType) != nil }
        return true
    }
}

final class CueRowView: NSTableRowView {
    var active = false
    var strong = true
    var color = NSColor.systemRed
    override func drawBackground(in dirtyRect: NSRect) {
        if active {
            color.withAlphaComponent(strong ? 0.40 : 0.15).setFill()
            NSBezierPath(rect: bounds).fill()
            color.setFill(); NSBezierPath(rect: .init(x: 0, y: 0, width: 5, height: bounds.height)).fill()
        } else { super.drawBackground(in: dirtyRect) }
    }
    override func drawSelection(in dirtyRect: NSRect) {
        if active {
            NSColor.controlAccentColor.setStroke()
            let outline = NSBezierPath(rect: bounds.insetBy(dx: 1, dy: 1)); outline.lineWidth = 2; outline.stroke()
        } else { super.drawSelection(in: dirtyRect) }
    }
}
