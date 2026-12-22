import SwiftUI
import KosaCore

/// A palette editor owns a draft. Typing and reordering never modify the show.
private struct ShotNameListsDraft {
    let projectID: UUID
    let original: [ShotNameList]
    var lists: [ShotNameList]
    var selection: UUID?
    init(projectID: UUID, lists: [ShotNameList]) {
        self.projectID = projectID; original = lists; self.lists = lists; selection = lists.first?.id
    }
    var selectedIndex: Int? { lists.firstIndex { $0.id == selection } }
    mutating func add(name: String) {
        let list = ShotNameList(name: name)
        lists.append(list); selection = list.id
    }
    mutating func removeSelected() {
        guard let index = selectedIndex else { return }
        lists.remove(at: index)
        selection = lists.isEmpty ? nil : lists[min(index, lists.count - 1)].id
    }
    mutating func moveSelected(by offset: Int) {
        guard let index = selectedIndex, lists.indices.contains(index + offset) else { return }
        lists.swapAt(index, index + offset)
    }
    func titlesText(for id: UUID) -> String { lists.first { $0.id == id }?.titles.joined(separator: "\n") ?? "" }
    mutating func setTitlesText(_ text: String, for id: UUID) {
        guard let index = lists.firstIndex(where: { $0.id == id }) else { return }
        let newlines = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        lists[index].titles = newlines.components(separatedBy: .newlines)
    }
}

struct ShotNameListsView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ShotNameListsDraft
    @State private var message = ""
    init(projectID: UUID, lists: [ShotNameList]) {
        _draft = State(initialValue: .init(projectID: projectID, lists: lists))
    }
    private var stale: Bool { store.project.id != draft.projectID || store.project.shotNameLists != draft.original }
    private var editable: Bool { store.canEdit && !stale }
    private var titleCount: Int { draft.lists.reduce(0) { $0 + nonemptyTitles($1.titles).count } }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(store.tr("Shot name lists")).font(.title2)
                Spacer(minLength: 12)
                Button(store.tr("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(store.tr("Save lists")) { save() }.keyboardShortcut(.defaultAction).disabled(!editable)
            }
            Text(store.tr("Lists belong to this project. Changing or deleting a list keeps the titles already assigned to shots."))
                .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 16) {
                sidebar.frame(width: 210)
                Divider()
                ScrollView {
                    if let index = draft.selectedIndex { listEditor(index).padding(.trailing, 5) }
                    else {
                        Text(store.tr("Add a list, paste its shot names, and choose the cameras that can use it."))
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
            Text(String(format: store.tr("%d lists · %d titles"), draft.lists.count, titleCount)).font(.caption).foregroundStyle(Theme.muted)
        }.padding(22).frame(width: 720, height: 680).background(Theme.background)
    }
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button { draft.add(name: store.tr("New shot name list")); message = "" } label: { Label(store.tr("Add list"), systemImage: "plus") }
                    .disabled(!editable || draft.lists.count >= ShotNameCatalog.maximumLists)
                Spacer(minLength: 0)
                Button { draft.moveSelected(by: -1) } label: { Image(systemName: "arrow.up") }.help(store.tr("Move list up"))
                    .disabled(!editable || (draft.selectedIndex.map { $0 == 0 } ?? true))
                Button { draft.moveSelected(by: 1) } label: { Image(systemName: "arrow.down") }.help(store.tr("Move list down"))
                    .disabled(!editable || (draft.selectedIndex.map { $0 == draft.lists.count - 1 } ?? true))
            }
            ScrollView {
                LazyVStack(spacing: 5) {
                    ForEach(draft.lists) { list in
                        Button { draft.selection = list.id } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(list.name.isEmpty ? store.tr("Unnamed list") : list.name).fontWeight(.medium)
                                    .lineLimit(2).fixedSize(horizontal: false, vertical: true).help(list.name)
                                Text(String(format: store.tr("%d titles"), nonemptyTitles(list.titles).count))
                                    .font(.caption).foregroundStyle(Theme.muted)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
                                .background(draft.selection == list.id ? Theme.accent.opacity(0.22) : Theme.inset, in: RoundedRectangle(cornerRadius: 6))
                        }.buttonStyle(.plain).help(list.name).accessibilityAddTraits(draft.selection == list.id ? .isSelected : [])
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            Button(role: .destructive) { draft.removeSelected(); message = "" } label: { Label(store.tr("Delete list"), systemImage: "trash") }
                .disabled(!editable || draft.selectedIndex == nil)
        }.font(.system(size: 11))
    }
    private func listEditor(_ index: Int) -> some View {
        let id = draft.lists[index].id
        return VStack(alignment: .leading, spacing: 12) {
            field("List name") { TextField(store.tr("List name"), text: listBinding(id, \.name, fallback: "")).textFieldStyle(.roundedBorder) }
            field("Shot names · one per line") {
                TextEditor(text: Binding(get: { draft.titlesText(for: id) }, set: { draft.setTitlesText($0, for: id) }))
                    .font(.system(size: 12)).frame(height: 220).scrollContentBackground(.hidden)
                    .padding(6).background(Theme.inset, in: RoundedRectangle(cornerRadius: 6))
                Text(store.tr("Paste multiple lines. Blank lines and repeated names are removed when saving."))
                    .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            Toggle(store.tr("Available for all cameras"), isOn: listBinding(id, \.appliesToAllCameras, fallback: true))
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
                    }
                }
                if draft.lists[index].cameraIDs.isEmpty {
                    Text(store.tr("An unassigned list remains saved but is hidden from camera title menus."))
                        .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
        }.font(.system(size: 12)).frame(maxWidth: .infinity, alignment: .leading).disabled(!editable)
    }
    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) { Text(store.tr(label)).foregroundStyle(Theme.muted); content() }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func listBinding<T>(_ id: UUID, _ keyPath: WritableKeyPath<ShotNameList, T>, fallback: T) -> Binding<T> {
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
    private func nonemptyTitles(_ values: [String]) -> [String] { values.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }
    private func save() {
        do {
            try store.saveShotNameLists(draft.lists, expectedProjectID: draft.projectID, expectedLists: draft.original)
            dismiss()
        } catch { message = store.tr(error.localizedDescription) }
    }
}
