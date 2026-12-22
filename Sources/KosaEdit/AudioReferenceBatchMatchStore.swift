import AppKit
import AVFoundation
import Combine
import UniformTypeIdentifiers
import KosaCore

struct AudioReferenceBatchSelection: Sendable {
    let context: AudioReferenceMatchContext
    let candidate: AudioMatchCandidate
    let sourceDuration: Double
}

struct AudioReferenceBatchRow: Identifiable, Sendable {
    let id: UUID
    let name: String
    let audio: ReferenceAudioClip?
    let expectedVideo: ReferenceVideoClip?
    let start: Int64
    let duration: Int64
    let unavailableReason: String?
    var context: AudioReferenceMatchContext?
    var result: AudioMatchResult?
    var sourceDuration = 0.0
    var candidateID: Int?
    var previewedCandidateID: Int?
    var message = "Waiting"
    var candidate: AudioMatchCandidate? { result?.candidates.first { $0.id == candidateID } }
    var reviewed: Bool { candidateID != nil && candidateID == previewedCandidateID }
    var selection: AudioReferenceBatchSelection? {
        guard reviewed, let context, let candidate else { return nil }
        return .init(context: context, candidate: candidate, sourceDuration: sourceDuration)
    }
}

/// A window owns its queue and immutable document context. No project mutation
/// occurs during analysis or preview; the reviewed selection commits once.
@MainActor final class AudioReferenceBatchMatchState: ObservableObject {
    @Published var videoPath = ""
    @Published var proxyPath = ""
    @Published var queryOffsetSeconds = 0.0
    @Published var queryLengthSeconds = 60.0
    @Published var includedSongIDs = Set<UUID>()
    @Published var applySongIDs = Set<UUID>()
    @Published private(set) var rows: [AudioReferenceBatchRow] = []
    @Published private(set) var busy = false
    @Published private(set) var applying = false
    @Published private(set) var progress = 0.0
    @Published private(set) var phase = ""
    @Published private(set) var message = ""
    @Published private(set) var previewPlayer: AVPlayer?
    @Published private(set) var previewSongID: UUID?
    @Published private(set) var appliedSongIDs = Set<UUID>()
    private(set) var projectID: UUID?
    private(set) var sessionID: UUID?
    private var frameRate: FrameRate = .fps25
    private var ltcPaths: [String] = []
    private var task: Task<Void, Never>?
    private var applyTask: Task<Void, Never>?
    private var job: AudioReferenceMatchJob?
    private var generation = UUID()
    deinit { job?.cancel(); task?.cancel(); applyTask?.cancel() }

    func load(project: ShowProject, session: UUID) {
        cancel(); projectID = project.id; sessionID = session; frameRate = project.frameRate
        ltcPaths = project.scenes.compactMap { $0.ltcReference?.path }
        let ltc = Set(ltcPaths.map { URL(fileURLWithPath: $0).standardizedFileURL.path })
        rows = project.scenes.map { song in
            let audio = song.effectiveAudioClip
            let reason: String? = audio == nil ? "No song audio attached" :
                ltc.contains(URL(fileURLWithPath: audio!.path).standardizedFileURL.path) ? "LTC-only reference excluded" : nil
            return .init(id: song.id, name: song.name, audio: audio, expectedVideo: song.effectiveVideoClip,
                         start: song.startFrame, duration: song.durationFrames, unavailableReason: reason)
        }
        includedSongIDs = Set(rows.filter { $0.unavailableReason == nil }.map(\.id))
        applySongIDs = []; appliedSongIDs = []
        videoPath = project.scenes.compactMap { $0.effectiveVideoClip?.path }.first ?? ""
        proxyPath = project.scenes.compactMap(\.effectiveVideoClip).first { $0.path == videoPath }?.proxyPath ?? ""
        message = ""
    }
    func chooseVideo(proxy: Bool = false) {
        guard !busy, !applying else { return }
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.movie, .video, UTType(filenameExtension: "mxf") ?? .data]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if proxy { proxyPath = url.path } else { videoPath = url.path; proxyPath = "" }
        clearResults()
    }
    func clearResults() {
        pausePreview(); previewPlayer = nil; previewSongID = nil; applySongIDs = []; appliedSongIDs = []
        for index in rows.indices {
            rows[index].context = nil; rows[index].result = nil; rows[index].candidateID = nil
            rows[index].previewedCandidateID = nil; rows[index].message = "Waiting"
        }
    }
    func cancel() {
        generation = UUID(); job?.cancel(); task?.cancel(); job = nil; task = nil
        applyTask?.cancel(); applyTask = nil; applying = false
        busy = false; phase = ""; pausePreview()
    }
    func cancelAnalysis() { cancel(); message = "Audio matching cancelled" }
    func pausePreview() { previewPlayer?.pause() }
    func invalidate() {
        cancel(); clearResults(); rows = []; includedSongIDs = []; projectID = nil; sessionID = nil
        message = "The project changed. Reload the setlist before analysing."
    }
    func chooseCandidate(songID: UUID, candidateID: Int) {
        guard !busy, !applying, let index = rows.firstIndex(where: { $0.id == songID }),
              rows[index].result?.candidates.contains(where: { $0.id == candidateID }) == true else { return }
        rows[index].candidateID = candidateID; rows[index].previewedCandidateID = nil
        applySongIDs.remove(songID); pausePreview()
    }
    func preview(songID: UUID) {
        guard !busy, !applying, let index = rows.firstIndex(where: { $0.id == songID }),
              let context = rows[index].context, let candidate = rows[index].candidate else { return }
        pausePreview()
        let player = AVPlayer(url: URL(fileURLWithPath: context.playbackPath)); player.isMuted = true
        player.seek(to: CMTime(seconds: candidate.sourceInSeconds, preferredTimescale: 48_000), toleranceBefore: .zero, toleranceAfter: .zero)
        previewPlayer = player; previewSongID = songID
        rows[index].previewedCandidateID = candidate.id; applySongIDs.insert(songID)
    }
    var reviewedSelection: [AudioReferenceBatchSelection] {
        rows.filter { applySongIDs.contains($0.id) && !appliedSongIDs.contains($0.id) }.compactMap(\.selection)
    }
    func analyse(store: AppStore) {
        guard !busy, !applying, !store.recording, !store.projectDocumentActivity.isBusy,
              projectID == store.project.id, sessionID == store.documentSessionID,
              queryOffsetSeconds.isFinite, queryOffsetSeconds >= 0,
              queryLengthSeconds.isFinite, (4...90).contains(queryLengthSeconds), !videoPath.isEmpty else {
            message = "Choose a video, an audio offset and a reference section from 4 to 90 seconds. Reload if the project changed."; return
        }
        let wanted = rows.filter { includedSongIDs.contains($0.id) && $0.unavailableReason == nil }
        guard !wanted.isEmpty else { message = "Select at least one song with listening audio."; return }
        guard frameRate == store.project.frameRate, wanted.allSatisfy({ row in
            store.project.scenes.contains { $0.id == row.id && $0.startFrame == row.start && $0.durationFrames == row.duration &&
                $0.effectiveAudioClip == row.audio && $0.effectiveVideoClip == row.expectedVideo }
        }) else { message = "Song media or timing changed. Reload the setlist before analysing again."; return }
        cancel(); clearResults(); message = ""; busy = true; progress = 0
        let token = generation, project = store.project.id, session = store.documentSessionID, rate = frameRate
        let source = videoPath, playback = proxyPath.isEmpty ? videoPath : proxyPath
        let offset = queryOffsetSeconds, length = queryLengthSeconds, provenance = ltcPaths
        let ffmpeg = MediaToolLocator.url("ffmpeg"), worker = AudioReferenceMatchJob(); job = worker
        let progressGate = AudioMatchProgressGate()
        let publish: @Sendable (Double, String) -> Void = { [weak self] value, phase in
            guard progressGate.accepts(phase, value: value) else { return }
            Task { @MainActor [weak self] in
                guard let self, self.generation == token, self.busy, value >= self.progress else { return }
                self.progress = value; self.phase = phase
            }
        }
        task = Task.detached(priority: .utility) { [weak self, weak store] in
            do {
                var sourceIdentities: [String: AudioReferenceMatchFileIdentity] = [:]
                for path in Set([source, playback]) {
                    guard let identity = AudioReferenceMatchFileIdentity.read(path) else { throw AudioMatchingError.invalidFormat }
                    sourceIdentities[path] = identity
                }
                // Keep this immutable fingerprint alive for the entire batch,
                // independently of the global cache's eviction policy.
                let long = try await worker.decode(url: URL(fileURLWithPath: playback), start: 0, duration: nil, ffmpeg: ffmpeg) {
                    publish($0 * 0.45, "Reading shared concert soundtrack…")
                }
                let ltc = Set(provenance.map { URL(fileURLWithPath: $0).standardizedFileURL.resolvingSymlinksInPath().path })
                for (position, row) in wanted.enumerated() {
                    try worker.checkCancellation()
                    do {
                        guard let audio = row.audio,
                              !ltc.contains(URL(fileURLWithPath: audio.path).standardizedFileURL.resolvingSymlinksInPath().path) else {
                            throw AudioMatchingError.invalidFormat
                        }
                        let start = audio.sourceInSeconds + offset
                        let duration = audio.sourceOutSeconds.map { min(length, $0 - start) } ?? min(length, Double(row.duration) / rate.actual - offset)
                        guard duration >= 4 else { throw AudioMatchingError.insufficientAudio }
                        let base = 0.45 + 0.55 * Double(position) / Double(wanted.count)
                        let share = 0.55 / Double(wanted.count)
                        guard let audioIdentity = AudioReferenceMatchFileIdentity.read(audio.path) else { throw AudioMatchingError.invalidFormat }
                        let query = try await worker.decode(url: URL(fileURLWithPath: audio.path), start: start, duration: duration, ffmpeg: ffmpeg) {
                            publish(base + share * $0 * 0.4, "Reading song audio…")
                        }
                        let result = try AudioReferenceMatcher.match(query: query.fingerprint, source: long.fingerprint,
                            cancelled: { worker.isCancelled }, progress: { publish(base + share * (0.4 + $0 * 0.6), "Matching setlist songs…") })
                        var context = AudioReferenceMatchContext(projectID: project, documentSessionID: session,
                            songID: row.id, frameRate: rate, expectedAudio: audio, expectedVideo: row.expectedVideo,
                            expectedSongStart: row.start, expectedSongDuration: row.duration, query: audio,
                            queryAnalysisInSeconds: start, sourcePath: source, playbackPath: playback)
                        context.fileIdentities = sourceIdentities
                        context.fileIdentities[audio.path] = audioIdentity
                        guard context.fileIdentities.allSatisfy({ AudioReferenceMatchFileIdentity.read($0.key) == $0.value }) else {
                            throw NSError(domain: "KosaEdit.AudioMatch", code: 2, userInfo: [NSLocalizedDescriptionKey: "A reference file changed during audio matching. Analyse it again."])
                        }
                        try worker.checkCancellation()
                        guard let store else { throw CancellationError() }
                        await self?.accept(result, context: context, duration: long.assetDuration, store: store, token: token)
                    } catch {
                        if error is CancellationError { throw error }
                        try worker.checkCancellation()
                        await self?.failRow(row.id, message: error.localizedDescription, token: token)
                    }
                }
                await self?.finish(token: token, message: "Analysis complete. Preview each candidate before applying reviewed results.")
            } catch {
                await self?.finish(token: token, message: error is CancellationError ? "Audio matching cancelled" : error.localizedDescription)
            }
        }
    }
    func accept(_ result: AudioMatchResult, context: AudioReferenceMatchContext, duration: Double, store: AppStore, token: UUID? = nil) {
        guard token == nil || token == generation, let index = rows.firstIndex(where: { $0.id == context.songID }) else { return }
        guard store.referenceBatchContextMatches(context) else {
            rows[index].message = "Song media or timing changed. Reload the setlist before analysing again."; return
        }
        rows[index].context = context; rows[index].result = result; rows[index].sourceDuration = duration
        rows[index].candidateID = result.candidates.first?.id; rows[index].previewedCandidateID = nil
        rows[index].message = result.candidates.isEmpty ? "No reliable match" : result.ambiguous ? "Several candidates · review required" :
            result.candidates.first?.tentative == true ? "Tentative · verify manually" : "Ready for review"
    }
    private func failRow(_ id: UUID, message: String, token: UUID) {
        guard token == generation, let index = rows.firstIndex(where: { $0.id == id }) else { return }; rows[index].message = message
    }
    private func finish(token: UUID, message: String) {
        guard token == generation else { return }; busy = false; progress = 1; phase = ""; self.message = message; job = nil; task = nil
    }
    func apply(store: AppStore) {
        let selected = reviewedSelection
        guard !busy, !applying, !selected.isEmpty else { return }
        applying = true
        let token = generation
        applyTask = Task { [weak self] in
            guard let self, generation == token, !Task.isCancelled else { return }
            let success = await store.applyReferenceBatchMatches(selected)
            guard generation == token, !Task.isCancelled else { return }
            applying = false; applyTask = nil
            if success {
                appliedSongIDs.formUnion(selected.map { $0.context.songID }); applySongIDs.subtract(appliedSongIDs)
                pausePreview(); message = "Reviewed video segments applied in one Undo step. Audio and timeline timecodes are unchanged."
            } else { message = "A project, song or reference file changed, or editing is locked. Analyse again before applying." }
        }
    }
}

@MainActor extension AppStore {
    func referenceBatchContextMatches(_ context: AudioReferenceMatchContext) -> Bool {
        guard context.projectID == project.id, context.documentSessionID == documentSessionID, context.frameRate == project.frameRate,
              let song = project.scenes.first(where: { $0.id == context.songID }) else { return false }
        return song.effectiveAudioClip == context.expectedAudio && song.effectiveVideoClip == context.expectedVideo &&
            song.startFrame == context.expectedSongStart && song.durationFrames == context.expectedSongDuration
    }
    func canApplyReferenceBatchMatches(_ selection: [AudioReferenceBatchSelection]) -> Bool {
        guard canEdit, !recording, !projectDocumentActivity.isBusy, !selection.isEmpty,
              Set(selection.map { $0.context.songID }).count == selection.count else { return false }
        return selection.allSatisfy { entry in
            guard referenceBatchContextMatches(entry.context) else { return false }
            return Self.batchMatchedClip(entry) != nil
        }
    }
    static func batchMatchedClip(_ entry: AudioReferenceBatchSelection) -> ReferenceVideoClip? {
        let c = entry.context
        let start = entry.candidate.sourceInSeconds - (c.queryAnalysisInSeconds - c.query.sourceInSeconds)
        guard start.isFinite, start >= 0, entry.sourceDuration.isFinite, start < entry.sourceDuration else { return nil }
        let duration = c.query.sourceOutSeconds.map { $0 - c.query.sourceInSeconds } ?? Double(c.expectedSongDuration) / c.frameRate.actual
        let clip = ReferenceVideoClip(path: c.sourcePath, sourceInSeconds: start, sourceOutSeconds: min(entry.sourceDuration, start + duration),
            timelineStartFrame: c.query.timelineStartFrame, metadata: c.expectedVideo?.path == c.sourcePath ? c.expectedVideo?.metadata : nil,
            proxyPath: c.playbackPath == c.sourcePath ? nil : c.playbackPath)
        return clip.validSourceRange ? clip : nil
    }
    @discardableResult func applyReferenceBatchMatches(_ selection: [AudioReferenceBatchSelection]) async -> Bool {
        guard canApplyReferenceBatchMatches(selection) else { return false }
        let identities = selection.flatMap { Array($0.context.fileIdentities) }
        let worker = Task.detached(priority: .userInitiated) {
            identities.allSatisfy { !Task.isCancelled && AudioReferenceMatchFileIdentity.read($0.key) == $0.value }
        }
        let filesMatch = await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
        guard !Task.isCancelled, filesMatch, canApplyReferenceBatchMatches(selection) else { return false }
        let replacements = Dictionary(uniqueKeysWithValues: selection.compactMap { item in Self.batchMatchedClip(item).map { (item.context.songID, $0) } })
        guard replacements.count == selection.count else { return false }
        mutate { project in
            for index in project.scenes.indices {
                if let clip = replacements[project.scenes[index].id] { project.scenes[index].videoClip = clip; project.scenes[index].videoPath = clip.path }
            }
        }
        if let sceneID, replacements[sceneID] != nil { loadMedia() }
        return true
    }
}
