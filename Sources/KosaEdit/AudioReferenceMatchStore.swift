import AppKit
import AVFoundation
import Combine
import UniformTypeIdentifiers
import Darwin
import KosaCore

struct AudioReferenceMatchFileIdentity: Equatable, Sendable {
    let size: UInt64
    let modified: Date
    let inode: UInt64
    let device: Int64?
    let changedSeconds: Int64?
    let changedNanoseconds: Int64?
    init(size: UInt64, modified: Date, inode: UInt64, device: Int64? = nil,
         changedSeconds: Int64? = nil, changedNanoseconds: Int64? = nil) {
        self.size = size; self.modified = modified; self.inode = inode; self.device = device
        self.changedSeconds = changedSeconds; self.changedNanoseconds = changedNanoseconds
    }
    static func read(_ path: String) -> Self? {
        let url = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
        var info = stat()
        guard url.withUnsafeFileSystemRepresentation({ $0.map { stat($0, &info) == 0 } ?? false }),
              info.st_mode & S_IFMT == S_IFREG, info.st_size >= 0 else { return nil }
        return .init(size: UInt64(info.st_size), modified: Date(timeIntervalSince1970:
            Double(info.st_mtimespec.tv_sec) + Double(info.st_mtimespec.tv_nsec) / 1_000_000_000),
            inode: UInt64(info.st_ino), device: Int64(info.st_dev), changedSeconds: Int64(info.st_ctimespec.tv_sec),
            changedNanoseconds: Int64(info.st_ctimespec.tv_nsec))
    }
}

struct AudioReferenceMatchContext: Equatable, Sendable {
    let projectID: UUID
    let documentSessionID: UUID
    let songID: UUID
    let frameRate: FrameRate
    let expectedAudio: ReferenceAudioClip?
    let expectedVideo: ReferenceVideoClip?
    let expectedSongStart: Int64
    let expectedSongDuration: Int64
    let query: ReferenceAudioClip
    let queryAnalysisInSeconds: Double
    let sourcePath: String
    let playbackPath: String
    var fileIdentities: [String: AudioReferenceMatchFileIdentity] = [:]
}

final class AudioMatchProgressGate: @unchecked Sendable {
    private let lock = NSLock()
    private var lastTime = 0.0
    private var lastPhase = ""
    func accepts(_ phase: String, value: Double) -> Bool {
        lock.lock(); defer { lock.unlock() }
        let now = ProcessInfo.processInfo.systemUptime
        guard value >= 1 || phase != lastPhase || now - lastTime >= 0.1 else { return false }
        lastTime = now; lastPhase = phase; return true
    }
}

@MainActor final class AudioReferenceMatchState: ObservableObject {
    @Published var videoPath = ""
    @Published var audioPath = ""
    @Published var queryInSeconds = 0.0
    @Published var queryLengthSeconds = 60.0
    @Published private(set) var busy = false
    @Published private(set) var progress = 0.0
    @Published private(set) var phase = ""
    @Published private(set) var message = ""
    @Published private(set) var result: AudioMatchResult?
    @Published var selectedCandidateID: Int?
    @Published private(set) var previewPlayer: AVPlayer?
    @Published private(set) var previewedCandidateID: Int?
    private(set) var context: AudioReferenceMatchContext?
    private(set) var sourceDuration = 0.0
    private var token = UUID()
    private var task: Task<Void, Never>?
    private var job: AudioReferenceMatchJob?
    deinit { job?.cancel(); task?.cancel() }
    var selected: AudioMatchCandidate? { result?.candidates.first { $0.id == selectedCandidateID } }
    func loadSelection(_ scene: ShowScene?) {
        guard !busy else { return }
        cancelPreview()
        videoPath = scene?.effectiveVideoClip?.path ?? ""
        audioPath = scene?.effectiveAudioClip?.path ?? ""
        queryInSeconds = scene?.effectiveAudioClip?.sourceInSeconds ?? 0
        result = nil; selectedCandidateID = nil; context = nil; message = ""
    }
    func chooseFile(video: Bool) {
        guard !busy else { return }
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = false; panel.canChooseDirectories = false
        panel.allowedContentTypes = video ? [.movie, .video, UTType(filenameExtension: "mxf") ?? .data] : [.audio]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if video { videoPath = url.path } else { audioPath = url.path; queryInSeconds = 0 }
        result = nil; selectedCandidateID = nil; context = nil; cancelPreview()
    }
    func cancel() {
        token = UUID(); job?.cancel(); job = nil; task?.cancel(); task = nil; busy = false; phase = ""; message = "Audio matching cancelled"
        cancelPreview()
    }
    func invalidate() {
        cancel(); context = nil; result = nil; selectedCandidateID = nil; message = ""
        videoPath = ""; audioPath = ""; queryInSeconds = 0
    }
    func setMessage(_ value: String) { message = value }
    func analyse(context: AudioReferenceMatchContext, ffmpeg: URL?) {
        cancel(); message = ""; result = nil; selectedCandidateID = nil
        self.context = context; busy = true; progress = 0; phase = "Reading reference audio…"
        let current = UUID(); token = current
        let worker = AudioReferenceMatchJob(); job = worker
        let queryStart = queryInSeconds, requested = min(90, max(4, queryLengthSeconds))
        let bounded = context.query.sourceOutSeconds.map { min(requested, $0 - queryStart) } ?? requested
        let queryURL = URL(fileURLWithPath: context.query.path), videoURL = URL(fileURLWithPath: context.playbackPath)
        let progressGate = AudioMatchProgressGate()
        task = Task.detached(priority: .utility) { [self] in
            @Sendable func publish(_ value: Double, _ phase: String) {
                guard progressGate.accepts(phase, value: value) else { return }
                Task { @MainActor [weak self] in
                    guard let self, self.token == current, self.busy, value >= self.progress else { return }; self.progress = value; self.phase = phase
                }
            }
            do {
                let query = try await worker.decode(url: queryURL, start: queryStart, duration: bounded, ffmpeg: ffmpeg) { publish($0 * 0.15, "Reading reference audio…") }
                let source = try await worker.decode(url: videoURL, start: 0, duration: nil, ffmpeg: ffmpeg) { publish(0.15 + $0 * 0.65, "Reading video soundtrack…") }
                let result = try AudioReferenceMatcher.match(query: query.fingerprint, source: source.fingerprint,
                    cancelled: { worker.isCancelled }, progress: { publish(0.8 + $0 * 0.2, "Comparing soundtracks…") })
                try worker.checkCancellation()
                await MainActor.run { [weak self] in
                    guard let self, self.token == current else { return }
                    self.showReview(result, context: context, sourceDuration: source.assetDuration)
                    self.message = result.candidates.isEmpty ? "No reliable match. Try a longer, distinctive section from the same performance." : result.ambiguous ? "Several sections sound alike. Preview and choose a candidate before applying." : result.candidates.first?.tentative == true ? "Tentative match only. Soundtracks differ; preview and trim manually." : "Match ready. Preview and verify the selected section before applying."
                    self.job = nil; self.task = nil
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self, self.token == current else { return }
                    self.busy = false; self.phase = ""; self.job = nil; self.task = nil
                    self.message = error is CancellationError ? "Audio matching cancelled" : error.localizedDescription
                }
            }
        }
    }
    /// The utility worker publishes an immutable result only after its token
    /// check. Kept separate so document/apply guards can be tested without IO.
    func showReview(_ result: AudioMatchResult, context: AudioReferenceMatchContext, sourceDuration: Double) {
        self.context = context; self.result = result; self.sourceDuration = sourceDuration
        progress = 1; busy = false; phase = ""; selectedCandidateID = result.candidates.first?.id
    }
    func preview() {
        guard let context, let candidate = selected, !busy else { return }
        cancelPreview()
        let player = AVPlayer(url: URL(fileURLWithPath: context.playbackPath)); player.isMuted = true
        player.seek(to: CMTime(seconds: candidate.sourceInSeconds, preferredTimescale: 48_000), toleranceBefore: .zero, toleranceAfter: .zero)
        previewPlayer = player; previewedCandidateID = candidate.id
    }
    func pausePreview() { previewPlayer?.pause() }
    func cancelPreview() {
        pausePreview()
        if previewPlayer != nil { previewPlayer = nil }
        if previewedCandidateID != nil { previewedCandidateID = nil }
    }
    func finishApplying(to scene: ShowScene?) {
        token = UUID(); job?.cancel(); job = nil; task?.cancel(); task = nil
        loadSelection(scene)
        phase = ""
        setMessage("Matched video segment applied. Audio and timeline timecode are unchanged.")
    }
}

@MainActor extension AppStore {
    func analyseReferenceAudioMatch(_ state: AudioReferenceMatchState) {
        guard let scene, !projectDocumentActivity.isBusy, !recording else { state.setMessage("Select a song and stop switcher recording before analysing."); return }
        let audioPath = state.audioPath.trimmingCharacters(in: .whitespacesAndNewlines)
        let videoPath = state.videoPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !audioPath.isEmpty, !videoPath.isEmpty,
              state.queryInSeconds.isFinite, state.queryInSeconds >= 0,
              state.queryLengthSeconds.isFinite, (4...90).contains(state.queryLengthSeconds) else {
            state.setMessage("Choose audio and video files and a reference section from 4 to 90 seconds."); return
        }
        let canonicalAudio = URL(fileURLWithPath: audioPath).standardizedFileURL.resolvingSymlinksInPath()
        guard !project.scenes.contains(where: { song in
            song.ltcReference.map { URL(fileURLWithPath: $0.path).standardizedFileURL.resolvingSymlinksInPath() == canonicalAudio } ?? false
        }) else {
            state.setMessage("LTC-only recordings cannot be used as listening references."); return
        }
        let expectedAudio = scene.effectiveAudioClip, expectedVideo = scene.effectiveVideoClip
        let query = expectedAudio?.path == audioPath ? expectedAudio! : ReferenceAudioClip(path: audioPath, timelineStartFrame: scene.startFrame)
        guard query.sourceOutSeconds.map({ $0 - state.queryInSeconds >= 4 }) ?? true,
              state.queryInSeconds >= query.sourceInSeconds else {
            state.setMessage("Choose at least four seconds within the song audio source In/Out."); return
        }
        var context = AudioReferenceMatchContext(projectID: project.id, documentSessionID: documentSessionID,
            songID: scene.id, frameRate: project.frameRate, expectedAudio: expectedAudio, expectedVideo: expectedVideo,
            expectedSongStart: scene.startFrame, expectedSongDuration: scene.durationFrames, query: query,
            queryAnalysisInSeconds: state.queryInSeconds, sourcePath: videoPath, playbackPath: expectedVideo?.path == videoPath ? expectedVideo!.playbackPath : videoPath)
        for path in Set([query.path, videoPath, context.playbackPath]) {
            if let identity = AudioReferenceMatchFileIdentity.read(path) { context.fileIdentities[path] = identity }
        }
        state.analyse(context: context, ffmpeg: MediaToolLocator.url("ffmpeg"))
    }
    func canApplyReferenceAudioMatch(_ state: AudioReferenceMatchState) -> Bool {
        guard canEdit, !recording, !projectDocumentActivity.isBusy, !state.busy,
              let context = state.context, let candidate = state.selected, state.previewedCandidateID == candidate.id,
              context.projectID == project.id, context.documentSessionID == documentSessionID,
              context.frameRate == project.frameRate, context.songID == sceneID,
              state.queryInSeconds == context.queryAnalysisInSeconds, state.audioPath == context.query.path, state.videoPath == context.sourcePath,
              let scene, scene.effectiveAudioClip == context.expectedAudio, scene.effectiveVideoClip == context.expectedVideo,
              scene.startFrame == context.expectedSongStart, scene.durationFrames == context.expectedSongDuration else { return false }
        return true
    }
    @discardableResult func applyReferenceAudioMatch(_ state: AudioReferenceMatchState) -> Bool {
        guard canApplyReferenceAudioMatch(state), let context = state.context, let candidate = state.selected else {
            state.setMessage("The project, song or media changed, or editing is locked. Analyse again before applying."); return false
        }
        // File checks happen only on explicit Apply, never in a SwiftUI body
        // or display-clock tick. Decoding already rechecked files off-thread.
        guard context.fileIdentities.allSatisfy({ AudioReferenceMatchFileIdentity.read($0.key) == $0.value }) else {
            state.setMessage("A reference file changed after analysis. Analyse it again before applying."); return false
        }
        // The selected query may start later in the attached audio. Preserve its
        // source In and its project TC anchor; never move songs, shots or audio.
        let videoAtAudioIn = candidate.sourceInSeconds - (context.queryAnalysisInSeconds - context.query.sourceInSeconds)
        guard videoAtAudioIn.isFinite, videoAtAudioIn >= 0, videoAtAudioIn < state.sourceDuration else {
            state.setMessage("This match starts before the video recording. Choose a later audio section or adjust the clip manually."); return false
        }
        let requestedDuration = context.query.sourceOutSeconds.map { $0 - context.query.sourceInSeconds }
            ?? Double(context.expectedSongDuration) / context.frameRate.actual
        let out = min(state.sourceDuration, videoAtAudioIn + requestedDuration)
        let sameVideo = context.expectedVideo?.path == context.sourcePath
        let clip = ReferenceVideoClip(path: context.sourcePath, sourceInSeconds: videoAtAudioIn, sourceOutSeconds: out,
            timelineStartFrame: context.query.timelineStartFrame,
            metadata: sameVideo ? context.expectedVideo?.metadata : nil,
            proxyPath: sameVideo ? context.expectedVideo?.proxyPath : nil)
        guard clip.validSourceRange else { state.setMessage("The matched video segment is invalid."); return false }
        mutate { p in
            guard let index = p.scenes.firstIndex(where: { $0.id == context.songID }) else { return }
            p.scenes[index].videoClip = clip; p.scenes[index].videoPath = clip.path
        }
        loadMedia()
        // A match can be applied only once. Undo restores the previous clip.
        state.finishApplying(to: scene)
        return true
    }
}
