import Combine
import Foundation
import KosaCore
import KosaHardware

struct PendingRecordedAudioPlacement: Identifiable, Sendable {
    let id: UUID
    let status: PCMRecordingStatus
    let projectID: UUID
    let documentSessionID: UUID
    let frameRate: FrameRate
}

@MainActor extension AppStore {
    func updateSongAudioClip(_ clip: ReferenceAudioClip, sceneID: UUID, projectID: UUID? = nil,
                            documentSessionID: UUID? = nil, expectedClip: ReferenceAudioClip? = nil,
                            expectedFrameRate: FrameRate? = nil) {
        guard projectID == nil || projectID == project.id,
              documentSessionID == nil || documentSessionID == self.documentSessionID,
              expectedFrameRate == nil || expectedFrameRate == project.frameRate else { return }
        guard canEdit, !recording, !projectDocumentActivity.isBusy,
              let index = project.scenes.firstIndex(where: { $0.id == sceneID }), clip.validSourceRange else {
            errorMessage = tr("Enter a valid audio timecode and source In/Out in seconds."); return
        }
        let original = project.scenes[index]
        guard expectedClip == nil || expectedClip == original.effectiveAudioClip else { return }
        if let ltc = original.ltcReference,
           URL(fileURLWithPath: ltc.path).standardizedFileURL == URL(fileURLWithPath: clip.path).standardizedFileURL {
            errorMessage = tr("This WAV is the song's LTC-only source. Choose a separate audio recording."); return
        }
        if self.sceneID == sceneID {
            let duration = original.effectiveVideoClip != nil ? songAudioPlayback.duration : mediaDuration
            if duration > 0, clip.sourceInSeconds >= duration || (clip.sourceOutSeconds.map { $0 > duration + 0.001 } ?? false) {
                errorMessage = tr("The audio segment exceeds the source file duration."); return
            }
        }
        var candidate = project; candidate.scenes[index].audioClip = clip; candidate.scenes[index].audioPath = clip.path
        let errors = ProjectIO.validate(candidate).filter { $0.severity == .error }
        guard errors.isEmpty else { errorMessage = errors.map(\.message).joined(separator: "\n"); return }
        mutate { $0 = candidate }
        if self.sceneID == sceneID { loadMedia() }
    }
    func configureRecordedAudioPlacementObservers() {
        let state = audioRecording
        guard state.placementSubscriptions.isEmpty else { return }
        $automationState.dropFirst().sink { [weak self] _ in self?.scheduleRecordedAudioPlacementRetry() }.store(in: &state.placementSubscriptions)
        $recording.dropFirst().sink { [weak self] _ in self?.scheduleRecordedAudioPlacementRetry() }.store(in: &state.placementSubscriptions)
        $isProjectLocked.dropFirst().sink { [weak self] _ in self?.scheduleRecordedAudioPlacementRetry() }.store(in: &state.placementSubscriptions)
        $projectDocumentActivity.dropFirst().sink { [weak self] _ in self?.scheduleRecordedAudioPlacementRetry() }.store(in: &state.placementSubscriptions)
        state.$placementQueue.dropFirst().sink { [weak self] _ in self?.projectConfigurationDidChange() }.store(in: &state.placementSubscriptions)
        state.$lastCompletedPlacement.dropFirst().sink { [weak self] _ in self?.projectConfigurationDidChange() }.store(in: &state.placementSubscriptions)
        $project.dropFirst().sink { [weak self] _ in self?.scheduleRecordedAudioPlacementRetry() }.store(in: &state.placementSubscriptions)
        state.onPlacementRestored = { [weak self] in self?.scheduleRecordedAudioPlacementRetry() }
        state.onStatusSettled = { [weak self] in self?.finishRecordedAudioPlacementWaitersIfReady() }
    }
    private func scheduleRecordedAudioPlacementRetry() {
        Task { @MainActor [weak self] in self?.retryRecordedAudioPlacement(); self?.finishRecordedAudioPlacementWaitersIfReady() }
    }
    func completedIndependentAudio(_ status: PCMRecordingStatus, projectID: UUID, documentSessionID: UUID,
                                   frameRate: FrameRate, automatic: Bool) {
        guard self.project.id == projectID, self.documentSessionID == documentSessionID else { return }
        let request = PendingRecordedAudioPlacement(id: status.sessionID ?? UUID(), status: status,
            projectID: projectID, documentSessionID: documentSessionID, frameRate: frameRate)
        audioRecording.lastCompletedPlacement = request
        guard automatic else {
            audioRecording.placementMessage = tr("Audio saved with timecode metadata. Use Place recorded audio to add it to the timeline.")
            finishRecordedAudioPlacementWaitersIfReady(); return
        }
        if !audioRecording.placementQueue.contains(where: { $0.id == request.id }) { audioRecording.placementQueue.append(request) }
        retryRecordedAudioPlacement()
    }
    func retryRecordedAudioPlacement() {
        guard let request = audioRecording.pendingPlacement, !audioRecording.placementBusy else { return }
        guard validRecordedAudioPlacementContext(request) else {
            audioRecording.placementQueue.removeAll { $0.id == request.id }
            audioRecording.placementMessage = tr("Audio saved. The project or frame rate changed; place the recording manually.")
            retryRecordedAudioPlacement(); finishRecordedAudioPlacementWaitersIfReady(); return
        }
        guard canEdit, !recording, !projectDocumentActivity.isBusy else {
            audioRecording.placementMessage = tr("Audio saved. Disarm, stop switcher REC, or unlock the project to place it on the timeline.")
            return
        }
        prepareRecordedAudioPlacement(request, replacingSceneID: nil)
    }
    func placeLastRecordedAudio(replaceSelectedSong: Bool = false) {
        let source = replaceSelectedSong ? audioRecording.lastCompletedPlacement : (audioRecording.pendingPlacement ?? audioRecording.lastCompletedPlacement)
        guard !audioRecording.placementBusy, let request = source,
              validRecordedAudioPlacementContext(request), canEdit, !recording, !projectDocumentActivity.isBusy else { return }
        if replaceSelectedSong, sceneID == nil { return }
        prepareRecordedAudioPlacement(request, replacingSceneID: replaceSelectedSong ? sceneID : nil)
    }
    private func validRecordedAudioPlacementContext(_ request: PendingRecordedAudioPlacement) -> Bool {
        project.id == request.projectID && documentSessionID == request.documentSessionID && project.frameRate == request.frameRate
    }
    private func prepareRecordedAudioPlacement(_ request: PendingRecordedAudioPlacement, replacingSceneID: UUID?) {
        guard let path = request.status.url?.path, let anchor = request.status.firstSampleAnchor else {
            audioRecording.placementQueue.removeAll { $0.id == request.id }
            audioRecording.placementMessage = tr("The recording does not contain valid sample and timecode coordinates.")
            finishRecordedAudioPlacementWaitersIfReady(); return
        }
        let original = project, revision = projectRevision, token = UUID()
        let description = tr("Automatically created from recorded rehearsal audio.")
        audioRecording.placementToken = token; audioRecording.placementBusy = true
        audioRecording.placementMessage = tr("Placing recorded audio on the timeline…")
        let work = Task.detached(priority: .utility) {
            try Task.checkCancellation()
            return try RecordedAudioPlacement.prepare(project: original, path: path, sampleRate: request.status.sampleRate,
                sampleFrames: request.status.sampleFrames, anchor: anchor, events: request.status.clockEvents,
                createdSongDescription: description, replacingExistingAudioForSceneID: replacingSceneID)
        }
        audioRecording.placementTask = Task { [weak self] in
            do {
                let plan = try await withTaskCancellationHandler(operation: { try await work.value }, onCancel: { work.cancel() })
                guard let self, self.audioRecording.placementToken == token else { return }
                self.audioRecording.placementBusy = false; self.audioRecording.placementTask = nil
                guard self.validRecordedAudioPlacementContext(request) else { self.retryRecordedAudioPlacement(); self.finishRecordedAudioPlacementWaitersIfReady(); return }
                // A new rehearsal take, song edit, or save snapshot can arrive
                // while preparation runs. Replan instead of installing old shots.
                guard self.projectRevision == revision, self.project == original else {
                    if replacingSceneID != nil { self.audioRecording.placementMessage = self.tr("The project changed while preparing audio placement. Try again.") }
                    else { self.retryRecordedAudioPlacement() }
                    self.finishRecordedAudioPlacementWaitersIfReady(); return
                }
                guard self.canEdit, !self.recording, !self.projectDocumentActivity.isBusy else {
                    self.audioRecording.placementMessage = self.tr("Audio saved. Disarm, stop switcher REC, or unlock the project to place it on the timeline.")
                    self.finishRecordedAudioPlacementWaitersIfReady(); return
                }
                let errors = ProjectIO.validate(plan.project).filter { $0.severity == .error }
                guard errors.isEmpty else { throw AudioPlacementValidationError(text: errors.map(\.message).joined(separator: "\n")) }
                self.audioRecording.placementQueue.removeAll { $0.id == request.id }
                if plan.isChanged {
                    self.mutate { $0 = plan.project }
                    if self.sceneID == nil, let id = plan.createdSceneIDs.first {
                        self.selectScene(id, seekToStart: false); self.setlistEditingSceneID = id
                    } else { self.loadMedia() }
                }
                var messages = [String(format: self.tr("Recorded audio placed in %d song(s)."), plan.placedSceneIDs.count)]
                for issue in plan.issues.prefix(6) {
                    let prefix = issue.sceneName.map { $0 + ": " } ?? ""
                    let source = String(format: " [%.3f–%.3f s]", Double(issue.sourceStartSample) / request.status.sampleRate, Double(issue.sourceEndSample) / request.status.sampleRate)
                    messages.append(prefix + self.tr(issue.localizedDescription) + source)
                }
                if plan.issues.count > 6 { messages.append(String(format: self.tr("Additional audio placement notices: %d"), plan.issues.count - 6)) }
                self.audioRecording.placementMessage = messages.joined(separator: "\n")
                self.log(self.audioRecording.placementMessage + " " + path)
                self.retryRecordedAudioPlacement(); self.finishRecordedAudioPlacementWaitersIfReady()
            } catch {
                guard let self, self.audioRecording.placementToken == token else { return }
                self.audioRecording.placementBusy = false; self.audioRecording.placementTask = nil
                self.audioRecording.placementQueue.removeAll { $0.id == request.id }
                self.audioRecording.placementMessage = self.tr("Audio saved; automatic timeline placement failed.") + " " + self.tr(error.localizedDescription)
                self.retryRecordedAudioPlacement(); self.finishRecordedAudioPlacementWaitersIfReady()
            }
        }
    }
    /// Quit must save after finalization and placement, so the new clip is part
    /// of the saved project rather than arriving after its last save snapshot.
    func finishAudioFileRecordingsAndPlacement(completion: @escaping () -> Void) {
        audioRecording.placementFinishWaiters.append(completion)
        audioRecording.fileFinishPending = true
        finishAudioFileRecordings { [weak self] in
            guard let self else { completion(); return }
            self.audioRecording.fileFinishPending = false
            self.retryRecordedAudioPlacement(); self.finishRecordedAudioPlacementWaitersIfReady()
        }
    }
    private func finishRecordedAudioPlacementWaitersIfReady() {
        let state = audioRecording
        guard !state.fileFinishPending, !state.ltcStatus.isActive, !state.audioStatus.isActive, !state.placementBusy else { return }
        // A password lock is a deliberate edit barrier. The file is finalized;
        // keep its pending request visible without making Quit wait forever.
        guard state.pendingPlacement == nil || isProjectLocked else { return }
        let callbacks = state.placementFinishWaiters; state.placementFinishWaiters.removeAll()
        callbacks.forEach { $0() }
    }
}

private struct AudioPlacementValidationError: LocalizedError {
    let text: String
    var errorDescription: String? { text }
}
