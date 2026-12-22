import SwiftUI
import KosaCore

/// A form may be taller than its dock. Only the form scrolls; dock resizing never
/// reserves a second fixed-height log or preview inside the same panel.
struct InspectorView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let shot = store.selectedShot { shotForm(shot) }
                else if let source = store.selectedSource { sourceForm(source) }
                else { Text(store.tr("Select a shot or camera to edit its properties.")).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true) }
                if let macros = store.snapshot?.macros.filter({ $0.valid }), !macros.isEmpty {
                    Divider()
                    Text(store.tr("ATEM MACROS")).font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.muted)
                    ForEach(macros.prefix(12)) { macro in
                        Button { store.runMacro(macro.index) } label: {
                            Text("\(macro.index + 1) · \(macro.name)").fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                        }.font(.system(size: 10))
                    }
                }
                if !store.validation.isEmpty {
                    Divider()
                    Text(store.tr("PROJECT CHECK")).font(.system(size: 9, weight: .bold)).foregroundStyle(.orange)
                    ForEach(Array(store.validation.prefix(8).enumerated()), id: \.offset) { _, issue in
                        Text(issue.message).font(.system(size: 10)).foregroundStyle(issue.severity == .error ? Theme.red : .orange).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
        }.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity).background(Theme.panel).buttonStyle(DockPanelActionStyle())
    }
    private func shotBinding<T>(_ shot: Shot, _ keyPath: WritableKeyPath<Shot, T>) -> Binding<T> {
        Binding(get: { store.selectedShot?[keyPath: keyPath] ?? shot[keyPath: keyPath] }, set: { value in var changed = store.selectedShot ?? shot; changed[keyPath: keyPath] = value; store.updateShot(changed) })
    }
    private func titleBinding(_ shot: Shot) -> Binding<String> {
        let projectID = store.project.id
        let sceneID = store.ownerSceneID(forShotID: shot.id)
        return Binding(get: { store.selectedShot.flatMap { $0.id == shot.id ? $0.title : nil } ?? shot.title }, set: { value in
            guard let sceneID, store.project.id == projectID, let current = store.selectedShot,
                  current.id == shot.id, current.sourceID == shot.sourceID else { return }
            store.updateShotTitle(value, shotID: shot.id, sceneID: sceneID, projectID: projectID, expectedSourceID: shot.sourceID)
        })
    }
    private func notesBinding(_ shot: Shot) -> Binding<String> {
        let projectID = store.project.id
        let documentSessionID = store.documentSessionID
        let sceneID = store.ownerSceneID(forShotID: shot.id)
        return Binding(get: { store.selectedShot.flatMap { $0.id == shot.id ? $0.notes : nil } ?? shot.notes }, set: { value in
            guard let sceneID, store.project.id == projectID, store.documentSessionID == documentSessionID,
                  let current = store.selectedShot, current.id == shot.id, current.sourceID == shot.sourceID else { return }
            store.updateShotNotes(value, shotID: shot.id, sceneID: sceneID, projectID: projectID,
                                  expectedNotes: shot.notes, expectedSourceID: shot.sourceID,
                                  expectedDocumentSessionID: documentSessionID)
        })
    }
    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(store.tr(label)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            content().frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func shotForm(_ shot: Shot) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(store.tr("SHOT")).font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.muted)
            field("Camera") {
                Picker(store.tr("Camera"), selection: shotBinding(shot, \.sourceID)) {
                    ForEach(store.project.sources) { source in Text("\(source.id) · \(source.name)").tag(source.id) }
                }.labelsHidden()
                if let source = store.source(shot.sourceID) { Text(source.name).font(.system(size: 9)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true) }
            }
            if shot.route.kind == .program {
                field("Alternative camera") {
                    Picker(store.tr("Alternative camera"), selection: shotBinding(shot, \.alternativeSourceID)) {
                        Text(store.tr("None")).tag(Optional<Int>.none)
                        ForEach(store.project.sources.filter { $0.id != shot.sourceID }) { source in
                            Text("CAM \(source.id) · \(source.name)").tag(Optional(source.id))
                        }
                    }.labelsHidden()
                    if let id = shot.alternativeSourceID, let source = store.source(id) {
                        Text(source.name).font(.system(size: 9)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                        field("Ask before transition · seconds") {
                            TextField(store.tr("Seconds"), value: Binding(get: { store.selectedShot?.cameraChoiceLeadSeconds ?? shot.cameraChoiceLeadSeconds }, set: { value in
                                var changed = store.selectedShot ?? shot
                                changed.cameraChoiceLeadSeconds = value.isFinite ? min(120, max(0, value)) : 5
                                store.updateShot(changed)
                            }), format: .number)
                        }
                        Text(store.tr("Choose the planned or alternative camera before the take. No answer keeps the planned camera.")).font(.system(size: 9)).foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            TimecodeField(label: "Start", frame: shotBinding(shot, \.startFrame), rate: store.project.frameRate)
            if let ownerID = store.ownerSceneID(forShotID: shot.id) {
                ShotDurationField(shot: shot, sceneID: ownerID, projectID: store.project.id)
                    .id("\(store.project.id)-\(shot.id)")
            }
            field("Transition") {
                Picker(store.tr("Transition"), selection: shotBinding(shot, \.transition)) {
                    ForEach(TransitionKind.allCases) { Text(store.tr($0.rawValue)).tag($0) }
                }.labelsHidden()
            }
            if shot.transition != .cut { field("Transition frames") { TextField(store.tr("Frames"), value: shotBinding(shot, \.transitionFrames), format: .number) } }
            field("Output") {
                Picker(store.tr("Output"), selection: Binding(get: { shot.route.kind }, set: { value in var updated = store.selectedShot ?? shot; updated.route.kind = value; updated.route.index = 0; store.updateShot(updated) })) {
                    ForEach(RouteKind.allCases) { Text(store.tr($0.rawValue)).tag($0) }
                }.labelsHidden()
            }
            Stepper("\(shot.route.kind == .aux ? "AUX" : "M/E") \(shot.route.index + 1)", value: Binding(get: { shot.route.index }, set: { value in var updated = store.selectedShot ?? shot; updated.route.index = value; store.updateShot(updated) }), in: 0...(shot.route.kind == .aux ? 63 : 3))
            ShotTitleField(title: titleBinding(shot), sourceID: shot.sourceID, inlineEditing: true).id("title-\(store.project.id)-\(shot.id)")
            field("notes") {
                ShotDescriptionField(notes: notesBinding(shot), sourceID: shot.sourceID, inlineEditing: true)
                    .id("notes-\(store.project.id)-\(store.documentSessionID)-\(shot.id)-\(shot.sourceID)")
            }
            Toggle(store.tr("Enabled"), isOn: shotBinding(shot, \.enabled))
            if let macros = store.snapshot?.macros.filter({ $0.valid }), !macros.isEmpty {
                field("Macro at shot start") {
                    Picker(store.tr("Macro at shot start"), selection: shotBinding(shot, \.macroIndex)) {
                        Text(store.tr("None")).tag(Optional<Int>.none)
                        ForEach(macros) { macro in Text("\(macro.index + 1) · \(macro.name)").tag(Optional(macro.index)) }
                    }.labelsHidden()
                }
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    Text(shot.macroIndex.map { $0 >= 0 && $0 < Int.max ? String(format: store.tr("Macro %d at start"), $0 + 1) : store.tr("Invalid macro") } ?? store.tr("No macro at start")).fixedSize(horizontal: false, vertical: true)
                    Stepper(store.tr("Macro at shot start"), value: Binding(get: { shot.macroIndex ?? -1 }, set: { value in var updated = store.selectedShot ?? shot; updated.macroIndex = value < 0 ? nil : value; store.updateShot(updated) }), in: -1...99).labelsHidden()
                }
            }
            HStack { Button(store.tr("Duplicate")) { store.duplicateShot() }; Button(role: .destructive) { store.deleteShot() } label: { Image(systemName: "trash") } }
        }.font(.system(size: 11)).disabled(!store.canEdit)
    }
    private func sourceForm(_ source: CameraSource) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(format: store.tr("CAMERA %lld"), source.id)).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color(hex: source.colorHex))
            field("Camera name") { SourceNameLabel(sourceID: source.id) }
            TextField(store.tr("Operator name"), text: sourceBinding(source, \.operatorName))
            if let inputs = store.snapshot?.inputs, store.snapshot?.model != "Rehearsal outputs" {
                field("ATEM input") {
                    Picker(store.tr("ATEM input"), selection: sourceBinding(source, \.inputID)) { ForEach(inputs) { Text("\($0.id) · \($0.name)").tag($0.id) } }.labelsHidden()
                    if let input = inputs.first(where: { $0.id == source.inputID }) { Text(input.name).font(.system(size: 9)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true) }
                }
            } else { field("ATEM input ID") { TextField(store.tr("ID"), value: sourceBinding(source, \.inputID), format: .number) } }
            TextField(store.tr("Color · #RRGGBB"), text: sourceBinding(source, \.colorHex))
            Button { store.manualCamera(source) } label: { Text(store.tr("Manual CUT to Program")).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }
            Button { store.selectedSourceID = source.id; store.addShot() } label: { Text(store.tr("Add shot at playhead")).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }.disabled(!store.canEdit)
            Button(store.tr("Delete camera…"), role: .destructive) { store.requestDeleteSource(source.id) }.disabled(!store.canEdit)
        }.font(.system(size: 11))
    }
    private func sourceBinding<T>(_ source: CameraSource, _ keyPath: WritableKeyPath<CameraSource, T>) -> Binding<T> {
        Binding(get: { store.source(source.id)?[keyPath: keyPath] ?? source[keyPath: keyPath] }, set: { value in store.mutate { p in if let i = p.sources.firstIndex(where: { $0.id == source.id }) { p.sources[i][keyPath: keyPath] = value } } })
    }
}

/// Keep partial keyboard input out of the project. A complete duration is
/// committed once, after Enter or focus leaves this field.
struct ShotDurationField: View {
    @EnvironmentObject private var store: AppStore
    let shot: Shot
    let sceneID: UUID
    let projectID: UUID
    @State private var text: String
    @State private var baseline: Shot
    @State private var message = ""
    @FocusState private var focused: Bool
    init(shot: Shot, sceneID: UUID, projectID: UUID) {
        self.shot = shot; self.sceneID = sceneID; self.projectID = projectID
        _text = State(initialValue: String(shot.durationFrames)); _baseline = State(initialValue: shot)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(store.tr("Duration · frames")).foregroundStyle(Theme.muted)
            TextField(store.tr("Frames"), text: $text).focused($focused).onSubmit { commit() }
                .onChange(of: focused) { _, value in if !value { commit() } }
            if let value = ShotDurationInput.parse(text) {
                Text(String(format: store.tr("%.2f seconds"), Double(value) / store.project.frameRate.actual))
                    .font(.system(size: 9)).foregroundStyle(Theme.muted)
            }
            Text(store.tr("Enter or leave this field to apply. A longer shot can extend this song."))
                .font(.system(size: 9)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            if !message.isEmpty { Text(message).font(.system(size: 10)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
        }.frame(maxWidth: .infinity, alignment: .leading)
            .onChange(of: shot) { _, current in
                if !focused { text = String(current.durationFrames); baseline = current; message = "" }
            }
    }
    private func commit() {
        // Switching projects or selections may destroy a focused field; never
        // commit its pending text into whichever shot replaced it.
        guard store.project.id == projectID, store.selectedShotID == shot.id else { return }
        guard let duration = ShotDurationInput.parse(text) else {
            message = store.tr("Enter a positive whole number of frames without separators."); return
        }
        guard duration != baseline.durationFrames else { text = String(duration); message = ""; return }
        do {
            let saved = try store.saveShotDuration(duration, shotID: shot.id, sceneID: sceneID, projectID: projectID, expectedShot: baseline)
            baseline = saved; text = String(saved.durationFrames); message = ""
        } catch { message = store.tr(error.localizedDescription) }
    }
}
