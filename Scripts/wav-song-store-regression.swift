import Foundation

/// Import planning consumes an inspected LTC source; these fixtures exercise
/// actual AppStore commit/history/selection gates without opening audio devices.
@MainActor func runWAVSongStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    func request(name: String = "Song.take 01", start: Int64 = 10_000, rate: FrameRate = .fps25) -> WAVSongImportRequest {
        let reference = WAVLTCReference(path: "/offline/\(name).wav", channel: 0, frameRate: rate, sampleRate: 48_000,
            sampleCount: 480_000, firstDecodedFrame: start, firstSampleIndex: 23, detectedStartFrame: start)
        let inspection = WAVLTCInspection(reference: reference, suggestedName: name, channelCount: 1, durationSeconds: 10,
            durationFrames: Int64((10 * rate.actual).rounded()), decodedFrameCount: 250,
            lastDecodedFrame: start + 249, lastSampleIndex: 478_103)
        return .init(inspection: inspection)
    }
    func reject(_ store: AppStore, requests: [WAVSongImportRequest], projectID: UUID? = nil) throws -> Error {
        let project = store.project, sample = store.playback.sample, current = store.sceneID, selected = store.selectedShotID
        let editing = store.setlistEditingSceneID, updates = store.fake.updates, seeks = store.fake.seekRequests
        let dirty = store.dirty
        var rejection: Error?
        do { _ = try store.importWAVSongs(requests, projectID: projectID ?? store.project.id) }
        catch { rejection = error }
        try require(rejection != nil, "Invalid WAV song batch was accepted")
        try require(store.project == project && store.playback.sample == sample && store.sceneID == current && store.selectedShotID == selected && store.setlistEditingSceneID == editing, "Rejected batch changed timeline, transport, or editing selection")
        try require(store.fake.updates == updates && store.fake.seekRequests == seeks && store.dirty == dirty, "Rejected batch changed conductor, seeks, or dirty state")
        return rejection!
    }
    test("WAV song batch is one Undo Redo transaction preserving original song content") {
        let store = recordingStore(), original = store.project
        let first = request(name: "Concert intro", start: 10_000), second = request(name: "Encore", start: 20_000)
        let ids = try store.importWAVSongs([second, first], projectID: original.id)
        let imported = store.project
        try require(ids.count == 2 && Set(ids).count == 2 && imported.scenes.count == original.scenes.count + 2, "Batch did not append exactly two independent songs")
        try require(Array(imported.scenes.prefix(original.scenes.count)) == original.scenes && Array(imported.scenes.suffix(2)).map(\.id) == ids, "Batch altered original contents or chronological ID order")
        try require(Array(imported.scenes.suffix(2)).map(\.startFrame) == [10_000, 20_000], "Reverse-selected LTC files were not imported chronologically")
        try require(store.dirty && store.setlistEditingSceneID == ids.first, "Imported songs have no dirty/editing indication")
        store.undo(); try require(store.project == original, "Single Undo did not remove the complete batch")
        store.undo(); try require(store.project == original, "Import added more than one Undo transaction")
        store.redo(); try require(store.project == imported, "Redo failed to restore the complete exact batch")
    }
    test("chronological WAV import keeps the existing manually arranged setlist in place") {
        let store = recordingStore()
        let current = store.project.scenes[0]
        store.project.scenes = [.init(name: "Manual encore first", startFrame: 50_000, durationFrames: 250), current]
        let original = store.project, sample = store.playback.sample, selected = store.sceneID
        let ids = try store.importWAVSongs([
            request(name: "Third selected", start: 30_000),
            request(name: "Second selected", start: 20_000),
            request(name: "First selected", start: 10_000)
        ], projectID: original.id)
        let imported = store.project
        try require(Array(imported.scenes.prefix(2)) == original.scenes, "Chronological import reordered or edited existing manual setlist songs")
        try require(Array(imported.scenes.suffix(3)).map(\.startFrame) == [10_000, 20_000, 30_000], "New batch ignored decoded LTC order")
        try require(Array(imported.scenes.suffix(3)).map(\.id) == ids && store.setlistEditingSceneID == ids.first, "Returned IDs or editing selection do not follow the imported chronological batch")
        try require(store.sceneID == selected && store.playback.sample == sample, "Sorting import navigated the active song or clock")
        store.undo(); try require(store.project == original, "Chronological batch was not a single Undo")
        store.redo(); try require(store.project == imported, "Redo changed chronological IDs or existing manual setlist order")
    }
    test("WAV import honors edited final timecodes while retaining the decoded order in provenance") {
        let store = recordingStore()
        var decodedEarly = request(name: "Decoded early", start: 10_000)
        decodedEarly.startFrame = 40_000; decodedEarly.name = "Moved later"
        var decodedLate = request(name: "Decoded late", start: 30_000)
        decodedLate.startFrame = 20_000; decodedLate.name = "Moved earlier"
        let ids = try store.importWAVSongs([decodedEarly, decodedLate], projectID: store.project.id)
        let additions = Array(store.project.scenes.suffix(2))
        try require(additions.map(\.name) == ["Moved earlier", "Moved later"] && additions.map(\.startFrame) == [20_000, 40_000], "Explicit timecode edits were ignored or imported out of order")
        try require(additions.compactMap { $0.ltcReference?.detectedStartFrame } == [30_000, 10_000], "Sorting by final song TC rewrote the original decoded LTC addresses")
        try require(additions.map(\.id) == ids && store.setlistEditingSceneID == ids.first, "Edited timecode ordering did not determine import IDs and editor selection")
    }
    test("equal final WAV timecodes reject the entire batch in stable input order") {
        let store = recordingStore(), original = store.project
        var first = request(name: "Selected first", start: 30_000); first.startFrame = 10_000
        let second = request(name: "Selected second", start: 10_000)
        let rejection = try reject(store, requests: [first, second])
        try require(rejection as? WAVSongImportError == .overlap("Selected second", "Selected first"), "Equal timecode collision changed tie order or silently moved one song")
        let reversed = try reject(store, requests: [second, first])
        try require(reversed as? WAVSongImportError == .overlap("Selected first", "Selected second"), "Equal timecode collision was not stable for the caller's file order")
        store.undo(); try require(store.project == original, "Rejected equal-TC imports consumed Undo history")
    }
    test("adding LTC WAV songs never navigates an active clock or rebuilds its reference decoder") {
        let store = recordingStore(), video = AudioContinuityPlayer()
        store.project.scenes[0].videoPath = "/private/inert-current-song.mov"
        store.project.scenes[0].videoClip = .init(path: "/private/inert-current-song.mov", timelineStartFrame: 100)
        store.selectedShotID = store.shots[0].id; store.mediaPlayer = video
        store.playing = true; store.playback.setRunning(true); video.rate = 1
        let originalSong = store.scene, scene = store.sceneID, selected = store.selectedShotID, sample = store.playback.sample
        let identity = store.referenceMediaLoadIdentity, seeks = store.fake.seekRequests, decoderSeeks = video.seeks
        let ids = try store.importWAVSongs([request()], projectID: store.project.id)
        try require(ids.count == 1 && store.scene == originalSong && store.sceneID == scene && store.selectedShotID == selected, "Import changed current scene or cue selection")
        try require(store.playing && store.playback.sample == sample && store.fake.seekRequests == seeks, "Import navigated or stopped the show clock")
        try require(store.mediaPlayer === video && store.referenceMediaLoadIdentity == identity && video.seeks == decoderSeeks && video.rate == 1, "Import replaced, sought, or paused the active video decoder")
        try require(video.underlyingMuted, "Inert video fixture reached physical output")
        store.stop(); store.mediaPlayer = nil
    }
    test("LTC WAV song names remain editable and no imported LTC path is attached for listening") {
        let store = recordingStore()
        var first = request(name: "Song.take 01", start: 10_000); first.name = "  Edited concert title  "; first.startFrame = 12_000; first.durationFrames = 75
        let second = request(name: "02 Final song", start: 20_000)
        let ids = try store.importWAVSongs([first, second], projectID: store.project.id)
        let additions = store.project.scenes.filter { ids.contains($0.id) }
        try require(additions.map(\.name) == ["Edited concert title", "02 Final song"] && additions[0].startFrame == 12_000 && additions[0].durationFrames == 75, "Operator name/timecode/duration overrides were lost")
        try require(additions[0].ltcReference == first.inspection.reference && additions[1].ltcReference == second.inspection.reference, "Import overrides altered original LTC file provenance")
        try require(additions.allSatisfy { $0.audioPath == nil && $0.audioPlaybackSource == nil && $0.videoPath == nil && $0.videoClip == nil && $0.shots.isEmpty && $0.markers.isEmpty }, "LTC import created a listening track, video, or fabricated cues")
        let restored = try JSONDecoder().decode(ShowProject.self, from: JSONEncoder().encode(store.project))
        try require(restored == store.project, "Imported LTC references did not survive Save Load serialization")
    }
    test("WAV song importer rejects a stale project identity without any history entry") {
        let store = recordingStore(), original = store.project
        _ = try reject(store, requests: [request()], projectID: UUID())
        store.undo(); try require(store.project == original, "Stale import added Undo history")
    }
    test("WAV song importer rejects an inspection after the project frame rate changes") {
        let store = recordingStore(); store.project.frameRate = .fps24
        let rejection = try reject(store, requests: [request(rate: .fps25)])
        try require(rejection as? WAVSongImportError == .frameRateChanged, "Frame-rate mismatch did not request a new LTC scan")
    }
    test("WAV song importer respects project protection ARM rehearsal REC and opening saving guards") {
        for mode in ["protection", "arm", "recording", "opening", "saving"] {
            let store = recordingStore()
            switch mode {
            case "protection": store.isProjectLocked = true
            case "arm": store.automationState = "Armed"; store.project.settings.editWhileArmed = false
            case "recording": store.recording = true
            case "opening": store.projectDocumentActivity = .opening
            default: store.projectDocumentActivity = .saving
            }
            _ = try reject(store, requests: [request()])
        }
    }
    test("explicit allowed live editing adds WAV songs without disarming monitored LTC") {
        let store = recordingStore(); store.project.settings.editWhileArmed = true
        store.automationState = "Armed"; store.ltcMonitoring = true; store.ltcSignalPresent = true
        let sample = store.playback.sample
        let ids = try store.importWAVSongs([request()], projectID: store.project.id)
        try require(ids.count == 1 && store.automationState == "Armed" && store.ltcMonitoring && store.ltcSignalPresent && store.playback.sample == sample, "Allowed import reconfigured automation or LTC monitoring")
    }
    test("an overlap in the second WAV row rejects the entire batch and preserves Undo history") {
        let store = recordingStore(), original = store.project
        let first = request(name: "First valid", start: 10_000), second = request(name: "Second overlap", start: 10_200)
        let rejection = try reject(store, requests: [first, second])
        try require(rejection as? WAVSongImportError == .overlap("Second overlap", "First valid"), "Batch overlap did not identify both rows")
        store.undo(); try require(store.project == original, "Rejected partial batch consumed an Undo entry")
        _ = try reject(store, requests: [first, request(name: "Existing collision", start: 100)])
        try require(store.project == original, "Collision with existing song appended the earlier valid row")
    }
    test("empty WAV batches and invalid timecode ranges cannot mutate project or selection") {
        let store = recordingStore()
        let empty = try reject(store, requests: [])
        try require(empty as? WAVSongImportError == .emptyBatch, "Empty import did not report no files")
        for (start, duration) in [(Int64(-1), Int64(25)), (store.project.frameRate.framesPerDay - 5, 6), (10_000, 0), (Int64.max, Int64.max)] {
            var row = request(); row.startFrame = start; row.durationFrames = duration
            _ = try reject(store, requests: [row])
        }
    }
    test("invalid WAV inspection and blank or oversized song names are atomic in AppStore") {
        let store = recordingStore()
        var blank = request(); blank.name = "  \n "
        var long = request(); long.name = String(repeating: "x", count: 201)
        let valid = request().inspection
        let brokenReference = WAVLTCReference(path: "", channel: 0, frameRate: .fps25, sampleRate: 48_000,
            sampleCount: 480_000, firstDecodedFrame: 10_000, firstSampleIndex: 23, detectedStartFrame: 10_000)
        let corrupt = WAVLTCInspection(reference: brokenReference, suggestedName: "Corrupt", channelCount: 1,
            durationSeconds: valid.durationSeconds, durationFrames: valid.durationFrames, decodedFrameCount: valid.decodedFrameCount,
            lastDecodedFrame: valid.lastDecodedFrame, lastSampleIndex: valid.lastSampleIndex)
        for row in [blank, long, .init(inspection: corrupt)] { _ = try reject(store, requests: [row]) }
    }
    test("128 adjacent LTC WAV songs commit once while a 129 file request is rejected") {
        let store = recordingStore(), original = store.project
        let rows = (0..<128).map { request(name: "Song \($0 + 1)", start: 10_000 + Int64($0) * 250) }
        let ids = try store.importWAVSongs(rows, projectID: store.project.id)
        try require(ids.count == 128 && Set(ids).count == 128 && store.project.scenes.count == 129, "Maximum supported batch lost songs or identifiers")
        try require(store.project.scenes.last?.startFrame == rows.last?.startFrame && store.project.scenes.last?.audioPath == nil, "Maximum batch moved the final song or attached LTC audio")
        store.undo(); try require(store.project == original, "Maximum batch was not a single Undo")
        let overLimit = rows + [request(name: "Song 129", start: 10_000 + 128 * 250)]
        _ = try reject(store, requests: overLimit)
    }
    test("an empty setlist adopts the first imported song without seeking or playing its LTC file") {
        let store = recordingStore(); store.project.scenes = []; store.sceneID = nil; store.selectedShotID = nil
        let sample = store.playback.sample, seeks = store.fake.seekRequests
        let ids = try store.importWAVSongs([request()], projectID: store.project.id)
        try require(store.sceneID == ids.first && store.setlistEditingSceneID == ids.first, "First imported song was not selected in empty setlist")
        try require(store.playback.sample == sample && store.fake.seekRequests == seeks && !store.playing && store.mediaPlayer == nil && store.songAudioPlayback.player == nil, "Empty setlist import sought or played an LTC file")
    }
}
