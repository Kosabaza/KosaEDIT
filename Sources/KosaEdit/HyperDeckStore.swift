import Foundation
import Combine
import KosaCore
import KosaHardware

/// Isolated observation boundary: deck timecode must not invalidate AppStore or
/// the timeline. Session identity prevents an old deck repainting a new project.
@MainActor final class HyperDeckStore: ObservableObject {
    @Published private(set) var configuration = HyperDeckConfiguration()
    @Published private(set) var state = HyperDeckClientState()
    @Published var selectedClipID: Int?
    @Published var gotoTimecode = "00:00:00:00"
    private var client: HyperDeckClient?
    private var connectionToken = UUID()
    private(set) var documentSessionID = UUID()
    var onConfigurationChanged: (() -> Void)?
    private var lastTimelineSample: HyperDeckTimelineSample?

    var connected: Bool { state.phase == .connected }
    var connecting: Bool { state.phase == .connecting }
    var canControl: Bool { connected && state.snapshot.canControl }
    var isRecording: Bool { connected && state.snapshot.isRecording }
    var busy: Bool { state.pendingCommand != nil }

    func setConfiguration(_ value: HyperDeckConfiguration) {
        let normalized = value.normalized
        guard configuration != normalized else { return }
        // Endpoint and chase-map changes require an explicit reconnect/re-enable.
        if configuration.host != normalized.host || configuration.port != normalized.port || configuration.pollInterval != normalized.pollInterval {
            disconnect()
        } else if configuration.chase != normalized.chase && state.chaseEnabled { setChaseEnabled(false) }
        configuration = normalized; onConfigurationChanged?()
    }
    func reset(configuration: HyperDeckConfiguration = .init(), documentSessionID: UUID) {
        disconnect(); self.documentSessionID = documentSessionID
        self.configuration = configuration.normalized; selectedClipID = nil; gotoTimecode = "00:00:00:00"; lastTimelineSample = nil
    }
    func connect() {
        disconnect()
        guard configuration.hasValidAddress else { state.message = "Enter a valid HyperDeck host and TCP port."; return }
        let token = UUID(); connectionToken = token
        let session = documentSessionID
        let adapter = HyperDeckClient(); client = adapter; state.phase = .connecting
        adapter.onState = { [weak self] value in
            Task { @MainActor in
                guard let self, self.connectionToken == token, self.documentSessionID == session else { return }
                self.state = value
                if let selected = self.selectedClipID, !value.snapshot.clips.contains(where: { $0.id == selected }) { self.selectedClipID = nil }
            }
        }
        adapter.connect(configuration: configuration, documentSessionID: session)
    }
    func disconnect() {
        connectionToken = UUID(); let old = client; client = nil; old?.disconnect()
        state = .init(); selectedClipID = nil
    }
    func refresh() { client?.refresh() }
    func supports(_ command: HyperDeckCommand) -> Bool {
        if let caps = state.snapshot.capabilities { return caps.supports(command) }
        if case .gotoClipFrame = command { return false }
        return true
    }
    func execute(_ command: HyperDeckCommand) { client?.execute(command) }
    func play() { execute(.play(speed: configuration.playbackSpeed, loop: configuration.loop, singleClip: configuration.singleClip)) }
    func pause() { execute(.pause) }
    func stop() { execute(.stop) }
    func record() { execute(.record(name: configuration.recordingName)) }
    func selectClip() { if let id = selectedClipID { execute(.gotoClip(id)) } }
    func seek() { execute(.gotoTimecode(gotoTimecode)) }
    func setChaseEnabled(_ value: Bool) {
        client?.setChase(enabled: value, configuration: configuration.chase, documentSessionID: documentSessionID)
        if value, let sample = lastTimelineSample { client?.updateTimeline(sample) }
    }
    func updateTimeline(_ sample: HyperDeckTimelineSample) {
        guard sample.documentSessionID == documentSessionID else { return }
        lastTimelineSample = sample
        if state.chaseEnabled { client?.updateTimeline(sample) }
    }
}
