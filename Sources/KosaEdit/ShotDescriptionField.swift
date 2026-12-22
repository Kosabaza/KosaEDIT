import SwiftUI
import KosaCore

private struct ShotDescriptionListsSheet: Identifiable {
    let id = UUID()
    let projectID: UUID
    let documentSessionID: UUID
    let lists: [ShotDescriptionList]
}

/// Menu labels are short, but selecting an entry always copies the full notes,
/// including all line breaks. Stored shots never depend on the catalog entry.
func shotDescriptionMenuLabel(_ text: String) -> String {
    let singleLine = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        .replacingOccurrences(of: "\n", with: " ↵ ")
    return singleLine.count > 100 ? String(singleLine.prefix(99)) + "…" : singleLine
}

struct ShotDescriptionField: View {
    @EnvironmentObject private var store: AppStore
    @Binding var notes: String
    let sourceID: Int
    var inlineEditing = false
    /// The popover supplies its existing native field so Enter/Escape still
    /// commit/cancel the whole shot draft rather than only this description.
    var manualEditor: AnyView?
    var accessibilityIdentifier = "shot-description"
    @State private var sheet: ShotDescriptionListsSheet?
    @State private var showSearch = false
    @State private var showComposer = false
    @State private var searchModel: ShotDescriptionPaletteModel?
    @State private var searchProjectID: UUID?
    @State private var searchSessionID: UUID?
    @State private var searchCameraID: Int?
    @State private var searchOriginalNotes: String?

    private var lists: [ShotDescriptionList] { ShotDescriptionCatalog.lists(for: sourceID, in: store.project.shotDescriptionLists) }
    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            if let manualEditor {
                manualEditor
            } else if inlineEditing {
                ShotQuickTextField(text: $notes, label: "notes", multiline: true)
                    .accessibilityIdentifier(accessibilityIdentifier)
            } else {
                TextEditor(text: $notes).frame(height: 90).scrollContentBackground(.hidden)
                    .padding(6).background(Theme.inset, in: RoundedRectangle(cornerRadius: 6))
                    .accessibilityLabel(store.tr("notes")).accessibilityIdentifier(accessibilityIdentifier)
            }
            VStack(spacing: 9) {
                Button {
                    searchProjectID = store.project.id; searchSessionID = store.documentSessionID; searchCameraID = sourceID
                    searchOriginalNotes = notes
                    searchModel = ShotDescriptionPaletteModel(project: store.project, cameraID: sourceID, currentText: notes)
                    showComposer = false; showSearch = true
                } label: { Image(systemName: "magnifyingglass") }
                    .buttonStyle(.borderless).help(store.tr("Search descriptions…"))
                    .accessibilityLabel(store.tr("Search descriptions…"))
                    .accessibilityIdentifier(accessibilityIdentifier + "-search")
                    .popover(isPresented: $showSearch) {
                        if let searchModel {
                            if showComposer {
                                ShotDescriptionDraftComposer(banks: store.project.shotDescriptionWorkspace.composer,
                                    currentText: searchModel.manualText, translate: store.tr,
                                    apply: { text in applyDraft(text) }, cancel: { showSearch = false }, back: { showComposer = false })
                            } else {
                                ShotDescriptionPaletteContent(model: searchModel, translate: store.tr, cameraID: sourceID,
                                    apply: { text in applyDraft(text) }, close: { showSearch = false }, workspace: { showComposer = true })
                            }
                        }
                    }
                Menu {
                    ForEach(store.project.shotDescriptionWorkspace.favorites.filter { $0.applies(to: sourceID) }) { favorite in
                        Button("★ " + favorite.name) { notes = favorite.text }.help(favorite.text)
                    }
                    let recents = store.project.shotDescriptionWorkspace.recents.filter { $0.cameraID == sourceID }
                    if !recents.isEmpty {
                        Menu(store.tr("Recent descriptions")) {
                            ForEach(recents) { recent in Button(shotDescriptionMenuLabel(recent.text)) { notes = recent.text }.help(recent.text) }
                        }
                    }
                    if lists.isEmpty { Text(store.tr("No shot description lists for this camera")) }
                    ForEach(lists) { list in
                        Menu(list.name) {
                            ForEach(Array(list.descriptions.enumerated()), id: \.offset) { _, value in
                                Button { notes = value } label: {
                                    HStack { Text(shotDescriptionMenuLabel(value)); if notes == value { Image(systemName: "checkmark") } }
                                }.help(value)
                            }
                        }
                    }
                    Divider()
                    Button(store.tr("Manage shot description lists…")) { openLists() }
                } label: { Image(systemName: "list.bullet") }
                    .menuStyle(.borderlessButton).fixedSize().help(store.tr("Choose a shot description"))
                    .accessibilityLabel(store.tr("Choose a shot description")).accessibilityIdentifier(accessibilityIdentifier + "-palette")
                Button { openLists() } label: { Image(systemName: "square.and.pencil") }
                    .buttonStyle(.borderless).help(store.tr("Manage shot description lists…"))
                    .accessibilityLabel(store.tr("Manage shot description lists…"))
                    .accessibilityIdentifier(accessibilityIdentifier + "-manage")
            }.padding(.top, 3)
        }.disabled(!store.canEdit)
            .sheet(item: $sheet) { snapshot in
                ShotDescriptionListsView(projectID: snapshot.projectID, documentSessionID: snapshot.documentSessionID, lists: snapshot.lists)
                    .environmentObject(store)
            }
            .onChange(of: store.documentSessionID) { _, _ in showSearch = false }
            .onChange(of: sourceID) { _, _ in showSearch = false }
            .onChange(of: store.canEdit) { _, allowed in if !allowed { showSearch = false } }
    }
    private func applyDraft(_ text: String) -> Bool {
        guard store.canEdit, store.project.id == searchProjectID, store.documentSessionID == searchSessionID,
              sourceID == searchCameraID, notes == searchOriginalNotes, text.utf8.count <= 65_536 else { return false }
        notes = text; showSearch = false; return true
    }
    private func openLists() {
        guard store.canEdit else { return }
        sheet = .init(projectID: store.project.id, documentSessionID: store.documentSessionID, lists: store.project.shotDescriptionLists)
    }
}
