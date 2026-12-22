import Foundation

/// These status/configuration tests do not instantiate an input stream, show
/// modal panels, request microphone permission, or write recording files.
@MainActor func runAudioRecordingStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    test("raw LTC status rejects an older request even when its WAV filename is reused") {
        let state = AudioRecordingState(), url = URL(fileURLWithPath: "/offline/received.wav")
        let old = state.prepareLTC(url: url), current = state.prepareLTC(url: url)
        var stale = PCMRecordingStatus(); stale.url = url; stale.sessionID = old; stale.phase = .failed; stale.message = "Old error"
        state.acceptLTC(stale)
        try require(state.ltcStatus.phase == .waitingForSamples && state.ltcStatus.sessionID == current && state.ltcStatus.message.isEmpty,
                    "A delayed failed request cancelled the new raw LTC recording")
        stale.sessionID = current; stale.phase = .recording; state.acceptLTC(stale)
        try require(state.ltcStatus.phase == .recording, "Current raw recording confirmation was dropped")
    }
    test("STOP remains finishing when earlier queued raw audio states arrive") {
        let state = AudioRecordingState(), url = URL(fileURLWithPath: "/offline/received.wav")
        let id = state.prepareLTC(url: url); state.markLTCFinishing()
        var stale = PCMRecordingStatus(); stale.url = url; stale.sessionID = id; stale.phase = .recording
        state.acceptLTC(stale)
        try require(state.ltcStatus.phase == .finishing, "An old Recording status reversed the operator's STOP")
        stale.phase = .waitingForSamples; state.acceptLTC(stale)
        try require(state.ltcStatus.phase == .finishing, "An old Waiting status reversed the operator's STOP")
        stale.phase = .completed; state.acceptLTC(stale)
        try require(state.ltcStatus.phase == .completed, "File finalization did not complete the STOP")
    }
    test("reopened document invalidates old recording status even with the same URL") {
        let state = AudioRecordingState(), url = URL(fileURLWithPath: "/offline/received.wav")
        let old = state.prepareLTC(url: url); state.resetDocumentContext()
        var stale = PCMRecordingStatus(); stale.url = url; stale.sessionID = old; stale.phase = .completed
        state.acceptLTC(stale)
        try require(state.ltcStatus.phase == .idle && state.ltcStatus.url == nil && state.audioStatus.phase == .idle,
                    "Late recorder completion replaced the reopened document's idle state")
    }
    test("music status checks both request nonce and producer session when a WAV path is reused") {
        let state = AudioRecordingState(), url = URL(fileURLWithPath: "/offline/music.wav")
        let old = state.prepareAudioRequest(url: url), current = state.prepareAudioRequest(url: url)
        var stale = PCMRecordingStatus(); stale.url = url; stale.sessionID = old; stale.phase = .failed
        state.acceptAudio(stale, requestID: current)
        try require(state.audioStatus.phase == .idle, "An older writer reached a newer callback for the same filename")
        stale.sessionID = current; stale.phase = .recording; state.acceptAudio(stale, requestID: current)
        try require(state.audioStatus.phase == .recording, "Current music recording confirmation was rejected")
        state.resetDocumentContext(); stale.phase = .completed; state.acceptAudio(stale, requestID: current)
        try require(state.audioStatus.phase == .idle, "Old music completion crossed a document replacement")
    }
    test("audio recording input and destination are normalized and saved in project configuration") {
        let store = recordingStore()
        let value = AudioRecordingOptions(deviceUID: "Scarlett Solo stable UID", deviceName: "Scarlett Solo 4th Gen", channel: 1, channelCount: 1, directoryPath: "/offline/take-recordings")
        store.setAudioRecordingOptions(value)
        let configuration = store.audioConfigurationForTest
        try require(configuration.audioRecording == value && store.audioRecording.configuration == value,
                    "Audio destination or stable USB input choice was omitted from the project configuration")
        let data = try JSONEncoder().encode(configuration), restored = try JSONDecoder().decode(ProjectApplicationConfiguration.self, from: data)
        try require(restored.audioRecording == value, "Saving/loading configuration lost selected audio source/channel/path")
        store.isProjectLocked = true; store.setAudioRecordingOptions(.init(deviceUID: "Other device"))
        try require(store.audioRecording.configuration == value, "A locked project allowed recorder configuration changes")
    }
    test("stale audio placement editor cannot change a reopened same-UUID song and clip") {
        let store = recordingStore(), id = store.project.scenes[0].id
        let clip = ReferenceAudioClip(path: "/offline/rehearsal.wav", sourceInSeconds: 1, sourceOutSeconds: 10, timelineStartFrame: 0)
        store.project.scenes[0].audioPath = clip.path; store.project.scenes[0].audioClip = clip
        let original = store.project, projectID = store.project.id, oldSession = store.documentSessionID
        store.documentSessionID = UUID()
        var draft = clip; draft.sourceInSeconds = 2
        let dirty = store.dirty, updates = store.fake.updates
        store.updateSongAudioClip(draft, sceneID: id, projectID: projectID, documentSessionID: oldSession,
            expectedClip: clip, expectedFrameRate: .fps25)
        try require(store.project == original && store.dirty == dirty && store.fake.updates == updates,
                    "Old editor changed audio placement after reopening the same project/song UUID")
    }

}
