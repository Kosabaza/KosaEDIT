import SwiftUI

@MainActor struct AudioReferenceBatchMatchView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var state: AudioReferenceBatchMatchState
    @State private var selectedSongID: UUID?
    init(state: AudioReferenceBatchMatchState? = nil) { _state = StateObject(wrappedValue: state ?? AudioReferenceBatchMatchState()) }
    private var selected: AudioReferenceBatchRow? { state.rows.first { $0.id == selectedSongID } }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(store.tr("Match video to setlist"), systemImage: "waveform").font(.title2.bold())
                Spacer()
                Button(store.tr("Done")) { state.cancel(); dismiss() }.disabled(state.applying)
            }
            Text(store.tr("Analyse one concert soundtrack for selected songs. Preview each result, then apply reviewed segments together in one Undo step."))
                .font(.callout).foregroundStyle(Theme.muted)
            HStack {
                VStack(alignment: .leading) {
                    Text(store.tr("Long reference video")).font(.caption.bold())
                    Text(state.videoPath.isEmpty ? store.tr("Choose a file…") : URL(fileURLWithPath: state.videoPath).lastPathComponent)
                        .lineLimit(1).help(state.videoPath)
                }
                Spacer()
                Button(store.tr("Choose video…")) { state.chooseVideo() }
                Button(store.tr("Playback proxy…")) { state.chooseVideo(proxy: true) }
                if !state.proxyPath.isEmpty {
                    Text(URL(fileURLWithPath: state.proxyPath).lastPathComponent).font(.caption).lineLimit(1).help(state.proxyPath)
                    Button(store.tr("Clear proxy")) { state.proxyPath = ""; state.clearResults() }
                }
            }.disabled(state.busy || state.applying)
            HStack {
                Text(store.tr("Offset from song audio In (s)"))
                TextField("0", value: $state.queryOffsetSeconds, format: .number).frame(width: 65)
                Text(store.tr("Analyse (s)"))
                TextField("60", value: $state.queryLengthSeconds, format: .number).frame(width: 65)
                Spacer()
                Button(store.tr("Reload setlist")) { state.load(project: store.project, session: store.documentSessionID) }
            }.font(.caption).disabled(state.busy || state.applying)
            Text(store.tr("Use a full-length proxy aligned to the original video. The first audio track is analysed; LTC-only sources are excluded. Similarity is not a probability."))
                .font(.caption).foregroundStyle(Theme.muted)
            HSplitView {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(state.rows) { row in
                            HStack(alignment: .top, spacing: 9) {
                                Toggle(store.tr("Include song"), isOn: Binding(get: { state.includedSongIDs.contains(row.id) }, set: { value in
                                    if value { state.includedSongIDs.insert(row.id) } else { state.includedSongIDs.remove(row.id) }
                                })).labelsHidden().disabled(state.busy || state.applying || row.unavailableReason != nil)
                                Button { selectedSongID = row.id } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(row.name).font(.headline)
                                        Text(store.tc(row.start)).monospacedDigit().font(.caption)
                                        Text(store.tr(row.unavailableReason ?? (state.appliedSongIDs.contains(row.id) ? "Applied" : row.message)))
                                            .font(.caption).foregroundStyle(row.unavailableReason == nil ? Theme.muted : .orange)
                                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                if row.reviewed && !state.appliedSongIDs.contains(row.id) {
                                    Toggle(store.tr("Apply"), isOn: Binding(get: { state.applySongIDs.contains(row.id) }, set: { value in
                                        if value { state.applySongIDs.insert(row.id) } else { state.applySongIDs.remove(row.id) }
                                    })).disabled(state.busy || state.applying)
                                }
                            }.padding(9).background(selectedSongID == row.id ? Theme.accent.opacity(0.18) : Theme.inset,
                                                        in: RoundedRectangle(cornerRadius: 6))
                        }
                    }.padding(5)
                }.frame(minWidth: 300, idealWidth: 370)
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if let row = selected {
                            Text(row.name).font(.headline)
                            if let audio = row.audio { Text(URL(fileURLWithPath: audio.path).lastPathComponent).font(.caption).foregroundStyle(Theme.muted) }
                            if let result = row.result {
                                Text(store.tr("Analysis step: 32 ms. Microphone delay, reverberation and clock drift may require manual trimming. Verify the picture before applying."))
                                    .font(.caption).foregroundStyle(Theme.muted)
                                ForEach(result.candidates) { candidate in
                                    Button { state.chooseCandidate(songID: row.id, candidateID: candidate.id) } label: {
                                        HStack {
                                            Image(systemName: candidate.id == row.candidateID ? "largecircle.fill.circle" : "circle")
                                            Text(String(format: "%02d:%02d:%06.3f", Int(candidate.sourceInSeconds) / 3600,
                                                Int(candidate.sourceInSeconds) / 60 % 60, candidate.sourceInSeconds.truncatingRemainder(dividingBy: 60))).monospacedDigit()
                                            Spacer()
                                            Text(String(format: "%.0f%%", candidate.similarity * 100)).monospacedDigit()
                                        }
                                    }.disabled(state.busy || state.applying || state.appliedSongIDs.contains(row.id))
                                }
                                if row.candidate != nil {
                                    Button(store.tr("Preview candidate")) { state.preview(songID: row.id) }
                                        .disabled(state.busy || state.applying || state.appliedSongIDs.contains(row.id))
                                }
                                if result.ambiguous || row.candidate?.tentative == true {
                                    Text(store.tr("Tentative · verify manually")).font(.caption).foregroundStyle(.orange)
                                }
                            } else { Text(store.tr(row.unavailableReason ?? row.message)).foregroundStyle(Theme.muted) }
                        } else { Text(store.tr("Select a song to review its candidates.")).foregroundStyle(Theme.muted) }
                        if let player = state.previewPlayer {
                            if let preview = state.rows.first(where: { $0.id == state.previewSongID }) {
                                Text(store.tr("Preview") + " · " + preview.name).font(.caption.bold())
                            }
                            AudioMatchPreviewView(player: player, translate: store.tr)
                            Text(store.tr("Preview starts muted. Player controls do not move the project playhead.")).font(.caption).foregroundStyle(Theme.muted)
                        }
                    }.padding(8)
                }.frame(minWidth: 380)
            }.frame(minHeight: 270)
            if state.busy { ProgressView(value: state.progress); Text(store.tr(state.phase)).font(.caption) }
            if !state.message.isEmpty {
                Text(store.tr(state.message)).font(.caption).foregroundStyle(Theme.muted).lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Text(String(format: store.tr("%d songs selected · %d reviewed for Apply"), state.includedSongIDs.count, state.reviewedSelection.count)).font(.caption)
                Spacer()
                if state.busy { Button(store.tr("Cancel analysis")) { state.cancelAnalysis() } }
                else { Button(store.tr("Analyse selected songs")) { state.analyse(store: store) }.disabled(state.applying || state.includedSongIDs.isEmpty || state.videoPath.isEmpty || store.recording || store.projectDocumentActivity.isBusy) }
                Button(store.tr("Apply reviewed selection")) { state.apply(store: store) }
                    .buttonStyle(.borderedProminent).disabled(state.busy || state.applying || !store.canApplyReferenceBatchMatches(state.reviewedSelection))
                if state.applying { ProgressView().controlSize(.small) }
            }
        }.padding(18).frame(minWidth: 900, idealWidth: 1100, minHeight: 620, idealHeight: 760).background(Theme.background)
            .onAppear {
                if state.projectID == nil { state.load(project: store.project, session: store.documentSessionID) }
                selectedSongID = state.rows.first?.id
            }
            .onChange(of: store.documentSessionID) { _, _ in state.invalidate(); selectedSongID = nil }
            .onChange(of: state.queryOffsetSeconds) { _, _ in if !state.busy { state.clearResults() } }
            .onChange(of: state.queryLengthSeconds) { _, _ in if !state.busy { state.clearResults() } }
            .onDisappear { state.pausePreview(); Task { @MainActor in state.cancel() } }
    }
}
