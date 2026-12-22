import Foundation
import Combine

@MainActor func runAudioReferenceMatchStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    func ready() -> (AppStore, AudioReferenceMatchState) {
        let store = recordingStore()
        store.project.scenes[0].audioClip = .init(path: "/offline/matching-song.wav", sourceInSeconds: 2, sourceOutSeconds: 8, timelineStartFrame: 100)
        store.project.scenes[0].audioPath = "/offline/matching-song.wav"
        store.project.scenes[0].videoClip = .init(path: "/offline/concert.mov", timelineStartFrame: 100)
        store.project.scenes[0].videoPath = "/offline/concert.mov"
        let scene = store.scene!, state = AudioReferenceMatchState()
        state.loadSelection(scene); state.queryInSeconds = 4
        let context = AudioReferenceMatchContext(projectID: store.project.id, documentSessionID: store.documentSessionID,
            songID: scene.id, frameRate: store.project.frameRate, expectedAudio: scene.effectiveAudioClip,
            expectedVideo: scene.effectiveVideoClip, expectedSongStart: scene.startFrame, expectedSongDuration: scene.durationFrames,
            query: scene.effectiveAudioClip!, queryAnalysisInSeconds: 4, sourcePath: "/offline/concert.mov", playbackPath: "/offline/concert.mov")
        let result = AudioMatchResult(candidates: [.init(offsetFrames: 1563, similarity: 0.94, matchingAnchors: 80, coverage: 0.9)], ambiguous: false, queryDuration: 4, sourceDuration: 100)
        state.showReview(result, context: context, sourceDuration: 100)
        return (store, state)
    }
    test("audio match requires explicit candidate preview before it can alter media") {
        let (store, state) = ready(), original = store.project
        try require(!store.canApplyReferenceAudioMatch(state) && !store.applyReferenceAudioMatch(state) && store.project == original,
                    "Unpreviewed match was applied")
        state.preview(); try require(store.canApplyReferenceAudioMatch(state) && state.previewPlayer?.isMuted == true && state.previewPlayer?.rate == 0,
                    "Explicit preview is not muted/paused or does not enable review")
        state.invalidate()
    }
    test("matched video preserves audio offset TC shots and one Undo restores previous clip") {
        let (store, state) = ready(), original = store.project, frame = store.frame
        state.preview(); try require(store.applyReferenceAudioMatch(state), "Reviewed match could not be applied")
        let scene = store.scene!, clip = scene.effectiveVideoClip!
        try require(abs(clip.sourceInSeconds - (1563 * 0.032 - 2)) < 0.00001 && clip.timelineStartFrame == 100,
                    "Analysis section offset changed the song audio's TC anchor")
        try require(scene.audioClip == original.scenes[0].audioClip && scene.audioPath == original.scenes[0].audioPath && scene.shots == original.scenes[0].shots && store.frame == frame,
                    "Applying video moved audio, shots or playhead")
        store.undo(); try require(store.project.scenes == original.scenes, "One Undo did not restore the previous media assignment")
        state.invalidate(); store.mediaPlayer = nil; store.songAudioPlayback.load(path: nil)
    }
    test("audio match cannot cross an equal-UUID reopened document") {
        let (store, state) = ready(), original = store.project
        state.preview(); store.documentSessionID = UUID()
        try require(!store.canApplyReferenceAudioMatch(state) && !store.applyReferenceAudioMatch(state) && store.project == original,
                    "Old match crossed document sessions")
        state.invalidate()
    }
    test("audio match rejects changed frame rate song timing audio and video clips") {
        let (store, state) = ready(), original = store.project
        state.preview(); store.project.frameRate = .fps30
        try require(!store.canApplyReferenceAudioMatch(state), "Old-rate match stayed applicable")
        store.project = original; store.project.scenes[0].startFrame += 1
        try require(!store.canApplyReferenceAudioMatch(state), "Retimed song retained stale match")
        store.project = original; store.project.scenes[0].audioClip?.sourceInSeconds += 0.5
        try require(!store.canApplyReferenceAudioMatch(state), "Changed audio In retained stale match")
        store.project = original; store.project.scenes[0].videoClip?.sourceInSeconds += 0.5
        try require(!store.canApplyReferenceAudioMatch(state), "Changed video In retained stale match")
        state.invalidate()
    }
    test("audio match cannot edit while ARM cue REC or project opening blocks editing") {
        let (store, state) = ready()
        state.preview(); store.automationState = "Armed"
        try require(!store.canApplyReferenceAudioMatch(state), "ARM protection bypassed")
        store.automationState = "Disarmed"; store.recording = true
        try require(!store.canApplyReferenceAudioMatch(state), "Cue REC protection bypassed")
        store.recording = false; store.projectDocumentActivity = .opening
        try require(!store.canApplyReferenceAudioMatch(state), "Opening project protection bypassed")
        state.invalidate()
    }
    test("editing query In after matching disables stale apply") {
        let (store, state) = ready(), original = store.project
        state.preview(); state.queryInSeconds += 0.5
        try require(!store.canApplyReferenceAudioMatch(state) && !store.applyReferenceAudioMatch(state) && store.project == original,
                    "Mutable query UI shifted an already analysed proposal")
        state.invalidate()
    }
    test("switching candidate removes preview acknowledgement") {
        let (store, state) = ready()
        state.preview(); state.cancelPreview()
        try require(!store.canApplyReferenceAudioMatch(state), "Candidate remained approved after preview reset")
        state.invalidate()
    }
    test("preview disappearance pauses without publishing or removing the reviewed player") {
        let (store, state) = ready()
        state.preview()
        let player = try requireValue(state.previewPlayer, "Missing paused preview player")
        let candidate = state.previewedCandidateID, context = state.context
        var publications = 0
        let observation = state.objectWillChange.sink { publications += 1 }
        state.pausePreview(); state.pausePreview()
        try require(publications == 0, "Disappearance mutated ObservableObject state during native view teardown")
        try require(state.previewPlayer === player && player.isMuted && player.rate == 0,
                    "Disappearance removed, unmuted or resumed the preview decoder")
        try require(state.context == context && state.previewedCandidateID == candidate && store.canApplyReferenceAudioMatch(state),
                    "Pausing the disappearing surface consumed or changed the reviewed match")
        observation.cancel(); state.invalidate()
    }
    test("repeated preview cancellation is silent and preserves analysis for a new preview") {
        let (store, state) = ready()
        state.preview()
        let player = try requireValue(state.previewPlayer, "Missing preview player before cancellation")
        let result = state.result, context = state.context, candidate = state.selectedCandidateID
        state.cancelPreview()
        var publications = 0
        let observation = state.objectWillChange.sink { publications += 1 }
        for _ in 0..<20 { state.cancelPreview() }
        try require(publications == 0 && state.previewPlayer == nil && state.previewedCandidateID == nil && player.rate == 0,
                    "Repeated clear republished nil or resumed the removed player")
        try require(state.result == result && state.context == context && state.selectedCandidateID == candidate && !store.canApplyReferenceAudioMatch(state),
                    "Cancellation discarded the analysis or retained Apply acknowledgement")
        observation.cancel()
        state.preview()
        try require(state.previewPlayer != nil && state.previewPlayer !== player && state.previewPlayer?.isMuted == true && store.canApplyReferenceAudioMatch(state),
                    "Cancelled preview could not be reopened with a fresh muted decoder")
        state.invalidate()
    }
    test("applying a reviewed match clears presentation once and preserves one-step Undo") {
        let (store, state) = ready(), original = store.project
        state.preview()
        let player = try requireValue(state.previewPlayer, "Missing player before applying")
        var clearedPlayers = 0, clearedAcknowledgements = 0
        let playerObservation = state.$previewPlayer.dropFirst().sink { if $0 == nil { clearedPlayers += 1 } }
        let candidateObservation = state.$previewedCandidateID.dropFirst().sink { if $0 == nil { clearedAcknowledgements += 1 } }
        try require(store.applyReferenceAudioMatch(state), "Reviewed match failed to apply")
        try require(clearedPlayers == 1 && clearedAcknowledgements == 1 && player.rate == 0,
                    "Apply cleared the mounted preview repeatedly or left its transport running")
        try require(state.previewPlayer == nil && state.previewedCandidateID == nil && state.selectedCandidateID == nil && state.context == nil && state.result == nil,
                    "Apply left a stale preview, candidate or document context")
        try require(!state.busy && state.phase.isEmpty && state.videoPath == store.scene?.effectiveVideoClip?.path && state.audioPath == store.scene?.effectiveAudioClip?.path && state.message.contains("applied"),
                    "Apply did not reload linked media fields or show its completion status")
        playerObservation.cancel(); candidateObservation.cancel()
        let applied = store.project
        try require(!store.applyReferenceAudioMatch(state) && store.project == applied,
                    "A consumed match could apply a second edit")
        store.undo()
        try require(store.project.scenes == original.scenes, "Preview cleanup introduced a second Undo transaction")
        state.invalidate(); store.mediaPlayer = nil; store.songAudioPlayback.load(path: nil)
    }
    test("analysis rejects LTC-only reference before decoding any samples") {
        let (store, state) = ready(), original = store.project
        // Match a known LTC path even when it belongs to another song.
        var song = original.scenes[0]; song.id = UUID(); song.ltcReference = .init(path: state.audioPath, channel: 0, frameRate: .fps25, sampleRate: 48000, sampleCount: 192000, firstDecodedFrame: 0, firstSampleIndex: 0, detectedStartFrame: 0)
        store.project.scenes.append(song)
        store.analyseReferenceAudioMatch(state)
        try require(!state.busy && state.message.contains("LTC-only"), "Known LTC audio reached soundtrack decoding")
        state.invalidate()
    }
}
