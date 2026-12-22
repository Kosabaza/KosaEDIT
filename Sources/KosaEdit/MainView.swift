import SwiftUI
import AVKit
import KosaCore

enum Theme {
    static let background = Color(hex: "#10141C")
    static let panel = Color(hex: "#151B25")
    static let inset = Color(hex: "#0C1017")
    static let border = Color(hex: "#283242")
    static let muted = Color(hex: "#8796AC")
    static let accent = Color(hex: "#8BAAFE")
    static let green = Color(hex: "#61D9B0")
    static let red = Color(hex: "#FF6A82")
}
extension Color {
    init(hex: String) { let value = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x4CA8F5; self.init(red: Double((value >> 16) & 255)/255, green: Double((value >> 8) & 255)/255, blue: Double(value & 255)/255) }
}
struct Pill: View {
    @EnvironmentObject var store: AppStore
    var text: String; var color: Color = Theme.muted
    var body: some View { HStack(spacing: 6) { Circle().fill(color).frame(width: 6, height: 6); Text(store.tr(text)).font(.system(size: 10, weight: .semibold)).lineLimit(1) }.padding(.horizontal, 9).padding(.vertical, 6).background(color.opacity(0.1), in: Capsule()) }
}
struct MainView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.openWindow) var openWindow
    @AppStorage("workspace.timelineFocus") private var timelineFocus = false
    @ObservedObject var workspace: WorkspaceLayoutStore
    var body: some View {
        VStack(spacing: 0) {
            if !timelineFocus {
            header
            Divider().overlay(Theme.border)
            }
            if store.projectDocumentBannerVisible { ProjectDocumentStatusView() }
            WorkspaceView(workspace: workspace) {
                VStack(spacing: 0) {
                    if !timelineFocus {
                        EditorTransportView()
                        if workspace.configuration.showLiveCues { EditorLiveCuesView() }
                        EditorTimelineToolbar()
                    }
                    Group { if store.layout == .cues && !timelineFocus { CueListView() } else { CameraTimelineView(allowsKeyboardNavigation: true).id(store.documentSessionID) } }.frame(minHeight: 0, maxHeight: .infinity).layoutPriority(1)
                    if !timelineFocus && workspace.configuration.showStatusBar {
                    Divider().overlay(Theme.border)
                    HStack(spacing: 10) {
                        Image(systemName: store.validation.contains(where: { $0.severity == .error }) ? "exclamationmark.triangle.fill" : "checkmark.circle.fill").foregroundStyle(store.validation.isEmpty ? Theme.green : .orange)
                        Text(store.validation.first?.message ?? "Timeline ready · \(store.project.frameRate.rawValue) fps · \(store.shots.count) shots").lineLimit(1)
                        Spacer()
                        Text(store.tr(store.canEdit ? "Editing enabled" : "Editing locked")).foregroundStyle(Theme.muted)
                    }.font(.system(size: 10)).padding(.horizontal, 16).padding(.vertical, 8).background(Theme.panel)
                    }
                }
            }
        }.background(Theme.background).tint(Theme.accent).background(MainWindowAccess(onResolve: { store.resolveMainWindow($0) }, onMiniaturized: { store.log(store.tr("Window minimized · show control continues")) }))
            .background(CameraChoicePanelHost(store: store))
            .background(FloatingWorkspacePanelsHost(store: store, workspace: workspace))
            .sheet(isPresented: $store.showSetlistEditor, onDismiss: { store.setlistEditingSceneID = nil }) { SetlistEditorView().environmentObject(store) }
            .sheet(isPresented: $store.showUserPreferences) { UserPreferencesView().environmentObject(store) }
            .sheet(isPresented: $store.showMarkerEditor) { MarkerEditorView().environmentObject(store) }
            .sheet(isPresented: $store.showSwitcherControl) { SwitcherControlView().environmentObject(store) }
            .sheet(isPresented: $store.showSettings) { SettingsView().environmentObject(store) }
            .sheet(isPresented: $store.showProjectProtection) { ProjectProtectionSheet().environmentObject(store) }
            .sheet(isPresented: $store.showShotNameLists) { ShotNameListsView(projectID: store.project.id, lists: store.project.shotNameLists).environmentObject(store) }
            .sheet(isPresented: $store.showShotDescriptionLists) { ShotDescriptionListsView(projectID: store.project.id, documentSessionID: store.documentSessionID, lists: store.project.shotDescriptionLists).environmentObject(store) }
            .sheet(isPresented: $store.showShotDescriptionWorkspace) { ShotDescriptionWorkspaceView(mode: store.descriptionWorkspaceMode).environmentObject(store) }
            .sheet(item: $store.shotEditorRequest) { ShotEditorView(request: $0).environmentObject(store) }
            .onAppear {
                ShotDescriptionUIActions.presentPalette = { store, shotID, sceneID, anchor, rect in
                    ShotDescriptionPalettePresenter.shared.show(shotID: shotID, sceneID: sceneID,
                        store: store, anchor: anchor, rect: rect)
                }
            }
            .alert("KosaEdit", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) { Button(store.tr("OK")) { store.errorMessage = nil } } message: { Text(store.errorMessage ?? "") }
    }
    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "square.stack.3d.up.fill").foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 3) {
                Text(store.project.name + (store.dirty ? " •" : "")).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(store.scene?.name ?? "No scene").font(.system(size: 10)).foregroundStyle(Theme.muted).lineLimit(1)
            }.frame(maxWidth: .infinity, alignment: .leading)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    Pill(text: store.simulation ? "REHEARSAL OUTPUTS" : store.snapshot?.model ?? "NO SWITCHER", color: store.simulation ? .orange : store.snapshot?.connected == true ? Theme.green : Theme.red)
                    Pill(text: store.clockState, color: store.clockState == "LTC locked" ? Theme.green : .orange)
                }
                Circle().fill(store.simulation ? .orange : store.snapshot?.connected == true ? Theme.green : Theme.red).frame(width: 8, height: 8)
            }.frame(maxWidth: 330)
            Button { openWindow(id: "director") } label: { Image(systemName: "person.crop.rectangle") }.help(store.tr("Director"))
            Button { openWindow(id: "operator") } label: { Image(systemName: "rectangle.on.rectangle") }.help(store.tr("operator"))
            Menu { WorkspaceMenuItems(workspace: workspace, store: store) } label: { Image(systemName: "rectangle.3.group") }.help(store.tr("Customize workspace"))
            WindowChromeActionsView()
            Button { if store.isProjectLocked { store.requestProjectUnlock() } else { store.lockProject() } } label: {
                Image(systemName: store.isProjectLocked ? "lock.fill" : "lock.open").frame(width: 32, height: 30)
            }.help(store.tr(store.isProjectLocked ? "Unlock project" : "Lock project")).disabled(store.projectPasswordBusy)
            Button { store.openSettings() } label: { Image(systemName: "slider.horizontal.3") }.help(store.tr("settings"))
        }.controlSize(.small).padding(.horizontal, 14).padding(.vertical, 10).background(Theme.panel)
    }

}

struct Sidebar: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { Text(store.tr("scene").uppercased()); Spacer(); Button { store.addScene() } label: { Image(systemName: "plus") }.buttonStyle(.plain).disabled(!store.canEdit) }.font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.muted).padding(16)
            ScrollView {
                VStack(spacing: 3) {
                    ForEach(Array(store.project.scenes.enumerated()), id: \.element.id) { index, scene in
                        Button { store.selectScene(scene.id) } label: {
                            HStack(alignment: .top, spacing: 9) { Text(String(format: "%02d", index + 1)).foregroundStyle(Theme.muted).font(.system(size: 11, design: .monospaced)); VStack(alignment: .leading, spacing: 5) { Text(scene.name).font(.system(size: 12, weight: .medium)).lineLimit(2); Text(store.tc(scene.startFrame)).font(.system(size: 9, design: .monospaced)).foregroundStyle(Theme.muted) }; Spacer(minLength: 0) }.padding(10).frame(maxWidth: .infinity, alignment: .leading).background(store.sceneID == scene.id ? Theme.accent.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 6))
                        }.buttonStyle(.plain)
                    }
                }.padding(.horizontal, 8)
            }.frame(maxHeight: 170)
            Divider().overlay(Theme.border).padding(.top, 12)
            HStack { Text(store.tr("sources").uppercased()); Spacer(); Button { store.addSource() } label: { Image(systemName: "plus") }.buttonStyle(.plain).disabled(!store.canEdit) }.font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.muted).padding(16)
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(store.project.sources) { source in
                        HStack(spacing: 9) {
                            Text("\(source.id)").font(.system(size: 11, weight: .bold, design: .monospaced)).frame(width: 26, height: 28).background(Color(hex: source.colorHex).opacity(0.2), in: RoundedRectangle(cornerRadius: 4)).foregroundStyle(Color(hex: source.colorHex))
                            VStack(alignment: .leading, spacing: 3) { SourceNameLabel(sourceID: source.id); Text(source.operatorName.isEmpty ? "Input \(source.inputID)" : source.operatorName).font(.system(size: 9)).foregroundStyle(Theme.muted).lineLimit(1) }.frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                            Spacer(minLength: 0)
                            if store.onAirSource?.id == source.id { Circle().fill(Theme.red).frame(width: 6, height: 6) }
                            Button { store.manualCamera(source) } label: { Image(systemName: "arrow.up.right").font(.system(size: 9)) }.buttonStyle(.borderless).help(store.tr("Manual CUT · M/E 1"))
                        }.padding(.horizontal, 8).padding(.vertical, 6).background(store.selectedSourceID == source.id ? Theme.accent.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 5)).contentShape(Rectangle()).onTapGesture { store.selectedSourceID = source.id; store.selectedShotID = nil }
                            .contextMenu {
                                Button(store.tr("Rename camera…")) { store.requestRenameSource(source.id) }
                                Button(store.tr("Delete camera…")) { store.requestDeleteSource(source.id) }.disabled(!store.canEdit)
                            }
                    }
                }.padding(.horizontal, 8)
            }
            Divider().overlay(Theme.border)
            VStack(alignment: .leading, spacing: 8) { HStack { Image(systemName: "waveform"); Text(store.tr("ltc")); Spacer(); Circle().fill(store.ltcActive ? Theme.green : Theme.muted).frame(width: 6, height: 6) }.font(.system(size: 10)); AudioLevelMeterView(state: store.audioMeter); Text(store.audioDevices.first(where: { $0.id == store.audioDeviceID })?.name ?? "Choose audio input").font(.system(size: 9)).foregroundStyle(Theme.muted).lineLimit(1); Button(store.ltcActive ? "Stop LTC" : "Start LTC") { store.toggleLTC() }.disabled(store.audioDevices.isEmpty) }.padding(14)
        }.background(Theme.panel)
    }
}

struct TimecodeField: View {
    @EnvironmentObject var store: AppStore
    var label: String; @Binding var frame: Int64; var rate: FrameRate
    @State private var text = ""
    @State private var invalid = false
    var body: some View {
        ViewThatFits(in: .horizontal) {
            LabeledContent(store.tr(label)) { editor }.fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 5) { Text(store.tr(label)).foregroundStyle(Theme.muted); editor }
        }.onAppear { text = Timecode.format(frame, rate: rate) }.onChange(of: frame) { _, value in text = Timecode.format(value, rate: rate) }
    }
    private var editor: some View {
        TextField(store.tr("HH:MM:SS:FF"), text: $text).font(.system(size: 11, design: .monospaced)).frame(width: 110)
            .foregroundStyle(invalid ? Theme.red : .primary)
            .onSubmit { if let value = try? Timecode.parse(text, rate: rate) { frame = value; invalid = false } else { invalid = true } }
    }

}
struct PlayerView: NSViewRepresentable {
    var player: AVPlayer
    // The timeline transport owns this shared player. Native AVKit controls
    // would pause or scrub reference media independently of the show clock.
    func makeNSView(context: Context) -> AVPlayerView { let view = AVPlayerView(); view.controlsStyle = .none; view.player = player; return view }
    func updateNSView(_ view: AVPlayerView, context: Context) { if view.player !== player { view.player = player } }
}
