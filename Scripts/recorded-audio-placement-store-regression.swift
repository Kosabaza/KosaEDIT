import Foundation

@MainActor func runRecordedAudioPlacementStoreRegressions(testAsync: (String, @MainActor () async throws -> Void) async -> Void) async {
    func store(empty: Bool = false) -> AppStore {
        let value = recordingStore()
        value.project.scenes = empty ? [] : [
            .init(name: "First song", startFrame: 90_000, durationFrames: 125),
            .init(name: "Second song", startFrame: 90_125, durationFrames: 125)
        ]
        value.sceneID = value.project.scenes.first?.id
        value.frame = 90_250
        value.configureRecordedAudioPlacementObservers()
        return value
    }
    func status(path: String = "/offline/rehearsal-recording.wav") -> PCMRecordingStatus {
        var value = PCMRecordingStatus(); value.phase = .completed; value.url = URL(fileURLWithPath: path)
        value.sessionID = UUID(); value.sampleRate = 48_000; value.channels = 1; value.sampleFrames = 480_000
        value.firstSampleAnchor = .init(framePosition: 90_000, hostUptime: 100, frameRate: .fps25, clock: "LTC locked")
        return value
    }
    func complete(_ value: AppStore, _ capture: PCMRecordingStatus, automatic: Bool = true) {
        value.completedIndependentAudio(capture, projectID: value.project.id, documentSessionID: value.documentSessionID,
            frameRate: value.project.frameRate, automatic: automatic)
    }
    func wait(_ value: AppStore, allowPending: Bool = false) async throws {
        for _ in 0..<300 {
            if !value.audioRecording.placementBusy && (allowPending || value.audioRecording.pendingPlacement == nil) { return }
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        throw AppStoreTestFailure("Recorded audio placement did not settle")
    }
    await testAsync("completed audio maps across songs with accurate source In and one Undo") {
        let value = store(), original = value.project, frame = value.frame, song = value.sceneID
        complete(value, status()); try await wait(value)
        let clips = value.project.scenes.compactMap(\.audioClip)
        try require(clips.count == 2 && clips[0].sourceInSeconds == 0 && clips[0].sourceOutSeconds == 5 && clips[1].sourceInSeconds == 5 && clips[1].sourceOutSeconds == 10,
                    "Cross-song placement lost physical file offsets")
        try require(value.frame == frame && value.sceneID == song, "Automatic audio placement sought or selected another song")
        value.undo(); try require(value.project.scenes == original.scenes, "One Undo did not remove all placed song clips")
        value.redo(); try require(value.project.scenes.compactMap(\.audioClip).count == 2, "Redo lost recorded file placement")
    }
    await testAsync("empty setlist creates a recorded song without seeking the running clock") {
        let value = store(empty: true); value.frame = 12_345
        let before = value.project, seeks = value.fake.seekRequests.count
        complete(value, status()); try await wait(value)
        try require(value.project.scenes.count == 1 && value.project.scenes[0].startFrame == 90_000 && value.project.scenes[0].durationFrames == 250,
                    "Empty setlist did not receive the finished recorded segment")
        try require(value.project.sources == before.sources && value.frame == 12_345 && value.fake.seekRequests.count == seeks,
                    "Creating recorded song changed cameras or sought live playback")
        try require(value.sceneID == value.project.scenes[0].id, "New recorded song was not selected for review")
    }
    await testAsync("ARM defers audio placement and automatically retries after disarming") {
        let value = store(), original = value.project
        value.automationState = "Armed"; complete(value, status())
        try require(value.project == original && value.audioRecording.placementQueue.count == 1 && !value.audioRecording.placementBusy,
                    "Armed recorder bypassed editing guards or dropped the file")
        value.automationState = "Disarmed"; try await Task.sleep(nanoseconds: 10_000_000); try await wait(value)
        try require(value.project.scenes.allSatisfy { $0.audioClip != nil }, "Disarming did not retry scoped pending placement")
    }
    await testAsync("switcher cue REC defers independent audio placement until REC finishes") {
        let value = store(), original = value.project
        value.recording = true; complete(value, status())
        try require(value.project == original && value.audioRecording.pendingPlacement != nil, "Cue REC was edited by audio file completion")
        value.recording = false; try await Task.sleep(nanoseconds: 10_000_000); try await wait(value)
        try require(value.project.scenes.allSatisfy { $0.audioClip != nil }, "Cue REC completion did not retry audio attachment")
    }
    await testAsync("background audio placement replans after a concurrent project edit") {
        let value = store(); complete(value, status())
        value.mutate { $0.sources[0].name = "Camera renamed after planning began" }
        try await wait(value)
        try require(value.project.sources[0].name == "Camera renamed after planning began" && value.project.scenes.allSatisfy { $0.audioClip != nil },
                    "Old planning snapshot overwrote a newer camera edit or lost placement")
    }
    await testAsync("recorded file cannot attach across a frame-rate or document replacement") {
        let value = store(), original = value.project
        complete(value, status()); value.project.frameRate = .fps30
        try await wait(value)
        try require(value.project.scenes == original.scenes && value.audioRecording.pendingPlacement == nil,
                    "Old-rate audio was reinterpreted as a new project format")
        value.project.frameRate = .fps25
        complete(value, status()); value.resetAudioRecordingDocumentContext(); value.documentSessionID = UUID()
        try await Task.sleep(nanoseconds: 20_000_000)
        try require(value.project.scenes == original.scenes && !value.audioRecording.placementBusy,
                    "Late placement crossed a document session")
    }
    await testAsync("unrelated attached audio is preserved until explicit selected-song replacement") {
        let value = store(); value.project.scenes[0].audioPath = "/offline/existing-song.wav"
        let id = value.project.scenes[0].id; value.sceneID = id
        complete(value, status()); try await wait(value)
        try require(value.project.scenes[0].audioPath == "/offline/existing-song.wav" && value.project.scenes[1].audioClip != nil,
                    "Automatic placement replaced an unrelated song recording")
        let other = value.project.scenes[1]
        value.placeLastRecordedAudio(replaceSelectedSong: true); try await wait(value)
        try require(value.project.scenes[0].audioPath == "/offline/rehearsal-recording.wav" && value.project.scenes[1] == other,
                    "Explicit Replace omitted selected song or changed another song")
    }
    await testAsync("auto-placement off keeps metadata file reviewable for explicit placement") {
        let value = store(), original = value.project
        complete(value, status(), automatic: false)
        try require(value.project == original && value.audioRecording.lastCompletedPlacement != nil && value.audioRecording.pendingPlacement == nil,
                    "Disabled automatic placement still edited the timeline or lost manual review")
        value.placeLastRecordedAudio(); try await wait(value)
        try require(value.project.scenes.allSatisfy { $0.audioClip != nil }, "Explicit Place did not assign metadata-only recording")
    }
    await testAsync("several audio files completed while armed stay queued in order") {
        let value = store(); value.automationState = "Armed"
        complete(value, status(path: "/offline/first-take.wav")); complete(value, status(path: "/offline/second-take.wav"))
        try require(value.audioRecording.placementQueue.count == 2, "A later finished take replaced an earlier pending file")
        value.automationState = "Disarmed"; try await Task.sleep(nanoseconds: 10_000_000); try await wait(value)
        try require(value.project.scenes[0].audioPath == "/offline/first-take.wav" && value.audioRecording.lastCompletedPlacement?.status.url?.lastPathComponent == "second-take.wav",
                    "Queue order or preservation of the first song audio changed")
    }
    await testAsync("quit finalization callback runs after recorded clips have committed") {
        let value = store(); complete(value, status())
        var called = false, sawClips = false
        value.finishAudioFileRecordingsAndPlacement { called = true; sawClips = value.project.scenes.allSatisfy { $0.audioClip != nil } }
        for _ in 0..<300 { if called { break }; try await Task.sleep(nanoseconds: 5_000_000) }
        try require(called && sawClips, "Quit/save callback arrived before automatic recorded audio placement")
    }
    await testAsync("locked pending recordings save and restore with a fresh document scope before unlock") {
        let value = store(); value.isProjectLocked = true; complete(value, status())
        value.persistProjectConfiguration(markDirty: false)
        let encoded = try JSONEncoder().encode(value.project), restoredProject = try JSONDecoder().decode(ShowProject.self, from: encoded)
        let config = try ProjectApplicationConfiguration.decode(try requireValue(restoredProject.applicationSettings, "Missing pending audio archive"))
        try require(config.pendingAudioPlacements?.count == 1 && config.lastRecordedAudioPlacement != nil, "Saving a locked project omitted pending WAV coordinates")
        let fresh = store(); fresh.project = restoredProject; fresh.documentSessionID = UUID(); fresh.isProjectLocked = true
        fresh.audioRecording.restorePlacements(pending: config.pendingAudioPlacements ?? [], last: config.lastRecordedAudioPlacement,
            projectID: fresh.project.id, documentSessionID: fresh.documentSessionID)
        try await Task.sleep(nanoseconds: 10_000_000)
        try require(fresh.project.scenes.allSatisfy { $0.audioClip == nil } && fresh.audioRecording.placementQueue.allSatisfy { $0.documentSessionID == fresh.documentSessionID },
                    "Restored pending audio edited a locked project or retained the previous document session")
        fresh.isProjectLocked = false; try await Task.sleep(nanoseconds: 10_000_000); try await wait(fresh)
        try require(fresh.project.scenes.allSatisfy { $0.audioClip != nil }, "Unlock did not place restored recording at its saved timecode")
    }
    await testAsync("recording archive keeps FIFO source order and latest review after reopening") {
        let value = store(); value.automationState = "Armed"
        complete(value, status(path: "/offline/archive-first.wav")); complete(value, status(path: "/offline/archive-last.wav"))
        let pending = try JSONDecoder().decode([RecordedAudioPlacementArchive].self, from: JSONEncoder().encode(value.audioRecording.archivedPendingPlacements))
        let last = value.audioRecording.archivedLastPlacement
        let fresh = store(); fresh.automationState = "Armed"; fresh.documentSessionID = UUID()
        fresh.audioRecording.restorePlacements(pending: pending, last: last, projectID: fresh.project.id, documentSessionID: fresh.documentSessionID)
        try require(fresh.audioRecording.placementQueue.map { $0.status.url?.lastPathComponent } == ["archive-first.wav", "archive-last.wav"] && fresh.audioRecording.lastCompletedPlacement?.status.url?.lastPathComponent == "archive-last.wav",
                    "Reopening lost queued source order or the latest Replace review file")
        try require(fresh.audioRecording.placementQueue.allSatisfy { $0.projectID == fresh.project.id && $0.documentSessionID == fresh.documentSessionID }, "Restored queue was bound to another show")
    }
    await testAsync("metadata-only latest recording remains reviewable after project configuration roundtrip") {
        let value = store(), original = value.project
        var options = value.audioRecording.configuration; options.automaticallyPlaceOnTimeline = false; value.setAudioRecordingOptions(options)
        complete(value, status(), automatic: false); value.persistProjectConfiguration(markDirty: false)
        let config = try ProjectApplicationConfiguration.decode(try requireValue(value.project.applicationSettings, "Missing latest recording archive"))
        try require(config.pendingAudioPlacements == nil && config.lastRecordedAudioPlacement != nil && config.audioRecording?.automaticallyPlaceOnTimeline == false,
                    "Metadata-only save lost review coordinates or incorrectly queued automatic placement")
        let fresh = store(); fresh.project = original; fresh.sceneID = original.scenes.first?.id
        fresh.audioRecording.restorePlacements(pending: [], last: config.lastRecordedAudioPlacement,
            projectID: fresh.project.id, documentSessionID: fresh.documentSessionID)
        try await Task.sleep(nanoseconds: 10_000_000)
        try require(fresh.project.scenes == original.scenes && fresh.audioRecording.lastCompletedPlacement != nil, "Reopening metadata-only capture automatically modified songs")
        fresh.placeLastRecordedAudio(); try await wait(fresh)
        try require(fresh.project.scenes.allSatisfy { $0.audioClip != nil }, "Restored review file could not be explicitly placed")
    }
    await testAsync("locked quit callback keeps pending file coordinates available for the following save") {
        let value = store(); value.isProjectLocked = true; complete(value, status())
        var called = false, archived = false
        value.finishAudioFileRecordingsAndPlacement {
            value.persistProjectConfiguration(markDirty: false)
            archived = value.audioRecording.archivedPendingPlacements.count == 1; called = true
        }
        for _ in 0..<300 { if called { break }; try await Task.sleep(nanoseconds: 5_000_000) }
        try require(called && archived && value.project.scenes.allSatisfy { $0.audioClip == nil }, "Locked Quit lost pending metadata, bypassed the password, or waited forever")
    }

}
