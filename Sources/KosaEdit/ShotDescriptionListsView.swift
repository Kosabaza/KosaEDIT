import SwiftUI
import KosaCore

/// A description is one complete, possibly multiline entry. Editing the local
/// draft never modifies shot notes or the project until the single Save action.
struct ShotDescriptionListsDraft {
    let projectID: UUID
    let documentSessionID: UUID
    let original: [ShotDescriptionList]
    var lists: [ShotDescriptionList]
    var selection: UUID?
    var descriptionSelection: Int?

    init(projectID: UUID, documentSessionID: UUID, lists: [ShotDescriptionList]) {
        self.projectID = projectID; self.documentSessionID = documentSessionID
        original = lists; self.lists = lists; selection = lists.first?.id
        descriptionSelection = lists.first?.descriptions.isEmpty == false ? 0 : nil
    }
    var selectedIndex: Int? { lists.firstIndex { $0.id == selection } }
    var selectedDescriptionIndex: Int? {
        guard let index = selectedIndex, let descriptionSelection,
              lists[index].descriptions.indices.contains(descriptionSelection) else { return nil }
        return descriptionSelection
    }
    mutating func selectList(_ id: UUID) {
        selection = id
        descriptionSelection = lists.first { $0.id == id }?.descriptions.isEmpty == false ? 0 : nil
    }
    mutating func add(name: String) {
        let list = ShotDescriptionList(name: name)
        lists.append(list); selection = list.id; descriptionSelection = nil
    }
    mutating func duplicateSelected(name: String) {
        guard let index = selectedIndex else { return }
        var list = lists[index]; list.id = UUID(); list.name = name
        lists.insert(list, at: index + 1); selection = list.id
    }
    mutating func removeSelected() {
        guard let index = selectedIndex else { return }
        lists.remove(at: index)
        if lists.isEmpty { selection = nil; descriptionSelection = nil }
        else { selectList(lists[min(index, lists.count - 1)].id) }
    }
    mutating func moveSelected(by offset: Int) {
        guard let index = selectedIndex, lists.indices.contains(index + offset) else { return }
        lists.swapAt(index, index + offset)
    }
    mutating func addDescription() {
        guard let index = selectedIndex else { return }
        lists[index].descriptions.append("")
        descriptionSelection = lists[index].descriptions.count - 1
    }
    mutating func removeDescription() {
        guard let index = selectedIndex, let entry = selectedDescriptionIndex else { return }
        lists[index].descriptions.remove(at: entry)
        descriptionSelection = lists[index].descriptions.isEmpty ? nil : min(entry, lists[index].descriptions.count - 1)
    }
    mutating func moveDescription(by offset: Int) {
        guard let index = selectedIndex, let entry = selectedDescriptionIndex,
              lists[index].descriptions.indices.contains(entry + offset) else { return }
        lists[index].descriptions.swapAt(entry, entry + offset); descriptionSelection = entry + offset
    }
    func description(for listID: UUID, at index: Int) -> String {
        guard let list = lists.first(where: { $0.id == listID }), list.descriptions.indices.contains(index) else { return "" }
        return list.descriptions[index]
    }
    mutating func setDescription(_ text: String, for listID: UUID, at index: Int) {
        guard let list = lists.firstIndex(where: { $0.id == listID }), lists[list].descriptions.indices.contains(index) else { return }
        lists[list].descriptions[index] = text
    }
}

struct ShotDescriptionListsView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ShotDescriptionListsDraft
    @State private var message = ""

    init(projectID: UUID, documentSessionID: UUID, lists: [ShotDescriptionList]) {
        _draft = State(initialValue: .init(projectID: projectID, documentSessionID: documentSessionID, lists: lists))
    }
    private var stale: Bool {
        store.project.id != draft.projectID || store.documentSessionID != draft.documentSessionID || store.project.shotDescriptionLists != draft.original
    }
    private var editable: Bool { store.canEdit && !stale }
    private var descriptionCount: Int {
        draft.lists.reduce(0) { total, list in total + list.descriptions.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(store.tr("Shot description lists")).font(.title2)
                Spacer(minLength: 12)
                Button(store.tr("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(store.tr("Save lists")) { save() }.keyboardShortcut(.defaultAction).disabled(!editable)
                    .accessibilityIdentifier("shot-description-lists-save")
            }
            Text(store.tr("Description lists belong to this project. Changing or deleting a list keeps the descriptions already assigned to shots."))
                .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 16) {
                sidebar.frame(width: 210)
                Divider()
                ScrollView {
                    if let index = draft.selectedIndex { listEditor(index).padding(.trailing, 5) }
                    else {
                        Text(store.tr("Add a list, create its shot descriptions, and choose the cameras that can use it."))
                            .foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            if stale {
                Text(store.tr("Lists or project changed while this window was open. Close it and open the lists again."))
                    .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            } else if !store.canEdit {
                Text(store.tr("Editing is locked. Disarm automation or allow live editing in Settings to save these lists."))
                    .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            if !message.isEmpty { Text(message).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            Text(String(format: store.tr("%d lists · %d descriptions"), draft.lists.count, descriptionCount))
                .font(.caption).foregroundStyle(Theme.muted)
        }.padding(22).frame(width: 820, height: 720).background(Theme.background)
    }
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button { draft.add(name: store.tr("New shot description list")); message = "" } label: {
                    Label(store.tr("Add list"), systemImage: "plus")
                }.disabled(!editable || draft.lists.count >= ShotDescriptionCatalog.maximumLists)
                    .accessibilityIdentifier("shot-description-list-add")
                Spacer(minLength: 0)
                Button { draft.moveSelected(by: -1) } label: { Image(systemName: "arrow.up") }
                    .help(store.tr("Move list up")).disabled(!editable || (draft.selectedIndex.map { $0 == 0 } ?? true))
                Button { draft.moveSelected(by: 1) } label: { Image(systemName: "arrow.down") }
                    .help(store.tr("Move list down")).disabled(!editable || (draft.selectedIndex.map { $0 == draft.lists.count - 1 } ?? true))
            }
            ScrollView {
                LazyVStack(spacing: 5) {
                    ForEach(draft.lists) { list in
                        Button { draft.selectList(list.id) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(list.name.isEmpty ? store.tr("Unnamed list") : list.name).fontWeight(.medium)
                                    .lineLimit(2).fixedSize(horizontal: false, vertical: true).help(list.name)
                                Text(String(format: store.tr("%d descriptions"), list.descriptions.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count))
                                    .font(.caption).foregroundStyle(Theme.muted)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
                                .background(draft.selection == list.id ? Theme.accent.opacity(0.22) : Theme.inset, in: RoundedRectangle(cornerRadius: 6))
                        }.buttonStyle(.plain).accessibilityAddTraits(draft.selection == list.id ? .isSelected : [])
                            .accessibilityIdentifier("shot-description-list-\(list.id)")
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            Button {
                guard let index = draft.selectedIndex else { return }
                draft.duplicateSelected(name: draft.lists[index].name + " · " + store.tr("Copy")); message = ""
            } label: { Label(store.tr("Duplicate list"), systemImage: "doc.on.doc") }
                .disabled(!editable || draft.selectedIndex == nil || draft.lists.count >= ShotDescriptionCatalog.maximumLists)
            Button(role: .destructive) { draft.removeSelected(); message = "" } label: { Label(store.tr("Delete list"), systemImage: "trash") }
                .disabled(!editable || draft.selectedIndex == nil).accessibilityIdentifier("shot-description-list-delete")
        }.font(.system(size: 11))
    }
    private func listEditor(_ index: Int) -> some View {
        let id = draft.lists[index].id
        return VStack(alignment: .leading, spacing: 12) {
            field("List name") {
                TextField(store.tr("List name"), text: listBinding(id, \.name, fallback: "")).textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("shot-description-list-name")
            }
            field("Shot descriptions") {
                descriptionEntries(listID: id, index: index)
                Text(store.tr("Each entry is one complete description. Use Add description for another entry; line breaks stay inside the selected description."))
                    .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                if let entry = draft.selectedDescriptionIndex {
                    TextEditor(text: Binding(get: { draft.description(for: id, at: entry) }, set: { draft.setDescription($0, for: id, at: entry) }))
                        .font(.system(size: 12)).frame(height: 130).scrollContentBackground(.hidden)
                        .padding(6).background(Theme.inset, in: RoundedRectangle(cornerRadius: 6))
                        .accessibilityLabel(store.tr("Shot description")).accessibilityIdentifier("shot-description-entry-editor")
                    Text(String(format: store.tr("%d / %d characters"), draft.description(for: id, at: entry).count, ShotDescriptionCatalog.maximumDescriptionLength))
                        .font(.caption).foregroundStyle(draft.description(for: id, at: entry).count > ShotDescriptionCatalog.maximumDescriptionLength ? .orange : Theme.muted)
                }
                Text(store.tr("Blank descriptions and repeated entries are removed when saving."))
                    .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            Toggle(store.tr("Available for all cameras"), isOn: listBinding(id, \.appliesToAllCameras, fallback: true))
                .accessibilityIdentifier("shot-description-all-cameras")
            if draft.lists[index].appliesToAllCameras {
                Text(store.tr("This list is available for every camera, including cameras added later."))
                    .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(store.tr("Assigned cameras")).foregroundStyle(Theme.muted)
                LazyVGrid(columns: [.init(.adaptive(minimum: 155), alignment: .leading)], alignment: .leading, spacing: 10) {
                    ForEach(store.project.sources) { source in
                        Toggle(isOn: cameraBinding(id, cameraID: source.id)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("CAM \(source.id)").fontWeight(.semibold)
                                Text(source.name).font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                            }
                        }.toggleStyle(.checkbox).frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("shot-description-camera-\(source.id)")
                    }
                }
                if draft.lists[index].cameraIDs.isEmpty {
                    Text(store.tr("An unassigned list remains saved but is hidden from camera description menus."))
                        .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
        }.font(.system(size: 12)).frame(maxWidth: .infinity, alignment: .leading).disabled(!editable)
    }
    private func descriptionEntries(listID: UUID, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(draft.lists[index].descriptions.enumerated()), id: \.offset) { entry, value in
                        Button { draft.descriptionSelection = entry } label: {
                            HStack(alignment: .top, spacing: 7) {
                                Text("\(entry + 1).").foregroundStyle(Theme.muted).monospacedDigit()
                                Text(value.isEmpty ? store.tr("Empty description") : shotDescriptionMenuLabel(value))
                                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(7)
                                .background(draft.descriptionSelection == entry ? Theme.accent.opacity(0.22) : Theme.inset, in: RoundedRectangle(cornerRadius: 5))
                        }.buttonStyle(.plain).help(value).accessibilityIdentifier("shot-description-entry-\(entry)")
                    }
                }
            }.frame(height: 120)
            HStack(spacing: 9) {
                Button { draft.addDescription() } label: { Label(store.tr("Add description"), systemImage: "plus") }
                    .disabled(draft.lists[index].descriptions.count >= ShotDescriptionCatalog.maximumDescriptionsPerList)
                    .accessibilityIdentifier("shot-description-entry-add")
                Spacer(minLength: 0)
                Button { draft.moveDescription(by: -1) } label: { Image(systemName: "arrow.up") }
                    .help(store.tr("Move description up")).disabled(draft.selectedDescriptionIndex.map { $0 == 0 } ?? true)
                Button { draft.moveDescription(by: 1) } label: { Image(systemName: "arrow.down") }
                    .help(store.tr("Move description down")).disabled(draft.selectedDescriptionIndex.map { $0 == draft.lists[index].descriptions.count - 1 } ?? true)
                Button(role: .destructive) { draft.removeDescription() } label: { Image(systemName: "trash") }
                    .help(store.tr("Delete description")).disabled(draft.selectedDescriptionIndex == nil)
                    .accessibilityIdentifier("shot-description-entry-delete")
            }
        }
    }
    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) { Text(store.tr(label)).foregroundStyle(Theme.muted); content() }
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func listBinding<T>(_ id: UUID, _ keyPath: WritableKeyPath<ShotDescriptionList, T>, fallback: T) -> Binding<T> {
        Binding(get: { draft.lists.first { $0.id == id }?[keyPath: keyPath] ?? fallback }, set: { value in
            if let index = draft.lists.firstIndex(where: { $0.id == id }) { draft.lists[index][keyPath: keyPath] = value }
        })
    }
    private func cameraBinding(_ id: UUID, cameraID: Int) -> Binding<Bool> {
        Binding(get: { draft.lists.first { $0.id == id }?.cameraIDs.contains(cameraID) ?? false }, set: { selected in
            guard let index = draft.lists.firstIndex(where: { $0.id == id }) else { return }
            if selected { if !draft.lists[index].cameraIDs.contains(cameraID) { draft.lists[index].cameraIDs.append(cameraID) } }
            else { draft.lists[index].cameraIDs.removeAll { $0 == cameraID } }
        })
    }
    private func save() {
        do {
            try store.saveShotDescriptionLists(draft.lists, expectedProjectID: draft.projectID, expectedLists: draft.original,
                                              expectedDocumentSessionID: draft.documentSessionID)
            dismiss()
        } catch { message = store.tr(error.localizedDescription) }
    }
}
