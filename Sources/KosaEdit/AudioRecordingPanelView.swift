import AppKit
import SwiftUI
import KosaCore
import KosaHardware

struct AudioRecordingPanelView: View {
    @EnvironmentObject var store: AppStore
    var body: some View { AudioRecordingControls(state: store.audioRecording).environmentObject(store) }
}

private struct AudioRecordingControls: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var state: AudioRecordingState
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(store.tr("Audio file recording")).fontWeight(.semibold)
            Text(store.tr("LTC signal WAV")).font(.caption).foregroundStyle(Theme.muted)
            Button(store.tr(state.ltcStatus.isActive ? "Stop LTC recording" : "Record received LTC…")) { store.toggleLTCFileRecording() }
                .disabled(state.ltcStatus.phase == .finishing || (!state.ltcStatus.isActive && (!store.ltcMonitoring || store.isProjectLocked)))
            recordingStatus(state.ltcStatus)
            Divider()
            Text(store.tr("Independent audio + timecode metadata")).font(.caption).foregroundStyle(Theme.muted)
            Picker(store.tr("Audio recording input"), selection: Binding(get: { store.audioRecordingDevice?.uid ?? "" }, set: { uid in
                guard let device = store.audioDevices.first(where: { $0.uid == uid }) else { return }
                var value = state.configuration; value.deviceUID = device.uid; value.deviceName = device.name
                value.channel = min(value.channel, max(0, device.channels - 1)); value.channelCount = min(value.channelCount, max(1, device.channels - value.channel))
                store.setAudioRecordingOptions(value)
            })) {
                Text(store.tr("Choose audio input")).tag("")
                ForEach(store.audioDevices) { device in Text(device.name).tag(device.uid) }
            }.disabled(state.audioStatus.isActive || store.isProjectLocked)
            HStack {
                Picker(store.tr("First channel"), selection: Binding(get: { state.configuration.channel }, set: { channel in
                    var value = state.configuration; value.channel = channel
                    if let device = store.audioRecordingDevice { value.channelCount = min(value.channelCount, max(1, device.channels - channel)) }
                    store.setAudioRecordingOptions(value)
                })) { ForEach(0..<max(1, store.audioRecordingDevice?.channels ?? 1), id: \.self) { Text("\($0 + 1)").tag($0) } }
                Picker(store.tr("Channels"), selection: Binding(get: { state.configuration.channelCount }, set: { count in var value = state.configuration; value.channelCount = count; store.setAudioRecordingOptions(value) })) {
                    Text(store.tr("Mono")).tag(1)
                    if (store.audioRecordingDevice?.channels ?? 0) - state.configuration.channel >= 2 { Text(store.tr("Stereo")).tag(2) }
                }
            }.disabled(state.audioStatus.isActive || store.isProjectLocked)
            Button(store.tr(state.audioStatus.isActive ? "Stop audio recording" : "Record audio + timecode…")) { store.toggleIndependentAudioRecording() }
                .disabled(state.authorizationPending || state.audioStatus.phase == .finishing || (!state.audioStatus.isActive && (store.audioRecordingDevice == nil || store.isProjectLocked)))
            recordingStatus(state.audioStatus)
            Toggle(store.tr("Automatically place finished audio by timecode"), isOn: Binding(
                get: { state.configuration.automaticallyPlaceOnTimeline },
                set: { var value = state.configuration; value.automaticallyPlaceOnTimeline = $0; store.setAudioRecordingOptions(value) }))
                .disabled(state.audioStatus.isActive || store.isProjectLocked)
            if state.lastCompletedPlacement != nil || state.pendingPlacement != nil {
                ViewThatFits(in: .horizontal) {
                    HStack { placementButton; replacementButton }
                    VStack(alignment: .leading) { placementButton; replacementButton }
                }
            }
            if !state.placementQueue.isEmpty {
                Text(String(format: store.tr("Recordings waiting for timeline placement: %d"), state.placementQueue.count))
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            if state.placementBusy { HStack { ProgressView().controlSize(.small); Text(store.tr("Placing recorded audio on the timeline…")) }.font(.caption) }
            if !state.placementMessage.isEmpty {
                Text(store.tr(state.placementMessage)).font(.caption).foregroundStyle(Theme.muted).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            Text(store.tr("Audio REC has its own Start/Stop. Switcher REC does not control this recording.")).font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            Text(store.tr("WAV: 24-bit PCM at the input device's sample rate. BWF metadata describes the first sample; later timeline jumps are logged in the JSON sidecar.")).font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }.font(.system(size: 11)).buttonStyle(DockPanelActionStyle())
    }
    private var placementButton: some View {
        Button(store.tr("Place recorded audio")) { store.placeLastRecordedAudio() }
            .disabled(state.placementBusy || !store.canEdit || store.recording || store.projectDocumentActivity.isBusy)
    }
    private var replacementButton: some View {
        Button(store.tr("Replace audio in selected song")) { store.placeLastRecordedAudio(replaceSelectedSong: true) }
            .disabled(state.placementBusy || state.lastCompletedPlacement == nil || store.sceneID == nil || !store.canEdit || store.recording || store.projectDocumentActivity.isBusy)
    }
    @ViewBuilder private func recordingStatus(_ status: PCMRecordingStatus) -> some View {
        if status.phase != .idle {
            HStack(alignment: .firstTextBaseline) {
                Circle().fill(status.isActive ? Theme.red : (status.phase == .failed ? .orange : Theme.green)).frame(width: 8, height: 8)
                Text(store.tr(status.phase == .waitingForSamples ? "Waiting for audio samples" : status.phase == .recording ? "Recording audio" : status.phase == .finishing ? "Finishing recording…" : status.phase == .completed ? "Recording saved" : "Recording failed"))
                Spacer(minLength: 3)
                Text(String(format: "%02d:%02d", Int(status.elapsedSeconds) / 60, Int(status.elapsedSeconds) % 60)).monospacedDigit()
            }
            if let url = status.url {
                HStack(alignment: .top) {
                    Text(url.lastPathComponent).fixedSize(horizontal: false, vertical: true).help(url.path)
                    if !status.isActive { Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: { Image(systemName: "folder") }.help(store.tr("Show recording in Finder")) }
                }.font(.caption)
            }
            if status.sampleRate > 0 { Text("\(status.channels) ch · \(Int(status.sampleRate)) Hz · PCM 24 bit · \(ByteCountFormatter.string(fromByteCount: status.bytesWritten, countStyle: .file))").font(.caption).foregroundStyle(Theme.muted) }
            if let timecode = status.firstSampleTimecode { Text(store.tr("First sample TC") + ": " + timecode + " · " + store.tr(status.clock ?? "Internal clock")).font(.caption).monospacedDigit() }
            if !status.message.isEmpty, status.phase == .failed { Text(store.tr(status.message)).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
        }
    }
}
