import SwiftUI

/// Uses the reference player's private route; it never changes macOS audio.
struct ReferenceAudioControls: View {
    @EnvironmentObject private var store: AppStore
    var compact = false
    private var outputIsUnavailable: Bool {
        !store.referenceAudioOutputUID.isEmpty && !store.audioOutputs.contains { $0.id == store.referenceAudioOutputUID }
    }
    private var displayedVolume: Double {
        store.referenceAudioVolume.isFinite ? min(1, max(0, store.referenceAudioVolume)) : 1
    }
    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 9) {
            if compact {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { muteButton; volume; output }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 8) { HStack(spacing: 12) { muteButton; volume }; output }
                }
            } else {
                muteButton
                volume
                output
            }
            if store.playbackSpeed < 0 {
                Text(store.tr("Reverse playback is muted")).foregroundStyle(Theme.muted)
            }
            if store.playbackSpeed > 0 && store.referenceAudioUsesFramePreview {
                Text(store.tr("Fast reference playback is muted for this codec")).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            if store.referenceSelectedAudioHasTrack == false {
                Label(store.tr("No audio track in playback media"), systemImage: "speaker.slash").foregroundStyle(.orange)
            }
            if !store.referenceSelectedAudioMessage.isEmpty && store.referenceSelectedAudioMessage != "Reference media has no audio track." {
                Text(store.tr(store.referenceSelectedAudioMessage)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            if store.mediaMessage == "Reference media is not playable. Create a playback proxy." {
                Text(store.tr(store.mediaMessage)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            ReferenceAudioContinuityControls(store: store, state: store.referenceSelectedAudioSynchronization)
        }.font(.caption)
            .onAppear { store.refreshAudioOutputs() }
    }
    private var muteButton: some View {
        Toggle(isOn: $store.mediaMuted) {
            Label(store.tr(store.mediaMuted ? "Unmute reference audio" : "Mute reference audio"),
                  systemImage: store.mediaMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
        }.toggleStyle(.button)
    }
    private var volume: some View {
        HStack(spacing: 7) {
            Text(store.tr("Volume"))
            Slider(value: Binding(get: { displayedVolume }, set: { store.referenceAudioVolume = $0 }), in: 0...1)
                .frame(minWidth: 70, idealWidth: 110, maxWidth: 180)
                .accessibilityLabel(store.tr("Reference audio volume"))
            Text("\(Int((displayedVolume * 100).rounded()))%")
                .monospacedDigit().frame(width: 38, alignment: .trailing)
        }
    }
    private var output: some View {
        HStack(alignment: .center, spacing: 7) {
            Picker(store.tr("Audio output"), selection: $store.referenceAudioOutputUID) {
                Text(store.tr("System default")).tag("")
                ForEach(store.audioOutputs) { device in Text(device.name).tag(device.id) }
                if outputIsUnavailable {
                    Text(store.tr("Selected output unavailable")).tag(store.referenceAudioOutputUID)
                }
            }.frame(minWidth: 0, maxWidth: .infinity)
            Button { store.refreshAudioOutputs() } label: { Image(systemName: "arrow.clockwise") }
                .help(store.tr("Refresh audio outputs"))
        }.help(store.tr("Only reference playback uses this output. The macOS default and LTC input are unchanged."))
    }
}

private struct ReferenceAudioContinuityControls: View {
    let store: AppStore
    @ObservedObject var state: ReferenceAudioSynchronizationState
    var body: some View {
        HStack(spacing: 8) {
            if state.buffering {
                Text(store.tr("Reference preview is buffering")).foregroundStyle(Theme.muted)
            } else if state.canResync && state.needsResync, let offset = state.offsetSeconds {
                Text(store.tr("Reference offset") + String(format: " · %+.1f s", offset))
                    .monospacedDigit().foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            Button(store.tr("Resync reference")) { store.resynchronizeReferenceMedia() }
                .disabled(!state.canResync)
                .help(store.tr("Align reference media with the show clock without changing the timeline or mixer."))
        }
    }
}
