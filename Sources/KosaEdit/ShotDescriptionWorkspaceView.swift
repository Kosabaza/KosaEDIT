import SwiftUI
import Combine
import AppKit
import KosaCore

/// This model deliberately subscribes to document and permission changes only.
/// Clock samples, live routing and video frames never rebuild the work queue.
@MainActor final class ShotDescriptionWorkspaceModel: ObservableObject {
    let store: AppStore
    let projectID: UUID
    let documentSessionID: UUID
    @Published private(set) var project: ShowProject
    @Published private(set) var editable: Bool
    @Published private(set) var valid = true
    @Published private(set) var revision: UInt64 = 0
    private var subscriptions: Set<AnyCancellable> = []
    private var lastRevision: UInt64

    init(store: AppStore) {
        self.store = store; projectID = store.project.id; documentSessionID = store.documentSessionID
        project = store.project; editable = store.canEdit && !store.projectDocumentActivity.isBusy; lastRevision = store.projectRevision
        store.$project.dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in self?.refresh() }.store(in: &subscriptions)
        store.$documentSessionID.dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in self?.refresh() }.store(in: &subscriptions)
        store.$automationState.dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in self?.refresh() }.store(in: &subscriptions)
        store.$isProjectLocked.dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in self?.refresh() }.store(in: &subscriptions)
        store.$projectDocumentActivity.dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in self?.refresh() }.store(in: &subscriptions)
        store.$language.dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in self?.revision &+= 1 }.store(in: &subscriptions)
        store.preferences.$configuration.dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in self?.revision &+= 1 }.store(in: &subscriptions)
    }

    func refresh() {
        let matches = store.project.id == projectID && store.documentSessionID == documentSessionID
        if valid != matches { valid = matches }
        let allowed = matches && store.canEdit && !store.projectDocumentActivity.isBusy
        if editable != allowed { editable = allowed }
        if matches && store.projectRevision != lastRevision {
            lastRevision = store.projectRevision; project = store.project; revision &+= 1
        }
    }
    func tr(_ key: String) -> String { store.tr(key) }
}

/// The environment wrapper stays small; the editor below observes the isolated
/// document model rather than AppStore's frequently changing live show state.
struct ShotDescriptionWorkspaceView: View {
    @EnvironmentObject private var store: AppStore
    let mode: ShotDescriptionWorkspaceMode
    init(mode: ShotDescriptionWorkspaceMode = .queue) { self.mode = mode }
    var body: some View { ShotDescriptionWorkspaceContent(store: store, mode: mode) }
}

private struct DescriptionWorkspaceRow: Identifiable {
    let target: ShotDescriptionEditTarget
    let sceneName: String
    let cameraName: String
    let reasons: Set<ShotDescriptionReviewReason>
    var id: UUID { target.shotID }
}

private struct DescriptionWorkspaceListsSheet: Identifiable {
    let id = UUID()
    let projectID: UUID
    let documentSessionID: UUID
    let lists: [ShotDescriptionList]
}

private struct DescriptionWorkspaceShotLocation: Equatable {
    let sceneID: UUID
    let shotID: UUID
    let startFrame: Int64
}

private struct DescriptionWorkspaceListGroup: Equatable {
    let name: String
    let values: [String]
}

/// A visible, text-labelled native menu. Choosing a list entry only copies its
/// complete text into the local draft; Enter or Apply owns the document edit.
private struct DescriptionWorkspaceListPicker: NSViewRepresentable {
    let title: String
    let emptyTitle: String
    let groups: [DescriptionWorkspaceListGroup]
    let identifier: String
    let selectionContext: String
    let choose: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: true)
        button.controlSize = .regular
        button.font = .systemFont(ofSize: NSFont.systemFontSize)
        button.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        return button
    }
    func updateNSView(_ button: NSPopUpButton, context: Context) {
        let coordinator = context.coordinator
        coordinator.choose = choose
        coordinator.button = button
        button.isEnabled = context.environment.isEnabled
        button.setAccessibilityIdentifier(identifier)
        button.setAccessibilityLabel(title)
        guard coordinator.title != title || coordinator.emptyTitle != emptyTitle || coordinator.groups != groups ||
                coordinator.selectionContext != selectionContext else { return }
        coordinator.title = title; coordinator.emptyTitle = emptyTitle; coordinator.groups = groups
        coordinator.selectionContext = selectionContext; coordinator.generation = UUID().uuidString
        let menu = NSMenu(title: title)
        menu.autoenablesItems = false
        menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
        if groups.isEmpty {
            let empty = menu.addItem(withTitle: emptyTitle, action: nil, keyEquivalent: "")
            empty.isEnabled = false
        }
        for group in groups {
            let item = menu.addItem(withTitle: group.name, action: nil, keyEquivalent: "")
            let submenu = NSMenu(title: group.name); submenu.autoenablesItems = false
            for value in group.values {
                let choice = submenu.addItem(withTitle: shotDescriptionMenuLabel(value), action: #selector(Coordinator.selectValue(_:)), keyEquivalent: "")
                choice.target = coordinator
                choice.representedObject = ["value": value, "generation": coordinator.generation]
                choice.toolTip = value
            }
            item.submenu = submenu
        }
        button.menu = menu
        button.selectItem(at: 0)
    }

    final class Coordinator: NSObject {
        weak var button: NSPopUpButton?
        var choose: ((String) -> Void)?
        var title = ""
        var emptyTitle = ""
        var groups: [DescriptionWorkspaceListGroup] = []
        var selectionContext = ""
        var generation = UUID().uuidString
        @objc func selectValue(_ sender: NSMenuItem) {
            guard button?.isEnabled == true, let choice = sender.representedObject as? [String: String],
                  choice["generation"] == generation, let text = choice["value"] else { return }
            choose?(text)
        }
    }
}

private struct ShotDescriptionWorkspaceContent: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: ShotDescriptionWorkspaceModel
    @State private var mode: ShotDescriptionWorkspaceMode
    @State private var songID: UUID?
    @State private var cameraID = 0
    @State private var pendingOnly = true
    @State private var includeMissing = true
    @State private var includeGeneric = true
    @State private var includeFlagged = true
    @State private var rows: [DescriptionWorkspaceRow] = []
    @State private var scopeTotal = 0
    @State private var pendingCount = 0
    @State private var selectedID: UUID?
    @State private var editTarget: ShotDescriptionEditTarget?
    @State private var title = ""
    @State private var notes = ""
    @State private var automaticallyAdvance = false
    @State private var batchTitle = false
    @State private var batchNotes = true
    @State private var batchTargets: [ShotDescriptionEditTarget] = []
    @State private var message = ""
    @State private var catalogOriginal: ShotDescriptionWorkspace
    @State private var catalogDraft: ShotDescriptionWorkspace
    @State private var favoriteID: UUID?
    @State private var subject = ""
    @State private var size = ""
    @State private var movement = ""
    @State private var additionalNotes = ""
    @State private var banksExpanded = false
    @State private var focusGeneration = UUID()
    @State private var listsSheet: DescriptionWorkspaceListsSheet?
    @State private var followedShot: DescriptionWorkspaceShotLocation?

    init(store: AppStore, mode: ShotDescriptionWorkspaceMode) {
        _model = StateObject(wrappedValue: ShotDescriptionWorkspaceModel(store: store))
        _mode = State(initialValue: mode); _songID = State(initialValue: store.sceneID)
        _selectedID = State(initialValue: store.selectedShotID)
        _pendingOnly = State(initialValue: mode != .sequential)
        _automaticallyAdvance = State(initialValue: mode == .sequential)
        _catalogOriginal = State(initialValue: store.project.shotDescriptionWorkspace)
        _catalogDraft = State(initialValue: store.project.shotDescriptionWorkspace)
        _favoriteID = State(initialValue: store.project.shotDescriptionWorkspace.favorites.first?.id)
    }

    private var store: AppStore { model.store }
    private func tr(_ key: String) -> String { model.tr(key) }
    private var currentRow: DescriptionWorkspaceRow? { rows.first { $0.id == selectedID } }
    private var listSelectionContext: String {
        let targets = mode == .batch ? batchTargets : editTarget.map { [$0] } ?? []
        let selection = targets.map { "\($0.sceneID.uuidString):\($0.shotID.uuidString)" }.sorted().joined(separator: ",")
        return "\(model.projectID):\(model.documentSessionID):\(mode.rawValue):\(selection):\(String(describing: songID)):\(cameraID):\(pendingOnly):\(includeMissing):\(includeGeneric):\(includeFlagged)"
    }
    private var favoriteIndex: Int? { catalogDraft.favorites.firstIndex { $0.id == favoriteID } }
    private var catalogChanged: Bool {
        catalogDraft.favorites != catalogOriginal.favorites || catalogDraft.composer != catalogOriginal.composer
    }
    private var catalogConflicted: Bool {
        model.project.shotDescriptionWorkspace.favorites != catalogOriginal.favorites ||
        model.project.shotDescriptionWorkspace.composer != catalogOriginal.composer
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Label(tr("Shot description workspace"), systemImage: "text.bubble").font(.title2.bold())
                Spacer()
                Button(tr("Done")) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Picker(tr("Description workflow"), selection: $mode) {
                Text(tr("Shots to describe")).tag(ShotDescriptionWorkspaceMode.queue)
                Text(tr("Describe consecutive shots")).tag(ShotDescriptionWorkspaceMode.sequential)
                Text(tr("Batch edit")).tag(ShotDescriptionWorkspaceMode.batch)
                Text(tr("Favorites")).tag(ShotDescriptionWorkspaceMode.favorites)
                Text(tr("Description composer")).tag(ShotDescriptionWorkspaceMode.composer)
            }.pickerStyle(.segmented).accessibilityIdentifier("description-workspace-mode")
            if !model.valid {
                Text(tr("The project changed. Close this window and reopen it for the current project.")).foregroundStyle(.orange)
            } else if !model.editable {
                Text(tr("Editing is locked. Disarm automation or allow live editing in Settings to save descriptions.")).foregroundStyle(.orange)
            }
            Group {
                switch mode {
                case .queue, .sequential: queueContent
                case .batch: batchContent
                case .favorites: favoritesContent
                case .composer: composerContent
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            if !message.isEmpty { Text(message).font(.callout).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading) }
            HStack {
                Text(tr("Selecting a shot moves the playhead to its start when timeline navigation is available. Each Apply is one Undo step."))
                    .font(.caption).foregroundStyle(Theme.muted)
                Spacer()
                Button(tr("Description lists…")) {
                    guard model.editable else { return }
                    listsSheet = .init(projectID: model.projectID, documentSessionID: model.documentSessionID, lists: store.project.shotDescriptionLists)
                }.disabled(!model.editable)
            }
        }.padding(20).frame(minWidth: 900, idealWidth: 1040, minHeight: 650, idealHeight: 760)
            .background(Theme.background)
            .sheet(item: $listsSheet) { snapshot in
                ShotDescriptionListsView(projectID: snapshot.projectID, documentSessionID: snapshot.documentSessionID, lists: snapshot.lists)
                    .environmentObject(store)
            }
            .onAppear {
                batchTargets = store.shotDescriptionTargets(); refreshRows()
                if mode == .queue || mode == .sequential { loadSelectedDraft() }
                else if let target = batchTargets.first {
                    editTarget = target
                    title = Set(batchTargets.map(\.title)).count == 1 ? target.title : ""
                    notes = Set(batchTargets.map(\.notes)).count == 1 ? target.notes : ""
                }
            }
            .onChange(of: model.revision) { _, _ in
                refreshRows()
                if !catalogChanged && !catalogConflicted { reloadCatalog() }
            }
            .onChange(of: songID) { _, _ in refreshRows(); loadSelectedDraft() }
            .onChange(of: cameraID) { _, _ in refreshRows(); loadSelectedDraft() }
            .onChange(of: pendingOnly) { _, _ in refreshRows(); loadSelectedDraft() }
            .onChange(of: includeMissing) { _, _ in refreshRows(); loadSelectedDraft() }
            .onChange(of: includeGeneric) { _, _ in refreshRows(); loadSelectedDraft() }
            .onChange(of: includeFlagged) { _, _ in refreshRows(); loadSelectedDraft() }
            .onChange(of: selectedID) { _, _ in loadSelectedDraft() }
            .onChange(of: mode) { _, value in
                message = ""
                if value == .sequential { automaticallyAdvance = true; pendingOnly = false; refreshRows(); loadSelectedDraft() }
                if value == .queue { refreshRows(); loadSelectedDraft() }
                if value == .batch { batchTargets = store.shotDescriptionTargets() }
            }
    }

    private var scopeControls: some View {
        HStack {
            Picker(tr("Song"), selection: $songID) {
                Text(tr("Whole setlist")).tag(Optional<UUID>.none)
                ForEach(model.project.scenes) { Text($0.name).tag(Optional($0.id)) }
            }.frame(maxWidth: 280)
            Picker(tr("Camera"), selection: $cameraID) {
                Text(tr("All cameras")).tag(0)
                ForEach(model.project.sources) { Text("CAM \($0.id) · \($0.name)").tag($0.id) }
            }.frame(maxWidth: 260)
            Spacer(minLength: 0)
        }
    }

    private var queueContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            scopeControls
            HStack(spacing: 12) {
                Toggle(tr("Only shots to describe"), isOn: $pendingOnly)
                Toggle(tr("Missing description"), isOn: $includeMissing).disabled(!pendingOnly)
                Toggle(tr("Working title"), isOn: $includeGeneric).disabled(!pendingOnly)
                Toggle(tr("Flagged for review"), isOn: $includeFlagged).disabled(!pendingOnly)
            }.toggleStyle(.checkbox).font(.caption)
            HStack {
                ProgressView(value: Double(max(0, scopeTotal - pendingCount)), total: Double(max(1, scopeTotal)))
                    .frame(maxWidth: 220).accessibilityLabel(tr("Description progress"))
                Text(String(format: tr("%d of %d shots ready · %d to describe"), max(0, scopeTotal - pendingCount), scopeTotal, pendingCount))
                    .font(.caption).foregroundStyle(Theme.muted)
                Spacer()
                Button(tr("Previous")) { step(-1) }.disabled(rows.isEmpty).accessibilityIdentifier("description-previous")
                Button(tr("Next")) { step(1) }.disabled(rows.isEmpty).accessibilityIdentifier("description-next")
            }
            HSplitView {
                queueList.frame(minWidth: 330, maxWidth: .infinity)
                ScrollView {
                  VStack(alignment: .leading, spacing: 10) {
                    if let target = editTarget {
                        HStack {
                            Text("CAM \(target.sourceID)").font(.headline)
                            Text(Timecode.format(target.startFrame, rate: model.project.frameRate)).monospacedDigit().foregroundStyle(Theme.muted)
                            Spacer()
                            Button(tr("Reload shot")) { loadSelectedDraft() }.accessibilityIdentifier("description-reload")
                        }
                        Text(tr("Shot title")).font(.caption).foregroundStyle(Theme.muted)
                        TimelineQuickShotTextField(text: $title, identifier: "description-sequential-title", label: tr("Shot title"),
                            commit: applyCurrent, cancel: { dismiss() }).frame(height: 28)
                        titleListPicker(cameraIDs: [target.sourceID], identifier: "description-sequential-title-list") { title = $0; focusGeneration = UUID() }
                        Text(tr("Shot description")).font(.caption).foregroundStyle(Theme.muted)
                        ShotDescriptionTextEditor(text: $notes, identifier: "description-sequential-notes", label: tr("Shot description"),
                            focusToken: focusGeneration, commit: applyCurrent, cancel: { dismiss() })
                            .frame(minHeight: 150, maxHeight: 220)
                        descriptionListPicker(cameraIDs: [target.sourceID], identifier: "description-sequential-notes-list") { notes = $0; focusGeneration = UUID() }
                        descriptionMenu(camera: target.sourceID) { notes = $0 }
                        HStack {
                            Button(tr("Copy previous camera description")) { copyPrevious() }
                            Button { addFavorite(text: notes, camera: target.sourceID) } label: { Image(systemName: "star") }
                                .help(tr("Save as favorite"))
                        }
                        Toggle(tr("Save and advance to the next shot"), isOn: $automaticallyAdvance)
                            .accessibilityIdentifier("description-auto-advance")
                        Text(tr("Enter applies; Shift+Enter inserts a new line. Advancing moves the playhead to the next shot when LTC and recording allow it."))
                            .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                        if notes != target.notes || title != target.title {
                            Text(tr("Apply your draft before selecting another shot or changing filters."))
                                .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                        }
                        HStack {
                            Button(tr("Flag for review")) { setReview(true, targets: [target]) }
                            Spacer()
                            Button(tr(automaticallyAdvance ? "Apply and next" : "Apply description"), action: applyCurrent)
                                .buttonStyle(.borderedProminent).accessibilityIdentifier("description-sequential-apply")
                        }
                    } else {
                        Text(tr("Select a shot to describe and locate it on the timeline."))
                            .foregroundStyle(Theme.muted).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    Spacer(minLength: 0)
                  }.padding(.trailing, 4)
                }.padding(.leading, 14).frame(minWidth: 360, maxWidth: .infinity)
            }
        }.disabled(!model.editable)
    }

    private var queueList: some View {
        List(selection: $selectedID) {
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("CAM \(row.target.sourceID)").font(.caption.bold()).foregroundStyle(Theme.accent)
                        Text(Timecode.format(row.target.startFrame, rate: model.project.frameRate)).font(.caption.monospacedDigit())
                        Spacer()
                        if row.reasons.contains(.flagged) { Image(systemName: "flag.fill").foregroundStyle(.orange) }
                    }
                    Text(row.target.title.isEmpty ? tr("Untitled shot") : row.target.title).font(.body).lineLimit(1)
                    Text(row.target.notes.isEmpty ? tr("Missing description") : shotDescriptionMenuLabel(row.target.notes))
                        .font(.caption).foregroundStyle(Theme.muted).lineLimit(2)
                    Text("\(row.sceneName) · \(row.cameraName)").font(.caption2).foregroundStyle(Theme.muted).lineLimit(1)
                }.padding(.vertical, 5).tag(row.id)
                    .accessibilityIdentifier("description-queue-\(row.id)")
            }
        }.listStyle(.inset).overlay {
            if rows.isEmpty { Text(tr("No shots match these filters.")).foregroundStyle(Theme.muted) }
        }
    }

    private var batchContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(format: tr("%d selected shots"), batchTargets.count)).font(.headline)
            HStack {
                Button(tr("Use timeline selection")) { batchTargets = store.shotDescriptionTargets(); message = "" }
                Button(tr("Select this camera in song")) {
                    let camera = editTarget?.sourceID ?? store.selectedSourceID
                    if store.selectShotsForCamera(camera, sceneID: songID ?? store.sceneID) { batchTargets = store.shotDescriptionTargets() }
                }
                Spacer()
                Button(tr("Flag selected for review")) { setReview(true, targets: batchTargets) }
            }
            ScrollView(.horizontal) {
                HStack { ForEach(batchTargets) { target in Text("CAM \(target.sourceID) · \(target.title)").font(.caption).padding(6).background(Theme.inset, in: RoundedRectangle(cornerRadius: 5)) } }
            }.frame(height: 40)
            Toggle(tr("Replace shot titles"), isOn: $batchTitle)
                .accessibilityIdentifier("description-batch-replace-title")
            TextField(tr("Shot title"), text: $title).textFieldStyle(.roundedBorder).disabled(!batchTitle)
                .accessibilityIdentifier("description-batch-title")
            titleListPicker(cameraIDs: Set(batchTargets.map(\.sourceID)), identifier: "description-batch-title-list") { title = $0; batchTitle = true }
            Toggle(tr("Replace shot descriptions"), isOn: $batchNotes)
                .accessibilityIdentifier("description-batch-replace-notes")
            TextEditor(text: $notes).font(.system(size: 14)).scrollContentBackground(.hidden).padding(8)
                .background(Theme.inset, in: RoundedRectangle(cornerRadius: 6)).frame(minHeight: 180).disabled(!batchNotes)
                .accessibilityIdentifier("description-batch-notes")
            descriptionListPicker(cameraIDs: Set(batchTargets.map(\.sourceID)), identifier: "description-batch-notes-list") { notes = $0; batchNotes = true }
            if Set(batchTargets.map(\.sourceID)).count == 1, let camera = batchTargets.first?.sourceID {
                descriptionMenu(camera: camera) { notes = $0; batchNotes = true }
            }
            Text(tr("Only enabled fields are replaced, including empty text. The entire selection is saved atomically with one Undo."))
                .font(.caption).foregroundStyle(Theme.muted)
            Spacer()
            HStack { Spacer(); Button(tr("Apply to selected shots")) { applyBatch() }.buttonStyle(.borderedProminent)
                .disabled(batchTargets.isEmpty || (!batchTitle && !batchNotes)).accessibilityIdentifier("description-batch-apply") }
        }.disabled(!model.editable)
    }

    private var favoritesContent: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Button { addFavorite(text: notes, camera: editTarget?.sourceID) } label: { Label(tr("Add favorite"), systemImage: "plus") }
                    Spacer()
                    Button { moveFavorite(-1) } label: { Image(systemName: "arrow.up") }.disabled(favoriteIndex == nil || favoriteIndex == 0)
                    Button { moveFavorite(1) } label: { Image(systemName: "arrow.down") }.disabled(favoriteIndex == nil || favoriteIndex == catalogDraft.favorites.count - 1)
                }
                List(selection: $favoriteID) {
                    ForEach(catalogDraft.favorites) { favorite in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(favorite.name.isEmpty ? tr("Untitled favorite") : favorite.name).fontWeight(.medium)
                            HStack {
                                Text(favorite.appliesToAllCameras ? tr("All cameras") : favorite.cameraIDs.map { "CAM \($0)" }.joined(separator: ", "))
                                if let slot = favorite.shortcutSlot { Spacer(); Text(store.preferences.configuration.favoriteShortcutModifiers.symbol + "\(slot)").monospaced() }
                            }.font(.caption).foregroundStyle(Theme.muted)
                        }.padding(.vertical, 4).tag(favorite.id)
                    }
                }.listStyle(.inset)
                Button(role: .destructive) { removeFavorite() } label: { Label(tr("Delete favorite"), systemImage: "trash") }.disabled(favoriteIndex == nil)
            }.frame(minWidth: 230, maxWidth: 320)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let index = favoriteIndex {
                        TextField(tr("Favorite name"), text: favoriteBinding(index, \.name)).textFieldStyle(.roundedBorder)
                        TextEditor(text: favoriteBinding(index, \.text)).font(.system(size: 14)).scrollContentBackground(.hidden)
                            .padding(8).background(Theme.inset, in: RoundedRectangle(cornerRadius: 6)).frame(height: 190)
                        Picker(tr("Favorite shortcut slot"), selection: favoriteBinding(index, \.shortcutSlot)) {
                            Text(tr("None")).tag(Optional<Int>.none)
                            ForEach(1...9, id: \.self) { Text("\($0)").tag(Optional($0)) }
                        }
                        Text(tr("Each slot can be reused by different cameras. Keyboard modifiers are configurable in Preferences; Companion buttons can apply these favorites too."))
                            .font(.caption).foregroundStyle(Theme.muted)
                        Toggle(tr("Available to all cameras"), isOn: favoriteBinding(index, \.appliesToAllCameras))
                        if !catalogDraft.favorites[index].appliesToAllCameras {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading) {
                                ForEach(model.project.sources) { camera in
                                    Toggle("CAM \(camera.id) · \(camera.name)", isOn: favoriteCameraBinding(favoriteID: catalogDraft.favorites[index].id, cameraID: camera.id)).toggleStyle(.checkbox)
                                }
                            }
                        }
                        Button(tr("Apply saved favorite to timeline selection")) { applySelectedFavorite() }
                            .disabled(catalogChanged || store.shotDescriptionTargets().isEmpty)
                    } else { Text(tr("Add a favorite, enter its description and assign cameras or a shortcut slot.")).foregroundStyle(Theme.muted) }
                    catalogActions
                }.padding(.leading, 14)
            }.frame(minWidth: 440, maxWidth: .infinity)
        }.disabled(!model.editable)
    }

    private var composerContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(tr("Build a description from reusable phrases, then edit the result freely.")).foregroundStyle(Theme.muted)
                composerField("Subject", text: $subject, values: catalogDraft.composer.subjects)
                composerField("Shot size", text: $size, values: catalogDraft.composer.sizes)
                composerField("Movement", text: $movement, values: catalogDraft.composer.movements)
                composerField("Additional notes", text: $additionalNotes, values: catalogDraft.composer.notes)
                HStack {
                    Button(tr("Compose description")) { notes = ShotDescriptionComposerBanks.compose(subject: subject, size: size, movement: movement, notes: additionalNotes) }
                    Button(tr("Add phrases to project banks")) { rememberComposerPhrases() }
                }
                TextEditor(text: $notes).font(.system(size: 14)).scrollContentBackground(.hidden).padding(8)
                    .background(Theme.inset, in: RoundedRectangle(cornerRadius: 6)).frame(height: 150)
                HStack {
                    Button(tr("Save as favorite")) { addFavorite(text: notes, camera: editTarget?.sourceID) }
                    Spacer()
                    Button(tr("Apply to selected shots")) { applyComposed() }.buttonStyle(.borderedProminent)
                        .disabled(store.shotDescriptionTargets().isEmpty)
                }
                DisclosureGroup(tr("Edit project phrase banks"), isExpanded: $banksExpanded) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(tr("One phrase per line. These banks belong to the project.")).font(.caption).foregroundStyle(Theme.muted)
                        bankEditor("Subject", values: $catalogDraft.composer.subjects)
                        bankEditor("Shot size", values: $catalogDraft.composer.sizes)
                        bankEditor("Movement", values: $catalogDraft.composer.movements)
                        bankEditor("Additional notes", values: $catalogDraft.composer.notes)
                    }.padding(.top, 8)
                }
                catalogActions
            }
        }.disabled(!model.editable)
    }

    private var catalogActions: some View {
        VStack(alignment: .leading, spacing: 8) {
            if catalogConflicted { Text(tr("Favorites or phrase banks changed. Reload before editing them again.")).foregroundStyle(.orange) }
            HStack {
                Button(tr("Reload favorites and phrase banks")) { reloadCatalog() }
                Spacer()
                Button(tr("Save favorites and phrase banks")) { saveCatalog() }.buttonStyle(.borderedProminent)
                    .disabled(!catalogChanged || catalogConflicted).accessibilityIdentifier("description-catalog-save")
            }
        }.padding(.top, 12)
    }

    private func descriptionMenu(camera: Int, choose: @escaping (String) -> Void) -> some View {
        HStack {
            Menu(tr("Favorites")) {
                ForEach(model.project.shotDescriptionWorkspace.favorites.filter { $0.appliesToAllCameras || $0.cameraIDs.contains(camera) }) { favorite in
                    Button("★ " + favorite.name) { choose(favorite.text) }
                }
                if !model.project.shotDescriptionWorkspace.recents.filter({ $0.cameraID == camera }).isEmpty {
                    Menu(tr("Recent descriptions")) {
                        ForEach(model.project.shotDescriptionWorkspace.recents.filter { $0.cameraID == camera }) { recent in
                            Button(shotDescriptionMenuLabel(recent.text)) { choose(recent.text) }
                        }
                    }
                }
            }
            Spacer()
        }
    }
    private func titleListPicker(cameraIDs: Set<Int>, identifier: String, choose: @escaping (String) -> Void) -> some View {
        let groups = model.project.shotNameLists.filter { list in
            !cameraIDs.isEmpty && (list.appliesToAllCameras || cameraIDs.isSubset(of: Set(list.cameraIDs))) && !list.titles.isEmpty
        }.map { DescriptionWorkspaceListGroup(name: $0.name, values: $0.titles) }
        return HStack {
            DescriptionWorkspaceListPicker(title: tr("Choose a shot name"), emptyTitle: tr("No shot name lists for this camera"),
                groups: groups, identifier: identifier, selectionContext: listSelectionContext, choose: choose).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
    private func descriptionListPicker(cameraIDs: Set<Int>, identifier: String, choose: @escaping (String) -> Void) -> some View {
        let groups = model.project.shotDescriptionLists.filter { list in
            !cameraIDs.isEmpty && (list.appliesToAllCameras || cameraIDs.isSubset(of: Set(list.cameraIDs))) && !list.descriptions.isEmpty
        }.map { DescriptionWorkspaceListGroup(name: $0.name, values: $0.descriptions) }
        return HStack {
            DescriptionWorkspaceListPicker(title: tr("Choose a shot description"), emptyTitle: tr("No shot description lists for this camera"),
                groups: groups, identifier: identifier, selectionContext: listSelectionContext, choose: choose).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
    private func composerField(_ label: String, text: Binding<String>, values: [String]) -> some View {
        HStack {
            Text(tr(label)).frame(width: 130, alignment: .leading)
            TextField(tr(label), text: text).textFieldStyle(.roundedBorder)
            Menu { ForEach(Array(values.enumerated()), id: \.offset) { _, value in Button(value) { text.wrappedValue = value } } }
                label: { Image(systemName: "list.bullet") }.menuStyle(.borderlessButton).fixedSize()
                .accessibilityLabel(tr(label))
        }
    }
    private func bankEditor(_ label: String, values: Binding<[String]>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(tr(label)).font(.caption.bold())
            TextEditor(text: Binding(get: { values.wrappedValue.joined(separator: "\n") }, set: { values.wrappedValue = $0.components(separatedBy: "\n") }))
                .font(.system(size: 12)).scrollContentBackground(.hidden).padding(6)
                .background(Theme.inset, in: RoundedRectangle(cornerRadius: 6)).frame(height: 80)
        }
    }

    private func refreshRows() {
        guard model.valid else { rows = []; return }
        let cameras = Dictionary(uniqueKeysWithValues: model.project.sources.map { ($0.id, $0.name) })
        let queue = store.descriptionQueue(sceneID: songID, cameraID: cameraID == 0 ? nil : cameraID)
        let reasons: Set<ShotDescriptionReviewReason> = Set([includeMissing ? .missingDescription : nil, includeGeneric ? .genericTitle : nil, includeFlagged ? .flagged : nil].compactMap { $0 })
        let pendingIDs = Set(queue.filter { !$0.reasons.intersection(reasons).isEmpty }.map { $0.shot.id })
        var all: [DescriptionWorkspaceRow] = []
        let reasonsByID = Dictionary(uniqueKeysWithValues: queue.map { ($0.shot.id, $0.reasons) })
        for scene in model.project.scenes where songID == nil || scene.id == songID {
            for shot in scene.shots where cameraID == 0 || shot.sourceID == cameraID {
                let target = ShotDescriptionEditTarget(shotID: shot.id, sceneID: scene.id, sourceID: shot.sourceID,
                    startFrame: shot.startFrame, title: shot.title, notes: shot.notes)
                all.append(.init(target: target, sceneName: scene.name, cameraName: cameras[shot.sourceID] ?? "CAM \(shot.sourceID)", reasons: reasonsByID[shot.id] ?? []))
            }
        }
        all.sort { $0.target.startFrame == $1.target.startFrame ? $0.id.uuidString < $1.id.uuidString : $0.target.startFrame < $1.target.startFrame }
        scopeTotal = all.count; pendingCount = pendingIDs.count
        rows = pendingOnly ? all.filter { pendingIDs.contains($0.id) } : all
        if !rows.contains(where: { $0.id == selectedID }) { selectedID = rows.first?.id }
    }
    private func loadSelectedDraft() {
        guard mode == .queue || mode == .sequential else { return }
        guard let row = currentRow else { editTarget = nil; return }
        editTarget = row.target; title = row.target.title; notes = row.target.notes; message = ""; focusGeneration = UUID()
        let location = DescriptionWorkspaceShotLocation(sceneID: row.target.sceneID, shotID: row.id, startFrame: row.target.startFrame)
        if store.selectDescriptionWorkspaceShot(row.target, expectedProjectID: model.projectID,
            expectedDocumentSessionID: model.documentSessionID, movePlayhead: followedShot != location) {
            followedShot = location
        }
    }
    private func step(_ direction: Int) {
        guard !rows.isEmpty else { return }
        let index = rows.firstIndex { $0.id == selectedID } ?? (direction > 0 ? -1 : rows.count)
        let destination = min(rows.count - 1, max(0, index + direction))
        selectedID = rows[destination].id; loadSelectedDraft()
    }
    private func applyCurrent() {
        guard model.editable, let target = editTarget else { return }
        let nextID = rows.firstIndex(where: { $0.id == target.shotID }).flatMap { rows.indices.contains($0 + 1) ? rows[$0 + 1].id : nil }
        guard store.applyShotDescription(notes, title: title, to: [target], expectedProjectID: model.projectID,
                                        expectedDocumentSessionID: model.documentSessionID) else { conflict(); return }
        model.refresh(); refreshRows()
        if automaticallyAdvance, let nextID, rows.contains(where: { $0.id == nextID }) { selectedID = nextID }
        loadSelectedDraft()
        if automaticallyAdvance && nextID == nil { message = tr("Reached the last shot in this scope.") }
    }
    private func applyBatch() {
        guard model.editable, !batchTargets.isEmpty, batchTitle || batchNotes else { return }
        guard store.applyShotDescription(batchNotes ? notes : nil, title: batchTitle ? title : nil, to: batchTargets,
            expectedProjectID: model.projectID, expectedDocumentSessionID: model.documentSessionID) else { conflict(); return }
        let ids = Set(batchTargets.map(\.shotID)); model.refresh(); batchTargets = store.shotDescriptionTargets(ids)
        message = String(format: tr("Updated %d shots in one Undo step."), batchTargets.count)
    }
    private func applyComposed() {
        let targets = store.shotDescriptionTargets()
        guard model.editable, !targets.isEmpty else { return }
        guard store.applyShotDescription(notes, to: targets, expectedProjectID: model.projectID, expectedDocumentSessionID: model.documentSessionID) else { conflict(); return }
        model.refresh(); message = String(format: tr("Updated %d shots in one Undo step."), targets.count)
    }
    private func setReview(_ needed: Bool, targets: [ShotDescriptionEditTarget]) {
        guard store.setShotDescriptionReview(needed, shotIDs: Set(targets.map(\.shotID)), expectedProjectID: model.projectID,
            expectedDocumentSessionID: model.documentSessionID) else { conflict(); return }
        model.refresh(); refreshRows()
    }
    private func copyPrevious() {
        guard let target = editTarget else { return }
        // Copy into the local draft; Apply remains the single undoable change.
        let previous = model.project.scenes.first { $0.id == target.sceneID }?.shots
            .filter { $0.sourceID == target.sourceID && $0.startFrame < target.startFrame && !$0.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .max { $0.startFrame == $1.startFrame ? $0.id.uuidString < $1.id.uuidString : $0.startFrame < $1.startFrame }
        if let previous, !previous.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { notes = previous.notes }
        else { message = tr("No previous description for this camera.") }
    }
    private func conflict() { message = tr("A shot or project changed, or editing is locked. Reload the shot or selection before applying.") }
    private func favoriteBinding<T>(_ index: Int, _ path: WritableKeyPath<ShotDescriptionFavorite, T>) -> Binding<T> {
        let id = catalogDraft.favorites[index].id
        let fallback = catalogDraft.favorites[index][keyPath: path]
        return Binding(get: { catalogDraft.favorites.first { $0.id == id }?[keyPath: path] ?? fallback }, set: { value in
            guard let current = catalogDraft.favorites.firstIndex(where: { $0.id == id }) else { return }
            catalogDraft.favorites[current][keyPath: path] = value
        })
    }
    private func favoriteCameraBinding(favoriteID: UUID, cameraID: Int) -> Binding<Bool> {
        Binding(get: { catalogDraft.favorites.first { $0.id == favoriteID }?.cameraIDs.contains(cameraID) ?? false }, set: { enabled in
            guard let index = catalogDraft.favorites.firstIndex(where: { $0.id == favoriteID }) else { return }
            catalogDraft.favorites[index].cameraIDs.removeAll { $0 == cameraID }
            if enabled { catalogDraft.favorites[index].cameraIDs.append(cameraID) }
        })
    }
    private func addFavorite(text: String, camera: Int?) {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? tr("New favorite") : String(shotDescriptionMenuLabel(text).prefix(80))
        let favorite = ShotDescriptionFavorite(name: name, text: text, cameraIDs: camera.map { [$0] } ?? [], appliesToAllCameras: camera == nil)
        catalogDraft.favorites.append(favorite); favoriteID = favorite.id; mode = .favorites
    }
    private func removeFavorite() {
        guard let index = favoriteIndex else { return }
        catalogDraft.favorites.remove(at: index); favoriteID = catalogDraft.favorites.first?.id
    }
    private func moveFavorite(_ offset: Int) {
        guard let index = favoriteIndex, catalogDraft.favorites.indices.contains(index + offset) else { return }
        catalogDraft.favorites.swapAt(index, index + offset)
    }
    private func applySelectedFavorite() {
        guard let favoriteID, !catalogChanged else { return }
        let targets = store.shotDescriptionTargets()
        guard store.applyFavoriteDescription(favoriteID, to: targets, expectedProjectID: model.projectID, expectedDocumentSessionID: model.documentSessionID) else { conflict(); return }
        model.refresh(); message = String(format: tr("Updated %d shots in one Undo step."), targets.count)
    }
    private func reloadCatalog() {
        catalogOriginal = model.project.shotDescriptionWorkspace; catalogDraft = catalogOriginal
        if !catalogDraft.favorites.contains(where: { $0.id == favoriteID }) { favoriteID = catalogDraft.favorites.first?.id }
        message = ""
    }
    private func saveCatalog() {
        guard model.editable, !catalogConflicted else { conflict(); return }
        let current = store.project.shotDescriptionWorkspace
        guard current.favorites == catalogOriginal.favorites, current.composer == catalogOriginal.composer else {
            message = tr("Favorites or phrase banks changed. Reload before editing them again."); model.refresh(); return
        }
        var proposed = current; proposed.favorites = catalogDraft.favorites; proposed.composer = catalogDraft.composer
        do {
            try store.saveShotDescriptionWorkspace(proposed, expectedProjectID: model.projectID, expectedWorkspace: current,
                expectedDocumentSessionID: model.documentSessionID)
            model.refresh(); reloadCatalog(); message = tr("Favorites and phrase banks saved with the project.")
        } catch { message = tr(error.localizedDescription) }
    }
    private func rememberComposerPhrases() {
        func adding(_ value: String, to values: inout [String]) {
            let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty && !values.contains(text) { values.append(text) }
        }
        adding(subject, to: &catalogDraft.composer.subjects); adding(size, to: &catalogDraft.composer.sizes)
        adding(movement, to: &catalogDraft.composer.movements); adding(additionalNotes, to: &catalogDraft.composer.notes)
        message = tr("Phrases added to the draft. Save favorites and phrase banks to keep them in this project.")
    }
}

