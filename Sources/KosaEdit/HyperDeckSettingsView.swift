import SwiftUI
import KosaCore
import KosaHardware

struct HyperDeckSettingsView: View {
    @ObservedObject var controller: HyperDeckStore
    var translate: (String) -> String
    var canConfigure = true
    var projectFrameRate: FrameRate = .fps25
    @State private var showClips = true
    private func tr(_ value: String) -> String { translate(value) }
    private func binding<T>(_ key: WritableKeyPath<HyperDeckConfiguration, T>) -> Binding<T> {
        .init(get: { controller.configuration[keyPath: key] }, set: { var c = controller.configuration; c[keyPath: key] = $0; controller.setConfiguration(c) })
    }
    private func chaseBinding<T>(_ key: WritableKeyPath<HyperDeckChaseConfiguration, T>) -> Binding<T> {
        .init(get: { controller.configuration.chase[keyPath: key] }, set: { var c = controller.configuration; c.chase[keyPath: key] = $0; controller.setConfiguration(c) })
    }
    private var deck: HyperDeckSnapshot { controller.state.snapshot }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            connection
            Divider(); transport
            Divider(); timelineFollow
            if controller.connected {
                Divider(); clips
            }
            if !controller.state.message.isEmpty {
                Text(tr(controller.state.message)).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            Text(tr("HyperDeck Ethernet control uses TCP 9993. Opening a project never connects, starts recording, or enables timeline follow. Commands and options depend on the connected model and firmware."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.textFieldStyle(.roundedBorder)
    }
    private var connection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("HyperDeck", systemImage: "externaldrive.connected.to.line.below").font(.headline)
            ViewThatFits(in: .horizontal) {
                HStack { addressFields; connectionButtons }
                VStack(alignment: .leading) { addressFields; connectionButtons }
            }
            HStack(spacing: 8) {
                Circle().fill(controller.connected ? Color.green : controller.connecting ? Color.orange : Color.secondary).frame(width: 9, height: 9)
                Text(tr(controller.connected ? "Connected" : controller.connecting ? "Connecting…" : "Disconnected")).font(.subheadline.weight(.semibold))
                if controller.isRecording { Text("REC").font(.caption.bold()).foregroundStyle(.red) }
                if controller.state.recordRequested { Text(tr("Waiting for recording confirmation…")).font(.caption).foregroundStyle(.orange) }
                if controller.state.chaseEnabled { Label(tr("Timeline follow"), systemImage: "link").font(.caption).foregroundStyle(.green) }
            }
            if controller.connected {
                Text([deck.deviceName, deck.model, deck.softwareVersion.isEmpty ? "" : "v\(deck.softwareVersion)"].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                ViewThatFits(in: .horizontal) {
                    HStack { statusFields }
                    VStack(alignment: .leading, spacing: 5) { statusFields }
                }
                if !deck.canControl {
                    Text(tr("Remote control is disabled on the deck. Session override affects this connection only."))
                        .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Button(tr(deck.remoteOverride ? "Release session override" : "Enable session override")) { controller.execute(.remoteOverride(!deck.remoteOverride)) }
                        .disabled(!canConfigure || !controller.supports(.remoteOverride(true)))
                    Button(tr("Refresh")) { controller.refresh() }
                }
                if deck.capabilities == nil {
                    Text(tr("The deck did not provide a supported-command list. Basic controls remain available; compound clip following requires capability information."))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
    private var addressFields: some View {
        HStack {
            TextField(tr("HyperDeck IP address or hostname"), text: binding(\.host)).frame(minWidth: 120)
            TextField(tr("TCP port"), value: binding(\.port), format: .number.grouping(.never)).frame(width: 76)
        }.disabled(!canConfigure)
    }
    private var connectionButtons: some View {
        HStack {
            if controller.connected || controller.connecting { Button(tr("Disconnect")) { controller.disconnect() } }
            else { Button(tr("Connect")) { controller.connect() }.disabled(!canConfigure || !controller.configuration.hasValidAddress) }
        }
    }
    @ViewBuilder private var statusFields: some View {
        Text(deck.displayTimecode == "--:--:--:--" ? deck.timecode : deck.displayTimecode).font(.system(.title2, design: .monospaced).bold()).monospacedDigit()
        Text(tr(deck.status)).font(.caption.weight(.semibold))
        Text(deck.videoFormat).font(.caption)
        if let slot = deck.slotID { Text("\(tr("Slot")) \(slot) · \(deck.volumeName) · \(tr(deck.slotStatus))").font(.caption) }
        if let seconds = deck.remainingRecordingSeconds { Text("\(tr("Record time remaining")): \(seconds / 60)m \(seconds % 60)s").font(.caption) }
    }
    private var transport: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Transport")).font(.headline)
            ViewThatFits(in: .horizontal) {
                HStack { transportButtons }
                VStack(alignment: .leading) { transportButtons }
            }
            HStack {
                Button("−1f") { controller.execute(.stepFrames(-1)) }.disabled(!canPlayback || !controller.supports(.stepFrames(-1)))
                Button("+1f") { controller.execute(.stepFrames(1)) }.disabled(!canPlayback || !controller.supports(.stepFrames(1)))
                TextField("HH:MM:SS:FF", text: $controller.gotoTimecode).font(.system(.body, design: .monospaced)).frame(width: 126)
                Button(tr("Go to timecode")) { controller.seek() }.disabled(!canPlayback || !HyperDeckCommand.isTimecode(controller.gotoTimecode) || !controller.supports(.gotoTimecode(controller.gotoTimecode)))
            }
            HStack {
                Button(tr("Jog backward")) { controller.execute(.jogTimecode("-00:00:00:01")) }
                    .disabled(!canPlayback || !controller.supports(.jogTimecode("-00:00:00:01")))
                Button(tr("Jog forward")) { controller.execute(.jogTimecode("+00:00:00:01")) }
                    .disabled(!canPlayback || !controller.supports(.jogTimecode("+00:00:00:01")))
                Button(tr("Shuttle")) { controller.execute(.shuttle(controller.configuration.playbackSpeed)) }
                    .disabled(!canPlayback || !controller.supports(.shuttle(controller.configuration.playbackSpeed)))
            }
            ViewThatFits(in: .horizontal) {
                HStack { playbackOptions }
                VStack(alignment: .leading) { playbackOptions }
            }
            HStack {
                TextField(tr("Recording name (optional)"), text: binding(\.recordingName)).disabled(!canConfigure || controller.isRecording)
                Button(tr("Record")) { controller.record() }
                    .tint(.red).disabled(!canConfigure || !controller.canControl || controller.isRecording || controller.state.recordRequested || controller.busy || deck.slotStatus != "mounted" || deck.slotBlocked || !controller.supports(.record(name: controller.configuration.recordingName)))
            }
            Text(tr("Pause holds playback using the protocol Stop command. REC lights only after the deck confirms recording. Stop ends a recording. Manual transport disables timeline follow."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
    private var canPlayback: Bool { canConfigure && controller.canControl && !controller.isRecording && !controller.busy }
    @ViewBuilder private var transportButtons: some View {
        Button { controller.play() } label: { Label(tr("Play"), systemImage: "play.fill") }.disabled(!canPlayback || !controller.supports(.play()))
        Button { controller.pause() } label: { Label(tr("Pause"), systemImage: "pause.fill") }.disabled(!canPlayback || !controller.supports(.pause))
        Button { controller.stop() } label: { Label(tr("Stop"), systemImage: "stop.fill") }.disabled(!controller.canControl || !controller.supports(.stop))
    }
    @ViewBuilder private var playbackOptions: some View {
        Picker(tr("Speed"), selection: binding(\.playbackSpeed)) {
            ForEach([-800, -400, -200, -100, 25, 50, 100, 200, 400, 800], id: \.self) { speed in Text(String(format: "%g×", Double(speed) / 100)).tag(speed) }
        }.frame(maxWidth: 190)
        Toggle(tr("Loop"), isOn: binding(\.loop))
        Toggle(tr("Single clip"), isOn: binding(\.singleClip))
    }
    private var clips: some View {
        DisclosureGroup(tr("Clips on deck"), isExpanded: $showClips) {
            VStack(alignment: .leading, spacing: 8) {
                if deck.clips.isEmpty { Text(tr("No playable clips reported. Refresh after changing media or recording." )).font(.caption).foregroundStyle(.secondary) }
                else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            ForEach(deck.clips) { clip in
                                Button {
                                    controller.selectedClipID = clip.id
                                } label: {
                                    HStack(alignment: .top) {
                                        Text("\(clip.id)").monospacedDigit().frame(minWidth: 26, alignment: .trailing)
                                        Text(clip.name).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                                        Text(clip.duration).font(.system(.caption, design: .monospaced))
                                    }.padding(6).background(controller.selectedClipID == clip.id ? Color.accentColor.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 5))
                                }.buttonStyle(.plain)
                            }
                        }
                    }.frame(height: 160)
                    Button(tr("Cue selected clip")) { controller.selectClip() }.disabled(!canPlayback || controller.selectedClipID == nil || !controller.supports(.gotoClip(1)))
                }
            }.padding(.top, 8)
        }
    }
    private var timelineFollow: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Follow application timeline")).font(.headline)
            Text(tr("Map an application frame to a deck timeline frame or to a frame inside a chosen clip. Follow sends transport changes and occasional drift corrections, never Record. It is enabled manually for each connection."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Picker(tr("Deck target"), selection: chaseBinding(\.target)) {
                Text(tr("Deck timeline")).tag(HyperDeckChaseConfiguration.Target.timeline)
                Text(tr("Frame inside clip")).tag(HyperDeckChaseConfiguration.Target.clip)
            }.disabled(!canConfigure || controller.state.chaseEnabled)
            if controller.configuration.chase.target == .clip {
                TextField(tr("Clip ID"), value: chaseBinding(\.clipID), format: .number.grouping(.never)).disabled(!canConfigure || controller.state.chaseEnabled)
            }
            LabeledContent(tr("Application anchor frame")) {
                TextField("0", value: chaseBinding(\.projectAnchorFrame), format: .number.grouping(.never)).frame(width: 125)
            }.disabled(!canConfigure || controller.state.chaseEnabled)
            Text(Timecode.format(controller.configuration.chase.projectAnchorFrame, rate: projectFrameRate)).font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
            LabeledContent(tr("Deck anchor frame")) {
                TextField("0", value: chaseBinding(\.deckAnchorFrame), format: .number.grouping(.never)).frame(width: 125)
            }.disabled(!canConfigure || controller.state.chaseEnabled)
            LabeledContent(tr("Offset in frames")) {
                TextField("0", value: chaseBinding(\.offsetFrames), format: .number.grouping(.never)).frame(width: 125)
            }.disabled(!canConfigure || controller.state.chaseEnabled)
            Stepper("\(tr("Drift tolerance")): \(controller.configuration.chase.toleranceFrames)f", value: chaseBinding(\.toleranceFrames), in: 1...250)
                .disabled(!canConfigure || controller.state.chaseEnabled)
            Stepper("\(tr("Minimum correction interval")): \(controller.configuration.chase.correctionInterval, specifier: "%.1f")s", value: chaseBinding(\.correctionInterval), in: 0.5...30, step: 0.5)
                .disabled(!canConfigure || controller.state.chaseEnabled)
            Stepper("\(tr("Status refresh interval")): \(controller.configuration.pollInterval, specifier: "%.2f")s", value: binding(\.pollInterval), in: 0.25...5, step: 0.25)
                .disabled(!canConfigure || controller.connected)
            Button(tr(controller.state.chaseEnabled ? "Disable timeline follow" : "Enable timeline follow")) { controller.setChaseEnabled(!controller.state.chaseEnabled) }
                .disabled(!controller.state.chaseEnabled && (!canConfigure || !controller.canControl || controller.isRecording))
        }
    }
}
