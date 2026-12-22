import AppKit
import AVFoundation
import Combine
import KosaCore
import KosaHardware
import UniformTypeIdentifiers

@MainActor final class AudioRecordingState: ObservableObject {
    @Published var configuration = AudioRecordingOptions()
    @Published private(set) var ltcStatus = PCMRecordingStatus()
    @Published private(set) var audioStatus = PCMRecordingStatus()
    @Published var authorizationPending = false
    @Published var placementMessage = ""
    @Published var placementBusy = false
    @Published var placementQueue: [PendingRecordedAudioPlacement] = []
    var pendingPlacement: PendingRecordedAudioPlacement? { placementQueue.first }
    @Published var lastCompletedPlacement: PendingRecordedAudioPlacement?
    var placementTask: Task<Void, Never>?
    var placementToken = UUID()
    var placementSubscriptions: [AnyCancellable] = []
    var onCompletedAudio: ((PCMRecordingStatus) -> Void)?
    var onStatusSettled: (() -> Void)?
    var onPlacementRestored: (() -> Void)?
    var placementFinishWaiters: [() -> Void] = []
    var fileFinishPending = false
    private var completedMusicToken: UUID?
    private var expectedLTCURL: URL?
    private var expectedLTCSessionID: UUID?
    private var expectedAudioURL: URL?
    let audioSession = PCMRecordingSession()
    private var capture: AudioInputCapture?
    private let inputQueue = DispatchQueue(label: "KosaEdit.recording.input", qos: .userInitiated)
    private var musicToken = UUID()
    @discardableResult func prepareLTC(url: URL) -> UUID {
        let id = UUID(); expectedLTCSessionID = id
        expectedLTCURL = url; ltcStatus = .init(); ltcStatus.url = url; ltcStatus.sessionID = id; ltcStatus.phase = .waitingForSamples
        return id
    }
    func acceptLTC(_ status: PCMRecordingStatus) {
        guard expectedLTCSessionID != nil, status.sessionID == expectedLTCSessionID, status.url == expectedLTCURL else { return }
        if ltcStatus.phase == .finishing && (status.phase == .waitingForSamples || status.phase == .recording) { return }
        ltcStatus = status
        if !status.isActive { onStatusSettled?() }
    }
    func startAudio(url: URL, deviceID: UInt32, channel: Int, channelCount: Int, description: String,
                    anchorProvider: @escaping PCMRecordingSession.AnchorProvider) throws {
        guard !audioStatus.isActive, !ltcStatus.isActive || url != expectedLTCURL else {
            throw LTCAudioError.message("An audio recording is already active or finishing.")
        }
        let token = prepareAudioRequest(url: url)
        try audioSession.start(url: url, description: description, sessionID: token, anchorProvider: anchorProvider)
        audioStatus = .init(); audioStatus.url = url; audioStatus.phase = .waitingForSamples
        let input = AudioInputCapture()
        input.onSamples = { [weak audioSession] buffer, uptime in
            audioSession?.enqueue(buffer: buffer, channels: channel..<(channel + channelCount), uptime: uptime)
        }
        input.onError = { [weak audioSession] message in audioSession?.fail(message) }
        capture = input
        let session = audioSession
        inputQueue.async {
            do {
                try input.start(deviceID: deviceID)
                guard channel >= 0, (1...2).contains(channelCount), channel + channelCount <= input.channelCount else {
                    throw LTCAudioError.message("The selected recording channels are unavailable.")
                }
            } catch { input.stop(); session.fail(error.localizedDescription) }
        }
    }
    @discardableResult func prepareAudioRequest(url: URL) -> UUID {
        let token = UUID(); musicToken = token; completedMusicToken = nil; expectedAudioURL = url
        audioSession.onStatus = { [weak self] status in Task { @MainActor in self?.acceptAudio(status, requestID: token) } }
        return token
    }
    func acceptAudio(_ status: PCMRecordingStatus, requestID: UUID) {
        guard musicToken == requestID, status.sessionID == requestID, status.url == expectedAudioURL else { return }
        if audioStatus.phase == .finishing && (status.phase == .waitingForSamples || status.phase == .recording) { return }
        audioStatus = status
        if status.phase == .failed || status.phase == .completed {
            let input = capture; capture = nil; inputQueue.async { input?.stop() }
        }
        if status.phase == .completed, completedMusicToken != requestID {
            completedMusicToken = requestID; onCompletedAudio?(status)
        }
        if !status.isActive { onStatusSettled?() }
    }
    func stopAudio(completion: (() -> Void)? = nil) {
        let input = capture, session = audioSession; capture = nil
        if audioStatus.isActive { audioStatus.phase = .finishing }
        // Reject new callback samples immediately, then wait for HAL shutdown
        // and file finalization before reporting termination readiness.
        session.stop()
        inputQueue.async { input?.stop(); session.stop(completion: completion) }
    }
    func stopAll() { stopAudio() }
    func resetDocumentContext() {
        musicToken = UUID(); expectedAudioURL = nil; expectedLTCURL = nil; expectedLTCSessionID = nil
        audioStatus = .init(); ltcStatus = .init(); authorizationPending = false
        onCompletedAudio = nil; completedMusicToken = nil
        placementTask?.cancel(); placementTask = nil; placementToken = UUID()
        placementQueue = []; lastCompletedPlacement = nil; placementMessage = ""; placementBusy = false
    }
    /// Changes only archived path references, retaining queue order, coordinates,
    /// active capture state and recordings completed after the history action.
    @discardableResult func relinkArchivedPaths(_ changes: [RecordedAudioPathRelink]) -> [RecordedAudioPathRelink] {
        guard !changes.isEmpty else { return [] }
        var applied = Set<RecordedAudioPathRelink>()
        func rewrite(_ request: PendingRecordedAudioPlacement) -> PendingRecordedAudioPlacement {
            guard let path = request.status.url?.path,
                  let change = changes.first(where: { $0.recordingID == request.id && $0.fromPath == path }) else { return request }
            var status = request.status; status.url = URL(fileURLWithPath: change.toPath)
            applied.insert(change)
            return .init(id: request.id, status: status, projectID: request.projectID,
                         documentSessionID: request.documentSessionID, frameRate: request.frameRate)
        }
        let pending = placementQueue.map(rewrite)
        if !applied.isEmpty { placementQueue = pending }
        if let last = lastCompletedPlacement {
            let revised = rewrite(last)
            if revised.status.url != last.status.url { lastCompletedPlacement = revised }
        }
        if !audioStatus.isActive, let id = audioStatus.sessionID, let path = audioStatus.url?.path,
           let change = applied.first(where: { $0.recordingID == id && $0.fromPath == path }) {
            audioStatus.url = URL(fileURLWithPath: change.toPath)
        }
        return changes.filter { applied.contains($0) }
    }
    var archivedPendingPlacements: [RecordedAudioPlacementArchive] { placementQueue.compactMap(Self.archive) }
    var archivedLastPlacement: RecordedAudioPlacementArchive? { lastCompletedPlacement.flatMap(Self.archive) }
    private static func archive(_ request: PendingRecordedAudioPlacement) -> RecordedAudioPlacementArchive? {
        guard let path = request.status.url?.path, let anchor = request.status.firstSampleAnchor else { return nil }
        return .init(id: request.id, path: path, sampleRate: request.status.sampleRate, sampleFrames: request.status.sampleFrames,
            channels: request.status.channels, firstSampleAnchor: anchor, clockEvents: request.status.clockEvents, frameRate: request.frameRate)
    }
    func restorePlacements(pending: [RecordedAudioPlacementArchive], last: RecordedAudioPlacementArchive?, projectID: UUID, documentSessionID: UUID) {
        func restore(_ saved: RecordedAudioPlacementArchive) -> PendingRecordedAudioPlacement? {
            guard saved.isValid else { return nil }
            var status = PCMRecordingStatus(); status.phase = .completed; status.url = URL(fileURLWithPath: saved.path)
            status.sessionID = saved.id; status.sampleRate = saved.sampleRate; status.channels = saved.channels
            status.sampleFrames = saved.sampleFrames; status.bytesWritten = saved.sampleFrames <= Int64.max / Int64(saved.channels * 3) ? saved.sampleFrames * Int64(saved.channels * 3) : 0
            status.firstSampleAnchor = saved.firstSampleAnchor; status.clockEvents = saved.clockEvents
            status.firstSampleTimecode = Timecode.format(Int64(saved.firstSampleAnchor.framePosition.rounded(.down)), rate: saved.firstSampleAnchor.frameRate)
            status.clock = saved.firstSampleAnchor.clock
            return .init(id: saved.id, status: status, projectID: projectID, documentSessionID: documentSessionID, frameRate: saved.frameRate)
        }
        placementQueue = pending.compactMap(restore)
        lastCompletedPlacement = last.flatMap(restore) ?? placementQueue.last
        if let latest = lastCompletedPlacement { audioStatus = latest.status }
        if !placementQueue.isEmpty { placementMessage = "Audio saved. Disarm, stop switcher REC, or unlock the project to place it on the timeline." }
        onPlacementRestored?()
    }
    func markLTCFinishing() { if ltcStatus.isActive { ltcStatus.phase = .finishing } }
    func addClockEvent(_ event: AudioTimecodeAnchor) { audioSession.addClockEvent(event) }
}

extension AppStore {
    func configureAudioRecording() {
        conductor.onLTCRecordingStatus = { [weak self] status in Task { @MainActor in self?.audioRecording.acceptLTC(status) } }
        let session = audioRecording.audioSession
        conductor.onAudioClockEvent = { [weak session] event in session?.addClockEvent(event) }
        configureRecordedAudioPlacementObservers()
    }
    func setAudioRecordingOptions(_ value: AudioRecordingOptions) {
        guard !isProjectLocked, !audioRecording.audioStatus.isActive else { return }
        audioRecording.configuration = value.normalized
        projectConfigurationDidChange()
    }
    var audioRecordingDevice: AudioInputDevice? {
        let value = audioRecording.configuration
        if !value.deviceUID.isEmpty { return audioDevices.first { $0.uid == value.deviceUID } }
        if !value.deviceName.isEmpty { return audioDevices.first { $0.name == value.deviceName } }
        return audioDevices.first { $0.id == audioDeviceID } ?? audioDevices.first
    }
    func toggleLTCFileRecording() {
        if audioRecording.ltcStatus.isActive {
            audioRecording.markLTCFinishing(); conductor.stopLTCRecording(); return
        }
        guard !isProjectLocked, !projectDocumentActivity.isBusy, ltcMonitoring else {
            errorMessage = tr("Start the LTC input monitor before recording its signal."); return
        }
        let projectID = project.id, epoch = documentSessionID, input = audioDeviceID, channel = audioChannel
        guard let url = chooseAudioRecordingDestination(kind: "LTC") else { return }
        guard projectID == project.id, epoch == documentSessionID, input == audioDeviceID, channel == audioChannel,
              !isProjectLocked, !projectDocumentActivity.isBusy, ltcMonitoring, !audioRecording.ltcStatus.isActive else {
            errorMessage = tr("The project or audio input changed while choosing the recording file. Try again."); return
        }
        rememberAudioRecordingDirectory(url)
        let commandID = audioRecording.prepareLTC(url: url)
        conductor.startLTCRecording(url: url, projectID: project.id, documentSessionID: documentSessionID, commandID: commandID)
    }
    func toggleIndependentAudioRecording() {
        if audioRecording.audioStatus.isActive { audioRecording.stopAudio(); return }
        guard !isProjectLocked, !projectDocumentActivity.isBusy, !audioRecording.authorizationPending, let device = audioRecordingDevice else { errorMessage = tr("Choose an available audio recording input."); return }
        let value = audioRecording.configuration.normalized
        guard value.channel + value.channelCount <= device.channels else { errorMessage = tr("The selected recording channels are unavailable."); return }
        let projectID = project.id, epoch = documentSessionID
        let permission = AVCaptureDevice.authorizationStatus(for: .audio)
        if permission == .notDetermined {
            audioRecording.authorizationPending = true
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in Task { @MainActor in
                guard let self else { return }; self.audioRecording.authorizationPending = false
                guard self.project.id == projectID, self.documentSessionID == epoch,
                      self.audioRecording.configuration == value, !self.isProjectLocked, !self.projectDocumentActivity.isBusy,
                      !self.audioRecording.audioStatus.isActive else { return }
                if granted { self.toggleIndependentAudioRecording() }
                else { self.errorMessage = self.tr("Microphone access is unavailable. Enable KosaEdit in System Settings → Privacy & Security → Microphone.") }
            } }
            return
        }
        guard permission == .authorized else {
            errorMessage = tr("Microphone access is unavailable. Enable KosaEdit in System Settings → Privacy & Security → Microphone."); return
        }
        guard let url = chooseAudioRecordingDestination(kind: "Audio") else { return }
        guard projectID == project.id, epoch == documentSessionID, audioRecording.configuration == value,
              audioRecordingDevice?.id == device.id, !isProjectLocked, !projectDocumentActivity.isBusy,
              !audioRecording.audioStatus.isActive else {
            errorMessage = tr("The project or audio input changed while choosing the recording file. Try again."); return
        }
        rememberAudioRecordingDirectory(url)
        let conductor = self.conductor!, frameRate = project.frameRate
        audioRecording.onCompletedAudio = { [weak self] status in
            self?.completedIndependentAudio(status, projectID: projectID, documentSessionID: epoch,
                frameRate: frameRate, automatic: value.automaticallyPlaceOnTimeline)
        }
        let description = [project.name, scene?.name].compactMap { $0 }.joined(separator: " · ")
        do {
            try audioRecording.startAudio(url: url, deviceID: device.id, channel: value.channel,
                channelCount: value.channelCount, description: description) { [weak conductor] timestamp, completion in
                    guard let conductor else { completion(nil); return }
                    conductor.audioTimecodeAnchor(at: timestamp, projectID: projectID, documentSessionID: epoch, completion: completion)
                }
        } catch { errorMessage = tr(error.localizedDescription) }
    }
    /// Project replacement and termination close both writers; independent audio
    /// is intentionally unaffected by starting/stopping switcher-cue REC.
    func stopAudioFileRecordings() { audioRecording.stopAll(); audioRecording.markLTCFinishing(); conductor.stopLTCRecording() }
    func resetAudioRecordingDocumentContext() { audioRecording.resetDocumentContext() }
    var hasActiveAudioFileRecording: Bool { audioRecording.ltcStatus.isActive || audioRecording.audioStatus.isActive }
    func finishAudioFileRecordings(completion: @escaping () -> Void) {
        let group = DispatchGroup()
        group.enter(); audioRecording.stopAudio { group.leave() }
        group.enter(); conductor.stopLTCRecording { group.leave() }
        group.notify(queue: .main, execute: completion)
    }
    private func rememberAudioRecordingDirectory(_ url: URL) {
        var value = audioRecording.configuration; value.directoryPath = url.deletingLastPathComponent().path
        audioRecording.configuration = value; projectConfigurationDidChange()
    }
    private func chooseAudioRecordingDestination(kind: String) -> URL? {
        let panel = NSSavePanel(); panel.allowedContentTypes = [.wav]; panel.canCreateDirectories = true
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = TimeZone(identifier: "Europe/Warsaw"); formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        panel.nameFieldStringValue = "KosaEdit-\(kind)-\(formatter.string(from: Date())).wav"
        let directory = audioRecording.configuration.directoryPath
        if !directory.isEmpty { panel.directoryURL = URL(fileURLWithPath: directory, isDirectory: true) }
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        guard !FileManager.default.fileExists(atPath: url.path), !FileManager.default.fileExists(atPath: url.appendingPathExtension("clock-events.json").path) else {
            errorMessage = tr("Choose a new recording filename. Existing files are not overwritten."); return nil
        }
        return url
    }
}
