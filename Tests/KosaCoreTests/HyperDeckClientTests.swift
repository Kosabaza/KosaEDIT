import Foundation
import Network
import Testing
import KosaCore
import KosaHardware

private final class HyperDeckProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var value = HyperDeckClientState()
    func accept(_ state: HyperDeckClientState) { lock.lock(); value = state; lock.unlock() }
    var state: HyperDeckClientState { lock.lock(); defer { lock.unlock() }; return value }
}

/// Private ephemeral loopback only; no user device, DNS discovery or public bind.
private final class LoopbackHyperDeck: @unchecked Sendable {
    let queue = DispatchQueue(label: "KosaEdit.Tests.HyperDeck")
    let listener: NWListener
    var socket: NWConnection?
    var buffer = Data()
    var commands: [String] = []
    var remoteOverride = false
    var recording = false
    var playStatus = "stopped"
    var speed = 0
    var position = 0
    var delayTransport = false
    var dropNextStopReply = false
    var omitCompoundGoto = false
    var rejectRecord = false
    var port: Int { Int(listener.port!.rawValue) }
    init() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters, on: .any)
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { state in if case .ready = state { ready.signal() }; if case .failed = state { ready.signal() } }
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { connection.cancel(); return }; self.socket = connection
            connection.stateUpdateHandler = { [weak self] state in
                if case .ready = state {
                    self?.send("500 connection info:\r\nmodel: HyperDeck Extreme Test\r\nprotocol version: 1.12\r\n\r\n")
                    self?.receive(connection)
                }
            }
            connection.start(queue: self.queue)
        }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 3) == .success, listener.port != nil else { throw HyperDeckProtocolError("Loopback deck listener failed") }
    }
    func stop() { queue.sync { socket?.cancel(); socket = nil; listener.cancel() } }
    func seen() -> [String] { queue.sync { commands } }
    func setRecording(_ value: Bool) {
        queue.async { self.recording = value; self.playStatus = value ? "record" : "stopped"; self.send(self.transport(code: 508)) }
    }
    func withQueue(_ body: @escaping (LoopbackHyperDeck) -> Void) { queue.async { body(self) } }
    func send(_ value: String) {
        guard let socket else { return }
        let bytes = Data(value.utf8)
        // Split headers and UTF-8 payload across receive calls in the real adapter.
        let split = min(3, bytes.count)
        socket.send(content: bytes.prefix(split), completion: .contentProcessed { _ in })
        socket.send(content: bytes.dropFirst(split), completion: .contentProcessed { _ in })
    }
    func transport(code: Int = 208) -> String {
        "\(code) transport info:\r\nstatus: \(playStatus)\r\nspeed: \(speed)\r\nslot id: 1\r\nclip id: 1\r\ntimecode: 00:00:00:00\r\ndisplay timecode: 00:00:00:00\r\ntimeline: \(position)\r\nvideo format: 1080p25\r\n\r\n"
    }
    func receive(_ socket: NWConnection) {
        socket.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self, weak socket] bytes, _, done, error in
            guard let self, let socket else { return }
            if let bytes { self.buffer.append(bytes) }
            while let index = self.buffer.firstIndex(of: 10) {
                let raw = self.buffer[..<index]; self.buffer.removeSubrange(...index)
                if let line = String(data: raw, encoding: .utf8) { self.handle(line.trimmingCharacters(in: .newlines)) }
            }
            if !done && error == nil { self.receive(socket) }
        }
    }
    func handle(_ command: String) {
        commands.append(command)
        switch command {
        case "device info": send("204 device info:\r\nmodel: HyperDeck Extreme Test\r\nprotocol version: 1.12\r\nsoftware version: 9.9-test\r\nslot count: 2\r\nname: PRIVATE TEST\r\n\r\n")
        case "commands":
            let params: [(String, [String])] = [("play", ["speed", "loop", "single clip"]), ("stop", []), ("record", ["name"]),
                ("goto", omitCompoundGoto ? ["timeline", "timecode", "clip id"] : ["timeline", "timecode", "clip id", "clip"]), ("remote", ["override"]), ("shuttle", ["speed"]), ("notify", ["transport", "slot", "remote", "display timecode"])]
            let xml = params.map { name, p in "<command name=\"\(name)\">" + p.map { "<parameter name=\"\($0)\"/>" }.joined() + "</command>" }.joined()
            send("212 commands:\r\n<commands>\(xml)</commands>\r\n\r\n")
        case "remote": send("210 remote info:\r\nenabled: false\r\noverride: \(remoteOverride)\r\n\r\n")
        case "remote: override: true", "remote: override: false": remoteOverride = command.hasSuffix("true"); send("200 ok\r\n")
        case "transport info": if !delayTransport { send(transport()) }
        case "slot info": send("202 slot info:\r\nslot id: 1\r\nstatus: mounted\r\nvolume name: Test SSD\r\nrecording time: 3600\r\n\r\n")
        case "clips get": send("205 clips info:\r\nclip count: 2\r\n1: Band Song.mov 00:00:00:00 00:04:00:00\r\n2: Zażółć.mov 00:04:00:00 00:01:00:00\r\n\r\n")
        case "stop":
            if dropNextStopReply { dropNextStopReply = false; return }
            recording = false; playStatus = "stopped"; speed = 0; send("200 ok\r\n")
        default:
            if command.hasPrefix("notify:") { send("200 ok\r\n") }
            else if command.hasPrefix("record") { send(rejectRecord ? "105 no disk\r\n" : "200 ok\r\n") }
            else if command.hasPrefix("play:") { playStatus = "play"; speed = 100; send("508 transport info:\r\nstatus: play\r\nspeed: 100\r\n\r\n200 ok\r\n") }
            else if command.hasPrefix("goto:") {
                if command.hasPrefix("goto: timeline:"), let n = Int(command.split(separator: " ").last ?? "") { position = n }
                send("200 ok\r\n")
            } else { send("103 unsupported\r\n") }
        }
    }
}

private func waitForHyperDeck(_ predicate: @escaping () -> Bool, timeout: Double = 3) async -> Bool {
    let until = ProcessInfo.processInfo.systemUptime + timeout
    while ProcessInfo.processInfo.systemUptime < until {
        if predicate() { return true }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return predicate()
}

@Suite struct HyperDeckClientTests {
    @Test func explicitConnectionRemoteControlTransportAndConfirmedREC() async throws {
        let deck = try LoopbackHyperDeck(); defer { deck.stop() }
        let client = HyperDeckClient(), probe = HyperDeckProbe(); client.onState = { [probe] state in probe.accept(state) }
        defer { client.disconnect() }
        client.connect(configuration: .init(host: "127.0.0.1", port: deck.port, pollInterval: 0.25), documentSessionID: UUID())
        #expect(await waitForHyperDeck { probe.state.phase == .connected && probe.state.snapshot.clips.count == 2 && probe.state.snapshot.slotStatus == "mounted" })
        #expect(probe.state.snapshot.model == "HyperDeck Extreme Test")
        #expect(probe.state.snapshot.clips[1].name == "Zażółć.mov")
        #expect(!deck.seen().contains(where: { $0.hasPrefix("play:") || $0.hasPrefix("record") || $0.hasPrefix("goto:") }))
        client.execute(.play())
        #expect(await waitForHyperDeck { probe.state.message.contains("remote control is disabled") })
        #expect(!deck.seen().contains(where: { $0.hasPrefix("play:") }))
        client.execute(.remoteOverride(true))
        #expect(await waitForHyperDeck { probe.state.snapshot.canControl })
        client.execute(.play(speed: 200, loop: true))
        #expect(await waitForHyperDeck { probe.state.snapshot.status == "play" })
        #expect(deck.seen().contains("play: speed: 200 loop: true single clip: true"))
        client.execute(.stop)
        #expect(await waitForHyperDeck { probe.state.snapshot.status == "stopped" })
        client.execute(.record(name: "My concert"))
        #expect(await waitForHyperDeck { deck.seen().contains("record: name: My concert") })
        #expect(!probe.state.snapshot.isRecording) // ACK alone is not REC.
        deck.setRecording(true)
        #expect(await waitForHyperDeck { probe.state.snapshot.isRecording })
        let playCount = deck.seen().filter { $0.hasPrefix("play:") }.count
        client.execute(.gotoClip(2)); client.execute(.play())
        #expect(await waitForHyperDeck { probe.state.message.contains("Stop HyperDeck recording") })
        #expect(deck.seen().filter { $0.hasPrefix("play:") }.count == playCount)
        client.execute(.stop)
        #expect(await waitForHyperDeck { !probe.state.snapshot.isRecording && probe.state.snapshot.status == "stopped" })
        client.disconnect()
        #expect(await waitForHyperDeck { probe.state.phase == .disconnected && probe.state.snapshot.model.isEmpty })
        client.execute(.record(name: "should not run"))
        #expect(await waitForHyperDeck { probe.state.message.contains("Connect the HyperDeck") })
        #expect(!deck.seen().contains("record: name: should not run"))
    }
    @Test func recordFailureDoesNotClaimRecordingAndCommandsAreNotReplayed() async throws {
        let deck = try LoopbackHyperDeck(); defer { deck.stop() }; deck.withQueue { $0.rejectRecord = true }
        let client = HyperDeckClient(), probe = HyperDeckProbe(); client.onState = { [probe] state in probe.accept(state) }
        defer { client.disconnect() }
        client.connect(configuration: .init(host: "127.0.0.1", port: deck.port), documentSessionID: UUID())
        #expect(await waitForHyperDeck { probe.state.snapshot.slotStatus == "mounted" })
        client.execute(.remoteOverride(true)); #expect(await waitForHyperDeck { probe.state.snapshot.canControl })
        client.execute(.record(name: ""))
        #expect(await waitForHyperDeck { probe.state.message.contains("105") })
        #expect(!probe.state.snapshot.isRecording); #expect(!probe.state.recordRequested)
        #expect(deck.seen().filter { $0 == "record" }.count == 1)
        deck.withQueue { $0.dropNextStopReply = true }
        client.execute(.stop)
        #expect(await waitForHyperDeck({ probe.state.phase == .failed }, timeout: 5))
        #expect(probe.state.message.contains("commands were not repeated"))
        #expect(deck.seen().filter { $0 == "stop" }.count == 1)
    }
    @Test func timelineFollowIsOptInCoalescesSamplesAndStopsForManualControlOrREC() async throws {
        let deck = try LoopbackHyperDeck(); defer { deck.stop() }
        let client = HyperDeckClient(), probe = HyperDeckProbe(); client.onState = { [probe] state in probe.accept(state) }
        let session = UUID(); defer { client.disconnect() }
        client.connect(configuration: .init(host: "127.0.0.1", port: deck.port, pollInterval: 5), documentSessionID: session)
        #expect(await waitForHyperDeck { probe.state.snapshot.clips.count == 2 })
        client.execute(.remoteOverride(true)); #expect(await waitForHyperDeck { probe.state.snapshot.canControl })
        let now = ProcessInfo.processInfo.systemUptime
        let sample = HyperDeckTimelineSample(frame: 100, rate: .fps25, running: false, speed: 1, sampledAt: now, documentSessionID: session)
        client.updateTimeline(sample)
        try? await Task.sleep(nanoseconds: 50_000_000)
        #expect(!deck.seen().contains(where: { $0.hasPrefix("goto:") }))
        client.setChase(enabled: true, configuration: .init(), documentSessionID: session)
        #expect(await waitForHyperDeck { probe.state.chaseEnabled })
        client.updateTimeline(sample)
        #expect(await waitForHyperDeck { deck.seen().contains("goto: timeline: 100") })
        let before = deck.seen().filter { $0.hasPrefix("goto:") }.count
        for _ in 0..<500 { client.updateTimeline(sample) }
        try? await Task.sleep(nanoseconds: 100_000_000)
        #expect(deck.seen().filter { $0.hasPrefix("goto:") }.count == before)
        client.execute(.play(speed: 800))
        #expect(await waitForHyperDeck { !probe.state.chaseEnabled && deck.seen().contains("play: speed: 800 loop: false single clip: true") })
        client.setChase(enabled: true, configuration: .init(), documentSessionID: session)
        #expect(await waitForHyperDeck { probe.state.chaseEnabled })
        deck.setRecording(true)
        #expect(await waitForHyperDeck { !probe.state.chaseEnabled && probe.state.snapshot.isRecording })
        #expect(!deck.seen().contains(where: { $0.hasPrefix("record") }))
    }
    @Test func unsupportedCompoundClipFollowingAndOldSessionSamplesNeverMoveDeck() async throws {
        let deck = try LoopbackHyperDeck(); defer { deck.stop() }; deck.withQueue { $0.omitCompoundGoto = true }
        let client = HyperDeckClient(), probe = HyperDeckProbe(); client.onState = { [probe] state in probe.accept(state) }
        let session = UUID(); defer { client.disconnect() }
        client.connect(configuration: .init(host: "127.0.0.1", port: deck.port), documentSessionID: session)
        #expect(await waitForHyperDeck { probe.state.snapshot.capabilities != nil })
        client.execute(.remoteOverride(true)); #expect(await waitForHyperDeck { probe.state.snapshot.canControl })
        client.setChase(enabled: true, configuration: .init(target: .clip, clipID: 2), documentSessionID: session)
        #expect(await waitForHyperDeck { probe.state.chaseEnabled })
        client.updateTimeline(.init(frame: 1, rate: .fps25, running: true, speed: 1, sampledAt: ProcessInfo.processInfo.systemUptime, documentSessionID: UUID()))
        try? await Task.sleep(nanoseconds: 50_000_000)
        #expect(!deck.seen().contains(where: { $0.hasPrefix("goto:") }))
        client.updateTimeline(.init(frame: 1, rate: .fps25, running: true, speed: 1, sampledAt: ProcessInfo.processInfo.systemUptime, documentSessionID: session))
        #expect(await waitForHyperDeck { !probe.state.chaseEnabled && probe.state.message.contains("does not support") })
        #expect(!deck.seen().contains(where: { $0.hasPrefix("goto:") }))
    }
    @Test func queueRejectionDoesNotLatchRECAndSTOPHasPriority() async throws {
        let deck = try LoopbackHyperDeck(); defer { deck.stop() }
        let client = HyperDeckClient(), probe = HyperDeckProbe(); client.onState = { probe.accept($0) }
        defer { client.disconnect() }
        client.connect(configuration: .init(host: "127.0.0.1", port: deck.port, pollInterval: 5), documentSessionID: UUID())
        #expect(await waitForHyperDeck { probe.state.snapshot.slotStatus == "mounted" && probe.state.snapshot.clips.count == 2 })
        client.execute(.remoteOverride(true)); #expect(await waitForHyperDeck { probe.state.snapshot.canControl })
        deck.withQueue { $0.delayTransport = true }
        let count = deck.seen().filter { $0 == "transport info" }.count
        client.refresh()
        #expect(await waitForHyperDeck { deck.seen().filter { $0 == "transport info" }.count > count })
        for index in 0..<50 { client.execute(.remoteOverride(index % 2 == 0)) }
        #expect(await waitForHyperDeck { probe.state.message.contains("queue is busy") })
        client.execute(.record(name: "Rejected record"))
        try? await Task.sleep(nanoseconds: 50_000_000)
        #expect(!probe.state.recordRequested)
        client.execute(.stop)
        let before = deck.seen().count
        deck.withQueue { $0.delayTransport = false; $0.send($0.transport()) }
        #expect(await waitForHyperDeck { deck.seen().dropFirst(before).contains("stop") })
        #expect(deck.seen().dropFirst(before).first == "stop")
        #expect(!deck.seen().contains("record: name: Rejected record"))
    }
    @Test func queuedAbsoluteSeeksCoalesceButRelativeStepsRemainOrdered() async throws {
        let deck = try LoopbackHyperDeck(); defer { deck.stop() }
        let client = HyperDeckClient(), probe = HyperDeckProbe(); client.onState = { probe.accept($0) }
        defer { client.disconnect() }
        client.connect(configuration: .init(host: "127.0.0.1", port: deck.port, pollInterval: 5), documentSessionID: UUID())
        #expect(await waitForHyperDeck { probe.state.snapshot.clips.count == 2 })
        client.execute(.remoteOverride(true)); #expect(await waitForHyperDeck { probe.state.snapshot.canControl })
        deck.withQueue { $0.delayTransport = true }
        let count = deck.seen().filter { $0 == "transport info" }.count
        client.refresh(); #expect(await waitForHyperDeck { deck.seen().filter { $0 == "transport info" }.count > count })
        for index in 1...300 { client.execute(.gotoTimelineFrame(Int64(index))) }
        client.execute(.stepFrames(1)); client.execute(.stepFrames(1))
        client.execute(.gotoTimelineFrame(301)); client.execute(.gotoTimelineFrame(302))
        try? await Task.sleep(nanoseconds: 50_000_000)
        deck.withQueue { $0.delayTransport = false; $0.send($0.transport()) }
        #expect(await waitForHyperDeck { deck.seen().contains("goto: timeline: 302") })
        #expect(deck.seen().filter { $0.hasPrefix("goto:") } == ["goto: timeline: 300", "goto: timeline: +1", "goto: timeline: +1", "goto: timeline: 302"])
    }

}
