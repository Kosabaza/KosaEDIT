// App-level regressions against the actual Conductor.swift. This file is
// concatenated by test-conductor.sh so its extension can drive private queues
// deterministically. Fake adapters never open audio devices or sockets.
import Foundation
import Darwin

final class TestGate {
    let entered = DispatchSemaphore(value: 0)
    let release = DispatchSemaphore(value: 0)
    func block() { entered.signal(); release.wait() }
    func waitUntilEntered() throws {
        guard entered.wait(timeout: .now() + 2) == .success else { throw TestFailure("Operation did not reach its gate") }
    }
}

struct TestFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

final class ATEMClient {
    var routingEvents = ATEMRoutingEvents()
    func drainRoutingEvents() -> ATEMRoutingEvents { let result = routingEvents; routingEvents = .init(); return result }
    var connectGate: TestGate?
    var snapshotGate: TestGate?
    var executeGate: TestGate?
    var snapshotFails = false
    var executeFails = false
    var duringExecute: ((SwitcherCommand) -> Void)?
    private(set) var connected = false
    private(set) var address = ""
    private(set) var snapshotCalls = 0
    private(set) var metadataRefreshCalls = 0
    private(set) var commands: [SwitcherCommand] = []
    private var program: UInt64 = 1

    func connect(host: String) throws -> ATEMSnapshot {
        let gate = connectGate; connectGate = nil; gate?.block()
        connected = true; address = host
        return value()
    }
    func disconnect() { connected = false }
    func snapshot(refreshMetadata: Bool = false) throws -> ATEMSnapshot {
        snapshotCalls += 1
        if refreshMetadata { metadataRefreshCalls += 1 }
        let gate = snapshotGate; snapshotGate = nil; gate?.block()
        if snapshotFails { throw TestFailure("Test switcher disconnected") }
        return value()
    }
    func execute(_ command: SwitcherCommand) throws {
        let gate = executeGate; executeGate = nil; gate?.block()
        if executeFails { throw TestFailure("Test command failed") }
        duringExecute?(command)
        commands.append(command)
        if case let .source(input, route, _, _) = command, route == .init() { program = input }
    }
    private func value() -> ATEMSnapshot {
        .init(model: "Stub ATEM \(address)", inputs: [], program: [program], preview: [2], aux: [], connected: connected)
    }
}

enum LTCAudioError: LocalizedError { case message(String); var errorDescription: String? { if case let .message(text) = self { return text }; return nil } }

final class LTCAudioReceiver {
    var onRawAudio: (([Float], Double, Double, UInt64) -> Void)?
    private var currentInput: (UInt32, Int, FrameRate)?
    var onFrame: ((Int64, Double) -> Void)?
    var onSessionFrame: ((Int64, Double, UInt64) -> Void)?
    var onLevel: ((Float) -> Void)?
    var onError: ((String) -> Void)?
    var onSessionError: ((String, UInt64) -> Void)?
    private(set) var sessionGeneration: UInt64 = 0
    private(set) var starts = 0
    private(set) var stops = 0
    func stop() { stops += 1; sessionGeneration &+= 1; currentInput = nil }
    func start(deviceID: UInt32, channel: Int, frameRate: FrameRate) throws { starts += 1; sessionGeneration &+= 1; currentInput = (deviceID, channel, frameRate) }
    func isCapturing(deviceID: UInt32, channel: Int, frameRate: FrameRate) -> Bool { currentInput?.0 == deviceID && currentInput?.1 == channel && currentInput?.2 == frameRate }
}

private extension Conductor {
    func acceptSDKEvents(_ events: [ATEMRoutingEvent], anchorFrame: Int64, anchorTime: Double, recordingStart: Double? = nil) {
        queue.sync {
            if let recordingStart { recordingStartedAt = recordingStart }
            rememberAudioClockAnchor(.init(framePosition: Double(anchorFrame), hostUptime: anchorTime, frameRate: project.frameRate, clock: "Test", playbackSpeed: 1))
            client.routingEvents = .init(events: events, supported: true); consumeRoutingEvents()
        }
    }
    func acceptStalePoll(_ result: ATEMSnapshot, at timestamp: Double) { queue.sync { acceptSnapshot(result, sampledAt: timestamp) } }
    var traceReport: ShowPerformanceReport { performance.report() }
    func acceleratedConcertRecording(seconds: Int) {
        queue.sync {
            let origin = now - Double(seconds) - 1
            frame = 0; baseFrame = 0; baseSubframe = 0; baseTime = origin; running = true
            recordingStartedAt = origin; audioClockHistoryCount = 0
            rememberAudioClockAnchor(.init(framePosition: 0, hostUptime: origin, frameRate: project.frameRate, clock: "Deterministic concert", playbackSpeed: 1))
            lastRecorded.removeAll(); seedRecording(); recordingStartedAt = origin
            // Replay a 5 ms show clock for two hours without sleeping. Three
            // independent bus notifications arrive every simulated second.
            for pulse in 1...(seconds * 200) {
                frame = Int64((Double(pulse) * 0.005 * project.frameRate.actual).rounded(.down))
                if pulse % 200 == 0 {
                    let second = pulse / 200
                    let source: UInt64 = second % 2 == 0 ? 1 : 2
                    let timestamp = origin + Double(second) + 0.001
                    client.routingEvents = .init(events: project.settings.rehearsalRoutes.map { .init(route: $0, inputID: source, uptime: timestamp) }, supported: true)
                    consumeRoutingEvents()
                }
                execute(engine.tick(frame: frame, direction: .forward))
            }
            finishRecording()
        }
    }
    func flush() { queue.sync {} }
    func drainSDKOnly() { hardwareQueue.sync {} }
    func drainHardware() {
        // A completed SDK operation can enqueue clock work which then enqueues
        // another SDK command, for example automatic reconnect/chase.
        for _ in 0..<3 { hardwareQueue.sync {}; queue.sync {} }
    }
    var fake: ATEMClient { client }
    func received(frame value: Int64, input: UInt64) {
        queue.sync {
            frame = value
            var result = snapshot ?? .init(model: "Stub", inputs: [], program: [input], preview: [0], aux: [])
            result.program = [input]
            acceptSnapshot(result)
        }
    }
    func observed(frame value: Int64, program: [UInt64]? = nil, preview: [UInt64]? = nil, aux: [UInt64]? = nil, inputs: [ATEMInput]? = nil) {
        queue.sync {
            frame = value
            var result = snapshot!
            if let program { result.program = program }; if let preview { result.preview = preview }; if let aux { result.aux = aux }
            if let inputs { result.inputs = inputs }
            acceptSnapshot(result)
        }
    }
    func setTestFrame(_ value: Int64) { queue.sync { frame = value } }
    func setClockFrame(_ value: Int64, running isRunning: Bool = true) {
        queue.sync { frame = value; baseFrame = value; baseTime = now; running = isRunning }
    }
    func returnLTC(_ value: Int64, sourceIsContinuous: Bool = false, frozen: Bool = false) {
        queue.sync {
            let timestamp = now
            holdoverSince = timestamp - 1
            if frozen { running = false; holdoverExpired = true }
            // Source continuity and show-clock continuity are independent.
            // This fixture models a decoder which has kept receiving words
            // while the show clock was frozen or held on internal time.
            if sourceIsContinuous {
                lastLTCFrame = value - 1
                lastLTCTime = timestamp - 1 / project.frameRate.actual
            }
            receiveLTC(value, at: timestamp); publish()
        }
    }
    func requestPoll() { queue.sync { poll() } }
    func requestReconnect() { queue.sync { reconnect() } }
    func blockHardware(_ gate: TestGate) { hardwareQueue.async { gate.block() } }
    func evaluateChoiceFrame(_ value: Int64) { queue.sync { frame = value; baseFrame = value; baseTime = now; execute(engine.tick(frame: frame)); publish() } }
    var testProject: ShowProject { queue.sync { project } }
    var testChoices: [CameraChoiceRequest] { queue.sync { cameraChoices } }
    var testSnapshot: ATEMSnapshot? { queue.sync { snapshot } }
    var testAutomation: AutomationState { queue.sync { engine.state } }
    var testIsRecording: Bool { queue.sync { recording } }
    func setPromptPermissions(_ permissions: SwitcherControlPermissions) { queue.sync { project.settings.controlPermissions = permissions } }
    var testChoiceSelections: [UUID: Int] { queue.sync { cameraChoiceSelections } }
    var hasPendingProgram: Bool { queue.sync { pendingOutputs.contains(.init()) } }
    func injectLTC(_ value: Int64) { queue.sync { receiveLTC(value, at: now); publish() } }
    func expireLTC() { queue.sync { lastLTCReceipt = now - 10; publish() } }
    var testFrame: Int64 { queue.sync { frame } }
    var hasPendingRelock: Bool { queue.sync { pendingRelock != nil } }
    var audioStarts: Int { queue.sync { audio.starts } }
    var testAudio: LTCAudioReceiver { audio }
    var isMonitoring: Bool { queue.sync { monitoringLTC } }
    var hasReceivedLTC: Bool { queue.sync { lastLTCFrame != nil } }
    func blockClock(_ gate: TestGate) { queue.async { gate.block() } }
    func sampleClock(base: Int64, current: Int64, elapsed: Double) -> Double {
        queue.sync {
            baseTime = now - elapsed; baseFrame = base; frame = current; running = true; usingLTC = true
            publish(); return baseTime
        }
    }
    var testSpeeds: (effective: Double, base: Double) { queue.sync { (playbackSpeed, basePlaybackSpeed) } }
    func setSampleAnchorForRecordingTest() { queue.sync { baseFrame = 1_000; baseSubframe = 0.25; baseTime = 100; running = true; playbackSpeed = 1 } }
    func anchorTestClock(frame value: Int64, fraction: Double = 0, speed: Double = 1, running isRunning: Bool = true) {
        queue.sync {
            frame = value; baseFrame = value; baseSubframe = fraction; baseTime = now
            playbackSpeed = speed; basePlaybackSpeed = speed; running = isRunning
        }
    }
    func testSpeedPhase(_ speed: Double) -> (drift: Double, futureDelta: Double, sampleError: Double) {
        queue.sync {
            let oldTime = baseTime, oldFrame = baseFrame, oldFraction = baseSubframe, oldSpeed = playbackSpeed
            changePlaybackSpeed(to: speed)
            let oldPosition = Double(oldFrame) + oldFraction + (baseTime - oldTime) * project.frameRate.actual * oldSpeed
            let expected = oldSpeed < 0 ? max(0, oldPosition) : oldPosition.truncatingRemainder(dividingBy: Double(project.frameRate.framesPerDay))
            let actual = Double(baseFrame) + baseSubframe
            var sample: ConductorUpdate?
            onUpdate = { sample = $0 }; publish()
            let future = projectedPosition(at: baseTime + 0.1)
            let distance = speed < 0 ? future - actual : (future - actual + Double(project.frameRate.framesPerDay))
                .truncatingRemainder(dividingBy: Double(project.frameRate.framesPerDay))
            let samplePosition = projectedPosition(at: sample?.sampledAt ?? 0)
            return (abs(actual - expected), distance, abs((sample?.visualPosition ?? -1) - samplePosition))
        }
    }
    func advanceTestClock(seconds: Double) { queue.sync { baseTime = now - seconds; tick(); publish() } }
    func advanceClockWithoutTick(seconds: Double) { queue.sync { baseTime = now - seconds } }
    func publishedPosition() -> ConductorUpdate {
        queue.sync {
            var sample: ConductorUpdate?
            onUpdate = { sample = $0 }; publish(); return sample!
        }
    }
    var preciseTestPosition: Double { queue.sync { running ? projectedPosition(at: now) : Double(baseFrame) + baseSubframe } }
    var anchoredTestPosition: Double { queue.sync { Double(baseFrame) + baseSubframe } }
    func evaluatePlaybackFrame(_ value: Int64) {
        queue.sync {
            frame = value; baseFrame = value; baseSubframe = 0; baseTime = now
            execute(engine.tick(frame: value, direction: playbackDirection)); publish()
        }
    }
}

private let testShow = ShowProject(
    sources: [.init(id: 1, inputID: 1, name: "CAM 1"), .init(id: 2, inputID: 2, name: "CAM 2")],
    scenes: [.init(name: "Rehearsal", startFrame: 0, durationFrames: 1000,
                   shots: [.init(sourceID: 1, startFrame: 0, durationFrames: 1000)])])

private func liveConductor(project: ShowProject = testShow) -> Conductor {
    let conductor = Conductor(project: project, startsTimer: false)
    conductor.setSimulation(false); conductor.flush(); conductor.drainHardware()
    conductor.connect("A"); conductor.flush(); conductor.drainHardware()
    return conductor
}
private func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw TestFailure(message) }
}
private var failures: [String] = []
private var passed = 0
private func test(_ name: String, _ body: () throws -> Void) {
    do { try body(); passed += 1; print("PASS \(name)") }
    catch { let text = "FAIL \(name): \(error)"; failures.append(text); print(text) }
}

test("record physical CAM 1 → CAM 2 → CAM 1 after connection") {
    let conductor = liveConductor()
    var blocks: [(UInt64, Int64, Int64)] = []
    conductor.onRecord = { _, _, _, input, start, duration in blocks.append((input, start, duration)) }
    conductor.setRecording(true); conductor.flush()
    conductor.received(frame: 10, input: 2)
    conductor.received(frame: 20, input: 1)
    conductor.received(frame: 30, input: 1)
    conductor.setRecording(false); conductor.flush()
    try require(blocks.map { "\($0.0):\($0.1):\($0.2)" } == ["1:0:10", "2:10:10", "1:20:10"], "Lost the return cut: \(blocks)")
}

test("consume acknowledged app command before recording return cuts") {
    let conductor = liveConductor()
    conductor.manualSource(testShow.sources[0]); conductor.flush(); conductor.drainHardware()
    conductor.received(frame: 0, input: 1)
    var blocks: [(UInt64, Int64, Int64)] = []
    conductor.onRecord = { _, _, _, input, start, duration in blocks.append((input, start, duration)) }
    conductor.setRecording(true); conductor.flush()
    conductor.received(frame: 10, input: 2)
    conductor.received(frame: 20, input: 1)
    conductor.received(frame: 30, input: 1)
    conductor.setRecording(false); conductor.flush()
    try require(blocks.map { "\($0.0):\($0.1):\($0.2)" } == ["1:0:10", "2:10:10", "1:20:10"], "App command swallowed a later physical return: \(blocks)")
}

test("cancelled queued command cannot suppress a later physical cut") {
    let conductor = liveConductor()
    let gate = TestGate(); conductor.blockHardware(gate); try gate.waitUntilEntered()
    conductor.manualSource(testShow.sources[1]); conductor.flush()
    var blocks: [(UInt64, Int64, Int64)] = []
    conductor.onRecord = { _, _, _, input, start, duration in blocks.append((input, start, duration)) }
    conductor.setRecording(true); conductor.flush()
    gate.release.signal(); conductor.drainHardware()
    conductor.received(frame: 10, input: 2)
    conductor.received(frame: 20, input: 2)
    conductor.setRecording(false); conductor.flush()
    try require(conductor.fake.commands.isEmpty, "Cancelled app command reached the SDK")
    try require(blocks.map { "\($0.0):\($0.1):\($0.2)" } == ["1:0:10", "2:10:10"], "A cancelled expectation swallowed the physical cut: \(blocks)")
}

test("disconnect cancels an in-flight connect result") {
    let conductor = Conductor(project: testShow, startsTimer: false)
    conductor.setSimulation(false); conductor.flush(); conductor.drainHardware()
    let gate = TestGate(); conductor.fake.connectGate = gate
    conductor.connect("A"); conductor.flush(); try gate.waitUntilEntered()
    conductor.disconnect(); conductor.flush(); gate.release.signal(); conductor.drainHardware()
    try require(conductor.testSnapshot == nil, "A cancelled connection restored its snapshot")
    try require(!conductor.fake.connected, "The SDK connection remained open")
}

test("rehearsal cancels in-flight connect without replacing virtual outputs") {
    let conductor = Conductor(project: testShow, startsTimer: false)
    conductor.setSimulation(false); conductor.flush(); conductor.drainHardware()
    let gate = TestGate(); conductor.fake.connectGate = gate
    conductor.connect("A"); conductor.flush(); try gate.waitUntilEntered()
    conductor.setSimulation(true); conductor.flush()
    conductor.manualSource(testShow.sources[1]); conductor.flush(); conductor.arm(); conductor.flush()
    gate.release.signal(); conductor.drainHardware()
    try require(conductor.testSnapshot?.model == "Rehearsal outputs", "A hardware callback replaced rehearsal outputs")
    try require(conductor.testAutomation == .armed, "A stale connection altered rehearsal automation")
    try require(!conductor.fake.connected, "Rehearsal left the SDK connected")
}

test("new connection supersedes an older in-flight request") {
    let conductor = liveConductor()
    let gate = TestGate(); conductor.fake.connectGate = gate
    var connectedModels: [String] = []
    conductor.onUpdate = { if let value = $0.snapshot { connectedModels.append(value.model) } }
    conductor.connect("OLD"); conductor.flush(); try gate.waitUntilEntered()
    conductor.connect("NEW"); conductor.flush(); gate.release.signal(); conductor.drainHardware()
    try require(!connectedModels.contains("Stub ATEM OLD"), "Published a superseded connection")
    try require(conductor.testSnapshot?.model == "Stub ATEM NEW", "Did not install the newest connection")
}

test("disconnect ignores an in-flight polling snapshot") {
    let conductor = liveConductor()
    let gate = TestGate(); conductor.fake.snapshotGate = gate
    conductor.requestPoll(); try gate.waitUntilEntered()
    conductor.disconnect(); conductor.flush(); gate.release.signal(); conductor.drainHardware()
    try require(conductor.testSnapshot == nil, "A stale poll restored the disconnected snapshot")
}

test("rehearsal ignores an in-flight polling failure") {
    let conductor = liveConductor()
    conductor.arm(); conductor.flush(); conductor.drainHardware()
    let gate = TestGate(); conductor.fake.snapshotGate = gate; conductor.fake.snapshotFails = true
    conductor.requestPoll(); try gate.waitUntilEntered()
    conductor.setSimulation(true); conductor.flush(); conductor.arm(); conductor.flush()
    gate.release.signal(); conductor.drainHardware()
    try require(conductor.testAutomation == .armed, "A stale polling failure paused rehearsal")
    try require(conductor.testSnapshot?.model == "Rehearsal outputs", "A stale poll altered rehearsal outputs")
}

test("queued polling request is skipped after disconnect") {
    let conductor = liveConductor()
    let gate = TestGate(); conductor.blockHardware(gate); try gate.waitUntilEntered()
    conductor.requestPoll(); conductor.disconnect(); conductor.flush()
    gate.release.signal(); conductor.drainHardware()
    try require(conductor.fake.snapshotCalls == 0, "Executed a polling request for the cancelled session")
    try require(conductor.testSnapshot == nil, "Queued poll restored the session")
}

test("an explicit metadata refresh remains requested while a routing poll is in flight") {
    let conductor = liveConductor()
    let gate = TestGate(); conductor.fake.snapshotGate = gate
    conductor.requestPoll(); try gate.waitUntilEntered()
    conductor.refreshSnapshot(); conductor.refreshSnapshot(); conductor.flush()
    try require(conductor.fake.metadataRefreshCalls == 0, "Concurrent refresh started another SDK snapshot")
    gate.release.signal(); conductor.drainHardware(); conductor.requestPoll(); conductor.drainHardware()
    try require(conductor.fake.metadataRefreshCalls == 1, "The requested metadata refresh was lost or repeated")
}

test("slow snapshot collection cannot block clock publication or duplicate the queued camera cut") {
    let conductor = liveConductor()
    let gate = TestGate(); conductor.fake.snapshotGate = gate
    conductor.requestPoll(); try gate.waitUntilEntered()
    conductor.manualSource(testShow.sources[1]); conductor.flush()
    let before = ProcessInfo.processInfo.systemUptime
    conductor.anchorTestClock(frame: 25, running: true)
    let published = conductor.publishedPosition()
    let elapsed = ProcessInfo.processInfo.systemUptime - before
    try require(published.running && published.frame == 25 && elapsed < 0.1, "Slow SDK collection blocked the independent clock")
    try require(conductor.fake.commands.isEmpty, "An SDK command escaped serialization while a poll held the adapter")
    gate.release.signal(); conductor.drainHardware()
    try require(conductor.fake.commands.count == 1, "The queued CUT was lost or dispatched more than once")
}

test("disconnect cancels an in-flight automatic reconnect") {
    let conductor = liveConductor()
    conductor.arm(); conductor.flush(); conductor.drainHardware()
    conductor.fake.snapshotFails = true; conductor.requestPoll(); conductor.drainHardware()
    let gate = TestGate(); conductor.fake.connectGate = gate
    conductor.requestReconnect(); try gate.waitUntilEntered()
    conductor.disconnect(); conductor.flush(); gate.release.signal(); conductor.drainHardware()
    try require(conductor.testSnapshot == nil, "Cancelled reconnect restored the session")
    try require(conductor.testAutomation == .disarmed, "Cancelled reconnect rearmed automation")
    try require(!conductor.fake.connected, "Cancelled reconnect left the SDK connected")
}

test("successful reconnect retains automatic resume") {
    let conductor = liveConductor()
    conductor.arm(); conductor.flush(); conductor.drainHardware()
    conductor.fake.snapshotFails = true; conductor.requestPoll(); conductor.drainHardware()
    conductor.requestReconnect(); conductor.drainHardware()
    try require(conductor.testSnapshot?.connected == true, "Did not reconnect")
    try require(conductor.testAutomation == .armed, "Failed to resume previously armed automation")
}

test("operator disarm during reconnect prevents automatic resume") {
    let conductor = liveConductor()
    conductor.arm(); conductor.flush(); conductor.drainHardware()
    conductor.fake.snapshotFails = true; conductor.requestPoll(); conductor.drainHardware()
    let gate = TestGate(); conductor.fake.connectGate = gate
    conductor.requestReconnect(); try gate.waitUntilEntered()
    conductor.disarm(); conductor.flush(); gate.release.signal(); conductor.drainHardware()
    try require(conductor.testAutomation == .disarmed, "Reconnect bypassed the operator's explicit disarm")
}

test("long AUTO acknowledgement does not count as manual takeover") {
    let conductor = liveConductor()
    var project = testShow; project.scenes[0].shots[0].sourceID = 2; project.scenes[0].shots[0].transition = .mix
    conductor.update(project, sceneID: project.scenes[0].id); conductor.flush()
    conductor.arm(); conductor.flush(); conductor.drainHardware()
    Thread.sleep(forTimeInterval: 0.4); conductor.flush()
    conductor.received(frame: 10, input: 2)
    try require(conductor.testAutomation == .armed, "Mistook the delayed AUTO result for manual takeover")
    conductor.received(frame: 20, input: 1)
    guard case .paused = conductor.testAutomation else { throw TestFailure("Did not detect a real later physical cut") }
}

test("old command completion cannot release a newer Program holdoff") {
    let conductor = liveConductor()
    conductor.manualSource(testShow.sources[0]); conductor.flush(); conductor.drainHardware()
    Thread.sleep(forTimeInterval: 0.15)
    conductor.manualSource(testShow.sources[1]); conductor.flush(); conductor.drainHardware()
    Thread.sleep(forTimeInterval: 0.24); conductor.flush()
    try require(conductor.hasPendingProgram, "The first command released the newer command's holdoff")
    Thread.sleep(forTimeInterval: 0.16); conductor.flush()
    try require(!conductor.hasPendingProgram, "The latest command's holdoff never ended")
}

test("Preview completion cannot release a Program holdoff") {
    let conductor = liveConductor()
    conductor.manualSource(testShow.sources[0], route: .init(kind: .preview)); conductor.flush(); conductor.drainHardware()
    Thread.sleep(forTimeInterval: 0.15)
    conductor.manualSource(testShow.sources[1]); conductor.flush(); conductor.drainHardware()
    Thread.sleep(forTimeInterval: 0.24); conductor.flush()
    try require(conductor.hasPendingProgram, "Preview released the Program holdoff")
}

test("stale command failure cannot pause armed rehearsal") {
    let conductor = liveConductor()
    let gate = TestGate(); conductor.fake.executeGate = gate; conductor.fake.executeFails = true
    conductor.manualSource(testShow.sources[1]); conductor.flush(); try gate.waitUntilEntered()
    conductor.setSimulation(true); conductor.flush(); conductor.arm(); conductor.flush()
    gate.release.signal(); conductor.drainHardware()
    try require(conductor.testAutomation == .armed, "An old hardware command failure paused rehearsal")
    try require(conductor.testSnapshot?.model == "Rehearsal outputs", "An old command altered rehearsal outputs")
}

test("LTC monitor reports input while stopped without seeking or firing cues") {
    let conductor = Conductor(project: testShow, startsTimer: false)
    var reading: ConductorUpdate?
    conductor.onUpdate = { reading = $0 }
    conductor.startLTCMonitor(device: 1, channel: 0); conductor.flush()
    conductor.arm(); conductor.flush()
    conductor.injectLTC(500)
    try require(reading?.receivedLTCFrame == 500 && reading?.ltcSignalPresent == true, "Monitor did not publish received LTC")
    try require(reading?.ltcActive == false && reading?.running == false && conductor.testFrame == 0, "Monitor moved the show clock")
    try require(conductor.testAutomation == .armed, "Monitor changed automation state")
}
test("stopping LTC clock keeps decoder and received timecode active") {
    let conductor = Conductor(project: testShow, startsTimer: false)
    var reading: ConductorUpdate?
    conductor.onUpdate = { reading = $0 }
    conductor.startLTC(device: 1, channel: 0); conductor.flush(); conductor.injectLTC(100)
    conductor.stopLTC(); conductor.flush(); let stoppedFrame = conductor.testFrame
    conductor.injectLTC(200)
    try require(reading?.ltcMonitoring == true && reading?.receivedLTCFrame == 200, "Stopping clock stopped monitoring")
    try require(reading?.ltcActive == false && conductor.testFrame == stoppedFrame, "Monitor resumed clock after Stop LTC")
    try require(conductor.testAutomation == .disarmed, "Stop LTC failed to disarm")
}
test("monitor shows missing signal after timeout and restarts only for input changes") {
    let conductor = Conductor(project: testShow, startsTimer: false)
    var reading: ConductorUpdate?
    conductor.onUpdate = { reading = $0 }
    conductor.startLTCMonitor(device: 1, channel: 0); conductor.flush(); conductor.injectLTC(100)
    conductor.startLTCMonitor(device: 1, channel: 0); conductor.flush()
    try require(conductor.audioStarts == 1, "Same input needlessly restarted")
    conductor.expireLTC()
    try require(reading?.receivedLTCFrame == nil && reading?.ltcSignalPresent == false, "Stale TC was presented as live")
    conductor.startLTCMonitor(device: 2, channel: 1); conductor.flush()
    try require(conductor.audioStarts == 2 && reading?.receivedLTCFrame == nil, "New input retained old TC")
}
test("frame rate change restarts monitoring and stops show automation") {
    let conductor = Conductor(project: testShow, startsTimer: false)
    conductor.startLTC(device: 1, channel: 0); conductor.flush(); conductor.injectLTC(100)
    var project = testShow; project.frameRate = .fps30
    conductor.update(project, sceneID: project.scenes[0].id); conductor.flush()
    var reading: ConductorUpdate?; conductor.onUpdate = { reading = $0 }; conductor.injectLTC(300)
    try require(conductor.audioStarts == 2 && reading?.ltcMonitoring == true && reading?.ltcActive == false, "Rate change lost monitor or retained LTC clock")
    try require(reading?.receivedLTCFrame == 300 && reading?.running == false, "New rate monitor moved clock")
}
test("queued explicit LTC start then stop cannot leave clock following") {
    let conductor = Conductor(project: testShow, startsTimer: false)
    var reading: ConductorUpdate?; conductor.onUpdate = { reading = $0 }
    conductor.startLTC(device: 1, channel: 0); conductor.stopLTC(); conductor.flush(); conductor.injectLTC(500)
    try require(reading?.ltcActive == false && reading?.ltcMonitoring == true && conductor.testFrame == 0, "Rapid stop was dropped before LTC update")
}
test("duplicate explicit LTC start does not disarm an already armed clock") {
    let conductor = Conductor(project: testShow, startsTimer: false)
    conductor.startLTC(device: 1, channel: 0); conductor.flush(); conductor.injectLTC(100)
    conductor.arm(); conductor.flush(); conductor.startLTC(device: 1, channel: 0); conductor.flush()
    try require(conductor.testAutomation == .armed && conductor.audioStarts == 1, "Duplicate start reset automation or decoder")
}

for target: Int64 in [501, 51] {
    test("first Follow LTC reanchors REC \(target > 120 ? "forward" : "backward") despite consecutive input words") {
        let conductor = liveConductor()
        conductor.startLTCMonitor(device: 1, channel: 0); conductor.flush()
        conductor.injectLTC(target - 1)
        conductor.setClockFrame(100)
        var blocks: [(UInt64, Int64, Int64)] = []
        conductor.onRecord = { _, _, _, input, start, duration in blocks.append((input, start, duration)) }
        conductor.setRecording(true); conductor.flush(); conductor.setClockFrame(120)
        conductor.startLTC(device: 1, channel: 0); conductor.flush(); conductor.injectLTC(target)
        conductor.received(frame: target + 10, input: 2)
        conductor.setTestFrame(target + 20); conductor.setRecording(false); conductor.flush()
        try require(blocks.map { "\($0.0):\($0.1):\($0.2)" } == ["1:100:20", "1:\(target):10", "2:\(target + 10):10"], "Follow LTC lost the previous take or filled the unknown jump: \(blocks)")
        try require(conductor.testAutomation == .disarmed && conductor.fake.commands.isEmpty, "Following LTC armed or controlled the switcher")
    }
}

for target: Int64 in [500, 50] {
    test("operator Resume LTC reanchors REC \(target > 120 ? "forward" : "backward") after pending relock") {
        let conductor = liveConductor()
        conductor.startLTC(device: 1, channel: 0); conductor.flush(); conductor.injectLTC(100)
        var blocks: [(UInt64, Int64, Int64)] = []
        conductor.onRecord = { _, _, _, input, start, duration in blocks.append((input, start, duration)) }
        conductor.setRecording(true); conductor.flush(); conductor.setClockFrame(120)
        conductor.returnLTC(target)
        try require(conductor.hasPendingRelock && conductor.testFrame == 120 && blocks.isEmpty, "Pending relock changed the clock or recorded before operator choice")
        conductor.resume(); conductor.flush()
        conductor.received(frame: target + 10, input: 2)
        conductor.setTestFrame(target + 20); conductor.setRecording(false); conductor.flush()
        try require(blocks.map { "\($0.0):\($0.1):\($0.2)" } == ["1:100:20", "1:\(target):10", "2:\(target + 10):10"], "Resume lost the previous take or filled the unknown jump: \(blocks)")
        try require(conductor.testAutomation == .disarmed && conductor.fake.commands.isEmpty, "Clock-only resume armed or controlled the switcher")
    }
}

for target: Int64 in [500, 50] {
    test("automatic relock reanchors frozen REC \(target > 120 ? "forward" : "backward") despite continuous source") {
        var project = testShow; project.settings.relock = .automatic
        let conductor = liveConductor(project: project)
        conductor.startLTC(device: 1, channel: 0); conductor.flush(); conductor.injectLTC(100)
        var blocks: [(UInt64, Int64, Int64)] = []
        conductor.onRecord = { _, _, _, input, start, duration in blocks.append((input, start, duration)) }
        conductor.setRecording(true); conductor.flush(); conductor.setClockFrame(120)
        conductor.returnLTC(target, sourceIsContinuous: true, frozen: true)
        conductor.received(frame: target + 10, input: 2)
        conductor.setTestFrame(target + 20); conductor.setRecording(false); conductor.flush()
        try require(blocks.map { "\($0.0):\($0.1):\($0.2)" } == ["1:100:20", "1:\(target):10", "2:\(target + 10):10"], "Automatic relock lost the previous take or filled the frozen-clock gap: \(blocks)")
    }
}

test("continuous automatic relock preserves a single ongoing REC interval") {
    var project = testShow; project.settings.relock = .automatic
    let conductor = liveConductor(project: project)
    conductor.startLTC(device: 1, channel: 0); conductor.flush(); conductor.injectLTC(100)
    var blocks: [(UInt64, Int64, Int64)] = []
    conductor.onRecord = { _, _, _, input, start, duration in blocks.append((input, start, duration)) }
    conductor.setRecording(true); conductor.flush(); conductor.setClockFrame(120)
    conductor.returnLTC(120, sourceIsContinuous: true)
    conductor.received(frame: 130, input: 2)
    conductor.setTestFrame(140); conductor.setRecording(false); conductor.flush()
    try require(blocks.map { "\($0.0):\($0.1):\($0.2)" } == ["1:100:30", "2:130:10"], "Continuous relock unnecessarily split the known take: \(blocks)")
}

test("LTC monitor alone leaves recording clock and take anchors unchanged") {
    let conductor = liveConductor()
    conductor.startLTCMonitor(device: 1, channel: 0); conductor.flush(); conductor.setClockFrame(100)
    var blocks: [(UInt64, Int64, Int64)] = []
    conductor.onRecord = { _, _, _, input, start, duration in blocks.append((input, start, duration)) }
    conductor.setRecording(true); conductor.flush(); conductor.setClockFrame(120)
    conductor.injectLTC(500); conductor.injectLTC(50)
    try require(conductor.testFrame == 120 && blocks.isEmpty, "Monitor changed REC clock or closed its current take")
    conductor.received(frame: 130, input: 2)
    conductor.setTestFrame(140); conductor.setRecording(false); conductor.flush()
    try require(blocks.map { "\($0.0):\($0.1):\($0.2)" } == ["1:100:30", "2:130:10"], "Monitor moved the recording anchor: \(blocks)")
}

test("monitor-only routes block manual timeline and macro hardware commands") {
    let conductor = liveConductor()
    var project = testShow; project.settings.controlPermissions = .init(managedRoutes: [])
    conductor.update(project, sceneID: project.scenes[0].id); conductor.flush()
    conductor.manualSource(project.sources[1]); conductor.macro(0); conductor.arm()
    conductor.flush(); conductor.drainHardware()
    try require(conductor.fake.commands.isEmpty, "Read-only project sent hardware commands")
}
test("permission revocation cancels a queued hardware command") {
    let conductor = liveConductor(), gate = TestGate()
    conductor.blockHardware(gate); try gate.waitUntilEntered()
    conductor.manualSource(testShow.sources[1]); conductor.flush()
    var project = testShow; project.settings.controlPermissions.managedRoutes = []
    conductor.update(project, sceneID: project.scenes[0].id)
    gate.release.signal(); conductor.flush(); conductor.drainHardware()
    try require(conductor.fake.commands.isEmpty, "Revoked queued command reached the SDK")
}
test("Program Preview and AUX record independent observed intervals") {
    var project = testShow
    let preview = SwitcherRoute(kind: .preview), aux = SwitcherRoute(kind: .aux)
    project.settings.rehearsalRoutes = [.init(), preview, aux]
    project.settings.controlPermissions.managedRoutes = []
    let conductor = Conductor(project: project, startsTimer: false)
    conductor.setSimulation(false); conductor.flush(); conductor.drainHardware()
    conductor.connect("A"); conductor.flush(); conductor.drainHardware()
    conductor.observed(frame: 0, aux: [1])
    var blocks: [(SwitcherRoute, UInt64, Int64, Int64)] = []
    conductor.onRecord = { _, _, route, input, start, duration in blocks.append((route, input, start, duration)) }
    conductor.setRecording(true); conductor.flush()
    conductor.observed(frame: 10, preview: [1])
    conductor.observed(frame: 20, aux: [2])
    conductor.observed(frame: 30, program: [2])
    conductor.observed(frame: 40)
    conductor.setRecording(false); conductor.flush()
    let pgm = blocks.filter { $0.0 == .init() }, pvw = blocks.filter { $0.0 == preview }, auxiliary = blocks.filter { $0.0 == aux }
    try require(pgm.map { $0.3 } == [30, 10] && pvw.map { $0.3 } == [10, 30] && auxiliary.map { $0.3 } == [20, 20], "Routes share a take anchor")
    try require(conductor.fake.commands.isEmpty, "Monitoring required write ownership")
}

test("source-aware REC callback retains seeded SuperSource metadata and takes precedence") {
    let conductor = liveConductor()
    let descriptor = ATEMInput(id: 7000, name: "Custom SuperSource show", shortName: "SS A", type: "superSource")
    conductor.observed(frame: 100, program: [7000], inputs: [descriptor])
    let epoch = UUID()
    conductor.update(testShow, sceneID: testShow.scenes[0].id, documentSessionID: epoch); conductor.flush()
    var sessionCalls = 0, legacyCalls = 0
    var received: (UUID?, UUID, UUID?, SwitcherRoute, UInt64, ATEMInput?, Int64, Int64)?
    conductor.onRecord = { _, _, _, _, _, _ in legacyCalls += 1 }
    conductor.onSessionRecord = { _, _, _, _, _, _, _ in sessionCalls += 1 }
    conductor.onSessionSourceRecord = { received = ($0, $1, $2, $3, $4, $5, $6, $7) }
    conductor.setRecording(true); conductor.flush(); conductor.setTestFrame(125)
    conductor.setRecording(false); conductor.flush()
    try require(received?.0 == epoch && received?.1 == testShow.id && received?.2 == testShow.scenes[0].id,
                "The source-aware take lost its document/project/song context")
    try require(received?.3 == .init() && received?.4 == 7000 && received?.5 == descriptor && received?.6 == 100 && received?.7 == 25,
                "REC start failed to retain the existing SuperSource input and its SDK name")
    try require(sessionCalls == 0 && legacyCalls == 0, "Source-aware callback duplicated a legacy take")
}

test("new take uses metadata from the newly observed snapshot rather than the previous output") {
    let conductor = liveConductor()
    let initial = ATEMInput(id: 7000, name: "First composition", shortName: "SS 1", type: "superSource")
    let second = ATEMInput(id: 7001, name: "Second custom composition", shortName: "SS 2", type: "superSource")
    conductor.observed(frame: 100, program: [7000], inputs: [initial])
    var takes: [(UInt64, ATEMInput?, Int64, Int64)] = []
    conductor.onSessionSourceRecord = { _, _, _, _, input, descriptor, start, duration in takes.append((input, descriptor, start, duration)) }
    conductor.setRecording(true); conductor.flush()
    conductor.observed(frame: 110, program: [7001], inputs: [second])
    conductor.setTestFrame(130); conductor.setRecording(false); conductor.flush()
    try require(takes.count == 2 && takes[0].0 == 7000 && takes[0].1 == initial && takes[0].2 == 100 && takes[0].3 == 10,
                "The previous SuperSource take lost its captured metadata")
    try require(takes[1].0 == 7001 && takes[1].1 == second && takes[1].2 == 110 && takes[1].3 == 20,
                "The new SuperSource took metadata from the old snapshot")
}

test("unchanged source retains take-start metadata across switcher renames and metadata removal") {
    let conductor = liveConductor()
    let descriptor = ATEMInput(id: 7000, name: "Composition at take start", shortName: "START", type: "superSource")
    conductor.observed(frame: 40, program: [7000], inputs: [descriptor])
    var takes: [ATEMInput?] = []
    conductor.onSessionSourceRecord = { _, _, _, _, _, input, _, _ in takes.append(input) }
    conductor.setRecording(true); conductor.flush()
    var renamed = descriptor; renamed.name = "Renamed during take"
    conductor.observed(frame: 50, inputs: [renamed])
    conductor.observed(frame: 60, inputs: [])
    conductor.setRecording(false); conductor.flush()
    try require(takes.count == 1 && takes[0] == descriptor,
                "Polling replaced a take's metadata or created a phantom source change")
}

test("source descriptors and intervals are independent for Program Preview and AUX") {
    var project = testShow
    let program = SwitcherRoute(), preview = SwitcherRoute(kind: .preview), aux = SwitcherRoute(kind: .aux)
    project.settings.rehearsalRoutes = [program, preview, aux]
    project.settings.controlPermissions.managedRoutes = []
    let conductor = liveConductor(project: project)
    let first = ATEMInput(id: 7000, name: "SuperSource A", shortName: "SS A", type: "superSource")
    let second = ATEMInput(id: 7001, name: "SuperSource B", shortName: "SS B", type: "superSource")
    let player = ATEMInput(id: 3010, name: "Custom media player", shortName: "MP 1", type: "mediaPlayer")
    conductor.observed(frame: 100, program: [7000], preview: [7001], aux: [3010], inputs: [first, second, player])
    var takes: [(SwitcherRoute, UInt64, ATEMInput?, Int64, Int64)] = []
    conductor.onSessionSourceRecord = { _, _, _, route, input, descriptor, start, duration in takes.append((route, input, descriptor, start, duration)) }
    conductor.setRecording(true); conductor.flush()
    conductor.observed(frame: 110, program: [7001]); conductor.observed(frame: 120, preview: [3010])
    conductor.observed(frame: 130, aux: [7000]); conductor.setTestFrame(140)
    conductor.setRecording(false); conductor.flush()
    for (route, firstID, descriptor, expectedFirstDuration) in [(program, UInt64(7000), first, Int64(10)), (preview, 7001, second, 20), (aux, 3010, player, 30)] {
        let intervals = takes.filter { $0.0 == route }
        try require(intervals.count == 2 && intervals[0].1 == firstID && intervals[0].2 == descriptor && intervals[0].3 == 100 && intervals[0].4 == expectedFirstDuration,
                    "Route \(route.label) shared another output's source descriptor or anchor")
        try require(intervals[1].3 == 100 + expectedFirstDuration && intervals[1].4 == 40 - expectedFirstDuration,
                    "Route \(route.label) lost its final source interval")
    }
    try require(conductor.fake.commands.isEmpty, "Source-aware recording wrote to monitor-only outputs")
}

test("disconnect emits retained source metadata without recording the unknown connection gap") {
    let conductor = liveConductor()
    let source = ATEMInput(id: 7001, name: "Final SuperSource", shortName: "FINAL", type: "superSource")
    conductor.observed(frame: 100, program: [7001], inputs: [source])
    var takes: [(UInt64, ATEMInput?, Int64, Int64)] = []
    conductor.onSessionSourceRecord = { _, _, _, _, input, descriptor, start, duration in takes.append((input, descriptor, start, duration)) }
    conductor.setRecording(true); conductor.flush(); conductor.setTestFrame(115)
    conductor.disconnect(); conductor.flush(); conductor.drainHardware()
    try require(conductor.testSnapshot == nil && takes.count == 1 && takes[0].0 == 7001 && takes[0].1 == source && takes[0].2 == 100 && takes[0].3 == 15,
                "Disconnect discarded the final source metadata before its take closed")
    conductor.setTestFrame(500); conductor.setRecording(false); conductor.flush()
    try require(takes.count == 1, "An unknown disconnected period became a source take")
}

test("unlisted switcher source emits its raw input ID with an optional missing descriptor") {
    let conductor = liveConductor()
    let unlisted = UInt64(9_999_000_001)
    conductor.observed(frame: 100, program: [unlisted], inputs: [.init(id: 7000, name: "Other source", shortName: "OTHER")])
    var takes: [(UInt64, ATEMInput?)] = []
    conductor.onSessionSourceRecord = { _, _, _, _, input, descriptor, _, _ in takes.append((input, descriptor)) }
    conductor.setRecording(true); conductor.flush(); conductor.setTestFrame(125)
    conductor.setRecording(false); conductor.flush()
    try require(takes.count == 1 && takes[0].0 == unlisted && takes[0].1 == nil,
                "A source absent from metadata was omitted or assigned another input's name")
}

test("reopening the same project emits source metadata with the old document epoch") {
    let old = UUID(), fresh = UUID(), conductor = liveConductor()
    conductor.update(testShow, sceneID: testShow.scenes[0].id, documentSessionID: old); conductor.flush()
    let source = ATEMInput(id: 7000, name: "Old document composition", shortName: "OLD", type: "superSource")
    conductor.observed(frame: 100, program: [7000], inputs: [source])
    var takes: [(UUID?, UUID, ATEMInput?)] = []
    conductor.onSessionSourceRecord = { epoch, projectID, _, _, _, descriptor, _, _ in takes.append((epoch, projectID, descriptor)) }
    conductor.setRecording(true); conductor.flush(); conductor.setTestFrame(125)
    conductor.update(testShow, sceneID: testShow.scenes[0].id, documentSessionID: fresh); conductor.flush()
    try require(takes.count == 1 && takes[0].0 == old && takes[0].1 == testShow.id && takes[0].2 == source,
                "A queued source take was relabelled as belonging to a reopened document")
    try require(!conductor.testIsRecording && conductor.publishedPosition().documentSessionID == fresh,
                "A document replacement retained the source recording session")
}

test("changing project preserves the old source take context before switching show metadata") {
    let conductor = liveConductor()
    let source = ATEMInput(id: 7001, name: "Previous show composition", shortName: "PREV", type: "superSource")
    conductor.observed(frame: 100, program: [7001], inputs: [source])
    var replacement = testShow; replacement.id = UUID()
    var takes: [(UUID, ATEMInput?)] = []
    conductor.onSessionSourceRecord = { _, projectID, _, _, _, descriptor, _, _ in takes.append((projectID, descriptor)) }
    conductor.setRecording(true); conductor.flush(); conductor.setTestFrame(125)
    conductor.update(replacement, sceneID: replacement.scenes[0].id); conductor.flush()
    try require(takes.count == 1 && takes[0].0 == testShow.id && takes[0].1 == source && !conductor.testIsRecording,
                "The source take leaked into a replacement show")
}

test("zero length source intervals do not emit a phantom camera take") {
    let conductor = liveConductor()
    conductor.observed(frame: 100, program: [7000], inputs: [.init(id: 7000, name: "SuperSource", shortName: "SS")])
    var calls = 0
    conductor.onSessionSourceRecord = { _, _, _, _, _, _, _, _ in calls += 1 }
    conductor.setRecording(true); conductor.flush()
    conductor.observed(frame: 100, program: [7001], inputs: [.init(id: 7001, name: "Other SuperSource", shortName: "SS2")])
    conductor.setRecording(false); conductor.flush()
    try require(calls == 0, "Starting and stopping REC without elapsed frames created a source take")
}

test("source-aware callback can be removed while retaining legacy document-aware recording") {
    let conductor = liveConductor(), epoch = UUID()
    conductor.update(testShow, sceneID: testShow.scenes[0].id, documentSessionID: epoch); conductor.flush()
    var modern = 0, legacy: [UUID?] = []
    conductor.onSessionSourceRecord = { _, _, _, _, _, _, _, _ in modern += 1 }
    conductor.onSessionSourceRecord = nil
    conductor.onSessionRecord = { session, _, _, _, _, _, _ in legacy.append(session) }
    conductor.setRecording(true); conductor.flush(); conductor.setTestFrame(10)
    conductor.setRecording(false); conductor.flush()
    try require(modern == 0 && legacy == [epoch], "Adding source metadata broke the legacy document-aware callback")
}

test("disconnect closes takes and reconnect does not record unknown gap") {
    let conductor = liveConductor()
    var blocks: [(Int64, Int64)] = []
    conductor.onRecord = { _, _, _, _, start, duration in blocks.append((start, duration)) }
    conductor.setRecording(true); conductor.flush(); conductor.received(frame: 10, input: 1)
    conductor.disconnect(); conductor.flush(); conductor.drainHardware()
    conductor.setTestFrame(50)
    conductor.connect("A"); conductor.flush(); conductor.drainHardware()
    conductor.received(frame: 60, input: 1); conductor.setRecording(false); conductor.flush()
    try require(blocks.map { "\($0.0):\($0.1)" } == ["0:10", "50:10"], "Unknown disconnect interval became a shot")
}
test("recording route edits close old routes and seed new routes at current frame") {
    let conductor = liveConductor()
    var blocks: [(SwitcherRoute, Int64, Int64)] = []
    conductor.onRecord = { _, _, route, _, start, duration in blocks.append((route, start, duration)) }
    conductor.setRecording(true); conductor.flush(); conductor.received(frame: 10, input: 1)
    var project = testShow; project.settings.rehearsalRoutes = [.init(kind: .preview)]
    conductor.update(project, sceneID: project.scenes[0].id); conductor.flush()
    conductor.setTestFrame(20)
    conductor.setRecording(false); conductor.flush()
    try require(blocks.count == 2 && blocks[0].0 == .init() && blocks[0].2 == 10 && blocks[1].0.kind == .preview && blocks[1].1 == 10 && blocks[1].2 == 10, "Route edit lost or stretched a take")
}

test("an owned unavailable virtual output cannot create a phantom rehearsal take") {
    var project = testShow
    let route = SwitcherRoute(kind: .aux, index: 99)
    project.settings.controlPermissions.managedRoutes = [route]; project.settings.rehearsalRoutes = [route]
    let conductor = Conductor(project: project, startsTimer: false)
    var blocks = 0
    conductor.onRecord = { _, _, _, _, _, _ in blocks += 1 }
    conductor.setRecording(true); conductor.flush()
    conductor.manualSource(project.sources[1], route: route); conductor.flush(); conductor.setTestFrame(20)
    conductor.setRecording(false); conductor.flush()
    try require(blocks == 0 && conductor.testSnapshot?.aux.count == 8, "Unavailable output became a recorded route")
}

test("virtual switcher project topology drives manual controls and recording bounds") {
    var project = testShow; project.settings.virtualSwitcher = .init(meCount: 1, auxCount: 0)
    let unavailable = SwitcherRoute(kind: .aux)
    project.settings.controlPermissions.managedRoutes = [.init(), .init(kind: .preview), unavailable]
    project.settings.rehearsalRoutes = [.init(), unavailable]
    let conductor = Conductor(project: project, startsTimer: false)
    var recordedRoutes: [SwitcherRoute] = []
    conductor.onRecord = { _, _, route, _, _, _ in recordedRoutes.append(route) }
    conductor.setSimulation(true); conductor.flush(); conductor.setRecording(true); conductor.flush()
    conductor.manualSource(project.sources[1], route: .init()); conductor.flush(); conductor.setTestFrame(20)
    conductor.manualSource(project.sources[0], route: unavailable); conductor.flush()
    conductor.setRecording(false); conductor.flush()
    try require(conductor.testSnapshot?.program.count == 1 && conductor.testSnapshot?.preview.count == 1 && conductor.testSnapshot?.aux.isEmpty == true, "Virtual topology ignored project counts")
    try require(!recordedRoutes.contains(unavailable) && recordedRoutes.contains(.init()), "Unavailable virtual route produced a recorded take")
}
test("virtual topology edit disarms and closes takes while retaining surviving routing") {
    var project = testShow
    let conductor = Conductor(project: project, startsTimer: false)
    conductor.setSimulation(true); conductor.flush(); conductor.manualSource(project.sources[1], route: .init()); conductor.flush()
    conductor.setRecording(true); conductor.flush(); conductor.setTestFrame(10)
    var blocks = 0; conductor.onRecord = { _, _, _, _, _, _ in blocks += 1 }
    project.settings.virtualSwitcher = .init(meCount: 2, auxCount: 0)
    conductor.update(project, sceneID: project.scenes[0].id); conductor.flush()
    try require(blocks == 1 && !conductor.testIsRecording && !conductor.testAutomation.isArmed, "Topology edit left recording or ARM active")
    try require(conductor.testSnapshot?.program == [2, 0] && conductor.testSnapshot?.aux.isEmpty == true, "Topology edit reset surviving output or kept removed AUX")
}
test("virtual topology changes do not reconfigure a real switcher or disarm it") {
    let conductor = liveConductor(); conductor.arm(); conductor.flush()
    let snapshot = conductor.testSnapshot; let commands = conductor.fake.commands.count
    var project = testShow; project.settings.virtualSwitcher = .init(meCount: 1, auxCount: 0)
    conductor.update(project, sceneID: project.scenes[0].id); conductor.flush(); conductor.drainHardware()
    try require(conductor.testSnapshot == snapshot && conductor.fake.commands.count == commands && conductor.testAutomation.isArmed, "Virtual settings changed live outputs or ARM")
}
test("virtual camera metadata refresh preserves bus routing and current project boundary resets it") {
    var project = testShow
    let conductor = Conductor(project: project, startsTimer: false)
    conductor.setSimulation(true); conductor.flush(); conductor.manualSource(project.sources[1], route: .init()); conductor.flush()
    project.sources[1].name = "Updated label"
    conductor.update(project, sceneID: project.scenes[0].id); conductor.flush()
    try require(conductor.testSnapshot?.program.first == 2 && conductor.testSnapshot?.inputs.first(where: { $0.id == 2 })?.name == "Updated label", "Metadata did not refresh or reset routing")
    project.id = UUID(); conductor.update(project, sceneID: project.scenes[0].id); conductor.flush()
    try require(conductor.testSnapshot?.program.allSatisfy { $0 == 0 } == true, "A replacement project inherited virtual routing")
}

test("LTC clock samples retain fractional phase from the producer") {
    let conductor = Conductor(project: testShow, startsTimer: false)
    var reading: ConductorUpdate?
    conductor.onUpdate = { reading = $0 }
    let origin = conductor.sampleClock(base: 100, current: 100, elapsed: 0.025)
    try require(reading?.sampledAt == origin && reading?.frameRate == .fps25, "Publish reset the frame origin to delivery time")
}
test("LTC clock sample phase survives midnight and full-day cycles") {
    let conductor = Conductor(project: testShow, startsTimer: false)
    var reading: ConductorUpdate?; conductor.onUpdate = { reading = $0 }
    let expected = conductor.sampleClock(base: FrameRate.fps25.framesPerDay - 1, current: 24, elapsed: 86_401.025) + 86_401
    try require(abs((reading?.sampledAt ?? 0) - expected) < 0.000_001, "Rollover added a false day to the display")
}
test("LTC publish just before the next tick does not project yesterday into tomorrow") {
    let conductor = Conductor(project: testShow, startsTimer: false)
    var reading: ConductorUpdate?; conductor.onUpdate = { reading = $0 }
    let expected = conductor.sampleClock(base: 0, current: FrameRate.fps25.framesPerDay - 1, elapsed: 86_400.001) + 86_399.96
    try require(abs((reading?.sampledAt ?? 0) - expected) < 0.000_001, "A rollover race froze interpolation for a day")
}
test("queued LTC from the previous input cannot relock a restarted monitor") {
    let conductor = Conductor(project: testShow, startsTimer: false)
    conductor.startLTCMonitor(device: 1, channel: 0); conductor.flush()
    let session = conductor.testAudio.sessionGeneration
    let gate = TestGate(); conductor.blockClock(gate); try gate.waitUntilEntered()
    conductor.startLTCMonitor(device: 2, channel: 0)
    conductor.testAudio.onSessionFrame?(900, ProcessInfo.processInfo.systemUptime, session)
    gate.release.signal(); conductor.flush()
    try require(!conductor.hasReceivedLTC && conductor.isMonitoring, "Old input supplied timecode after restart")
}
test("queued audio failure from the previous input cannot stop its replacement") {
    let conductor = Conductor(project: testShow, startsTimer: false)
    conductor.startLTCMonitor(device: 1, channel: 0); conductor.flush()
    let session = conductor.testAudio.sessionGeneration
    let gate = TestGate(); conductor.blockClock(gate); try gate.waitUntilEntered()
    conductor.startLTCMonitor(device: 2, channel: 0)
    conductor.testAudio.onSessionError?("Audio device configuration changed. old", session)
    gate.release.signal(); conductor.flush()
    try require(conductor.isMonitoring && conductor.audioStarts == 2, "Stale audio failure stopped the new input")
}
test("show clock and cue commands continue while the main thread is blocked") {
    var project = testShow
    project.scenes[0].shots = [Shot(sourceID: 1, startFrame: 0, durationFrames: 1), Shot(sourceID: 2, startFrame: 1, durationFrames: 10)]
    let conductor = Conductor(project: project)
    conductor.arm(); conductor.play(); conductor.flush()
    // This executable's main thread cannot process any UI delivery here.
    Thread.sleep(forTimeInterval: 0.15)
    conductor.drainHardware()
    let value = (conductor.testFrame, conductor.testSnapshot?.program.first)
    try require(value.0 >= 3 && value.1 == 2, "Main-thread stall delayed show clock or cue commands")
    conductor.stop(); conductor.flush()
}

test("stopping the LTC monitor removes a pending relock before Resume") {
    var project = testShow; project.settings.relock = .ask
    let conductor = Conductor(project: project, startsTimer: false)
    conductor.startLTC(device: 1, channel: 0); conductor.flush(); conductor.injectLTC(100)
    conductor.returnLTC(900); try require(conductor.hasPendingRelock, "Fixture did not enter pending relock")
    conductor.stopLTCMonitor(); conductor.flush(); let stopped = conductor.testFrame
    var reading: ConductorUpdate?; conductor.onUpdate = { reading = $0 }
    conductor.resume(); conductor.flush()
    try require(!conductor.hasPendingRelock && conductor.testFrame == stopped && reading?.running == false && reading?.clock == "Internal clock", "Resume restored stopped or stale LTC")
}
test("frame rate replacement removes a pending relock before Resume") {
    var project = testShow; project.settings.relock = .ask
    let conductor = Conductor(project: project, startsTimer: false)
    conductor.startLTC(device: 1, channel: 0); conductor.flush(); conductor.injectLTC(100)
    conductor.returnLTC(900); try require(conductor.hasPendingRelock, "Fixture did not enter pending relock")
    project.frameRate = .fps30; conductor.update(project, sceneID: project.scenes.first?.id); conductor.flush()
    let stopped = conductor.testFrame; var reading: ConductorUpdate?; conductor.onUpdate = { reading = $0 }
    conductor.resume(); conductor.flush()
    try require(!conductor.hasPendingRelock && conductor.testFrame == stopped && reading?.running == false && reading?.frameRate == .fps30, "Resume interpreted a pending LTC address at a new rate")
}


private func choiceShow() -> ShowProject {
    var project = testShow
    project.scenes[0].shots = [.init(sourceID: 1, startFrame: 200, durationFrames: 100,
        transition: .mix, transitionFrames: 25, alternativeSourceID: 2, cameraChoiceLeadSeconds: 5)]
    return project
}
test("camera prompt opens five seconds early and expires on the cue") {
    let project = choiceShow(), c = Conductor(project: choiceShow(), startsTimer: false)
    c.arm(); c.flush(); c.evaluateChoiceFrame(74)
    try require(c.testChoices.isEmpty, "Prompt opened before its configured lead")
    c.evaluateChoiceFrame(75)
    try require(c.testChoices.count == 1 && c.testChoices[0].showFrame == 200, "Five-second prompt missing")
    c.evaluateChoiceFrame(200)
    try require(c.testChoices.isEmpty && c.testSnapshot?.program[0] == 1, "Unanswered prompt did not use planned camera")
    _ = project
}
test("choosing alternate camera does not take early or mutate project") {
    let project = choiceShow(), c = Conductor(project: choiceShow(), startsTimer: false)
    c.arm(); c.flush(); c.evaluateChoiceFrame(75)
    let request = c.testChoices[0], original = c.testProject
    c.chooseCamera(requestID: request.id, sourceID: 2, projectID: request.projectID); c.flush()
    try require(c.testChoices.isEmpty && c.testSnapshot?.program.first != 2, "Choice took immediately or reopened")
    try require(c.testProject == original, "Choice altered the saved timeline")
    c.evaluateChoiceFrame(200)
    try require(c.testSnapshot?.program[0] == 2, "Alternative was not used at the scheduled mix")
    _ = project
}
test("stale request cannot affect a new armed pass") {
    let c = Conductor(project: choiceShow(), startsTimer: false)
    c.arm(); c.flush(); c.evaluateChoiceFrame(75)
    let old = c.testChoices[0]
    c.disarm(); c.flush(); c.arm(); c.flush()
    try require(c.testChoices[0].id != old.id, "New pass reused a stale choice nonce")
    c.chooseCamera(requestID: old.id, sourceID: 2, projectID: old.projectID); c.flush(); c.evaluateChoiceFrame(200)
    try require(c.testSnapshot?.program[0] == 1, "Stale choice leaked into a new pass")
}
test("late choice cannot replace an already emitted primary camera") {
    let c = Conductor(project: choiceShow(), startsTimer: false)
    c.arm(); c.flush(); c.evaluateChoiceFrame(75)
    let request = c.testChoices[0]
    c.setTestFrame(200)
    c.chooseCamera(requestID: request.id, sourceID: 2, projectID: request.projectID); c.flush(); c.evaluateChoiceFrame(200)
    try require(c.testSnapshot?.program[0] == 1, "Late choice caused an extra take")
}
test("metadata editing preserves accepted alternative without reopening the prompt") {
    let c = Conductor(project: choiceShow(), startsTimer: false)
    c.arm(); c.flush(); c.evaluateChoiceFrame(75)
    let request = c.testChoices[0]
    c.chooseCamera(requestID: request.id, sourceID: 2, projectID: request.projectID); c.flush()
    var project = c.testProject; project.scenes[0].shots[0].notes = "New description"
    c.update(project, sceneID: project.scenes[0].id); c.flush(); c.evaluateChoiceFrame(100)
    try require(c.testChoices.isEmpty, "Notes edit reasked an already accepted choice")
    c.evaluateChoiceFrame(200)
    try require(c.testSnapshot?.program[0] == 2, "Notes edit discarded an accepted choice")
}
test("renamed pending alternative cue keeps its nonce and uses the new title") {
    var project = choiceShow(); project.scenes[0].shots[0].title = "Old title"
    let c = Conductor(project: project, startsTimer: false)
    c.arm(); c.flush(); c.evaluateChoiceFrame(75)
    let original = c.testChoices[0]
    project.scenes[0].shots[0].title = "New title"
    c.update(project, sceneID: project.scenes[0].id); c.flush(); c.evaluateChoiceFrame(100)
    let updated = c.testChoices[0]
    try require(updated.title == "New title", "Pending prompt retained its cached title")
    try require(updated.id == original.id && updated.shotID == original.shotID &&
                updated.startFrame == original.startFrame && updated.showFrame == original.showFrame &&
                updated.route == original.route && c.testAutomation.isArmed,
                "Title edit recreated the decision or changed its scheduling")
    c.chooseCamera(requestID: original.id, sourceID: 2, projectID: original.projectID); c.flush()
    c.evaluateChoiceFrame(200)
    try require(c.testSnapshot?.program[0] == 2, "Existing prompt answer became stale after renaming")
}
test("renaming a future alternative cue refreshes its title without a new pass") {
    var project = choiceShow(); project.scenes[0].shots[0].title = "Old title"
    let c = Conductor(project: project, startsTimer: false)
    c.arm(); c.flush(); c.evaluateChoiceFrame(50)
    project.scenes[0].shots[0].title = "Future title"
    c.update(project, sceneID: project.scenes[0].id); c.flush(); c.evaluateChoiceFrame(75)
    try require(c.testChoices.first?.title == "Future title" && c.testAutomation.isArmed,
                "Future prompt retained a stale title or disarmed automation")
}
test("renaming an accepted alternative cue preserves the exact selection") {
    var project = choiceShow(); project.scenes[0].shots[0].title = "Old title"
    let c = Conductor(project: project, startsTimer: false)
    c.arm(); c.flush(); c.evaluateChoiceFrame(75)
    let request = c.testChoices[0]
    c.chooseCamera(requestID: request.id, sourceID: 2, projectID: request.projectID); c.flush()
    let accepted = c.testChoiceSelections
    project.scenes[0].shots[0].title = "Accepted title"
    c.update(project, sceneID: project.scenes[0].id); c.flush(); c.evaluateChoiceFrame(100)
    try require(c.testChoices.isEmpty && c.testChoiceSelections == accepted && c.testAutomation.isArmed,
                "Title edit reasked or reset an accepted camera choice")
    c.evaluateChoiceFrame(200)
    try require(c.testSnapshot?.program[0] == 2, "Title edit lost the operator's selected source")
}
test("choice windows respect offset and output ownership") {
    var project = choiceShow(); project.settings.offsetFrames = 10
    let c = Conductor(project: project, startsTimer: false)
    c.arm(); c.flush(); c.evaluateChoiceFrame(65)
    try require(c.testChoices.first?.showFrame == 190, "Prompt ignored transition offset")
    c.evaluateChoiceFrame(190)
    try require(c.testSnapshot?.program[0] == 1, "Offset take missed its scheduled frame")
    project.settings.controlPermissions.managedRoutes = []
    let blocked = Conductor(project: project, startsTimer: false)
    blocked.arm(); blocked.flush(); blocked.evaluateChoiceFrame(75)
    try require(blocked.testChoices.isEmpty, "Monitor-only output prompted for a controllable take")
}

test("MIX camera prompt requires ownership of both Program and Preview") {
    var project = choiceShow(); project.settings.controlPermissions.managedRoutes = [.init()]
    let blocked = Conductor(project: project, startsTimer: false)
    blocked.arm(); blocked.flush(); blocked.evaluateChoiceFrame(75)
    try require(blocked.testChoices.isEmpty, "MIX promised a take despite monitor-only Preview")
    project.settings.controlPermissions.managedRoutes.append(.init(kind: .preview))
    let owned = Conductor(project: project, startsTimer: false)
    owned.arm(); owned.flush(); owned.evaluateChoiceFrame(75)
    try require(owned.testChoices.count == 1, "MIX did not offer a choice with both outputs owned")
}
test("CUT camera choice works with Program ownership and monitor-only Preview") {
    var project = choiceShow(); project.settings.controlPermissions.managedRoutes = [.init()]
    project.scenes[0].shots[0].transition = .cut
    let conductor = Conductor(project: project, startsTimer: false)
    conductor.arm(); conductor.flush(); conductor.evaluateChoiceFrame(75)
    try require(conductor.testChoices.count == 1, "CUT unnecessarily required Preview ownership")
    let request = conductor.testChoices[0]
    conductor.chooseCamera(requestID: request.id, sourceID: 2, projectID: request.projectID); conductor.flush()
    conductor.evaluateChoiceFrame(200)
    try require(conductor.testSnapshot?.program[0] == 2 && conductor.testSnapshot?.preview[0] == 0, "CUT failed to use the alternate or altered monitor-only Preview")
}
test("choice acceptance rechecks timed-transition ownership") {
    let conductor = liveConductor(project: choiceShow())
    conductor.arm(); conductor.flush(); conductor.evaluateChoiceFrame(75)
    let request = conductor.testChoices[0]
    let originalProgram = conductor.testSnapshot?.program
    // Model a permission change already applied on the owning queue before a
    // stale UI answer; it must never be accepted for a blocked timed take.
    conductor.setPromptPermissions(.init(managedRoutes: [.init()]))
    conductor.chooseCamera(requestID: request.id, sourceID: 2, projectID: request.projectID); conductor.flush()
    let chosen = conductor.testChoiceSelections[request.shotID]
    try require(chosen == nil, "Choice accepted after Preview became monitor-only")
    conductor.evaluateChoiceFrame(200); conductor.drainHardware()
    try require(conductor.testSnapshot?.program == originalProgram && conductor.fake.commands.isEmpty, "Blocked timed transition changed Program or dispatched a command")
}


test("editing scheduling rejects an old nonce even before next publication") {
    let c = Conductor(project: choiceShow(), startsTimer: false)
    c.arm(); c.flush(); c.evaluateChoiceFrame(75)
    let request = c.testChoices[0]
    var project = c.testProject; project.scenes[0].shots[0].startFrame = 210
    c.update(project, sceneID: project.scenes[0].id); c.flush()
    c.chooseCamera(requestID: request.id, sourceID: 2, projectID: request.projectID); c.flush()
    c.evaluateChoiceFrame(210)
    try require(c.testSnapshot?.program[0] == 1, "Old nonce selected an edited future cue")
}

test("manual speed changes preserve subframe phase and coherent visual samples") {
    for rate in FrameRate.allCases {
        var project = testShow; project.frameRate = rate
        let c = Conductor(project: project, startsTimer: false)
        for position in [Int64(100), rate.framesPerDay - 1] {
            c.anchorTestClock(frame: position, fraction: 0.625)
            for speed in [0.25, 2.0, 8.0, 0.5, 1.0] {
                let result = c.testSpeedPhase(speed)
                try require(result.drift < 0.000_001, "Rate change lost subframe phase for \(rate)")
                try require(abs(result.futureDelta - 0.1 * rate.actual * speed) < 0.000_001, "Projection ignored speed for \(rate)")
                try require(result.sampleError < 0.000_001, "Visual sample did not represent the same clock phase")
            }
        }
    }
}
test("speed commands validate limits and leave stopped clocks stopped") {
    let c = Conductor(project: testShow, startsTimer: false)
    var sample: ConductorUpdate?; c.onUpdate = { sample = $0 }
    c.setPlaybackSpeed(20); c.flush()
    try require(c.testSpeeds.effective == 8 && sample?.running == false && c.testFrame == 0, "Speed command started playback or failed to clamp")
    for invalid in [Double.nan, .infinity, -.infinity] { c.setPlaybackSpeed(invalid) }
    c.flush(); try require(c.testSpeeds.effective == 8, "Invalid speed entered the clock")
    c.setPlaybackSpeed(-1); c.flush()
    try require(c.testSpeeds.base == -1, "Signed reverse speed was not retained")
}
test("temporary speed restores base and rejects an obsolete release") {
    let c = Conductor(project: testShow, startsTimer: false)
    let old = UUID(), current = UUID()
    c.setPlaybackSpeed(0.75); c.beginTemporaryPlaybackSpeed(1.5, token: old); c.flush()
    try require(c.testSpeeds.effective == 1.5 && c.testSpeeds.base == 0.75, "Nudge overwrote operator base speed")
    c.beginTemporaryPlaybackSpeed(2, token: current); c.endTemporaryPlaybackSpeed(token: old); c.flush()
    try require(c.testSpeeds.effective == 2, "Old release cancelled the active nudge")
    c.endTemporaryPlaybackSpeed(token: current); c.flush()
    try require(c.testSpeeds.effective == 0.75, "Nudge did not restore selected speed")
    c.beginTemporaryPlaybackSpeed(2, token: old); c.setPlaybackSpeed(1.25); c.endTemporaryPlaybackSpeed(token: old); c.flush()
    try require(c.testSpeeds.effective == 1.25 && c.testSpeeds.base == 1.25, "Stale release overrode a newer explicit speed")
}
test("LTC follow and holdover are real time and reject manual nudges") {
    let c = Conductor(project: testShow, startsTimer: false)
    c.setPlaybackSpeed(2); c.startLTC(device: 1, channel: 0); c.flush(); c.injectLTC(100)
    c.setPlaybackSpeed(0.25); c.beginTemporaryPlaybackSpeed(2, token: UUID()); c.flush()
    try require(c.testSpeeds.effective == 1 && c.testSpeeds.base == 1, "Manual speed altered LTC follow")
    c.expireLTC(); c.advanceTestClock(seconds: 0.4)
    try require(c.testFrame == 110 && c.testSpeeds.effective == 1, "Holdover did not advance at real time")
    c.keepInternalClock(); c.setPlaybackSpeed(2); c.flush()
    try require(c.testSpeeds.effective == 1, "LTC recovery accepted a manual nudge before Stop LTC")
}
test("monitor-only LTC preserves manual speed without moving the show") {
    let c = Conductor(project: testShow, startsTimer: false)
    c.setPlaybackSpeed(1.5); c.startLTCMonitor(device: 1, channel: 0); c.flush(); c.injectLTC(500)
    try require(c.testSpeeds.effective == 1.5 && c.testFrame == 0, "Monitor-only input changed manual clock")
}
test("recording resets manual speed and protects rehearsal intervals") {
    let c = Conductor(project: testShow, startsTimer: false)
    c.setPlaybackSpeed(2); c.beginTemporaryPlaybackSpeed(0.5, token: UUID()); c.setRecording(true); c.flush()
    c.setPlaybackSpeed(0.25); c.beginTemporaryPlaybackSpeed(2, token: UUID()); c.flush()
    try require(c.testSpeeds.effective == 1 && c.testSpeeds.base == 1, "Recorded intervals used a variable clock rate")
    c.setRecording(false); c.setPlaybackSpeed(0.75); c.flush()
    try require(c.testSpeeds.effective == 0.75, "Recording left manual controls blocked")
}
test("project and frame rate replacement reset speed while metadata edits preserve it") {
    let c = Conductor(project: testShow, startsTimer: false)
    c.setPlaybackSpeed(2); c.flush()
    var project = testShow; project.name = "Changed title"
    c.update(project, sceneID: project.scenes[0].id); c.flush()
    try require(c.testSpeeds.base == 2, "Metadata editing changed playback speed")
    project.frameRate = .fps30; c.update(project, sceneID: project.scenes[0].id); c.flush()
    try require(c.testSpeeds.effective == 1 && c.testSpeeds.base == 1, "Frame rate change retained variable speed")
    c.setPlaybackSpeed(0.5); c.flush(); project.id = UUID(); c.update(project, sceneID: project.scenes[0].id); c.flush()
    try require(c.testSpeeds.base == 1, "Project replacement carried the old speed into a new session")
}
test("stopping or seeking cancels temporary speed without changing the base") {
    let c = Conductor(project: testShow, startsTimer: false)
    let token = UUID()
    c.setPlaybackSpeed(0.75); c.beginTemporaryPlaybackSpeed(2, token: token); c.stop(); c.flush()
    try require(c.testSpeeds.effective == 0.75, "Stop retained a stuck nudge")
    c.beginTemporaryPlaybackSpeed(2, token: token); c.seek(50); c.endTemporaryPlaybackSpeed(token: token); c.flush()
    try require(c.testSpeeds.effective == 0.75 && c.testFrame == 50, "Seek retained a nudge or old release changed its frame")
}
test("a delayed nudge from a replaced project cannot enter its new clock") {
    let c = Conductor(project: testShow, startsTimer: false)
    var project = testShow; project.id = UUID()
    c.update(project, sceneID: project.scenes[0].id)
    c.beginTemporaryPlaybackSpeed(2, token: UUID(), projectID: testShow.id); c.flush()
    try require(c.testSpeeds.effective == 1 && c.testSpeeds.base == 1, "Old-project nudge entered replacement session")
}
test("manual clock speeds still emit scheduled transitions with original duration") {
    var project = testShow
    project.scenes[0].shots = [.init(sourceID: 1, startFrame: 0, durationFrames: 10),
        .init(sourceID: 2, startFrame: 10, durationFrames: 20, transition: .mix, transitionFrames: 12)]
    for speed in [0.25, 2.0, 8.0] {
        let c = liveConductor(project: project)
        c.arm(); c.flush(); c.drainHardware()
        c.setPlaybackSpeed(speed); c.play(); c.flush()
        c.advanceTestClock(seconds: 0.4 / speed); c.drainHardware()
        try require(c.fake.commands.contains(.source(inputID: 2, route: .init(), transition: .mix, frames: 12)), "Changed speed omitted cue or scaled the physical MIX duration")
    }
}

test("signed rate changes preserve exact subframe phase in every frame format") {
    for rate in FrameRate.allCases {
        var project = testShow; project.frameRate = rate
        let c = Conductor(project: project, startsTimer: false)
        for position in [Int64(100), rate.framesPerDay - 1] {
            c.anchorTestClock(frame: position, fraction: 0.625)
            for speed in [-1.0, -1.25, -1.5, -2, -8, 0.25, 2, 8, -0.25, 1] {
                let result = c.testSpeedPhase(speed)
                try require(result.drift < 0.000_001, "Direction change lost a fraction for \(rate)")
                try require(abs(result.futureDelta - 0.1 * rate.actual * speed) < 0.000_001, "Signed projection ignored direction for \(rate)")
                try require(result.sampleError < 0.000_001, "Signed sample did not carry exact fractional position")
            }
        }
    }
}
test("shuttle validates signed limits and acknowledges only accepted commands") {
    let c = Conductor(project: testShow, startsTimer: false)
    c.anchorTestClock(frame: 100, fraction: 0.75, running: false)
    let accepted = UUID()
    c.shuttlePlayback(rate: -20, projectID: testShow.id, commandID: accepted); c.flush()
    try require(c.testSpeeds.effective == -8 && c.testSpeeds.base == -8 && c.publishedPosition().running, "Reverse shuttle did not clamp and start")
    for invalid in [0.0, Double.nan, .infinity, -.infinity] {
        c.shuttlePlayback(rate: invalid, commandID: UUID())
    }
    c.flush()
    try require(c.testSpeeds.base == -8 && c.publishedPosition().transportCommandID == accepted, "Invalid command changed or acknowledged the clock")
    let forward = UUID()
    c.shuttlePlayback(rate: 20, commandID: forward); c.flush()
    try require(c.testSpeeds.effective == 8 && c.publishedPosition().transportCommandID == forward, "Forward shuttle did not enforce its cap")
}
test("reverse clock moves continuously backwards in every timecode format") {
    for rate in FrameRate.allCases {
        var project = testShow; project.frameRate = rate
        let c = Conductor(project: project, startsTimer: false)
        c.anchorTestClock(frame: 1000, fraction: 0.75, speed: -1.25)
        c.advanceTestClock(seconds: 0.2)
        let sample = c.publishedPosition()
        let expected = 1000.75 - 0.2 * rate.actual * 1.25
        try require(abs((sample.visualPosition ?? 0) - expected) < 0.02, "Reverse was stepped or ignored speed: \(rate)")
        try require(c.testFrame == Int64(expected.rounded(.down)) && sample.playbackSpeed == -1.25, "Reverse frame or published direction incorrect")
    }
}
test("reverse reaches zero and pauses without wrapping into yesterday") {
    let c = Conductor(project: testShow, startsTimer: false)
    c.anchorTestClock(frame: 1, fraction: 0.25, speed: -2)
    c.advanceTestClock(seconds: 0.1)
    let sample = c.publishedPosition()
    try require(c.testFrame == 0 && sample.visualPosition == 0 && !sample.running, "Reverse crossed zero or stayed running")
    c.advanceTestClock(seconds: 86_401)
    c.shuttlePlayback(rate: -2); c.flush()
    try require(c.testFrame == 0 && !c.publishedPosition().running, "Repeated reverse at zero started a previous-day clock")
    c.shuttlePlayback(rate: 1); c.flush(); c.advanceTestClock(seconds: 0.1)
    try require(c.testFrame == 2 && c.publishedPosition().running, "Forward could not leave the beginning")
}
test("K pauses without disarming or changing the current switcher output") {
    let c = liveConductor()
    c.arm(); c.flush(); c.drainHardware()
    c.anchorTestClock(frame: 100, fraction: 0.625)
    let commands = c.fake.commands, output = c.testSnapshot?.program
    let commandID = UUID()
    c.pausePlayback(projectID: testShow.id, commandID: commandID); c.flush(); c.drainHardware()
    let sample = c.publishedPosition(), exact = c.preciseTestPosition
    try require(!sample.running && c.testAutomation == .armed && c.testSnapshot?.program == output && c.fake.commands == commands, "Pause changed ARM or switcher output")
    try require(sample.transportCommandID == commandID && sample.visualPosition == exact && exact - Double(c.testFrame) > 0.6, "K lost phase or its acknowledgement")
    c.advanceTestClock(seconds: 10)
    try require(c.preciseTestPosition == exact && c.publishedPosition().visualPosition == exact, "Paused fractional clock continued moving")
    c.shuttlePlayback(rate: 1.25); c.flush()
    try require(c.anchoredTestPosition == exact && c.testAutomation == .armed, "L resumed from an integer frame or disarmed")
}
test("paused direction changes retain fractional position until playback starts") {
    let c = Conductor(project: testShow, startsTimer: false)
    c.anchorTestClock(frame: 100, fraction: 0.75)
    c.pausePlayback(); c.flush()
    let paused = c.preciseTestPosition
    c.setPlaybackSpeed(0.75); c.flush()
    try require(c.preciseTestPosition == paused && !c.publishedPosition().running, "Paused rate change erased its fraction or started")
    c.shuttlePlayback(rate: -1); c.flush()
    try require(c.anchoredTestPosition == paused && c.publishedPosition().playbackSpeed == -1, "J restarted from a different clock phase")
}
test("entering armed reverse cancels stale commands and chases CUT without macros") {
    var project = testShow; project.settings.seek = .chase
    project.settings.controlPermissions.allowMacros = true
    project.scenes[0].shots = [.init(sourceID: 2, startFrame: 0, durationFrames: 20, macroIndex: 3),
        .init(sourceID: 1, startFrame: 20, durationFrames: 100, transition: .mix, transitionFrames: 12, macroIndex: 4)]
    let c = liveConductor(project: project)
    c.anchorTestClock(frame: 20, fraction: 0.5)
    let gate = TestGate(); c.blockHardware(gate); try gate.waitUntilEntered()
    c.arm(); c.flush()
    c.shuttlePlayback(rate: -2); c.flush()
    gate.release.signal(); c.drainHardware()
    try require(c.testAutomation == .armed && c.fake.commands == [.source(inputID: 1, route: .init(), transition: .cut, frames: 0)] && c.testChoices.isEmpty, "J disarmed or dispatched the stale MIX/macro instead of a destination CUT")
    c.advanceTestClock(seconds: 0.3); c.drainHardware()
    try require(c.testAutomation == .armed && c.fake.commands.last == .source(inputID: 2, route: .init(), transition: .cut, frames: 0), "Armed reverse did not take the previous shot")
    c.pausePlayback(); c.shuttlePlayback(rate: 1); c.flush(); c.advanceTestClock(seconds: 0.6); c.drainHardware()
    try require(c.testAutomation == .armed && c.fake.commands.contains(.source(inputID: 1, route: .init(), transition: .mix, frames: 12)) && c.fake.commands.filter { $0 == .macro(index: 4) }.count == 1, "Returning L did not restore the future MIX/macro exactly once")
}
test("forward shuttle preserves ARM and original physical transition durations") {
    var project = testShow
    project.scenes[0].shots = [.init(sourceID: 1, startFrame: 0, durationFrames: 10),
        .init(sourceID: 2, startFrame: 10, durationFrames: 100, transition: .mix, transitionFrames: 12)]
    let c = liveConductor(project: project)
    c.arm(); c.flush(); c.drainHardware()
    c.shuttlePlayback(rate: 2); c.flush(); c.advanceTestClock(seconds: 0.2); c.drainHardware()
    try require(c.testAutomation == .armed && c.fake.commands.contains(.source(inputID: 2, route: .init(), transition: .mix, frames: 12)), "L disarmed or scaled the ATEM transition")
}
test("LTC follow and recording reject J K L without acknowledging them") {
    let ltc = Conductor(project: testShow, startsTimer: false)
    ltc.startLTC(device: 1, channel: 0); ltc.flush(); ltc.injectLTC(100)
    ltc.shuttlePlayback(rate: -2, commandID: UUID()); ltc.pausePlayback(commandID: UUID()); ltc.shuttlePlayback(rate: 2, commandID: UUID()); ltc.flush()
    let ltcSample = ltc.publishedPosition()
    try require(ltcSample.running && ltcSample.ltcActive && ltcSample.transportCommandID == nil && ltcSample.playbackSpeed == 1 && ltcSample.visualPosition == nil, "Shuttle interrupted or changed LTC")
    let rec = liveConductor(); rec.setRecording(true); rec.play(); rec.flush()
    rec.shuttlePlayback(rate: -1, commandID: UUID()); rec.pausePlayback(commandID: UUID()); rec.shuttlePlayback(rate: 2, commandID: UUID()); rec.flush()
    let recSample = rec.publishedPosition()
    try require(recSample.recording && recSample.running && recSample.playbackSpeed == 1 && recSample.transportCommandID == nil, "Shuttle interrupted switch-change recording")
}
test("delayed J K L from another project cannot alter its replacement") {
    let c = Conductor(project: testShow, startsTimer: false)
    var replacement = testShow; replacement.id = UUID()
    c.update(replacement, sceneID: replacement.scenes[0].id); c.flush()
    c.shuttlePlayback(rate: -2, projectID: testShow.id, commandID: UUID())
    c.pausePlayback(projectID: testShow.id, commandID: UUID()); c.flush()
    let sample = c.publishedPosition()
    try require(sample.projectID == replacement.id && !sample.running && sample.playbackSpeed == 1 && sample.transportCommandID == nil, "Old shortcut changed a new project")
}
test("obsolete nudge release cannot override a newer shuttle or pause") {
    let c = Conductor(project: testShow, startsTimer: false)
    c.anchorTestClock(frame: 100, running: false)
    let token = UUID(), commandID = UUID()
    c.beginTemporaryPlaybackSpeed(2, token: token); c.shuttlePlayback(rate: -1.5, commandID: commandID); c.endTemporaryPlaybackSpeed(token: token); c.flush()
    try require(c.testSpeeds.effective == -1.5 && c.publishedPosition().transportCommandID == commandID, "Nudge release replaced J")
    c.setPlaybackSpeed(0.75); c.beginTemporaryPlaybackSpeed(2, token: token); c.pausePlayback(commandID: commandID); c.endTemporaryPlaybackSpeed(token: token); c.flush()
    try require(!c.publishedPosition().running && c.testSpeeds.effective == 0.75 && c.publishedPosition().transportCommandID == commandID, "Nudge release replaced K")
}
test("monitor-only LTC continues decoding while reverse controls the timeline") {
    let c = Conductor(project: testShow, startsTimer: false)
    c.anchorTestClock(frame: 100, running: false)
    c.startLTCMonitor(device: 1, channel: 0); c.shuttlePlayback(rate: -1); c.flush(); c.injectLTC(500)
    let sample = c.publishedPosition()
    try require(sample.running && sample.playbackSpeed == -1 && sample.ltcMonitoring && !sample.ltcActive && sample.receivedLTCFrame == 500 && sample.visualPosition != nil, "Monitor-only input prevented reverse or took over its clock")
}
test("reverse speed nudge and release retain direction and fractional phase") {
    let c = Conductor(project: testShow, startsTimer: false)
    c.anchorTestClock(frame: 100, fraction: 0.625, running: false)
    c.shuttlePlayback(rate: -0.75); c.flush()
    let token = UUID()
    c.beginTemporaryPlaybackSpeed(-1.5, token: token); c.flush()
    try require(c.testSpeeds.effective == -1.5 && c.testSpeeds.base == -0.75, "Reverse nudge switched forward or changed the selected rate")
    c.advanceTestClock(seconds: 0.2)
    let beforeRelease = c.preciseTestPosition
    try require(abs(beforeRelease - 93.125) < 0.02, "Reverse nudge lost fractional phase or advanced the clock")
    c.endTemporaryPlaybackSpeed(token: token); c.flush()
    try require(c.testSpeeds.effective == -0.75 && c.publishedPosition().running, "Release failed to restore the reverse base rate")
    try require(abs(c.anchoredTestPosition - beforeRelease) < 0.02, "Nudge release snapped the reverse clock to an integer")
}
test("a held nudge cannot change direction or replace the current token") {
    let c = Conductor(project: testShow, startsTimer: false)
    c.anchorTestClock(frame: 100, running: false)
    c.shuttlePlayback(rate: -1); c.flush()
    let active = UUID(), rejected = UUID()
    c.beginTemporaryPlaybackSpeed(-1.5, token: active)
    c.beginTemporaryPlaybackSpeed(2, token: rejected); c.endTemporaryPlaybackSpeed(token: rejected); c.flush()
    try require(c.testSpeeds.effective == -1.5 && c.testSpeeds.base == -1, "Opposite nudge changed direction or cancelled the valid hold")
    c.endTemporaryPlaybackSpeed(token: active); c.flush()
    try require(c.testSpeeds.effective == -1, "Opposite request stole the valid nudge token")
    c.pausePlayback(); c.setPlaybackSpeed(1.5); c.arm(); c.flush()
    c.beginTemporaryPlaybackSpeed(-1, token: rejected); c.flush()
    try require(c.testSpeeds.effective == 1.5 && c.testAutomation == .armed, "Negative temporary request reversed armed forward playback")
}
test("leaving LTC preserves the current clock phase for manual visual samples") {
    for stopMonitor in [false, true] {
        let c = Conductor(project: testShow, startsTimer: false)
        c.startLTC(device: 1, channel: 0); c.flush(); c.injectLTC(100)
        c.advanceTestClock(seconds: 0.1)
        let previousFrame = c.testFrame
        if stopMonitor { c.stopLTCMonitor() } else { c.stopLTC() }
        c.flush()
        let sample = c.publishedPosition()
        try require(!sample.running && !sample.ltcActive && sample.visualPosition == c.preciseTestPosition && (sample.visualPosition ?? 0) >= Double(previousFrame), "Stop LTC restored its old input anchor")
        try require((sample.visualPosition ?? 0) - Double(previousFrame) < 1, "Stop LTC jumped more than the remaining frame phase")
    }
}
test("ARM and Resume work during reverse and use CUT without macros") {
    var project = testShow
    project.settings.controlPermissions.allowMacros = true
    project.scenes[0].shots = [.init(sourceID: 2, startFrame: 10, durationFrames: 100, transition: .mix, transitionFrames: 12, macroIndex: 4)]
    let c = liveConductor(project: project)
    c.anchorTestClock(frame: 10, fraction: 0.5, running: false)
    c.shuttlePlayback(rate: -1); c.arm(); c.flush(); c.drainHardware()
    try require(c.testAutomation == .armed && c.fake.commands == [.source(inputID: 2, route: .init(), transition: .cut, frames: 0)], "Reverse ARM was rejected or emitted MIX/macro")
    c.disarm(); c.resume(); c.flush(); c.drainHardware()
    try require(c.testAutomation == .armed && c.fake.commands.count == 2 && c.fake.commands.last == .source(inputID: 2, route: .init(), transition: .cut, frames: 0), "Reverse Resume was rejected or emitted a macro")
}
test("armed reverse controls Program Preview extra ME and AUX simultaneously") {
    let routes: [SwitcherRoute] = [.init(), .init(kind: .preview), .init(index: 1), .init(kind: .preview, index: 1), .init(kind: .aux), .init(kind: .aux, index: 1)]
    var project = testShow
    project.settings.controlPermissions = .init(managedRoutes: routes, allowMacros: true)
    project.scenes[0].shots = routes.flatMap { route in
        [Shot(sourceID: 1, startFrame: 0, durationFrames: 10, route: route),
         Shot(sourceID: 2, startFrame: 10, durationFrames: 100, transition: route.kind == .program ? .mix : .cut, transitionFrames: 12, route: route, macroIndex: 4)]
    }
    let c = Conductor(project: project, startsTimer: false)
    c.anchorTestClock(frame: 20, running: false)
    c.shuttlePlayback(rate: -1); c.arm(); c.flush()
    try require(routes.allSatisfy { c.testSnapshot?.input(on: $0) == 2 } && c.testAutomation == .armed, "Reverse ARM failed to control every output lane")
    c.evaluatePlaybackFrame(9)
    try require(routes.allSatisfy { c.testSnapshot?.input(on: $0) == 1 } && c.testAutomation == .armed, "Reverse boundary missed a Program/Preview/ME/AUX lane")
    var logs: [String] = []; c.onLog = { logs.append($0) }
    for frame: Int64 in [8, 7, 6, 5, 4, 3, 2, 1] { c.evaluatePlaybackFrame(frame) }
    try require(logs.isEmpty, "Same reverse shot issued repeated commands or macros each frame")
}
test("reverse respects managed routes and keeps unmanaged mixer outputs fixed") {
    let owned: [SwitcherRoute] = [.init(), .init(kind: .preview, index: 1), .init(kind: .aux)]
    let unowned: [SwitcherRoute] = [.init(index: 1), .init(kind: .preview), .init(kind: .aux, index: 1)]
    var project = testShow
    project.settings.controlPermissions.managedRoutes = owned
    project.scenes[0].shots = (owned + unowned).flatMap { route in
        [Shot(sourceID: 1, startFrame: 0, durationFrames: 10, route: route), Shot(sourceID: 2, startFrame: 10, durationFrames: 100, route: route)]
    }
    let c = Conductor(project: project, startsTimer: false)
    c.anchorTestClock(frame: 20, running: false)
    c.shuttlePlayback(rate: -1); c.arm(); c.flush(); c.evaluatePlaybackFrame(9)
    try require(owned.allSatisfy { c.testSnapshot?.input(on: $0) == 1 } && unowned.allSatisfy { c.testSnapshot?.input(on: $0) == 0 } && c.testAutomation == .armed, "Reverse changed an unmanaged mixer route")
}
test("J K L never resumes manually paused automation or implicitly arms") {
    var project = testShow; project.settings.takeover = .pause
    let c = liveConductor(project: project)
    c.anchorTestClock(frame: 100, running: false)
    c.shuttlePlayback(rate: -1); c.flush(); c.drainHardware()
    try require(c.testAutomation == .disarmed && c.fake.commands.isEmpty, "J armed an unarmed show")
    c.arm(); c.flush(); c.drainHardware()
    c.manualSource(project.sources[1]); c.flush(); c.drainHardware()
    guard case .paused = c.testAutomation else { throw TestFailure("Manual takeover did not pause automation") }
    let commands = c.fake.commands
    c.pausePlayback(); c.shuttlePlayback(rate: 1); c.shuttlePlayback(rate: -2); c.flush(); c.advanceTestClock(seconds: 0.1); c.drainHardware()
    guard case .paused = c.testAutomation else { throw TestFailure("J/K/L resumed an operator pause") }
    try require(c.fake.commands == commands, "Direction changes overwrote the operator's manual source")
}
test("reverse at zero pauses the clock while leaving ARM active") {
    let c = Conductor(project: testShow, startsTimer: false)
    c.anchorTestClock(frame: 1, fraction: 0.25, running: false)
    c.shuttlePlayback(rate: -2); c.arm(); c.flush(); c.advanceTestClock(seconds: 0.1)
    let sample = c.publishedPosition()
    try require(sample.frame == 0 && sample.visualPosition == 0 && !sample.running && c.testAutomation == .armed && c.testSnapshot?.program[0] == 1, "Reverse zero disarmed or failed to chase the first shot")
}
test("K evaluates a boundary crossed since the latest clock tick") {
    var project = testShow
    project.settings.controlPermissions.allowMacros = true
    project.scenes[0].shots = [.init(sourceID: 1, startFrame: 0, durationFrames: 10), .init(sourceID: 2, startFrame: 10, durationFrames: 100, transition: .mix, transitionFrames: 12, macroIndex: 4)]
    for reverse in [false, true] {
        let c = liveConductor(project: project)
        c.anchorTestClock(frame: reverse ? 10 : 9, fraction: reverse ? 0.25 : 0.75, speed: reverse ? -1 : 1)
        c.arm(); c.flush(); c.drainHardware()
        c.advanceClockWithoutTick(seconds: 0.02)
        c.pausePlayback(); c.flush(); c.drainHardware()
        try require(!c.publishedPosition().running && c.testAutomation == .armed && c.testFrame == (reverse ? 9 : 10), "K did not freeze the latest boundary position")
        let expected: SwitcherCommand = reverse ? .source(inputID: 1, route: .init(), transition: .cut, frames: 0) : .source(inputID: 2, route: .init(), transition: .mix, frames: 12)
        try require(c.fake.commands.contains(expected), "Paused output did not match the active cue")
        try require(c.fake.commands.filter { $0 == .macro(index: 4) }.count == (reverse ? 0 : 1), "K boundary emitted the wrong macro behavior")
    }
}

test("timeline seek acknowledges the matching project and restores an exact frame phase") {
    var project = testShow; project.settings.seek = .chase
    let c = Conductor(project: project, startsTimer: false)
    c.anchorTestClock(frame: 100, fraction: 0.75, speed: -1.5, running: false)
    c.arm(); c.flush()
    let command = UUID()
    c.seek(50, projectID: project.id, commandID: command); c.flush()
    let sample = c.publishedPosition()
    try require(sample.frame == 50 && sample.visualPosition == 50 && c.anchoredTestPosition == 50, "Seek retained a stale fractional clock phase")
    try require(sample.transportCommandID == command && sample.projectID == project.id && sample.playbackSpeed == -1.5 && !sample.running, "Seek lost its identity, direction or paused state")
    try require(c.testAutomation == .armed, "Seek ignored the armed chase policy")
}
test("queued timeline seeks publish their individual command identities in order") {
    let c = Conductor(project: testShow, startsTimer: false)
    let gate = TestGate(), ids = [UUID(), UUID(), UUID()]
    var acknowledgements: [(Int64, UUID?)] = []
    c.onUpdate = { acknowledgements.append(($0.frame, $0.transportCommandID)) }
    c.blockClock(gate); try gate.waitUntilEntered()
    for (index, id) in ids.enumerated() { c.seek(Int64(121 + index), projectID: testShow.id, commandID: id) }
    gate.release.signal(); c.flush()
    try require(acknowledgements.map { $0.0 } == [121, 122, 123] && acknowledgements.map { $0.1 } == ids.map(Optional.some), "Queued seek acknowledgement order/identity changed")
    try require(c.publishedPosition().transportCommandID == ids.last && c.anchoredTestPosition == 123, "Latest seek identity/position was not retained for later clock samples")
}
test("a delayed seek belonging to another project leaves phase and acknowledgement unchanged") {
    let c = Conductor(project: testShow, startsTimer: false), accepted = UUID()
    c.seek(50, projectID: testShow.id, commandID: accepted); c.flush()
    var publications = 0; c.onUpdate = { _ in publications += 1 }
    c.seek(125, projectID: UUID(), commandID: UUID()); c.flush()
    try require(publications == 0 && c.anchoredTestPosition == 50 && c.publishedPosition().transportCommandID == accepted, "Foreign project seek changed the live clock")
}
test("legacy seeks keep default identity and clamp negative frames") {
    let c = Conductor(project: testShow, startsTimer: false)
    c.seek(50, commandID: UUID()); c.flush()
    c.seek(-10); c.flush()
    let sample = c.publishedPosition()
    try require(sample.frame == 0 && sample.visualPosition == 0 && sample.transportCommandID == nil, "Legacy seek default identity/clamp changed")
}

test("queued REC start stop start publishes each command identity and the latest state") {
    let c = Conductor(project: testShow, startsTimer: false), gate = TestGate(), ids = [UUID(), UUID(), UUID()]
    var acknowledgements: [(Bool, UUID?)] = []
    c.onUpdate = { acknowledgements.append(($0.recording, $0.recordingCommandID)) }
    c.blockClock(gate); try gate.waitUntilEntered()
    for (enabled, id) in zip([true, false, true], ids) { c.setRecording(enabled, projectID: testShow.id, commandID: id) }
    gate.release.signal(); c.flush()
    try require(acknowledgements.map { $0.0 } == [true, false, true] && acknowledgements.map { $0.1 } == ids.map(Optional.some), "REC command acknowledgements lost order, identity or state")
    try require(c.testIsRecording && c.publishedPosition().recordingCommandID == ids.last, "Clock samples did not retain the latest REC identity")
}
test("transport STOP acknowledges cancellation of a queued REC start") {
    let c = Conductor(project: testShow, startsTimer: false), gate = TestGate(), start = UUID(), stop = UUID()
    var acknowledgements: [(Bool, UUID?)] = []
    c.onUpdate = { acknowledgements.append(($0.recording, $0.recordingCommandID)) }
    c.blockClock(gate); try gate.waitUntilEntered()
    c.setRecording(true, projectID: testShow.id, commandID: start); c.stop(recordingCommandID: stop)
    gate.release.signal(); c.flush()
    try require(acknowledgements.map { $0.0 } == [true, false] && acknowledgements.map { $0.1 } == [start, stop], "STOP did not acknowledge the cancelled REC")
    let sample = c.publishedPosition()
    try require(!sample.recording && !sample.running && sample.recordingCommandID == stop && c.testAutomation == .disarmed, "A later clock sample revived recording after STOP")
}
test("REC start rejected by missing routes still returns an inactive acknowledgement") {
    var project = testShow; project.settings.rehearsalRoutes = []
    let c = Conductor(project: project, startsTimer: false), id = UUID()
    c.setRecording(true, projectID: project.id, commandID: id); c.flush()
    let sample = c.publishedPosition()
    try require(!sample.recording && sample.recordingCommandID == id, "Rejected REC could leave the UI waiting or display active")
}
test("a REC request from a replaced project cannot mutate or acknowledge the active show") {
    let c = Conductor(project: testShow, startsTimer: false), id = UUID()
    c.setRecording(true, projectID: testShow.id, commandID: id); c.flush()
    var replacement = testShow; replacement.id = UUID()
    c.update(replacement, sceneID: replacement.scenes.first?.id); c.flush()
    var publications = 0; c.onUpdate = { _ in publications += 1 }
    c.setRecording(true, projectID: testShow.id, commandID: UUID()); c.flush()
    try require(publications == 0 && !c.testIsRecording && c.testProject.id == replacement.id, "Foreign REC resumed recording on a replacement show")
}
test("cue REC completion after a selected-song change publishes inactive state") {
    var project = testShow; project.settings.autoScene = false
    let next = ShowScene(name: "Next song", startFrame: 500, durationFrames: 100); project.scenes.append(next)
    let c = Conductor(project: project, startsTimer: false), id = UUID()
    c.update(project, sceneID: project.scenes[0].id); c.flush()
    c.setRecording(true, projectID: project.id, commandID: id); c.flush()
    c.update(project, sceneID: next.id); c.flush()
    let sample = c.publishedPosition()
    try require(!sample.recording && sample.recordingCommandID == id, "Song change retained REC or discarded its settled acknowledgement")
}

test("first Follow click reuses a healthy Scarlett monitor and its current word") {
    let c = Conductor(project: testShow, startsTimer: false)
    c.startLTCMonitor(device: 4, channel: 1); c.flush(); c.injectLTC(900)
    c.startLTC(device: 4, channel: 1); c.flush()
    let sample = c.publishedPosition()
    try require(c.audioStarts == 1 && sample.ltcActive && sample.running && sample.frame >= 900,
                "Follow restarted a healthy input or waited for another click despite a recent LTC word")
}
test("Follow reopens an invalidated input despite stale monitor publication") {
    let c = Conductor(project: testShow, startsTimer: false)
    c.startLTCMonitor(device: 4, channel: 0); c.flush(); c.testAudio.stop()
    c.startLTC(device: 4, channel: 0); c.flush(); c.injectLTC(100)
    try require(c.audioStarts == 2 && c.publishedPosition().ltcActive, "Stale monitoring flag suppressed a required new input session")
}
test("same-UUID reopened document closes the old REC take with its old epoch") {
    let old = UUID(), fresh = UUID()
    let c = Conductor(project: testShow, startsTimer: false, documentSessionID: old)
    var epochs: [UUID?] = []; c.onSessionRecord = { epoch, _, _, _, _, _, _ in epochs.append(epoch) }
    c.setSimulation(true); c.flush(); c.setClockFrame(100, running: false)
    c.setRecording(true); c.flush(); c.setTestFrame(120)
    c.update(testShow, sceneID: testShow.scenes.first?.id, documentSessionID: fresh); c.flush()
    try require(!epochs.isEmpty && epochs.allSatisfy { $0 == old }, "Old take was assigned to the reopened document epoch")
    try require(c.publishedPosition().documentSessionID == fresh && !c.testIsRecording && !c.publishedPosition().running,
                "A reopened same-ID document retained REC/running state or the old display epoch")
}
test("legacy update leaves the current document epoch intact") {
    let epoch = UUID(), c = Conductor(project: testShow, startsTimer: false, documentSessionID: UUID())
    c.update(testShow, sceneID: testShow.scenes.first?.id, documentSessionID: epoch); c.flush()
    c.update(testShow, sceneID: testShow.scenes.first?.id); c.flush()
    try require(c.publishedPosition().documentSessionID == epoch, "A metadata update erased the document callback guard")
}
test("first audio sample uses host capture time instead of late callback time") {
    let epoch = UUID(), c = Conductor(project: testShow, startsTimer: false, documentSessionID: UUID())
    c.update(testShow, sceneID: testShow.scenes.first?.id, documentSessionID: epoch); c.flush()
    c.setSampleAnchorForRecordingTest()
    var anchor: AudioTimecodeAnchor?
    c.audioTimecodeAnchor(at: 99.96, projectID: testShow.id, documentSessionID: epoch) { anchor = $0 }; c.flush()
    try require(abs((anchor?.framePosition ?? 0) - 999.25) < 0.000_001 && anchor?.hostUptime == 99.96,
                "First sample lost its subframe phase or was pinned to a newer LTC word")
}
test("audio anchor request from a replaced same-UUID document is rejected") {
    let old = UUID(), fresh = UUID(), c = Conductor(project: testShow, startsTimer: false, documentSessionID: UUID())
    c.update(testShow, sceneID: testShow.scenes.first?.id, documentSessionID: old); c.flush()
    c.update(testShow, sceneID: testShow.scenes.first?.id, documentSessionID: fresh); c.flush()
    var responded = false, anchor: AudioTimecodeAnchor?
    c.audioTimecodeAnchor(at: 1, projectID: testShow.id, documentSessionID: old) { responded = true; anchor = $0 }; c.flush()
    try require(responded && anchor == nil, "Old audio was labelled using a reopened document's timecode")
}
test("seeking publishes an explicit timecode event without starting audio recording") {
    let c = Conductor(project: testShow, startsTimer: false); var events: [AudioTimecodeAnchor] = []
    c.onAudioClockEvent = { events.append($0) }; c.seek(1_234); c.flush()
    try require(events.count == 1 && events[0].framePosition == 1_234 && !c.testIsRecording,
                "Timeline jump was missing from the independent audio clock log or implicitly started cue REC")
}

test("queued raw LTC START then STOP cannot begin after stop completion") {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-raw-stop-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let url = root.appendingPathComponent("received.wav"), c = Conductor(project: testShow, startsTimer: false)
    c.startLTCMonitor(device: 4, channel: 0); c.flush()
    let gate = TestGate(); c.blockClock(gate); try gate.waitUntilEntered()
    let done = DispatchSemaphore(value: 0)
    c.startLTCRecording(url: url, projectID: testShow.id, documentSessionID: nil)
    c.stopLTCRecording { done.signal() }
    let prematureCompletion = done.wait(timeout: .now() + 0.02) == .success
    gate.release.signal(); c.flush()
    try require(!prematureCompletion && done.wait(timeout: .now() + 2) == .success, "STOP completed before an earlier queued START could be closed")
    c.testAudio.onRawAudio?([Float](repeating: 0.2, count: 512), 48_000, ProcessInfo.processInfo.systemUptime, c.testAudio.sessionGeneration)
    try require(!FileManager.default.fileExists(atPath: url.path), "Raw audio START resumed after STOP completion")
}
test("audio clock log records paused-to-L and paused-to-J with final running speed") {
    let c = Conductor(project: testShow, startsTimer: false); var events: [AudioTimecodeAnchor] = []
    c.onAudioClockEvent = { events.append($0) }; c.setClockFrame(100, running: false)
    c.shuttlePlayback(rate: 1); c.flush()
    try require(events.last?.playbackSpeed == 1, "First normal L start had no running clock event")
    c.pausePlayback(); c.flush()
    try require(events.last?.playbackSpeed == 0, "K pause retained a moving audio clock event")
    c.shuttlePlayback(rate: -1); c.flush()
    try require(events.last?.playbackSpeed == -1, "First reverse J start was logged before running became true")
}

test("first captured audio block preserves its earlier paused clock despite a later L start") {
    let c = Conductor(project: testShow, startsTimer: false)
    c.seek(100); c.flush()
    let captureTime = ProcessInfo.processInfo.systemUptime
    Thread.sleep(forTimeInterval: 0.005)
    c.shuttlePlayback(rate: 1); c.flush()
    var sample: AudioTimecodeAnchor?
    c.audioTimecodeAnchor(at: captureTime, projectID: testShow.id, documentSessionID: nil) { sample = $0 }; c.flush()
    try require(sample?.framePosition == 100 && sample?.playbackSpeed == 0, "A later play command changed timecode metadata for an already captured paused sample")
}

test("auto-scene publication preserves overlapping and out-of-song camera shots") {
    let program = Shot(sourceID: 1, startFrame: 100, durationFrames: 100)
    let aux = Shot(sourceID: 2, startFrame: 150, durationFrames: 100, route: .init(kind: .aux))
    var project = testShow; project.settings.autoScene = true
    project.scenes = [.init(name: "First", startFrame: 0, durationFrames: 10, shots: [program]),
                      .init(name: "Second", startFrame: 300, durationFrames: 10, shots: [aux])]
    let c = Conductor(project: project, startsTimer: false); c.setClockFrame(150, running: false)
    try require(c.publishedPosition().activeShotIDs == [program.id, aux.id], "Coverage filtering hid a shot outside its song or an overlapping route")
    c.setClockFrame(200, running: false)
    try require(c.publishedPosition().activeShotIDs == [aux.id], "Coverage filtering changed half-open shot boundaries")
}
test("coverage publication updates after moving deleting and adding songs and shots") {
    var project = testShow; project.settings.autoScene = true
    let first = Shot(sourceID: 1, startFrame: 100, durationFrames: 100)
    project.scenes = [.init(name: "First", startFrame: 0, durationFrames: 1_000, shots: [first])]
    let c = Conductor(project: project, startsTimer: false); c.setClockFrame(150, running: false)
    try require(c.publishedPosition().activeShotIDs == [first.id], "Initial coverage failed")
    project.scenes[0].shots[0].startFrame = 300; c.update(project, sceneID: nil); c.flush()
    try require(c.publishedPosition().activeShotIDs.isEmpty, "Moved shot left stale coverage")
    let added = Shot(sourceID: 2, startFrame: 125, durationFrames: 50)
    project.scenes.append(.init(name: "Added", startFrame: 0, durationFrames: 1_000, shots: [added])); c.update(project, sceneID: nil); c.flush()
    try require(c.publishedPosition().activeShotIDs == [added.id], "New song was absent from coverage")
    project.scenes.removeLast(); c.update(project, sceneID: nil); c.flush()
    try require(c.publishedPosition().activeShotIDs.isEmpty, "Deleted song remained active")
    project.scenes[0].shots[0].startFrame = 100; project.scenes[0].shots[0].enabled = false; c.update(project, sceneID: nil); c.flush()
    try require(c.publishedPosition().activeShotIDs.isEmpty, "Disabled shot retained active coverage")
}
test("manual song selection and timecode offset preserve exact active shot publication") {
    let first = Shot(sourceID: 1, startFrame: 100, durationFrames: 50)
    let second = Shot(sourceID: 2, startFrame: 100, durationFrames: 50)
    var project = testShow; project.settings.autoScene = false; project.settings.offsetFrames = 25
    project.scenes = [.init(name: "First", startFrame: 0, durationFrames: 1_000, shots: [first]),
                      .init(name: "Second", startFrame: 0, durationFrames: 1_000, shots: [second])]
    let c = Conductor(project: project, startsTimer: false); c.update(project, sceneID: project.scenes[0].id); c.flush(); c.setClockFrame(75, running: false)
    try require(c.publishedPosition().activeShotIDs == [first.id], "Selected-scene publication ignored the offset")
    c.update(project, sceneID: project.scenes[1].id); c.flush()
    try require(c.publishedPosition().activeShotIDs == [second.id], "Manual selected scene included another song's shot")
    project.settings.autoScene = true; c.update(project, sceneID: nil); c.flush()
    try require(c.publishedPosition().activeShotIDs == [first.id, second.id], "Switching to auto-scene failed to restore all active songs")
}
test("duplicate scene identifiers keep the first scene display behavior during coverage rebuild") {
    let first = Shot(sourceID: 1, startFrame: 100, durationFrames: 50)
    var original = ShowScene(name: "First", startFrame: 0, durationFrames: 1_000, shots: [first])
    var duplicate = original; duplicate.shots = [.init(sourceID: 2, startFrame: 800, durationFrames: 20)]
    var project = testShow; project.settings.autoScene = true; project.scenes = [original, duplicate]
    let c = Conductor(project: project, startsTimer: false); c.setClockFrame(100, running: false)
    try require(c.publishedPosition().activeShotIDs == [first.id], "Duplicate IDs hid the existing first-scene interval index")
    original.name = "Rename"; project.scenes[0] = original; project.scenes[1].shots[0].startFrame = 900; c.update(project, sceneID: nil); c.flush()
    try require(c.publishedPosition().activeShotIDs == [first.id], "A later duplicate scene overwrote the first scene's coverage")
}

test("routing notifications preserve rapid Program Preview and AUX changes at reception time") {
    var show = testShow; show.settings.rehearsalRoutes = [.init(), .init(kind: .preview), .init(kind: .aux)]
    let c = liveConductor(project: show)
    c.observed(frame: 100, program: [1], preview: [2], aux: [3]); c.setRecording(true); c.flush()
    var takes: [(SwitcherRoute, UInt64, Int64, Int64)] = []
    c.onRecord = { _, _, route, input, start, duration in takes.append((route, input, start, duration)) }
    let start = ProcessInfo.processInfo.systemUptime - 1
    c.acceptSDKEvents([
        .init(route: .init(), inputID: 2, uptime: start + 0.21),
        .init(route: .init(), inputID: 1, uptime: start + 0.25),
        .init(route: .init(kind: .preview), inputID: 1, uptime: start + 0.29),
        .init(route: .init(kind: .aux), inputID: 2, uptime: start + 0.33)
    ], anchorFrame: 100, anchorTime: start, recordingStart: start)
    c.setTestFrame(125); c.setRecording(false); c.flush()
    try require(takes.contains { $0.0 == .init() && $0.1 == 2 && $0.2 == 105 && $0.3 == 1 }, "A rapid return cut disappeared between polling snapshots")
    try require(takes.contains { $0.0 == .init(kind: .preview) && $0.1 == 1 && $0.2 == 107 }, "Preview notification used processing time")
    try require(takes.contains { $0.0 == .init(kind: .aux) && $0.1 == 2 && $0.2 == 108 }, "AUX notification used processing time")
}
test("a stale polling result cannot overwrite a newer routing notification") {
    let c = liveConductor(); let previous = c.testSnapshot!
    let start = ProcessInfo.processInfo.systemUptime - 1
    c.acceptSDKEvents([.init(route: .init(), inputID: 2, uptime: start + 0.5)], anchorFrame: 100, anchorTime: start)
    c.acceptStalePoll(previous, at: start)
    try require(c.testSnapshot?.program == [2], "An earlier in-flight poll rolled back the callback state")
}
test("SDK command diagnostics connect enqueue send and observed stages without project secrets") {
    let c = liveConductor(); c.manualSource(testShow.sources[1]); c.drainHardware(); c.requestPoll(); c.drainHardware()
    let report = c.traceReport
    let sent = report.events.first { $0.stage == .sent }
    try require(sent != nil && report.events.contains { $0.stage == .enqueued && $0.commandID == sent?.commandID }, "Missing command enqueue/send timing")
    try require(report.events.contains { $0.stage == .observed && $0.commandID == sent?.commandID }, "Missing observed command confirmation")
    try require(report.events.allSatisfy { $0.detail?.contains("192.") != true }, "Trace exposed a switcher address")
}
test("accelerated two-hour concert preserves all three bus intervals with bounded diagnostics") {
    var show = testShow; show.settings.rehearsalRoutes = [.init(), .init(kind: .preview), .init(kind: .aux)]
    let c = liveConductor(project: show)
    c.observed(frame: 0, program: [1], preview: [1], aux: [1]); c.setRecording(true); c.flush()
    var durations: [SwitcherRoute: Int64] = [:]; var count = 0
    c.onRecord = { _, _, route, _, _, duration in durations[route, default: 0] += duration; count += 1 }
    c.acceleratedConcertRecording(seconds: 7_200)
    try require(durations.values.allSatisfy { $0 == 180_000 } && durations.count == 3, "A bus lost concert time during accelerated replay")
    try require(count == 21_600, "Rapid changes were duplicated or omitted in long-session recording")
    try require(c.traceReport.events.count <= 8_192, "Diagnostics grew beyond their ring capacity")
}
test("a delayed pre-segment notification refines the seeded source without backdating the take") {
    let c = liveConductor(); c.setClockFrame(500, running: false); c.setRecording(true); c.flush()
    var takes: [(UInt64, Int64, Int64)] = []
    c.onRecord = { _, _, _, input, start, duration in takes.append((input, start, duration)) }
    let old = ProcessInfo.processInfo.systemUptime - 1
    c.acceptSDKEvents([.init(route: .init(), inputID: 2, uptime: old)], anchorFrame: 100, anchorTime: old)
    c.setTestFrame(550); c.setRecording(false); c.flush()
    try require(takes.count == 1 && takes[0].0 == 2 && takes[0].1 == 500 && takes[0].2 == 50, "A delayed callback backdated the new clock segment or retained its stale seed source")
}
test("an already-target routing observation cannot confirm a command still blocked in the SDK queue") {
    let c = liveConductor(); let gate = TestGate(); c.blockHardware(gate); try gate.waitUntilEntered()
    c.manualSource(testShow.sources[0]); c.flush()
    c.observed(frame: 0, program: [1])
    let queued = c.traceReport.events.last { $0.stage == .enqueued }!
    try require(!c.traceReport.events.contains { $0.stage == .observed && $0.commandID == queued.commandID }, "A queued command was confirmed before SDK dispatch")
    gate.release.signal(); c.drainHardware(); c.requestPoll(); c.drainHardware()
    let sent = c.traceReport.events.first { $0.stage == .sent && $0.commandID == queued.commandID }!
    let observed = c.traceReport.events.first { $0.stage == .observed && $0.commandID == queued.commandID }
    try require(observed != nil && observed!.uptime >= sent.uptime, "A post-dispatch same-camera state was not confirmed with ordered timestamps")
}
test("an in-flight poll captured before dispatch cannot confirm a newer same-camera command") {
    let c = liveConductor(); let sdk = TestGate(); c.fake.snapshotGate = sdk
    c.requestPoll(); try sdk.waitUntilEntered()
    c.manualSource(testShow.sources[0]); c.flush()
    let clock = TestGate(); c.blockClock(clock); try clock.waitUntilEntered()
    sdk.release.signal(); c.drainSDKOnly(); clock.release.signal(); c.flush()
    let queued = c.traceReport.events.last { $0.stage == .enqueued }!
    try require(c.traceReport.events.contains { $0.stage == .sent && $0.commandID == queued.commandID }, "The queued SDK command did not dispatch")
    try require(!c.traceReport.events.contains { $0.stage == .observed && $0.commandID == queued.commandID }, "A pre-dispatch poll was mistaken for a command acknowledgement")
    c.requestPoll(); c.drainHardware()
    try require(c.traceReport.events.contains { $0.stage == .observed && $0.commandID == queued.commandID }, "The later post-dispatch poll failed to confirm the command")
}
test("a routing callback arriving during SDK execution sees the synchronous dispatch marker") {
    let c = liveConductor()
    c.fake.duringExecute = { command in
        if case let .source(input, route, _, _) = command {
            let timestamp = ProcessInfo.processInfo.systemUptime
            c.acceptSDKEvents([.init(route: route, inputID: input, uptime: timestamp)], anchorFrame: 0, anchorTime: timestamp)
        }
    }
    c.manualSource(testShow.sources[1]); c.drainHardware()
    let report = c.traceReport
    let sent = report.events.last { $0.stage == .sent }!
    let observed = report.events.first { $0.stage == .observed && $0.commandID == sent.commandID }
    try require(observed != nil && observed!.uptime >= sent.uptime, "A valid immediate SDK callback arrived before an asynchronously posted dispatch marker")
    c.fake.duringExecute = nil
}
print("Conductor regressions: \(passed) passed, \(failures.count) failed")
if !failures.isEmpty { exit(1) }
