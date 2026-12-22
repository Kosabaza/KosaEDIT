import SwiftUI

struct AudioReferenceMatchView: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject var state: AudioReferenceMatchState
    @State private var expanded: Bool
    @State private var showSetlistMatch = false
    init(state: AudioReferenceMatchState, initiallyExpanded: Bool = false) {
        self.state = state; _expanded = State(initialValue: initiallyExpanded)
    }
    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 9) {
                Button(store.tr("Match video to whole setlist…")) { showSetlistMatch = true }
                    .disabled(store.project.scenes.isEmpty || store.projectDocumentActivity.isBusy || store.recording)
                if store.scene == nil {
                    Text(store.tr("Select or add a song before matching its video segment."))
                        .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
                Text(store.tr("Find the song in a full concert video by comparing soundtracks. Use recordings of the same performance. Nothing changes until Apply."))
                    .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                fileRow(title: "Reference audio", path: state.audioPath, video: false)
                fileRow(title: "Long reference video", path: state.videoPath, video: true)
                ViewThatFits(in: .horizontal) {
                    HStack { queryFields }
                    VStack(alignment: .leading) { queryFields }
                }
                Text(store.tr("The first audio track is analysed. LTC-only files are excluded. Up to 6 hours of video; a 4–90 second reference section. Similarity is not a probability or a guarantee."))
                    .font(.caption2).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                ViewThatFits(in: .horizontal) {
                    HStack { analysisActions }
                    VStack(alignment: .leading) { analysisActions }
                }
                if state.busy {
                    ProgressView(value: state.progress)
                    Text(store.tr(state.phase)).font(.caption)
                }
                if let result = state.result {
                    Text(store.tr("Analysis step: 32 ms. Microphone delay, reverberation and clock drift may require manual trimming. Verify the picture before applying."))
                        .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                    ForEach(result.candidates) { candidate in
                        Button {
                            state.selectedCandidateID = candidate.id; state.cancelPreview()
                        } label: {
                            HStack {
                                Image(systemName: state.selectedCandidateID == candidate.id ? "largecircle.fill.circle" : "circle")
                                Text(String(format: "%02d:%02d:%06.3f", Int(candidate.sourceInSeconds) / 3600, Int(candidate.sourceInSeconds) / 60 % 60, candidate.sourceInSeconds.truncatingRemainder(dividingBy: 60)))
                                    .monospacedDigit()
                                Spacer(minLength: 3)
                                VStack(alignment: .trailing, spacing: 1) {
                                    Text(store.tr("Similarity") + " " + String(format: "%.0f%%", candidate.similarity * 100)).monospacedDigit()
                                    if candidate.tentative { Text(store.tr("Tentative · verify manually")).font(.caption2).foregroundStyle(Theme.muted) }
                                }
                            }.font(.caption)
                        }.buttonStyle(.plain).padding(7).background(state.selectedCandidateID == candidate.id ? Theme.accent.opacity(0.18) : Theme.border.opacity(0.4), in: RoundedRectangle(cornerRadius: 5))
                    }
                    if state.selected != nil {
                        ViewThatFits(in: .horizontal) {
                            HStack { resultActions }
                            VStack(alignment: .leading) { resultActions }
                        }
                    }
                }
                if let player = state.previewPlayer {
                    AudioMatchPreviewView(player: player, translate: store.tr)
                    Text(store.tr("Preview starts muted. Player controls do not move the project playhead."))
                        .font(.caption2).foregroundStyle(Theme.muted)
                }
                if !state.message.isEmpty {
                    Text(store.tr(state.message)).font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                }
            }.padding(.top, 8)
        } label: {
            Label(store.tr("Match video by audio"), systemImage: "waveform").font(.headline)
        }
        .onAppear { if state.videoPath.isEmpty && state.audioPath.isEmpty { state.loadSelection(store.scene) } }
        .onChange(of: store.documentSessionID) { _, _ in state.invalidate(); state.loadSelection(store.scene) }
        // Do not publish model changes while SwiftUI is dismantling this graph.
        .onDisappear { state.pausePreview() }
        .sheet(isPresented: $showSetlistMatch) { AudioReferenceBatchMatchView().environmentObject(store) }
    }
    private var queryFields: some View {
        Group {
            HStack(spacing: 5) {
                Text(store.tr("Audio In (s)"))
                TextField("", value: $state.queryInSeconds, format: .number.precision(.fractionLength(0...3))).frame(width: 76)
            }
            HStack(spacing: 5) {
                Text(store.tr("Analyse (s)"))
                TextField("", value: $state.queryLengthSeconds, format: .number.precision(.fractionLength(0...1))).frame(width: 62)
            }
        }.font(.caption).disabled(state.busy)
    }
    @ViewBuilder private var analysisActions: some View {
        Button(store.tr("Use selected song")) { state.loadSelection(store.scene) }.disabled(state.busy || store.scene == nil)
        if state.busy { Button(store.tr("Cancel analysis")) { state.cancel() } }
        else {
            Button(store.tr("Analyse soundtracks")) { store.analyseReferenceAudioMatch(state) }
                .disabled(store.scene == nil || state.audioPath.isEmpty || state.videoPath.isEmpty || store.projectDocumentActivity.isBusy || store.recording)
        }
    }
    @ViewBuilder private var resultActions: some View {
        Button(store.tr("Preview candidate")) { state.preview() }
        Button(store.tr("Apply matched segment")) { _ = store.applyReferenceAudioMatch(state) }
            .disabled(!store.canApplyReferenceAudioMatch(state))
    }
    private func fileRow(title: String, path: String, video: Bool) -> some View {
        HStack(alignment: .top, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(store.tr(title)).font(.caption.weight(.semibold))
                Text(path.isEmpty ? store.tr("Choose a file…") : URL(fileURLWithPath: path).lastPathComponent)
                    .font(.caption).foregroundStyle(Theme.muted).lineLimit(2).help(path)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button { state.chooseFile(video: video) } label: { Image(systemName: "folder") }
                .help(store.tr("Choose a file…")).disabled(state.busy)
        }
    }
}
