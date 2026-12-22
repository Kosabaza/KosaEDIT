import SwiftUI
import KosaCore

struct ShotEditorView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let request: ShotEditorRequest
    @State private var draft: Shot
    @State private var placement: ShotPlacementMode
    @State private var startText = ""
    @State private var durationText: String
    @State private var untilNextCut = false
    @State private var keepAdding = false
    @State private var message = ""
    @State private var currentRequest: ShotEditorRequest
    init(request: ShotEditorRequest) {
        self.request = request
        _draft = State(initialValue: request.draft)
        _placement = State(initialValue: request.placement)
        _durationText = State(initialValue: String(request.draft.durationFrames))
        _currentRequest = State(initialValue: request)
    }
    private var scene: ShowScene? { store.project.scenes.first { $0.id == request.sceneID } }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(store.tr(request.original == nil ? "Add shot" : "Edit shot")).font(.title2)
                Spacer()
                Button(store.tr("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(store.tr(request.original == nil ? "Add shot" : "Save shot")) { save() }.keyboardShortcut(.defaultAction).disabled(!store.canEdit || store.project.id != request.projectID)
            }
            Text(scene?.name ?? store.tr("No scene")).font(.headline).foregroundStyle(Theme.muted)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 16) {
                        field("Camera") { Picker(store.tr("Camera"), selection: $draft.sourceID) { ForEach(store.project.sources) { Text("CAM \($0.id) · \($0.name)").tag($0.id) } }.labelsHidden() }
                        field("Output") {
                            HStack {
                                Picker(store.tr("Output"), selection: $draft.route.kind) { ForEach(RouteKind.allCases) { Text(store.tr($0.rawValue)).tag($0) } }.labelsHidden()
                                Stepper("\(draft.route.kind == .aux ? "AUX" : "M/E") \(draft.route.index + 1)", value: $draft.route.index, in: 0...(draft.route.kind == .aux ? 63 : 3))
                            }
                        }
                    }
                    HStack(alignment: .top, spacing: 16) {
                        field("Start") { TextField("HH:MM:SS:FF", text: $startText).monospaced().textFieldStyle(.roundedBorder) }
                        field("Duration · frames") {
                            TextField(store.tr("Frames"), text: $durationText).textFieldStyle(.roundedBorder).disabled(untilNextCut)
                            if let duration = ShotDurationInput.parse(durationText) {
                                Text(String(format: store.tr("%.2f seconds"), Double(duration) / store.project.frameRate.actual))
                                    .font(.system(size: 9)).foregroundStyle(Theme.muted)
                            }
                        }
                        field("Transition") {
                            Picker(store.tr("Transition"), selection: $draft.transition) { ForEach(TransitionKind.allCases) { Text($0.rawValue).tag($0) } }.labelsHidden().disabled(draft.route.kind != .program)
                        }
                    }
                    Toggle(store.tr("Until next cut or song end"), isOn: $untilNextCut)
                    Button(store.tr("Set duration to song end")) { setDurationToSongEnd() }
                    if !untilNextCut {
                        Text(store.tr("An exact duration can extend this song. Later songs stay in place; output conflicts and the end of the timecode day prevent the edit."))
                            .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    Picker(store.tr("Placement"), selection: $placement) { ForEach(ShotPlacementMode.allCases, id: \.self) { Text(store.tr($0.rawValue)).tag($0) } }
                    if placement == .replaceRange {
                        Label(store.tr("Overlapping shots on this output will be trimmed or split. Undo restores the whole change."), systemImage: "arrow.triangle.branch")
                            .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    }
                    if draft.transition != .cut && draft.route.kind == .program {
                        field("Transition frames") { TextField(store.tr("Frames"), value: $draft.transitionFrames, format: .number).textFieldStyle(.roundedBorder) }
                    }
                    if draft.route.kind == .program {
                        HStack {
                            field("Alternative camera") {
                                Picker(store.tr("Alternative camera"), selection: $draft.alternativeSourceID) {
                                    Text(store.tr("None")).tag(Optional<Int>.none)
                                    ForEach(store.project.sources.filter { $0.id != draft.sourceID }) { Text("CAM \($0.id) · \($0.name)").tag(Optional($0.id)) }
                                }.labelsHidden()
                            }
                            field("Ask before transition · seconds") { TextField("5", value: $draft.cameraChoiceLeadSeconds, format: .number).textFieldStyle(.roundedBorder) }
                        }
                    }
                    ShotTitleField(title: $draft.title, sourceID: draft.sourceID, inlineEditing: request.original != nil)
                    field("notes") {
                        ShotDescriptionField(notes: $draft.notes, sourceID: draft.sourceID, inlineEditing: request.original != nil)
                    }
                    HStack {
                        Toggle(store.tr("Enabled"), isOn: $draft.enabled)
                        Spacer()
                        Text(store.tr("Macro at shot start"))
                        Stepper(draft.macroIndex.map { $0 >= 0 && $0 < 100 ? String($0 + 1) : store.tr("Invalid macro") } ?? store.tr("None"), value: Binding(get: { min(99, max(-1, draft.macroIndex ?? -1)) }, set: { draft.macroIndex = $0 < 0 ? nil : $0 }), in: -1...99)
                    }
                    if request.original == nil { Toggle(store.tr("Keep adding consecutive shots"), isOn: $keepAdding) }
                }.padding(.trailing, 6).disabled(!store.canEdit)
            }
            if !message.isEmpty { Text(message).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            Text(store.tr("Double-click a shot to edit it. Double-click an empty track to add a shot at that position."))
                .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }.padding(22).frame(width: 720, height: 680).background(Theme.background)
            .onAppear { startText = store.tc(draft.startFrame) }
            .onChange(of: draft.route.kind) { _, kind in draft.route.index = 0; if kind != .program { draft.transition = .cut; draft.alternativeSourceID = nil } }
            .onChange(of: draft.sourceID) { _, value in if draft.alternativeSourceID == value { draft.alternativeSourceID = nil } }
    }
    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) { Text(store.tr(label)).foregroundStyle(Theme.muted); content() }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func save() {
        do {
            draft.startFrame = try Timecode.parse(startText, rate: store.project.frameRate)
            if untilNextCut { draft.durationFrames = 1 }
            else {
                guard let duration = ShotDurationInput.parse(durationText) else { message = store.tr("Enter a positive whole number of frames without separators."); return }
                draft.durationFrames = duration
            }
            let saved = try store.saveShotEditor(currentRequest, draft: draft, mode: placement, untilNextCut: untilNextCut)
            if keepAdding, request.original == nil, let scene, saved.endFrame < scene.startFrame + scene.durationFrames {
                draft = saved; draft.id = UUID(); draft.startFrame = saved.endFrame
                draft.durationFrames = min(saved.durationFrames, scene.startFrame + scene.durationFrames - draft.startFrame)
                startText = store.tc(draft.startFrame); durationText = String(draft.durationFrames)
                currentRequest = .init(projectID: request.projectID, sceneID: request.sceneID, original: nil, draft: draft, placement: placement)
                message = store.tr("Shot added. Choose the next camera and continue.")
            } else { dismiss() }
        } catch { message = store.tr(error.localizedDescription) }
    }
    private func setDurationToSongEnd() {
        guard let scene else { return }
        do {
            let start = try Timecode.parse(startText, rate: store.project.frameRate)
            guard scene.durationFrames > 0, scene.startFrame <= Int64.max - scene.durationFrames,
                  start >= scene.startFrame, start < scene.startFrame + scene.durationFrames else {
                message = store.tr("Use a start time inside the song and a positive duration."); return
            }
            durationText = String(scene.startFrame + scene.durationFrames - start)
            untilNextCut = false; message = ""
        } catch { message = store.tr(error.localizedDescription) }
    }
}
