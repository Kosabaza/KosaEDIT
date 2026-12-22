import SwiftUI
import AppKit
import KosaCore
import KosaHardware

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State private var search = ""
    private var visibleSections: [SettingsSection] { SettingsSection.allCases.filter { $0.matches(search, translate: store.tr) } }
    var body: some View {
        VStack(spacing: 0) {
            HStack { Text("KosaEdit · \(store.tr("Preferences"))").font(.system(size: 20, weight: .semibold)); Spacer(); Button(store.tr("Done")) { dismiss() }.keyboardShortcut(.defaultAction) }.padding(22)
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                TextField(store.tr("Search preferences"), text: $search).textFieldStyle(.roundedBorder).padding(8)
                ScrollView {
                    VStack(spacing: 3) {
                        ForEach(SettingsSection.groups, id: \.self) { group in
                        let sections = visibleSections.filter { $0.group == group }
                        if !sections.isEmpty {
                        Text(store.tr(group)).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 12).padding(.horizontal, 10)
                        ForEach(sections, id: \.self) { section in
                            Button { store.settingsSection = section } label: {
                                Label(store.tr(section.titleKey), systemImage: section.icon)
                                    .font(.system(size: 12)).frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 10).padding(.vertical, 9)
                            }.buttonStyle(.plain)
                                .background(store.settingsSection == section ? Theme.accent.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 6))
                                .accessibilityAddTraits(store.settingsSection == section ? .isSelected : [])
                        }
                        }
                        }
                        if visibleSections.isEmpty { Text(store.tr("No matching preferences")).font(.caption).foregroundStyle(Theme.muted).padding() }
                    }.padding(8)
                }
                }.frame(width: 190)
                Divider().overlay(Theme.border)
                selectedSettings.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            }.padding(.bottom, 12)

        }.frame(width: 800, height: 650).background(Theme.background)
            .onChange(of: search) { _, _ in
                if !visibleSections.contains(store.settingsSection), let first = visibleSections.first { store.settingsSection = first }
            }
    }
    @ViewBuilder private var selectedSettings: some View {
        switch store.settingsSection {
        case .project: projectSettings
        case .switcher: switcherSettings
        case .ltc: audioSettings
        case .policies: policySettings
        case .network: networkSettings
        case .capture: captureSettings
        case .referenceMedia: referenceSettings
        case .mediaLibrary: ProjectMediaManagerView()
        case .cameras: cameraSettings
        case .monitors: MonitorSettingsView()
        case .security: ProjectProtectionSettingsView()
        case .inspector: InspectorView()
        case .eventLog:
            VStack(spacing: 12) {
                HStack { Text(store.tr("Event log")).font(.headline); Spacer(); Button(store.tr("Customize workspace…")) { store.showSettings = false; store.showWorkspaceSettings = true } }.padding(12)
                Button(store.tr("Export diagnostic report…")) { store.exportSupportReport() }
                EventLogPanelView()
            }
        case .user: UserPreferencesForm(preferences: store.preferences)
        case .timeline: TimelinePreferencesView()
        case .workspace: WorkspaceSettingsView(workspace: store.workspace, embedded: true)
        case .shortcuts: KeyboardPreferencesView()
        case .hyperDeck:
            ScrollView { HyperDeckSettingsView(controller: store.hyperDeck, translate: store.tr,
                canConfigure: !store.isProjectLocked && !store.projectDocumentActivity.isBusy,
                projectFrameRate: store.project.frameRate).padding(18).frame(maxWidth: .infinity, alignment: .leading) }
        case .audioMatch: ScrollView { AudioReferenceMatchView(state: store.audioReferenceMatch, initiallyExpanded: true).padding(18) }
        }
    }
    private func setting<T>(_ path: WritableKeyPath<AutomationSettings, T>) -> Binding<T> { Binding(get: { store.project.settings[keyPath: path] }, set: { value in store.mutate { $0.settings[keyPath: path] = value } }) }
    private var projectSettings: some View {
        Form {
            Section(store.tr("Show")) {
                TextField(store.tr("Project name"), text: Binding(get: { store.project.name }, set: { value in store.mutate { $0.name = value } }))
                Picker(store.tr("Timecode format"), selection: Binding(get: { store.project.frameRate }, set: { newRate in
                    let previous = store.project.frameRate
                    store.mutate { project in
                        func convert(_ frame: Int64) -> Int64 { Int64((Double(frame) / previous.actual * newRate.actual).rounded()) }
                        for i in project.scenes.indices {
                            project.scenes[i].startFrame = convert(project.scenes[i].startFrame); project.scenes[i].durationFrames = convert(project.scenes[i].durationFrames)
                            if let placement = project.scenes[i].videoClip?.timelineStartFrame { project.scenes[i].videoClip?.timelineStartFrame = convert(placement) }
                            if let placement = project.scenes[i].audioClip?.timelineStartFrame { project.scenes[i].audioClip?.timelineStartFrame = convert(placement) }
                            for j in project.scenes[i].shots.indices { project.scenes[i].shots[j].startFrame = convert(project.scenes[i].shots[j].startFrame); project.scenes[i].shots[j].durationFrames = max(1, convert(project.scenes[i].shots[j].durationFrames)); project.scenes[i].shots[j].transitionFrames = Int(convert(Int64(project.scenes[i].shots[j].transitionFrames))) }
                            for j in project.scenes[i].markers.indices { project.scenes[i].markers[j].frame = convert(project.scenes[i].markers[j].frame) }
                        }
                        project.frameRate = newRate
                    }
                    store.ltcActive = false; store.playing = false; store.playback.setRunning(false)
                })) { ForEach(FrameRate.allCases) { Text($0.rawValue + " fps").tag($0) } }
                Text(store.tr("Changing frame rate preserves elapsed time and stops LTC and automation. Check imported timecodes after conversion.")).font(.caption).foregroundStyle(Theme.muted)
                Picker(store.tr("language"), selection: $store.language) { Text(store.tr("English")).tag("en"); Text(store.tr("Polski")).tag("pl") }.onChange(of: store.language) { _, _ in store.loadTranslations() }
            }
            Section(store.tr("Shot name lists")) {
                Text(String(format: store.tr("%d lists · %d titles"), store.project.shotNameLists.count, store.project.shotNameLists.reduce(0) { $0 + $1.titles.count }))
                    .font(.caption).foregroundStyle(Theme.muted)
                Button(store.tr("Manage shot name lists…")) { store.showSettings = false; store.openShotNameLists() }
                Text(store.tr("Lists belong to this project. Changing or deleting a list keeps the titles already assigned to shots."))
                    .font(.caption).foregroundStyle(Theme.muted)
            }
            Section(store.tr("Shot description lists")) {
                Text(String(format: store.tr("%d lists · %d descriptions"), store.project.shotDescriptionLists.count,
                    store.project.shotDescriptionLists.reduce(0) { $0 + $1.descriptions.count }))
                    .font(.caption).foregroundStyle(Theme.muted)
                Button(store.tr("Manage shot description lists…")) { store.showSettings = false; store.openShotDescriptionLists() }
                Text(store.tr("Description lists belong to this project. Changing or deleting a list keeps the descriptions already assigned to shots."))
                    .font(.caption).foregroundStyle(Theme.muted)
                Button(store.tr("Shot description workspace")) { store.showSettings = false; store.openDescriptionWorkspace(.queue) }
                Button(store.tr("Favorites and phrase banks…")) { store.showSettings = false; store.openDescriptionWorkspace(.favorites) }
            }
            if let scene = store.scene {
                Section(store.tr("Selected song")) {
                    SongNameSettingsField(sceneID: scene.id).id(scene.id)
                    TimecodeField(label: "Start timecode", frame: Binding(get: { store.scene?.startFrame ?? scene.startFrame }, set: { value in updateSong { $0.startFrame = value } }), rate: store.project.frameRate)
                    LabeledContent(store.tr("Duration in frames")) { TextField(store.tr("Frames"), value: Binding(get: { store.scene?.durationFrames ?? scene.durationFrames }, set: { value in updateSong { $0.durationFrames = value } }), format: .number).frame(width: 120) }
                    LabeledContent(store.tr("Tempo · BPM")) { TextField(store.tr("BPM"), value: Binding(get: { store.scene?.bpm ?? scene.bpm }, set: { value in updateSong { $0.bpm = value } }), format: .number).frame(width: 120) }
                    Button(store.tr("Setlist manager…")) { store.showSettings = false; store.showSetlistEditor = true }
                }
            }
            Section(store.tr("Recovery and version history")) { ProjectHistoryView() }
            Section(store.tr("Files")) {
                HStack { Button(store.tr("Save project")) { store.save() }; Button(store.tr("Open project…")) { store.open() }; Button(store.tr("New show")) { store.newProject() } }
                if store.hasRecovery { Button(store.tr("Recover last edit")) { store.restoreRecovery() } }
                HStack { Button(store.tr("Import CSV…")) { store.importTimeline(edl: false) }; Button(store.tr("Export CSV…")) { store.exportTimeline(edl: false) }; Button(store.tr("Import EDL…")) { store.importTimeline(edl: true) }; Button(store.tr("Export EDL…")) { store.exportTimeline(edl: true) } }
                Text(store.tr("CSV preserves routing and notes. CMX3600 EDL supports M/E 1 Program CUT/MIX. Other transitions and routes are rejected with an explanation.")).font(.caption).foregroundStyle(Theme.muted)
            }
        }.formStyle(.grouped)
    }
    private func updateSong(_ change: (inout ShowScene) -> Void) {
        guard var song = store.scene else { return }
        change(&song)
        _ = store.updateSetlistSong(song.id, edit: .init(name: song.name, startFrame: song.startFrame, durationFrames: song.durationFrames, bpm: song.bpm,
            timingMode: store.preferences.configuration.shiftSongContents ? .moveContents : .boundariesOnly))
    }
    private var switcherSettings: some View {
        Form {
            Section(store.tr("Output mode")) {
                Toggle(store.tr("Rehearsal outputs"), isOn: Binding(get: { store.simulation }, set: { store.setSimulation($0) }))
                Text(store.tr("Rehearsal uses virtual outputs. Disable it to send cues to the connected ATEM.")).font(.caption).foregroundStyle(Theme.muted)
            }
            VirtualSwitcherSettingsSection()
            SwitcherMonitoringSettingsSection()
            Section(store.tr("Output control")) {
                Button(store.tr("Output control")) {
                    store.showSettings = false
                    store.showSwitcherControl = true
                }
                Text(store.tr("Choose outputs KosaEdit may change. Other outputs remain monitor-only. These permissions are saved in the project; connecting does not change routing."))
                    .font(.caption).foregroundStyle(Theme.muted)
            }
            Section(store.tr("ATEM over Ethernet")) {
                TextField(store.tr("Switcher IP / hostname"), text: $store.host)
                HStack { Button(store.tr("Connect")) { store.connect() }.disabled(store.busy || store.host.isEmpty); Button(store.tr("Disconnect")) { store.disconnect() }; if store.busy { ProgressView().controlSize(.small) } }
                if let snapshot = store.snapshot {
                    LabeledContent(store.tr("Model"), value: snapshot.model)
                    LabeledContent(store.tr("M/E blocks"), value: "\(snapshot.program.count)")
                    LabeledContent(store.tr("AUX outputs"), value: "\(snapshot.aux.count)")
                    LabeledContent(store.tr("Sources reported by SDK"), value: "\(snapshot.inputs.count)")
                    Button(store.tr("Use ATEM input names for numbered cameras")) { store.mapDetectedInputs() }.disabled(store.simulation)
                }
                Text(store.tr("The installed Blackmagic ATEM SDK connects directly to the switcher. Each cue checks the model's actual inputs, M/E blocks, AUX outputs and transition support.")).font(.caption).foregroundStyle(Theme.muted)
            }
            if let snapshot = store.snapshot, !store.simulation {
                Section(store.tr("Detected input IDs")) { ScrollView { LazyVStack(alignment: .leading, spacing: 6) { ForEach(snapshot.inputs) { input in Text("\(input.id)  ·  \(input.name)").font(.system(size: 11, design: .monospaced)) } } }.frame(height: 120) }
            }
        }.formStyle(.grouped)
    }
    private var audioSettings: some View {
        Form {
            Section(store.tr("LTC audio input")) {
                Picker(store.tr("Device"), selection: $store.audioDeviceID) { ForEach(store.audioDevices) { Text($0.name).tag($0.id) } }.disabled(store.ltcActive).onChange(of: store.audioDeviceID) { _, _ in store.audioInputChanged() }
                let count = store.audioDevices.first(where: { $0.id == store.audioDeviceID })?.channels ?? 2
                Picker(store.tr("Input channel"), selection: $store.audioChannel) { ForEach(0..<max(1, count), id: \.self) { Text("Channel \($0 + 1)").tag($0) } }.disabled(store.ltcActive).onChange(of: store.audioChannel) { _, _ in store.audioInputChanged() }
                LabeledContent(store.tr("Project timecode"), value: store.project.frameRate.rawValue)
                HStack { Button(store.tr("Refresh devices")) { store.refreshAudio() }; Button(store.tr(store.ltcActive ? "Stop following LTC" : "Follow LTC")) { store.toggleLTC() }.disabled(store.audioDevices.isEmpty) }
                Button(store.tr(store.ltcMonitoring ? "Stop monitor" : "Enable monitor")) { store.toggleLTCMonitoring() }.disabled(store.ltcActive || store.audioDevices.isEmpty)
                LabeledContent(store.tr("Status"), value: store.ltcStatusText)
                LabeledContent(store.tr("Received LTC")) { ClockDisplay(playback: store.playback, content: .receivedLTC, fontSize: 24).frame(width: 187, height: 31) }
                AudioLevelMeterView(state: store.audioMeter)
                Text(store.tr("The monitor reads incoming LTC without moving the show clock. Follow LTC activates clock control. Stop following before changing the input; monitoring then restarts on the selected card and channel.")).font(.caption).foregroundStyle(Theme.muted)
            }
            Section(store.tr("Timing")) {
                Stepper("Dispatch offset: \(store.project.settings.offsetFrames) frames", value: setting(\.offsetFrames), in: -100...100)
                Text(store.tr("Positive offset sends cues earlier. Calibrate against recorded Program and LTC on the target mixer.")).font(.caption).foregroundStyle(Theme.muted)
                LabeledContent(store.tr("Loss timeout · seconds")) { TextField(store.tr("Seconds"), value: setting(\.ltcTimeoutSeconds), format: .number).frame(width: 80) }
                LabeledContent(store.tr("Holdover limit · seconds")) { TextField(store.tr("0 = unlimited"), value: setting(\.holdoverLimitSeconds), format: .number).frame(width: 80) }
                Text(store.tr("0 means unlimited internal clock continuation after LTC loss.")).font(.caption).foregroundStyle(Theme.muted)
            }
        }.formStyle(.grouped)
    }
    private var policySettings: some View {
        Form {
            Section(store.tr("Operator control")) {
                Picker(store.tr("Manual switch"), selection: setting(\.takeover)) { ForEach(TakeoverPolicy.allCases) { Text(store.tr($0.rawValue)).tag($0) } }
                Picker(store.tr("Timecode jump"), selection: setting(\.seek)) { ForEach(SeekPolicy.allCases) { Text(store.tr($0.rawValue)).tag($0) } }
                Picker(store.tr("LTC returns"), selection: setting(\.relock)) { ForEach(RelockPolicy.allCases) { Text(store.tr($0.rawValue)).tag($0) } }
                Picker(store.tr("Timeline gap / end"), selection: setting(\.gap)) { ForEach(GapPolicy.allCases) { Text(store.tr($0.rawValue)).tag($0) } }
                Toggle(store.tr("Reconnect and resume automatically"), isOn: setting(\.autoReconnect))
                Toggle(store.tr("Allow editing while armed"), isOn: setting(\.editWhileArmed))
                Toggle(store.tr("Select songs from incoming timecode"), isOn: setting(\.autoScene))
            }
            Section(store.tr("Keyboard")) {
                LabeledContent(store.tr("Arm / disarm"), value: "⌘ ⇧ Space")
                LabeledContent(store.tr("Disarm immediately"), value: "⌘ .")
                LabeledContent(store.tr("Internal clock play / stop"), value: "Space")
                LabeledContent(store.tr("Record rehearsal"), value: "⌘ R")
                LabeledContent(store.tr("Resume automation"), value: "⌘ ⇧ R")
                LabeledContent(store.tr("Manual cameras 1–9"), value: "⌘ 1 … ⌘ 9")
                LabeledContent(store.tr("New shot / marker"), value: "⌘ N / ⌘ ⇧ M")
                LabeledContent(store.tr("New project"), value: "⌘ ⇧ N")
                LabeledContent(store.tr("Copy / paste selected shot"), value: "⌘ C / ⌘ V")
                LabeledContent(store.tr("Reverse / pause / forward shuttle"), value: "J / K / L")
                LabeledContent(store.tr("Previous / next frame"), value: "← / →")
                LabeledContent(store.tr("Previous / next cut"), value: "↑ / ↓")
                LabeledContent(store.tr("Timeline zoom in / out"), value: "+ / −")
                LabeledContent(store.tr("Ripple trim previous / next boundary"), value: "Q / W")
                LabeledContent(store.tr("Trim selected shot start / end without ripple"), value: "⌥ Q / ⌥ W")
                Text(store.tr("Timeline editing shortcuts act when the timeline has focus. Text fields keep their normal typing and copy/paste behavior. Opposite J/L presses step the shuttle speed toward 1× before reversing direction."))
                    .font(.caption).foregroundStyle(Theme.muted)
                LabeledContent(store.tr("Minimize"), value: "⌘ M")
            }
        }.formStyle(.grouped)
    }
    private var networkSettings: some View {
        Form {
            Section(store.tr("Local network")) {
                LabeledContent(store.tr("HTTP port")) { TextField(store.tr("Port"), value: $store.remotePort, format: .number).frame(width: 100).disabled(store.remoteEnabled) }
                LabeledContent(store.tr("OSC UDP port")) { TextField(store.tr("Port"), value: $store.oscPort, format: .number).frame(width: 100).disabled(store.remoteEnabled) }
                TextField(store.tr("Access token"), text: $store.remoteToken).disabled(store.remoteEnabled)
                LabeledContent(store.tr("Status"), value: store.tr(store.remoteStatus))
                LabeledContent("HTTP / OSC", value: "\(store.httpReady ? "ready" : "stopped") / \(store.oscReady ? "ready" : "stopped")")
                Button(store.remoteEnabled ? "Stop network server" : "Start network server") { store.toggleRemote() }
                if store.remoteEnabled {
                    Text(store.remoteURL).font(.system(size: 10, design: .monospaced)).textSelection(.enabled)
                    HStack { Button(store.tr("Copy operator link")) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(store.remoteURL, forType: .string) }; Button(store.tr("Open operator page")) { if let url = URL(string: store.remoteURL) { NSWorkspace.shared.open(url) } } }
                }
                Text(store.tr("Open a read-only operator link on a tablet on the same network. Create camera-specific links below; only control tokens can execute commands.")).font(.caption).foregroundStyle(Theme.muted)
            }
            NetworkAccessSettingsView()
            Section(store.tr("Companion / Stream Deck / OSC")) {
                Button(store.tr("Show Companion module")) { store.revealCompanionModule() }
                Text(store.tr("Import the KosaEdit module into Companion to use ARM, REC, LTC and output feedback on Stream Deck.")).font(.caption).foregroundStyle(Theme.muted)
                Button(store.tr("Companion guide · PL")) { store.openCompanionGuide("PL") }
                Button(store.tr("Companion guide · EN")) { store.openCompanionGuide("EN") }
                Text("Companion HTTP action: GET /api/control?token=TOKEN&action=arm\nPOST JSON: {\"action\":\"camera\",\"argument\":2}\nActions: arm, disarm, resume, play, stop, camera, macro, next, previous, select-song, seek, next-marker, previous-marker, record-start, record-stop, ltc-start, ltc-stop\nOSC: /kosa/arm ,s TOKEN · /kosa/camera ,si TOKEN 2\nMacro indices are zero-based.").font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
            }
            Section(store.tr("MIDI")) {
                Button(store.midiEnabled ? "Disable MIDI control" : "Enable MIDI control") { store.toggleMIDI() }
                Text(store.tr("MIDI input: KosaEdit Input, plus physical sources connected when enabled. Note On 0–39 → cameras 1–40; 60 arm, 61 disarm, 62 play, 63 stop, 64 resume, 65 next song. Velocity 0 is ignored.")).font(.caption).foregroundStyle(Theme.muted)
            }
        }.formStyle(.grouped)
    }
    private var referenceSettings: some View { ReferenceMediaPanelView() }
    private var cameraSettings: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button(store.tr("Shot name lists")) { store.showSettings = false; store.openShotNameLists() }
                Button(store.tr("Shot description lists")) { store.showSettings = false; store.openShotDescriptionLists() }
                    .accessibilityIdentifier("settings-shot-description-lists")
                Spacer(minLength: 0)
            }.controlSize(.small).padding(12)
            Divider()
            SourcesPanelView(showsRecordingTitles: true)
        }
    }
    private var captureSettings: some View {
        Form {
            Section(store.tr("Live capture")) {
                Picker(store.tr("Capture device"), selection: $store.captureSourceID) {
                    ForEach(store.captureSources) { Text("\($0.name) · \($0.backend.rawValue)").tag($0.id) }
                }.disabled(store.captureActive || store.captureBusy)
                if store.captureSources.first(where: { $0.id == store.captureSourceID })?.backend == .deckLink {
                    Picker(store.tr("Input"), selection: $store.captureConnection) { ForEach(CaptureConnection.allCases) { Text($0.label).tag($0) } }.disabled(store.captureActive || store.captureBusy)
                    Picker(store.tr("Initial signal format"), selection: $store.captureMode) {
                        Text("1080p25").tag(UInt32(0x48703235)); Text("1080p30").tag(UInt32(0x48703330)); Text("1080p50").tag(UInt32(0x48703530)); Text("1080p59.94").tag(UInt32(0x48703539)); Text("1080i50").tag(UInt32(0x48693530)); Text("720p50").tag(UInt32(0x68703530))
                    }.disabled(store.captureActive || store.captureBusy)
                }
                if store.captureSources.first(where: { $0.id == store.captureSourceID })?.backend == .avFoundation {
                    Picker(store.tr("Capture audio input"), selection: $store.captureAudioDeviceID) {
                        Text(store.tr("No audio · video only")).tag("")
                        ForEach(store.captureAudioDevices) { Text($0.name).tag($0.id) }
                    }.disabled(store.captureActive || store.captureBusy)
                    Text(store.tr("Select the capture card audio or a separate sound input. This choice is independent of the LTC input.")).font(.caption).foregroundStyle(Theme.muted)
                } else {
                    Text(store.tr("Audio: embedded SDI/HDMI · stereo 48 kHz")).font(.caption).foregroundStyle(Theme.muted)
                }
                HStack {
                    Button(store.tr("Refresh devices")) { store.refreshCapture() }.disabled(store.captureBusy)
                    Button(store.tr(store.captureBusy ? "Starting…" : store.captureActive ? "Stop capture" : "Start capture")) { store.toggleCapture() }.disabled(store.captureBusy || store.captureSources.isEmpty)
                }
                LabeledContent(store.tr("Status"), value: store.tr(store.captureBusy ? "Starting…" : store.captureActive ? "Running" : "Stopped"))
                if store.captureSources.isEmpty { Text(store.tr("No video input detected. Connect a camera or capture card and refresh.")).foregroundStyle(.orange) }
                Text(store.tr("DeckLink supports Blackmagic SDI/HDMI inputs. AVFoundation supports the laptop camera, Continuity Camera and compatible USB/UVC capture devices exposed by macOS. Vendor drivers may be required. The preview appears in the inspector.")).font(.caption).foregroundStyle(Theme.muted)
                CapturePreviewView(state: store.capturePreview, maximumHeight: 180)
            }
            Section(store.tr("Video and audio recording")) {
                CaptureRecordingControls()
                Text(store.tr("Stop capture or quit to finalize the recording. Format changes, timestamp errors and overload are reported. A/V recording is separate from timeline REC.")).font(.caption).foregroundStyle(Theme.muted)
            }
            Section(store.tr("Audio file recording")) { AudioRecordingPanelView() }
            CaptureRecordingSettingsSection()
        }.formStyle(.grouped).onAppear { store.refreshCapture() }
    }
}

/// Text remains a draft while typing; validation belongs to the commit. This
/// allows deleting/replacing a name and writing spaces between its words.
struct SongNameSettingsField: View {
    @EnvironmentObject private var store: AppStore
    let sceneID: UUID
    @State private var draft = ""
    @FocusState private var focused: Bool
    private var savedName: String { store.project.scenes.first { $0.id == sceneID }?.name ?? "" }
    var body: some View {
        TextField(store.tr("Name"), text: $draft).focused($focused).disabled(!store.canEdit)
            .onAppear { draft = savedName }
            .onSubmit { commit() }
            .onChange(of: focused) { wasFocused, isFocused in if wasFocused && !isFocused { commit() } }
            .onChange(of: savedName) { _, name in if !focused { draft = name } }
            .onDisappear { if focused { commit() } }
    }
    private func commit() {
        guard let song = store.project.scenes.first(where: { $0.id == sceneID }) else { return }
        if store.updateSetlistSong(sceneID, edit: .init(name: draft, startFrame: song.startFrame, durationFrames: song.durationFrames,
                                                     bpm: song.bpm, timingMode: .boundariesOnly)) {
            draft = store.project.scenes.first { $0.id == sceneID }?.name ?? draft
        }
    }
}
