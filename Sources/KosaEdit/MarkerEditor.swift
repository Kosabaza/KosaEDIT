import SwiftUI
import KosaCore

extension AppStore {
    func editMarker(_ id: UUID? = nil, sceneID: UUID? = nil) {
        editingMarkerSceneID = sceneID ?? self.sceneID
        editingMarkerID = id
        showMarkerEditor = true
    }
    func saveMarker(_ marker: TimelineMarker, sceneID: UUID) -> Bool {
        guard canEdit, let scene = project.scenes.first(where: { $0.id == sceneID }),
              scene.markers.contains(where: { $0.id == marker.id }),
              !marker.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              marker.frame >= scene.startFrame, marker.frame < scene.startFrame + scene.durationFrames else { return false }
        mutate { project in
            guard let i = project.scenes.firstIndex(where: { $0.id == sceneID }), let j = project.scenes[i].markers.firstIndex(where: { $0.id == marker.id }) else { return }
            project.scenes[i].markers[j] = marker
        }
        return true
    }
    func deleteMarker(_ id: UUID, sceneID: UUID) {
        mutate { p in guard let i = p.scenes.firstIndex(where: { $0.id == sceneID }) else { return }; p.scenes[i].markers.removeAll { $0.id == id } }
    }
    func cameraRoutesUsed(_ sourceID: Int) -> [String] {
        guard let input = source(sourceID)?.inputID, let snapshot, snapshot.connected else { return [] }
        return snapshot.program.enumerated().filter { $0.element == input }.map { "PROGRAM · M/E \($0.offset + 1)" }
            + snapshot.preview.enumerated().filter { $0.element == input }.map { "PREVIEW · M/E \($0.offset + 1)" }
            + snapshot.aux.enumerated().filter { $0.element == input }.map { "AUX \($0.offset + 1)" }
    }
    func markerNavigation(forward: Bool) {
        guard let scene else { return }
        let markers = scene.markers.sorted { $0.frame < $1.frame }
        if let marker = forward ? markers.first(where: { $0.frame > frame }) : markers.last(where: { $0.frame < frame }) { seek(marker.frame) }
    }
}

struct MarkerEditorView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var timecode = ""
    @State private var message = ""
    private var scene: ShowScene? { store.project.scenes.first { $0.id == store.editingMarkerSceneID } }
    private var selected: TimelineMarker? { scene?.markers.first { $0.id == store.editingMarkerID } }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack { Text(store.tr("Marker editor")).font(.title2); Spacer(); Button(store.tr("Done")) { dismiss() }.keyboardShortcut(.cancelAction) }
            Picker(store.tr("Song"), selection: $store.editingMarkerSceneID) { ForEach(store.project.scenes) { Text($0.name).tag(Optional($0.id)) } }
                .onChange(of: store.editingMarkerSceneID) { _, _ in store.editingMarkerID = nil; message = "" }
            Table((scene?.markers ?? []).sorted { $0.frame < $1.frame }, selection: $store.editingMarkerID) {
                TableColumn(store.tr("Timecode")) { marker in Text(store.tc(marker.frame)).monospaced() }.width(120)
                TableColumn(store.tr("Title"), value: \.title)
            }.frame(minHeight: 160)
            if selected != nil {
                TextField(store.tr("Marker title"), text: $title)
                HStack { TextField("HH:MM:SS:FF", text: $timecode).font(.system(.body, design: .monospaced)).frame(width: 160); if let scene { Text("\(store.tc(scene.startFrame)) … \(store.tc(scene.startFrame + scene.durationFrames - 1))").foregroundStyle(Theme.muted) } }
                HStack {
                    Button(store.tr("Save marker")) { save() }.disabled(!store.canEdit)
                    Button(store.tr("Go to marker")) { if let selected { store.selectScene(scene!.id); store.seek(selected.frame) } }
                    Spacer()
                    Button(store.tr("Delete marker"), role: .destructive) { if let selected, let scene { store.deleteMarker(selected.id, sceneID: scene.id); store.editingMarkerID = nil } }.disabled(!store.canEdit)
                }
            }
            HStack {
                Button(store.tr("Add marker at playhead")) {
                    guard let scene else { return }
                    let marker = TimelineMarker(frame: max(scene.startFrame, min(scene.startFrame + scene.durationFrames - 1, store.frame)), title: "Marker \(scene.markers.count + 1)")
                    store.mutate { p in guard let i = p.scenes.firstIndex(where: { $0.id == scene.id }) else { return }; p.scenes[i].markers.append(marker) }
                    store.editingMarkerID = marker.id
                }.disabled(!store.canEdit || scene == nil)
                Text(store.tr("Saved markers are visible in operator views.")).foregroundStyle(Theme.muted)
            }
            if !message.isEmpty { Text(message).foregroundStyle(.orange) }
        }.padding(24).frame(width: 650, height: 530).background(Theme.background)
            .onAppear { refresh() }.onChange(of: selected) { _, _ in refresh() }
    }
    private func refresh() { title = selected?.title ?? ""; timecode = selected.map { store.tc($0.frame) } ?? ""; message = "" }
    private func save() {
        guard var marker = selected, let scene, let frame = try? Timecode.parse(timecode, rate: store.project.frameRate) else { message = store.tr("Enter a valid project timecode."); return }
        marker.title = title.trimmingCharacters(in: .whitespacesAndNewlines); marker.frame = frame
        if store.saveMarker(marker, sceneID: scene.id) { message = store.tr("Marker saved") } else { message = store.tr("Use a title and a timecode inside the song. Editing must be enabled.") }
    }
}
