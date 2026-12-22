import SwiftUI
import AppKit

struct CaptureRecordingControls: View {
    @EnvironmentObject var store: AppStore
    private var statusText: String {
        switch store.captureRecordingStatus.phase {
        case .idle: return store.captureActive && !store.captureBusy ? "Ready to record" : "Start capture before recording."
        case .waitingForSamples: return store.captureRecordingStatus.recordsAudio ? "Waiting for video and audio" : "Waiting for video"
        case .recording: return store.captureRecordingStatus.recordsAudio ? "Recording video + audio" : "Recording video"
        case .finishing: return "Finishing recording…"
        case .completed: return "Recording saved"
        case .failed: return "Recording failed"
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ViewThatFits(in: .horizontal) {
                HStack { recordingState; Spacer(minLength: 8); elapsedTime }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 5) { recordingState; elapsedTime }
            }
            Button { store.toggleCaptureRecording() } label: { Text(store.tr(store.captureRecordingStatus.isActive ? "Stop video recording" : store.captureRecordingIncludesAudio ? "Record video + audio…" : "Record video…")).fixedSize(horizontal: false, vertical: true) }
                .disabled(store.captureRecordingBusy || store.captureRecordingStatus.phase == .finishing || (!store.captureRecordingStatus.isActive && !store.canStartCaptureRecording))
            if !store.captureRecordingStatus.isActive, !store.captureRecordingIncludesAudio {
                Text(store.tr(store.captureRecordingOptions.audioChannels == .none ? "Video only. Change Recorded audio channels to include sound." : "Video only. Select a capture audio input to include sound.")).font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            if let url = store.captureRecordingStatus.url {
                HStack(alignment: .top) {
                    Text(url.lastPathComponent).fixedSize(horizontal: false, vertical: true).help(url.path)
                    if store.captureRecordingStatus.phase == .completed { Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: { Image(systemName: "folder") }.help(store.tr("Show recording in Finder")) }
                }.font(.caption)
            }
            if store.captureRecordingStatus.videoWidth > 0 {
                Text("\(store.captureRecordingStatus.videoWidth)×\(store.captureRecordingStatus.videoHeight) · \(store.captureRecordingStatus.codec.rawValue) · " + (store.captureRecordingStatus.recordsAudio ? "\(store.captureRecordingStatus.audioChannels) ch / \(Int(store.captureRecordingStatus.audioSampleRate)) Hz" : store.tr("Video only")))
                    .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .top) {
                Text(store.tr("Written") + ": " + ByteCountFormatter.string(fromByteCount: store.captureRecordingStatus.bytesWritten, countStyle: .file))
                if let free = store.captureRecordingStatus.freeDiskBytes { Text(store.tr("Free disk") + ": " + ByteCountFormatter.string(fromByteCount: free, countStyle: .file)) }
            }.font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            if store.captureRecordingStatus.isActive, store.captureRecordingStatus.queuedBytes > 8 * 1024 * 1024 {
                Text("\(store.tr("Encoder queue")): \(store.captureRecordingStatus.queuedSamples) · \(ByteCountFormatter.string(fromByteCount: Int64(store.captureRecordingStatus.queuedBytes), countStyle: .memory))").font(.caption).foregroundStyle(.orange)
            }
            if !store.captureRecordingStatus.message.isEmpty { Text(store.captureRecordingStatus.message).foregroundStyle(.orange).font(.caption).fixedSize(horizontal: false, vertical: true) }
        }
    }
    private var recordingState: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: "record.circle").foregroundStyle(store.captureRecordingStatus.isActive ? Theme.red : Theme.muted)
            Text(store.tr(statusText)).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
        }
    }
    private var elapsedTime: some View {
        Text(String(format: "%02d:%02d:%02d", Int(store.captureRecordingStatus.elapsedSeconds) / 3600, Int(store.captureRecordingStatus.elapsedSeconds) / 60 % 60, Int(store.captureRecordingStatus.elapsedSeconds) % 60)).monospacedDigit()
    }
}

struct CaptureStatusPanelView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 9) {
                ViewThatFits(in: .horizontal) {
                    HStack { captureState; Spacer(minLength: 8); settingsButton }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 6) { captureState; settingsButton }
                }
                if let device = store.captureSources.first(where: { $0.id == store.captureSourceID }) { Text(device.name).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true) }
                CaptureRecordingControls()
                DisclosureGroup(store.tr("Audio file recording")) { AudioRecordingPanelView() }
                CapturePreviewView(state: store.capturePreview, maximumHeight: 220)
            }.font(.system(size: 11)).padding(10).frame(maxWidth: .infinity, alignment: .leading)
        }.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity).background(Theme.panel).buttonStyle(DockPanelActionStyle())
    }
    private var captureState: some View {
        HStack(spacing: 5) { Circle().fill(store.captureActive ? Theme.green : Theme.muted).frame(width: 8, height: 8); Text(store.tr(store.captureActive ? "Capture running" : "Capture stopped")).fixedSize(horizontal: false, vertical: true) }
    }
    private var settingsButton: some View { Button(store.tr("Settings")) { store.openSettings(.capture) } }
}
