import SwiftUI
import KosaCore

/// A recording belongs to this song, independent of its LTC source and video.
struct SongAudioAttachmentView: View {
    @EnvironmentObject private var store: AppStore
    let sceneID: UUID
    private var scene: ShowScene? { store.project.scenes.first { $0.id == sceneID } }
    private var editable: Bool { store.canEdit && !store.recording && !store.projectDocumentActivity.isBusy }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(store.tr("Song audio recording")).font(.headline)
            if let clip = scene?.effectiveAudioClip {
                let path = clip.path
                Text(URL(fileURLWithPath: path).lastPathComponent)
                    .font(.caption).fixedSize(horizontal: false, vertical: true).textSelection(.enabled).help(path)
                if !FileManager.default.fileExists(atPath: path) {
                    Label(store.tr("Song audio file is missing. Relink the recording."), systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 9) {
                    Button(store.tr("Replace / relink audio…")) { store.importSongAudio(sceneID: sceneID) }
                    Button(store.tr("Remove song audio")) { store.removeSongAudio(sceneID: sceneID) }
                }.disabled(!editable)
                SongAudioPlacementFields(sceneID: sceneID, clip: clip).id(store.documentSessionID).disabled(!editable)
            } else {
                Text(store.tr("No song audio recording")).font(.caption).foregroundStyle(.secondary)
                Button(store.tr("Attach audio recording…")) { store.importSongAudio(sceneID: sceneID) }.disabled(!editable)
            }
            Picker(store.tr("Listening source"), selection: Binding(
                get: { scene?.audioPlaybackSource ?? .automatic },
                set: { store.setSongAudioSource($0, sceneID: sceneID) })) {
                Text(store.tr("Automatic — song audio if attached")).tag(ReferenceAudioSource.automatic)
                Text(store.tr("Song audio recording")).tag(ReferenceAudioSource.songAudio)
                Text(store.tr("Reference video audio")).tag(ReferenceAudioSource.videoAudio)
            }.disabled(!editable)
            Text(store.tr("Audio follows its timeline start and source In/Out. Song duration and video In/Out stay unchanged. Only the selected source is heard."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if store.songAudioImportingID == sceneID {
                HStack { ProgressView().controlSize(.small); Text(store.tr(store.songAudioImportMessage)).font(.caption) }
            }
            if store.sceneID == sceneID, !store.referenceSelectedAudioMessage.isEmpty {
                Text(store.tr(store.referenceSelectedAudioMessage)).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SongAudioPlacementFields: View {
    @EnvironmentObject var store: AppStore
    let sceneID: UUID
    let clip: ReferenceAudioClip
    @State private var start = ""
    @State private var sourceIn = ""
    @State private var sourceOut = ""
    @State private var projectID: UUID?
    @State private var documentSessionID: UUID?
    @State private var expectedClip: ReferenceAudioClip?
    @State private var expectedFrameRate: FrameRate?
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField(store.tr("Audio timeline start TC"), text: $start).textFieldStyle(.roundedBorder).onSubmit(apply)
            HStack {
                TextField(store.tr("Audio Source In (s)"), text: $sourceIn).textFieldStyle(.roundedBorder).onSubmit(apply)
                TextField(store.tr("Audio Source Out (s, optional)"), text: $sourceOut).textFieldStyle(.roundedBorder).onSubmit(apply)
            }
            Button(store.tr("Apply audio placement"), action: apply)
        }.font(.caption).onAppear(perform: load).onChange(of: clip) { _, _ in load() }
            .onChange(of: store.project.frameRate) { _, _ in load() }
    }
    private func load() {
        projectID = store.project.id; documentSessionID = store.documentSessionID
        expectedClip = clip; expectedFrameRate = store.project.frameRate
        start = store.tc(clip.timelineStartFrame)
        sourceIn = String(format: "%.6f", locale: Locale(identifier: "en_US_POSIX"), clip.sourceInSeconds)
        sourceOut = clip.sourceOutSeconds.map { String(format: "%.6f", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? ""
    }
    private func apply() {
        guard projectID == store.project.id, documentSessionID == store.documentSessionID,
              expectedFrameRate == store.project.frameRate, expectedClip == clip else { return }
        guard let timeline = try? Timecode.parse(start, rate: store.project.frameRate),
              let input = Double(sourceIn.replacingOccurrences(of: ",", with: ".")) else {
            store.errorMessage = store.tr("Enter a valid audio timecode and source In/Out in seconds."); return
        }
        let outputText = sourceOut.trimmingCharacters(in: .whitespacesAndNewlines)
        let output = outputText.isEmpty ? nil : Double(outputText.replacingOccurrences(of: ",", with: "."))
        guard outputText.isEmpty || output != nil else { store.errorMessage = store.tr("Enter a valid audio timecode and source In/Out in seconds."); return }
        store.updateSongAudioClip(.init(path: clip.path, sourceInSeconds: input, sourceOutSeconds: output, timelineStartFrame: timeline),
            sceneID: sceneID, projectID: projectID, documentSessionID: documentSessionID, expectedClip: expectedClip,
            expectedFrameRate: expectedFrameRate)
    }
}
