@MainActor private func batchMatchProject() -> ShowProject {
    let a = ShowScene(name: "First", startFrame: 100, durationFrames: 125,
        shots: [.init(sourceID: 1, startFrame: 100, durationFrames: 125, title: "Keep first")],
        audioClip: .init(path: "/offline/batch-first.wav", sourceInSeconds: 2, sourceOutSeconds: 7, timelineStartFrame: 100))
    let b = ShowScene(name: "Second", startFrame: 500, durationFrames: 125,
        shots: [.init(sourceID: 1, startFrame: 500, durationFrames: 125, title: "Keep second")],
        audioClip: .init(path: "/offline/batch-second.wav", sourceInSeconds: 0, sourceOutSeconds: 5, timelineStartFrame: 500))
    let c = ShowScene(name: "No listening audio", startFrame: 900, durationFrames: 125)
    return .init(name: "Private batch", sources: [.init(id: 1, inputID: 1, name: "Batch camera")], scenes: [a,b,c])
}

@MainActor func runBatchAudioMatchRegressions(movie: String) async throws -> Int {
    let namespace = "pl.kosa.KosaEdit.tests.BatchMatch." + UUID().uuidString
    let defaults = UserDefaults(suiteName: namespace)!
    defer { defaults.removePersistentDomain(forName: namespace) }
    let store = AppStore(preferences: UserPreferencesStore(defaults: defaults), initialProject: batchMatchProject())
    store.sceneID = store.project.scenes[0].id; store.mediaMuted = true
    defer { store.shutdown() }
    var count = 0
    func check(_ title: String, _ condition: Bool) throws {
        count += 1
        guard condition else { throw PreviewRegressionFailure(message: title) }
        print("PASS " + title)
    }
    let state = AudioReferenceBatchMatchState()
    state.load(project: store.project, session: store.documentSessionID)
    let songs = store.project.scenes
    try check("batch defaults include only songs with listening audio", state.includedSongIDs == Set(songs.prefix(2).map(\.id)) && state.rows[2].unavailableReason != nil)
    let candidate = AudioMatchCandidate(offsetFrames: 100, similarity: 0.9, matchingAnchors: 90, coverage: 0.9)
    let alternate = AudioMatchCandidate(offsetFrames: 130, similarity: 0.7, matchingAnchors: 60, coverage: 0.6)
    let result = AudioMatchResult(candidates: [candidate, alternate], ambiguous: true, queryDuration: 4, sourceDuration: 10)
    var contexts: [AudioReferenceMatchContext] = []
    for song in songs.prefix(2) {
        let audio = song.effectiveAudioClip!
        let context = AudioReferenceMatchContext(projectID: store.project.id, documentSessionID: store.documentSessionID,
            songID: song.id, frameRate: store.project.frameRate, expectedAudio: audio, expectedVideo: song.effectiveVideoClip,
            expectedSongStart: song.startFrame, expectedSongDuration: song.durationFrames, query: audio,
            queryAnalysisInSeconds: audio.sourceInSeconds + 1, sourcePath: movie, playbackPath: movie)
        contexts.append(context); state.accept(result, context: context, duration: 10, store: store)
    }
    try check("batch results remain unapplied and unselected until preview", state.reviewedSelection.isEmpty && store.project.scenes == songs)
    let clockBeforePreview = store.playback.sample
    state.preview(songID: songs[0].id)
    try check("batch preview is paused muted and does not seek the project", state.previewPlayer?.isMuted == true && state.previewPlayer?.rate == 0 && store.playback.sample == clockBeforePreview)
    try check("batch preview marks only its own candidate as reviewed", state.reviewedSelection.count == 1 && state.rows[0].reviewed && !state.rows[1].reviewed)
    state.chooseCandidate(songID: songs[0].id, candidateID: alternate.id)
    try check("changing batch candidate removes review acknowledgement and Apply selection", state.reviewedSelection.isEmpty && !state.rows[0].reviewed)
    state.chooseCandidate(songID: songs[0].id, candidateID: candidate.id)
    state.preview(songID: songs[0].id); state.preview(songID: songs[1].id)
    let entries = state.reviewedSelection
    try check("batch reviewed rows can apply across songs without selecting them", entries.count == 2 && store.canApplyReferenceBatchMatches(entries))
    state.apply(store: store); state.cancel()
    try await Task.sleep(nanoseconds: 20_000_000)
    try check("cancelling the batch window before Apply runs cannot commit queued changes", store.project.scenes == songs && !state.applying)
    try check("batch refuses duplicate song replacements atomically", !store.canApplyReferenceBatchMatches([entries[0], entries[0]]))
    let oldFrame = store.playback.sample, before = store.project
    try check("batch applies two reviewed results in one project operation", await store.applyReferenceBatchMatches(entries))
    try check("batch preserves all song times shots markers and listening audio", zip(store.project.scenes, songs).allSatisfy { a,b in a.startFrame == b.startFrame && a.durationFrames == b.durationFrames && a.shots == b.shots && a.markers == b.markers && a.effectiveAudioClip == b.effectiveAudioClip })
    try check("batch placement accounts for the analysed query offset", store.project.scenes.prefix(2).allSatisfy { abs(($0.videoClip?.sourceInSeconds ?? -1) - 2.2) < 0.000001 })
    try check("batch application never moves timeline clock or scene selection", store.playback.sample == oldFrame && store.sceneID == songs[0].id)
    store.undo()
    try check("one Undo restores every batch video assignment", store.project.scenes == before.scenes)
    store.redo()
    try check("one Redo restores every batch video assignment", store.project.scenes.prefix(2).allSatisfy { $0.videoClip != nil })
    store.undo()
    let savedSession = store.documentSessionID; store.documentSessionID = UUID()
    try check("batch rejects a result from a reopened document with the same UUID", !(await store.applyReferenceBatchMatches(entries)) && store.project.scenes == songs)
    store.documentSessionID = savedSession
    store.project.scenes[1].startFrame += 1
    try check("batch rejects all replacements if any song timing changed", !(await store.applyReferenceBatchMatches(entries)) && store.project.scenes[0].videoClip == nil)
    let staleAnalysis = AudioReferenceBatchMatchState(); staleAnalysis.load(project: before, session: store.documentSessionID)
    staleAnalysis.videoPath = movie; staleAnalysis.analyse(store: store)
    try check("batch refuses to reanalyse a stale song snapshot and requests Reload", !staleAnalysis.busy && staleAnalysis.message.contains("Reload"))
    staleAnalysis.accept(result, context: contexts[1], duration: 10, store: store)
    try check("a song changed during analysis cannot publish a ready batch candidate", staleAnalysis.rows[1].result == nil && staleAnalysis.rows[1].message.contains("Reload"))
    store.project = before
    store.recording = true
    try check("batch respects switcher REC guard", !store.canApplyReferenceBatchMatches(entries)); store.recording = false
    store.isProjectLocked = true
    try check("batch respects the project editing lock", !store.canApplyReferenceBatchMatches(entries)); store.isProjectLocked = false
    var changed = contexts[0]; changed.fileIdentities[movie] = .init(size: 1, modified: .distantPast, inode: 1)
    let stale = AudioReferenceBatchSelection(context: changed, candidate: candidate, sourceDuration: 10)
    try check("batch checks files off-thread and rejects changed media without partial commit", !(await store.applyReferenceBatchMatches([stale, entries[1]])) && store.project.scenes == songs)
    state.invalidate()
    try check("batch invalidation clears old results and selections", state.rows.isEmpty && state.reviewedSelection.isEmpty && state.projectID == nil)
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("KosaBatchMatch-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let changingFile = folder.appendingPathComponent("replaced-in-place.mov")
    try Data(repeating: 1, count: 64).write(to: changingFile)
    let originalIdentity = AudioReferenceMatchFileIdentity.read(changingFile.path)!
    try await Task.sleep(nanoseconds: 2_000_000)
    let fileHandle = try FileHandle(forUpdating: changingFile)
    try fileHandle.write(contentsOf: Data(repeating: 2, count: 64)); try fileHandle.close()
    try FileManager.default.setAttributes([.modificationDate: originalIdentity.modified], ofItemAtPath: changingFile.path)
    try check("match identity detects in-place source changes retaining size inode and mtime", AudioReferenceMatchFileIdentity.read(changingFile.path) != originalIdentity)
    var replaced = contexts[0]; replaced.fileIdentities = [changingFile.path: originalIdentity]
    try check("batch cannot apply an in-place replaced reference with restored mtime", !(await store.applyReferenceBatchMatches([.init(context: replaced, candidate: candidate, sourceDuration: 10)])) && store.project.scenes == songs)
    func signal(seconds: Double, seed: Int) -> [Float] {
        var samples = [Float](); samples.reserveCapacity(Int(seconds * 8000))
        for i in 0..<Int(seconds * 8000) {
            let t = Double(i) / 8000, section = Int(t * (4.3 + Double(seed) * 0.271))
            let a = Double(170 + ((section * section * 97 + seed * 193 + section * seed * 37) % 1500))
            let b = Double(220 + ((section * section * 71 + seed * 353 + section * seed * 73) % 1800))
            samples.append(Float((0.3 + 0.2 * sin(t * 3.3 + Double(seed))) * (sin(t * a * 2 * .pi) + 0.6 * sin(t * b * 2 * .pi))))
        }
        return samples
    }
    func write(_ samples: [Float], _ name: String) throws -> URL {
        let url = folder.appendingPathComponent(name)
        let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1)!
        var settings = format.settings; settings[AVLinearPCMIsNonInterleaved] = false
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4800)!
        for start in stride(from: 0, to: samples.count * 6, by: 4800) {
            let size = min(4800, samples.count * 6 - start); buffer.frameLength = AVAudioFrameCount(size)
            for i in 0..<size { buffer.floatChannelData![0][i] = samples[(start + i) / 6] }
            try file.write(from: buffer)
        }
        return url
    }
    let first = signal(seconds: 6, seed: 1), second = signal(seconds: 6, seed: 3)
    let firstURL = try write(first, "first.wav"), secondURL = try write(second, "second.wav")
    let concertURL = try write(signal(seconds: 2, seed: 9) + first + signal(seconds: 2, seed: 11) + second + signal(seconds: 2, seed: 7), "concert.wav")
    let sourceAsset = AVURLAsset(url: concertURL)
    let track = try await sourceAsset.loadTracks(withMediaType: .audio).first!
    let composition = AVMutableComposition()
    let outputTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!
    try outputTrack.insertTimeRange(.init(start: .zero, duration: CMTime(seconds: 18, preferredTimescale: 48000)), of: track, at: .zero)
    let longMovie = folder.appendingPathComponent("concert.mov")
    let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough)!
    if #available(macOS 15, *) { try await exporter.export(to: longMovie, as: .mov) }
    else { exporter.outputURL = longMovie; exporter.outputFileType = .mov; await exporter.export() }
    var decodingProject = batchMatchProject()
    for index in 0..<2 {
        decodingProject.scenes[index].durationFrames = 150
        decodingProject.scenes[index].audioClip = .init(path: index == 0 ? firstURL.path : secondURL.path,
            sourceInSeconds: 0, sourceOutSeconds: 6, timelineStartFrame: decodingProject.scenes[index].startFrame)
    }
    decodingProject.scenes[2].name = "Missing reference"
    decodingProject.scenes[2].audioClip = .init(path: folder.appendingPathComponent("missing.wav").path, timelineStartFrame: 900)
    store.project = decodingProject
    let batch = AudioReferenceBatchMatchState(); batch.load(project: decodingProject, session: store.documentSessionID)
    batch.videoPath = longMovie.path; batch.queryLengthSeconds = 6; batch.analyse(store: store)
    let deadline = Date().addingTimeInterval(20)
    while batch.busy && Date() < deadline { try await Task.sleep(nanoseconds: 20_000_000) }
    try check("real batch decoder finishes a shared MOV and multiple WAV queries offline", !batch.busy && batch.rows[0].result != nil && batch.rows[1].result != nil)
    try check("real batch finds separate song positions in a shared concert", abs((batch.rows[0].candidate?.sourceInSeconds ?? -1) - 2) <= 0.064 && abs((batch.rows[1].candidate?.sourceInSeconds ?? -1) - 10) <= 0.064)
    try check("one failed song retains other completed batch results", batch.rows[2].result == nil && batch.rows[2].message != "Waiting" && batch.rows[0].result != nil)
    try check("real batch analysis never assigns media before review", store.project == decodingProject && batch.reviewedSelection.isEmpty)
    if let directory = ProcessInfo.processInfo.environment["KOSA_BATCH_MATCH_RENDER_DIR"] {
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        for language in ["en", "pl"] {
            store.language = language; store.loadTranslations()
            for size in [NSSize(width: 1100, height: 760), NSSize(width: 900, height: 620)] {
                let host = NSHostingView(rootView: AudioReferenceBatchMatchView(state: batch).environmentObject(store))
                host.sizingOptions = []; host.frame = .init(origin: .zero, size: size)
                let window = MatchPreviewWindow(contentRect: host.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false; window.contentView = host; window.appearance = NSAppearance(named: .darkAqua)
                matchPreviewPump(host, window: window, iterations: 5)
                if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: directory).appendingPathComponent("batch-match-\(language)-\(Int(size.width)).png"))
                }
                try check("batch \(language) \(Int(size.width)) layout remains in a physically hidden QA window", !window.physicallyVisible)
                window.contentView = nil; window.close()
            }
        }
        store.language = "en"; store.loadTranslations()
    }
    batch.load(project: decodingProject, session: store.documentSessionID); batch.videoPath = longMovie.path
    batch.analyse(store: store); batch.cancel()
    try await Task.sleep(nanoseconds: 150_000_000)
    try check("batch cancellation rejects late decoder callbacks", !batch.busy && batch.rows.allSatisfy { $0.result == nil })
    return count
}
