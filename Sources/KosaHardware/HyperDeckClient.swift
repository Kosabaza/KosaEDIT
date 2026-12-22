import Foundation
import Network
import KosaCore

public enum HyperDeckConnectionPhase: String, Sendable { case disconnected, connecting, connected, failed }
public struct HyperDeckClientState: Equatable, Sendable {
    public var phase: HyperDeckConnectionPhase = .disconnected
    public var snapshot = HyperDeckSnapshot()
    public var pendingCommand: String?
    public var message = ""
    public var recordRequested = false
    public var chaseEnabled = false
    public init() {}
}

/// Serial asynchronous Ethernet adapter. No I/O, socket waits, or large response
/// parsing happens on the main actor. A reply has exactly one outstanding owner.
public final class HyperDeckClient: @unchecked Sendable {
    public var onState: (@Sendable (HyperDeckClientState) -> Void)?
    private let queue = DispatchQueue(label: "KosaEdit.HyperDeck", qos: .userInitiated)
    private var connection: NWConnection?
    private var generation = UUID()
    private var parser = HyperDeckMessageFramer()
    private var state = HyperDeckClientState()
    private var configuration = HyperDeckConfiguration()
    private var requests: [Request] = []
    private var current: Request?
    private var timer: DispatchSourceTimer?
    private var deadline: DispatchWorkItem?
    private var publishScheduled = false
    private var nextSlotPoll = 0.0
    private var pendingRecord = false
    private var transportSampledAt = 0.0
    private var chasePlanner = HyperDeckChasePlanner()
    private var documentSessionID = UUID()
    private var mailboxLock = NSLock()
    private var latestTimelineSample: HyperDeckTimelineSample?
    private var mailboxScheduled = false
    private struct Request {
        let id = UUID()
        let wire: String
        let label: String
        var automatic = false
        var chase = false
        var record = false
        var coalescingKey: String?
        var urgentStop = false
    }
    public init() {}
    deinit { connection?.cancel(); timer?.cancel(); deadline?.cancel() }

    public func connect(configuration: HyperDeckConfiguration, documentSessionID: UUID) {
        queue.async { [weak self] in self?.begin(configuration: configuration, documentSessionID: documentSessionID) }
    }
    public func disconnect() { queue.async { [weak self] in self?.close(phase: .disconnected, message: "") } }
    public func execute(_ command: HyperDeckCommand) { queue.async { [weak self] in self?.executeOnQueue(command) } }
    public func refresh() {
        queue.async { [weak self] in
            guard let self, self.state.phase == .connected else { return }
            for wire in ["transport info", "slot info", "clips get", "remote"] { self.enqueueQuery(wire) }
        }
    }
    public func setChase(enabled: Bool, configuration: HyperDeckChaseConfiguration, documentSessionID: UUID) {
        queue.async { [weak self] in
            guard let self, self.documentSessionID == documentSessionID else { return }
            self.configuration.chase = configuration.normalized
            self.chasePlanner.reset(); self.requests.removeAll { $0.chase }
            guard !enabled || (self.state.phase == .connected && self.state.snapshot.canControl && !self.state.snapshot.isRecording && !self.pendingRecord) else {
                self.state.message = "Connect the HyperDeck, enable remote control, and stop recording before following the timeline."
                self.emit(); return
            }
            self.state.chaseEnabled = enabled; self.state.message = ""; self.emit()
        }
    }
    /// Latest-value mailbox prevents a slow deck from accumulating clock work.
    public func updateTimeline(_ sample: HyperDeckTimelineSample) {
        mailboxLock.lock(); latestTimelineSample = sample
        let schedule = !mailboxScheduled; mailboxScheduled = true; mailboxLock.unlock()
        if schedule { queue.async { [weak self] in self?.consumeTimelineMailbox() } }
    }
    private func consumeTimelineMailbox() {
        mailboxLock.lock(); let sample = latestTimelineSample; latestTimelineSample = nil; mailboxScheduled = false; mailboxLock.unlock()
        guard let sample, state.chaseEnabled, sample.documentSessionID == documentSessionID, state.phase == .connected else { return }
        guard !state.snapshot.isRecording, !pendingRecord else { disableChase("HyperDeck timeline follow paused because the deck is recording."); return }
        if let deckRate = state.snapshot.videoFrameRate, abs(deckRate - sample.rate.actual) > 0.01 {
            disableChase("The HyperDeck video frame rate differs from the project. Match frame rates before following the timeline."); return
        }
        let now = ProcessInfo.processInfo.systemUptime
        var deckPosition: Double?
        if now - transportSampledAt < max(1, configuration.pollInterval * 2.5) {
            if configuration.chase.target == .timeline { deckPosition = state.snapshot.timelineFrame.map(Double.init) }
            else if state.snapshot.clipID == configuration.chase.clipID,
                    let clip = state.snapshot.clips.first(where: { $0.id == configuration.chase.clipID }),
                    let deckTC = try? Timecode.parse(state.snapshot.timecode, rate: sample.rate.dropFrame ? .fps2997 : sample.rate),
                    let clipTC = try? Timecode.parse(clip.startTimecode, rate: sample.rate.dropFrame ? .fps2997 : sample.rate) {
                deckPosition = Double(Timecode.forwardDistance(from: clipTC, to: deckTC, rate: sample.rate.dropFrame ? .fps2997 : sample.rate))
            }
            if let position = deckPosition, state.snapshot.status != "stopped" {
                deckPosition = position + max(0, now - transportSampledAt) * sample.rate.actual * Double(state.snapshot.speed) / 100
            }
        }
        let commands = chasePlanner.commands(sample: sample, configuration: configuration.chase, deckPosition: deckPosition, now: now)
        guard !commands.isEmpty else { return }
        guard commands.allSatisfy({ supports($0) }) else { disableChase("The HyperDeck does not support the commands required for this timeline mapping."); return }
        requests.removeAll { $0.chase }
        for command in commands {
            guard let wire = try? command.wire() else { continue }
            enqueue(.init(wire: wire, label: command.name, automatic: true, chase: true))
        }
    }
    private func begin(configuration: HyperDeckConfiguration, documentSessionID: UUID) {
        close(phase: .disconnected, message: "", publish: false)
        let value = configuration.normalized
        guard value.hasValidAddress, let port = NWEndpoint.Port(rawValue: UInt16(value.port)) else { close(phase: .failed, message: "Enter a valid HyperDeck host and TCP port."); return }
        self.configuration = value; self.documentSessionID = documentSessionID
        parser = .init(); state = .init(); state.phase = .connecting; emit()
        let token = generation
        let parameters = NWParameters.tcp
        parameters.prohibitedInterfaceTypes = []
        let connection = NWConnection(host: NWEndpoint.Host(value.host), port: port, using: parameters)
        self.connection = connection
        connection.stateUpdateHandler = { [weak self] status in
            guard let self, token == self.generation else { return }
            switch status {
            case .ready: self.receive(connection, token: token)
            case .failed(let error): self.close(phase: .failed, message: error.localizedDescription)
            case .waiting(let error): self.state.message = error.localizedDescription; self.emit()
            case .cancelled: break
            default: break
            }
        }
        setDeadline(seconds: 5, token: token, requestID: nil)
        connection.start(queue: queue)
    }
    private func receive(_ socket: NWConnection, token: UUID) {
        socket.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self, weak socket] data, _, complete, error in
            guard let self, let socket, token == self.generation else { return }
            if let data, !data.isEmpty {
                do { for message in try self.parser.append(data) { self.handle(message) } }
                catch { self.close(phase: .failed, message: error.localizedDescription); return }
            }
            guard token == self.generation else { return }
            if let error { self.close(phase: .failed, message: error.localizedDescription) }
            else if complete { self.close(phase: .disconnected, message: "HyperDeck closed the connection.") }
            else { self.receive(socket, token: token) }
        }
    }
    private func handle(_ message: HyperDeckMessage) {
        state.snapshot.apply(message)
        if message.code == 208 || message.code == 508 {
            transportSampledAt = ProcessInfo.processInfo.systemUptime
            if pendingRecord, message.code == 208 || state.snapshot.isRecording { pendingRecord = false; state.recordRequested = false }
        }
        if message.code == 500, state.phase == .connecting {
            deadline?.cancel(); deadline = nil; state.phase = .connected; emit()
            for wire in ["device info", "commands", "remote", "transport info", "slot info", "clips get"] { enqueueQuery(wire) }
            startPolling()
            return
        }
        if message.isNotification {
            if state.snapshot.isRecording && state.chaseEnabled { disableChase("HyperDeck timeline follow paused because the deck is recording.") }
            if message.code == 502 { enqueueQuery("clips get") }
            emit(immediate: message.code != 508); return
        }
        guard let request = current else {
            if message.isFailure { close(phase: .failed, message: "HyperDeck \(message.code): \(message.text)") }
            return
        }
        current = nil; deadline?.cancel(); deadline = nil; state.pendingCommand = nil
        if request.record && message.isFailure { pendingRecord = false; state.recordRequested = false }
        if message.isFailure {
            if !request.automatic || request.chase { state.message = "HyperDeck \(message.code): \(message.text)" }
            if request.chase { state.chaseEnabled = false; requests.removeAll { $0.chase }; chasePlanner.reset() }
        } else if !request.automatic { state.message = "" }
        // An ACK acknowledges a request; only transport telemetry may light REC.
        if !request.automatic, !request.wire.hasPrefix("remote") { enqueueQuery("transport info", first: true) }
        if request.wire.hasPrefix("remote:") { enqueueQuery("remote", first: true) }
        if request.wire == "commands\r\n", message.code == 212 {
            for key in ["transport", "slot", "remote", "display timecode"] {
                if state.snapshot.capabilities?.commands["notify"]?.contains(key) == true { enqueueQuery("notify: \(key): true") }
            }
        }
        emit(); pump()
    }
    private func supports(_ command: HyperDeckCommand) -> Bool {
        if let caps = state.snapshot.capabilities { return caps.supports(command) }
        // Documented common Ethernet commands remain usable on older firmware
        // that does not expose XML. Compound clip-relative chase requires XML.
        if case .gotoClipFrame = command { return false }
        return true
    }
    private func executeOnQueue(_ command: HyperDeckCommand) {
        guard state.phase == .connected else { state.message = "Connect the HyperDeck before sending a command."; emit(); return }
        let override: Bool = { if case .remoteOverride = command { return true }; return false }()
        guard override || state.snapshot.canControl else { state.message = "HyperDeck remote control is disabled. Enable it on the deck or use the session override."; emit(); return }
        guard supports(command) else { state.message = "The connected HyperDeck does not support this command."; emit(); return }
        if pendingRecord {
            switch command { case .stop: break
            default: state.message = "Wait for HyperDeck recording confirmation before sending another transport command."; emit(); return }
        }
        if state.snapshot.isRecording {
            switch command { case .stop, .remoteOverride: break
            default: state.message = "Stop HyperDeck recording before changing playback or position."; emit(); return }
        }
        if case .record = command {
            guard !pendingRecord, state.snapshot.slotStatus == "mounted", !state.snapshot.slotBlocked else { state.message = "HyperDeck recording requires a mounted writable recording disk."; emit(); return }
        }
        do {
            let wire = try command.wire()
            if state.chaseEnabled { state.chaseEnabled = false; requests.removeAll { $0.chase }; chasePlanner.reset() }
            let isRecord: Bool = { if case .record = command { return true }; return false }()
            let stop: Bool = { switch command { case .stop, .pause: return true; default: return false } }()
            let key: String? = { switch command {
            case .play, .shuttle: return "speed"
            case .gotoClip, .gotoClipFrame, .gotoTimelineFrame, .gotoTimecode: return "absolute-position"
            default: return nil // relative jog/steps and REC must never be coalesced
            } }()
            if stop {
                let cancelledRecord = requests.contains { $0.record }
                requests.removeAll { $0.chase || $0.record || $0.coalescingKey != nil || $0.urgentStop || $0.wire.hasPrefix("jog:") || $0.wire.hasPrefix("goto:") }
                if cancelledRecord && current?.record != true { pendingRecord = false; state.recordRequested = false }
            }
            if enqueue(.init(wire: wire, label: command.name, record: isRecord, coalescingKey: key, urgentStop: stop), first: stop), isRecord {
                pendingRecord = true; state.recordRequested = true; emit()
            }
        } catch { state.message = error.localizedDescription; emit() }
    }
    private func enqueueQuery(_ wire: String, first: Bool = false) {
        let framed = wire + "\r\n"
        guard current?.wire != framed, !requests.contains(where: { $0.wire == framed }) else { return }
        enqueue(.init(wire: framed, label: wire, automatic: true), first: first)
    }
    @discardableResult private func enqueue(_ request: Request, first: Bool = false) -> Bool {
        guard state.phase == .connected else { return false }
        if let key = request.coalescingKey {
            // Only a consecutive unsent run can collapse. A different control
            // request is a barrier, preserving goto/play and relative-step order.
            var index = requests.count
            while index > 0 {
                index -= 1
                if requests[index].automatic { continue }
                guard requests[index].coalescingKey == key else { break }
                requests.remove(at: index)
            }
        }
        // One reserved STOP slot keeps queue pressure from rejecting a stop.
        guard requests.count < (request.urgentStop ? 33 : 32) else { state.message = "HyperDeck command queue is busy. Wait for the current request."; emit(); return false }
        if request.urgentStop { requests.insert(request, at: 0) }
        else if first { requests.insert(request, at: requests.prefix(while: { $0.urgentStop }).count) }
        else { requests.append(request) }
        pump(); return true
    }
    private func pump() {
        guard current == nil, state.phase == .connected, let socket = connection, !requests.isEmpty else { return }
        let request = requests.removeFirst(); current = request
        state.pendingCommand = request.automatic ? nil : request.label
        let token = generation
        setDeadline(seconds: 4, token: token, requestID: request.id)
        socket.send(content: Data(request.wire.utf8), completion: .contentProcessed { [weak self] error in
            guard let self, token == self.generation else { return }
            if let error { self.close(phase: .failed, message: error.localizedDescription) }
        })
        if !request.automatic { emit() }
    }
    private func setDeadline(seconds: Double, token: UUID, requestID: UUID?) {
        deadline?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.generation == token, requestID == nil || self.current?.id == requestID else { return }
            self.close(phase: .failed, message: "HyperDeck did not respond. Reconnect before retrying; commands were not repeated.")
        }
        deadline = item; queue.asyncAfter(deadline: .now() + seconds, execute: item)
    }
    private func startPolling() {
        timer?.cancel(); let timer = DispatchSource.makeTimerSource(queue: queue); self.timer = timer
        timer.schedule(deadline: .now() + configuration.pollInterval, repeating: configuration.pollInterval)
        timer.setEventHandler { [weak self] in
            guard let self, self.state.phase == .connected else { return }
            self.enqueueQuery("transport info")
            let now = ProcessInfo.processInfo.systemUptime
            if now >= self.nextSlotPoll { self.nextSlotPoll = now + 10; self.enqueueQuery("slot info") }
        }
        timer.resume()
    }
    private func disableChase(_ reason: String) {
        state.chaseEnabled = false; state.message = reason; requests.removeAll { $0.chase }; chasePlanner.reset(); emit()
    }
    private func close(phase: HyperDeckConnectionPhase, message: String, publish: Bool = true) {
        generation = UUID(); deadline?.cancel(); deadline = nil; timer?.cancel(); timer = nil
        connection?.stateUpdateHandler = nil; connection?.cancel(); connection = nil
        requests = []; current = nil; pendingRecord = false; transportSampledAt = 0; nextSlotPoll = 0
        state.phase = phase; state.pendingCommand = nil; state.recordRequested = false; state.message = message; state.chaseEnabled = false
        // Stale deck values must never appear as current REC after disconnect.
        state.snapshot = .init(); chasePlanner.reset()
        if publish { emit() }
    }
    private func emit(immediate: Bool = true) {
        if immediate { onState?(state); return }
        guard !publishScheduled else { return }; publishScheduled = true
        let token = generation
        queue.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self else { return }; self.publishScheduled = false
            guard token == self.generation else { return }; self.onState?(self.state)
        }
    }
}
