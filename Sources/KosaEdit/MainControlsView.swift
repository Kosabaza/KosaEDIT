import SwiftUI
import AppKit
import KosaCore

struct EditorTransportView: View {
    @EnvironmentObject private var store: AppStore
    @State private var seekText = ""
    @State private var showSeek = false
    private var needsResume: Bool { store.clockState == "Relock pending" || (store.automationState != "Disarmed" && !store.isArmed) }
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { navigation; clock; ManualPlaybackControls(); Spacer(minLength: 8); actions }.fixedSize(horizontal: true, vertical: false)
            VStack(spacing: 7) {
                HStack { clock; Spacer(minLength: 0) }
                ScrollView(.horizontal) { HStack(spacing: 10) { navigation; ManualPlaybackControls(); actions } }.scrollIndicators(.visible).frame(height: 44)
            }
        }.buttonStyle(DockPanelActionStyle()).padding(.horizontal, 12).padding(.vertical, 9)
    }
    private var navigation: some View {
        HStack(spacing: 8) {
            Button { store.seek(store.scene?.startFrame ?? 0) } label: { Image(systemName: "backward.end.fill") }.help(store.tr("Go to scene start"))
                .disabled(!store.canAdjustPlaybackSpeed)
            Button { if let song = store.scene { store.seek(song.startFrame + max(0, song.durationFrames - 1)) } } label: { Image(systemName: "forward.end.fill") }.help(store.tr("Go to song end"))
                .disabled(!store.canAdjustPlaybackSpeed || store.scene == nil)
            Button { store.togglePlay() } label: { Image(systemName: store.playing ? "pause.fill" : "play.fill") }.disabled(store.ltcActive)
            Button { store.stop() } label: { Image(systemName: "stop.fill") }
        }.controlSize(.small)
    }
    private var clock: some View {
        HStack(spacing: 10) {
            Button { seekText = store.tc(store.frame); showSeek = true } label: {
                ClockDisplay(playback: store.playback, fontSize: 28).frame(width: 204, height: 36)
            }.buttonStyle(.plain).popover(isPresented: $showSeek) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(store.tr("Go to timecode"))
                    TextField(store.tr("HH:MM:SS:FF"), text: $seekText).frame(width: 180).onSubmit { performSeek() }
                    Button(store.tr("Go")) { performSeek() }
                }.padding()
            }
            Text(store.project.frameRate.rawValue).font(.system(size: 10)).foregroundStyle(Theme.muted)
        }
    }
    private func performSeek() { store.seekText(seekText); showSeek = false }
    private var actions: some View {
        HStack(spacing: 8) {
            if needsResume {
                Button(store.tr("RESUME")) { store.resume() }.tint(.orange)
                Button(store.tr("Keep internal")) { store.keepInternal() }
            }
            Button { store.toggleRecording() } label: {
                HStack(spacing: 6) {
                    Image(systemName: store.switcherRecordingPending ? "clock.arrow.circlepath" : store.switcherRecordingActive ? "record.circle.fill" : "record.circle")
                    Text(store.tr("REC")).fontWeight(.bold)
                    Text(store.tr(store.switcherRecordingPending ? "Pending" : store.switcherRecordingActive ? "ON" : "OFF")).font(.system(size: 9, weight: .bold))
                }.padding(.horizontal, 10).padding(.vertical, 7)
                    .background(store.switcherRecordingActive ? Theme.red : Theme.panel, in: RoundedRectangle(cornerRadius: 5))
                    .foregroundStyle(store.switcherRecordingActive ? Theme.inset : Color.white)
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(store.switcherRecordingActive ? Theme.red : Theme.border))
            }.buttonStyle(.plain)
                .accessibilityIdentifier("transport-switcher-recording")
                .accessibilityLabel(store.tr("Switcher cue recording"))
                .accessibilityValue(store.tr(store.switcherRecordingPending ? "Pending" : store.switcherRecordingActive ? "ON" : "OFF"))
                .help(store.tr(store.switcherRecordingPending ? "Waiting for the switcher recording command to be confirmed." : "Record selected Program / Preview / AUX changes during rehearsal"))
            Button { store.toggleArm() } label: {
                HStack(spacing: 6) { Image(systemName: store.isArmed ? "bolt.fill" : "bolt.slash"); Text(store.tr(store.isArmed ? "disarm" : "arm")).fontWeight(.bold) }
                    .padding(.horizontal, 12).padding(.vertical, 7).background(store.isArmed ? Theme.red : Theme.green, in: RoundedRectangle(cornerRadius: 5)).foregroundStyle(Theme.inset)
            }.buttonStyle(.plain).accessibilityIdentifier("transport-arm").help(store.tr("⌘⇧Space · arm automation"))
            Button { store.toggleLTC() } label: {
                HStack(spacing: 6) {
                    Image(systemName: store.ltcActive ? "lock.fill" : "lock.open")
                    Text(store.tr("LTC LOCK")).fontWeight(.bold)
                    Text(store.tr(store.ltcActive ? "ON" : "OFF")).font(.system(size: 9, weight: .bold))
                }.padding(.horizontal, 10).padding(.vertical, 7)
                    .background(store.ltcActive ? Theme.green : Theme.panel, in: RoundedRectangle(cornerRadius: 5))
                    .foregroundStyle(store.ltcActive ? Theme.inset : Color.white)
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(store.ltcActive ? Theme.green : Theme.border))
            }.buttonStyle(.plain)
                .accessibilityIdentifier("transport-ltc-lock")
                .disabled(!store.ltcActive && store.audioDevices.isEmpty)
                .accessibilityLabel(store.tr("LTC LOCK"))
                .accessibilityValue(store.tr(store.ltcActive ? "ON" : "OFF"))
                .help(store.tr("LTC LOCK follows the selected LTC input. Turning it off keeps input monitoring active.") + "\n" + store.ltcStatusText)
        }.controlSize(.small)
    }
}

struct ManualPlaybackControls: View {
    @EnvironmentObject private var store: AppStore
    var body: some View {
        HStack(spacing: 5) {
            SpeedNudgeButton(store: store, faster: false).frame(width: 26, height: 26)
            Picker(store.tr("Playback speed"), selection: Binding(get: { store.basePlaybackSpeed }, set: { store.setPlaybackSpeed($0) })) {
                ForEach(TimelinePlaybackSpeed.presets, id: \.self) { value in Text(String(format: "%.3g×", value)).tag(value) }
                if store.basePlaybackSpeed < 0 { Text(String(format: "−%.3g×", abs(store.basePlaybackSpeed))).tag(store.basePlaybackSpeed) }
            }.labelsHidden().frame(width: 90).help(store.tr("J: reverse · K: pause · L: forward. Repeated presses accelerate up to 8×; the opposite key slows down one step before reversing."))
            SpeedNudgeButton(store: store, faster: true).frame(width: 26, height: 26)
            Button("1×") { store.setPlaybackSpeed(1) }.help(store.tr("Reset playback speed"))
        }.disabled(!store.canAdjustPlaybackSpeed).controlSize(.small)
    }
}

private struct SpeedNudgeButton: NSViewRepresentable {
    let store: AppStore
    let faster: Bool
    func makeNSView(context: Context) -> NudgeNativeButton {
        let button = NudgeNativeButton()
        button.store = store; button.faster = faster
        button.setButtonType(.momentaryPushIn); button.bezelStyle = .smallSquare; button.controlSize = .small
        button.title = faster ? "+" : "−"
        button.installCancellationObservers()
        return button
    }
    func updateNSView(_ button: NudgeNativeButton, context: Context) {
        let allowed = store.canAdjustPlaybackSpeed && !store.showSettings && !store.showSetlistEditor && !store.showUserPreferences && !store.showMarkerEditor && !store.showSwitcherControl
        if !allowed { button.cancelNudge() }
        button.isEnabled = allowed
        let label = store.tr(faster ? "Hold to speed up temporarily" : "Hold to slow down temporarily")
        button.toolTip = label; button.setAccessibilityLabel(label)
    }
    static func dismantleNSView(_ button: NudgeNativeButton, coordinator: ()) { button.cleanup() }
}

final class NudgeNativeButton: NSButton {
    weak var store: AppStore?
    var faster = false
    private var token: UUID?
    private var cancellationObservers: [NSObjectProtocol] = []
    override func mouseDown(with event: NSEvent) {
        guard isEnabled, let store, store.canAdjustPlaybackSpeed else { return }
        cancelNudge(); let id = UUID(); token = id; store.beginSpeedNudge(faster: faster, token: id)
        defer { cancelNudge() }
        // Native tracking keeps the nudge active until mouse-up, rather than
        // treating a completed zero-duration long-press as a release.
        super.mouseDown(with: event)
    }
    func cancelNudge() { if let token { self.token = nil; store?.endSpeedNudge(token: token) } }
    func installCancellationObservers() {
        for name in [NSApplication.didResignActiveNotification, NSWindow.didResignKeyNotification, NSWindow.willBeginSheetNotification] {
            cancellationObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.cancelNudge() } })
        }
    }
    func cleanup() { cancelNudge(); cancellationObservers.forEach(NotificationCenter.default.removeObserver); cancellationObservers.removeAll() }
    deinit { cancellationObservers.forEach(NotificationCenter.default.removeObserver) }
}

struct EditorLiveCuesView: View {
    @EnvironmentObject private var store: AppStore
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { current(compact: false); upcoming(compact: false) }.frame(minWidth: 540)
            VStack(spacing: 5) { current(compact: true); upcoming(compact: true) }
        }.padding(.horizontal, 12).padding(.bottom, 8)
    }
    private func current(compact: Bool) -> some View {
        card(label: store.tr("current").uppercased(), camera: store.onAirSource, note: store.currentProgramShot?.notes ?? store.tr("Select a camera or arm the timeline"), color: Theme.red, compact: compact)
    }
    private func upcoming(compact: Bool) -> some View {
        CueSummaryView(state: store.cueSummary) { shot in
            card(label: store.tr("next").uppercased(), camera: shot.flatMap { store.source($0.sourceID) },
                 note: shot.map { "\(store.tc($0.startFrame)) · \($0.notes)" } ?? store.tr("End of scene"), color: Theme.green, compact: compact)
        }
    }
    private func card(label: String, camera: CameraSource?, note: String, color: Color, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if compact {
                HStack(spacing: 8) { Text(label).font(.system(size: 9, weight: .bold)).foregroundStyle(color); Text(camera.map { "CAM \($0.id) · \($0.name)" } ?? "—").font(.system(size: 11, weight: .semibold)).lineLimit(1) }
            } else {
                Text(label).font(.system(size: 9, weight: .bold)).foregroundStyle(color)
                Text(camera.map { "CAM \($0.id) · \($0.name)" } ?? "—").font(.system(size: 14, weight: .semibold)).lineLimit(1)
            }
            Text(note).font(.system(size: compact ? 10 : 11)).foregroundStyle(Theme.muted).lineLimit(1).help(note)
        }.padding(compact ? 7 : 10).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6)).overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border))
    }
}

struct EditorTimelineToolbar: View {
    @EnvironmentObject private var store: AppStore
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 9) {
                layoutPicker.pickerStyle(.segmented).frame(width: 290)
                Spacer(minLength: 5)
                addButtons
                zoom
            }.fixedSize(horizontal: true, vertical: false)
            HStack(spacing: 8) {
                layoutPicker.pickerStyle(.menu).frame(maxWidth: 140)
                Menu { shotActions; Button(store.tr("Marker editor")) { store.editMarker() }; Button(store.tr("Add marker at playhead")) { store.addMarker() }.disabled(!store.canEdit) } label: { Image(systemName: "plus") }
                Spacer(minLength: 0)
                zoom
            }
        }.font(.system(size: 10)).controlSize(.small).padding(.horizontal, 10).padding(.vertical, 8).background(Theme.panel)
    }
    private var layoutPicker: some View {
        Picker(store.tr("View"), selection: $store.layout) { ForEach(TimelineLayout.allCases) { layout in Text(store.tr(layout == .cameras ? "cameras" : layout == .sequential ? "sequential" : "cues")).tag(layout) } }.labelsHidden()
    }
    private var addButtons: some View {
        HStack(spacing: 8) {
            Button { store.openDescriptionWorkspace() } label: { Image(systemName: "text.badge.checkmark") }
                .help(store.tr("Shot description workspace…")).accessibilityLabel(store.tr("Shot description workspace…"))
            Button { store.editMarker() } label: { Image(systemName: "pencil.and.list.clipboard") }.help(store.tr("Marker editor"))
            Button { store.addMarker() } label: { Image(systemName: "bookmark") }.help(store.tr("Add marker at playhead")).disabled(!store.canEdit)
            Menu { shotActions } label: { Image(systemName: "plus"); Text(store.tr("newShot")) }.disabled(!store.canEdit)
        }
    }
    private var zoom: some View {
        HStack(spacing: 4) {
            Image(systemName: "minus.magnifyingglass").foregroundStyle(Theme.muted)
            Slider(value: Binding(get: { TimelineZoom.sliderPosition(store.zoom) },
                set: { store.zoom = TimelineZoom.fromSliderPosition($0) }), in: 0...1)
                .frame(width: 80).accessibilityLabel(store.tr("Zoom"))
            Image(systemName: "plus.magnifyingglass").foregroundStyle(Theme.muted)
        }
    }
    private var shotActions: some View {
        Group {
            Button(store.tr("Shot description workspace…")) { store.openDescriptionWorkspace() }
            Button(store.tr("New shot…")) { store.newShotEditor() }.disabled(!store.canEdit)
            Button(store.tr("Quick add at playhead")) { store.addShot() }.disabled(!store.canEdit)
            Button(store.tr("Add after selected shot…")) { store.newShotAfterSelection() }.disabled(!store.canEdit || store.selectedShot == nil)
        }
    }
}
