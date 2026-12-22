// Compiled alongside the actual AppStore.swift and core files. All hardware,
// Conductor, and network adapters below are inert, so tests exercise real
// @Published state and recording edits without launching the GUI application.
import Foundation
import SwiftUI
import Combine
import AppKit
import AVFoundation
import Darwin

final class Conductor {
    var onUpdate: ((ConductorUpdate) -> Void)?
    var onLog: ((String) -> Void)?
    var onRecord: ((UUID, UUID?, SwitcherRoute, UInt64, Int64, Int64) -> Void)?
    var onSessionRecord: ((UUID?, UUID, UUID?, SwitcherRoute, UInt64, Int64, Int64) -> Void)?
    var onSessionSourceRecord: ((UUID?, UUID, UUID?, SwitcherRoute, UInt64, ATEMInput?, Int64, Int64) -> Void)?
    var onLevel: ((Float) -> Void)?
    var onLTCRecordingStatus: ((PCMRecordingStatus) -> Void)?
    var onAudioClockEvent: ((AudioTimecodeAnchor) -> Void)?
    func startLTCRecording(url: URL, projectID: UUID, documentSessionID: UUID?, commandID: UUID? = nil) {}
    func stopLTCRecording(completion: (() -> Void)? = nil) { completion?() }
    func audioTimecodeAnchor(at timestamp: Double, projectID: UUID, documentSessionID: UUID?, completion: @escaping (AudioTimecodeAnchor?) -> Void) { completion(nil) }
    private(set) var updates = 0
    init(project: ShowProject, documentSessionID: UUID? = nil) {}
    func update(_ project: ShowProject, sceneID: UUID?, documentSessionID: UUID? = nil) { updates += 1 }
    func setSimulation(_ enabled: Bool) {}
    func play() {}
    private(set) var stopRecordingCommands: [UUID?] = []
    func stop(recordingCommandID: UUID? = nil) { stopRecordingCommands.append(recordingCommandID) }
    private(set) var speedRequests: [Double] = []
    private(set) var nudges: [(Double, UUID, UUID?)] = []
    private(set) var endedNudges: [UUID] = []
    func setPlaybackSpeed(_ value: Double) { speedRequests.append(value) }
    private(set) var shuttleRequests: [(Double, UUID?, UUID?)] = []
    private(set) var pauseRequests: [(UUID?, UUID?)] = []
    func shuttlePlayback(rate: Double, projectID: UUID? = nil, commandID: UUID? = nil) { shuttleRequests.append((rate, projectID, commandID)) }
    func pausePlayback(projectID: UUID? = nil, commandID: UUID? = nil) { pauseRequests.append((projectID, commandID)) }
    func beginTemporaryPlaybackSpeed(_ value: Double, token: UUID, projectID: UUID? = nil) { nudges.append((value, token, projectID)) }
    func endTemporaryPlaybackSpeed(token: UUID) { endedNudges.append(token) }
    private(set) var seekRequests: [Int64] = []
    private(set) var seekCommandRequests: [(Int64, UUID?, UUID?)] = []
    func seek(_ frame: Int64, projectID: UUID? = nil, commandID: UUID? = nil) {
        seekRequests.append(frame); seekCommandRequests.append((frame, projectID, commandID))
    }
    func arm() {}
    private(set) var disarmRequests = 0
    func disarm() { disarmRequests += 1 }
    func resume() {}
    func keepInternalClock() {}
    private(set) var manualRoutes: [SwitcherRoute] = []
    func manualSource(_ source: CameraSource, route: SwitcherRoute = .init()) { manualRoutes.append(route) }
    func macro(_ index: Int) {}
    private(set) var choices: [(UUID, Int, UUID)] = []
    func chooseCamera(requestID: UUID, sourceID: Int, projectID: UUID) { choices.append((requestID, sourceID, projectID)) }
    private(set) var recordingRequests: [(Bool, UUID?, UUID?)] = []
    func setRecording(_ enabled: Bool, projectID: UUID? = nil, commandID: UUID? = nil) { recordingRequests.append((enabled, projectID, commandID)) }
    func connect(_ address: String) {}
    func disconnect() {}
    func refreshSnapshot() {}
    func exportPerformanceDiagnostics(to: URL, completion: @escaping (Result<Void, Error>) -> Void) { completion(.success(())) }
    private(set) var ltcStarts: [(UInt32, Int)] = []
    private(set) var ltcMonitorStarts: [(UInt32, Int)] = []
    func startLTC(device: UInt32, channel: Int) { ltcStarts.append((device, channel)) }
    private(set) var ltcStops = 0
    func stopLTC() { ltcStops += 1 }
    func startLTCMonitor(device: UInt32, channel: Int) { ltcMonitorStarts.append((device, channel)) }
    func stopLTCMonitor() {}
}

struct AudioInputDevice: Identifiable {
    var id: UInt32
    var name: String
    var channels: Int
    var uid: String = ""
}
struct AudioOutputDevice: Identifiable, Equatable, Sendable { var id: String; var name: String }
enum AudioOutputDevices { static func devices() throws -> [AudioOutputDevice] { [] } }
enum LTCAudioReceiver {
    static func devices() throws -> [AudioInputDevice] { [] }
}
struct CaptureDevice: Identifiable, Sendable {
    var id: Int
    var name: String
}
enum CaptureConnection: Sendable { case sdi, hdmi }
final class DeckLinkCapture: @unchecked Sendable {
    func devices() throws -> [CaptureDevice] { [] }
    func stop() {}
    func start(deviceIndex: Int, connection: CaptureConnection, initialMode: UInt32,
               onFrame: @escaping (CGImage) -> Void, onError: @escaping (String) -> Void) throws {}
}
enum CaptureBackend: Sendable { case deckLink, avFoundation }
struct CaptureAudioDevice: Identifiable { var id: String; var name: String }
struct CaptureSourceDevice: Identifiable, Sendable { var id: String; var name: String; var backend: CaptureBackend }
final class CaptureStopGate: @unchecked Sendable {
    private let lock = NSLock()
    private let semaphore = DispatchSemaphore(value: 0)
    private var entered = false
    var hasEntered: Bool { lock.withLock { entered } }
    func pause() { lock.withLock { entered = true }; _ = semaphore.wait(timeout: .now() + 5) }
    func release() { semaphore.signal() }
}
final class UnifiedCaptureController: @unchecked Sendable {
    private let recordingLock = NSLock()
    private var recordingCalls: [(URL, CaptureRecordingOptions)] = []
    private var recordingCallbacks: [((CaptureRecordingStatus) -> Void, (String) -> Void)] = []
    private var nextStopGate: CaptureStopGate?
    private var stopped = 0
    var recordedLaunches: [(URL, CaptureRecordingOptions)] { recordingLock.withLock { recordingCalls } }
    var stopCount: Int { recordingLock.withLock { stopped } }
    func pauseNextStop() -> CaptureStopGate {
        let gate = CaptureStopGate(); recordingLock.withLock { nextStopGate = gate }; return gate
    }
    func devices() -> [CaptureSourceDevice] { [] }
    func audioDevices() -> [CaptureAudioDevice] { [] }
    var recordingStatus = CaptureRecordingStatus()
    func startRecording(to url: URL, options: CaptureRecordingOptions = .init(), onStatus: @escaping(CaptureRecordingStatus)->Void, onError: @escaping(String)->Void) throws {
        recordingLock.withLock { recordingCalls.append((url, options)); recordingCallbacks.append((onStatus, onError)) }
    }
    func emitRecordingStatus(_ status: CaptureRecordingStatus, request: Int = 0) { recordingLock.withLock { recordingCallbacks[request].0 }(status) }
    func emitRecordingError(_ message: String, request: Int = 0) { recordingLock.withLock { recordingCallbacks[request].1 }(message) }
    func stopRecording() async throws -> URL { URL(fileURLWithPath: "/private/tmp/fake.mov") }
    func finishRecording(_ completion: @escaping(Result<URL,Error>)->Void) { completion(.success(URL(fileURLWithPath: "/private/tmp/fake.mov"))) }
    func stop() {
        let gate = recordingLock.withLock { let result = nextStopGate; nextStopGate = nil; return result }
        gate?.pause(); recordingLock.withLock { stopped += 1 }
    }
    func start(sourceID: String, connection: CaptureConnection, initialMode: UInt32, audioDeviceID: String? = nil, resolution: CaptureVideoResolution = .hd720, onFrame: @escaping(CGImage)->Void, onError: @escaping(String)->Void) async throws {}
}
final class RemoteServer {
    private let stateLock = NSLock()
    private var stateData: Data?
    private var stateWasOnMain = false
    var lastState: Data? { stateLock.withLock { stateData } }
    var updatedOnMain: Bool { stateLock.withLock { stateWasOnMain } }
    var onCommand: ((RemoteCommand, @escaping(RemoteCommandResult)->Void)->Void)?
    var onReady: (() -> Void)?
    var onControl: ((String, Int?) -> Void)?
    var onError: ((String) -> Void)?
    func start(port: UInt16, token: String, access: NetworkAccessConfiguration = .init()) throws {}
    func updateAccess(_ access: NetworkAccessConfiguration) {}
    func stop() {}
    func updateState(_ data: Data) { stateLock.withLock { stateData = data; stateWasOnMain = Thread.isMainThread } }
    static func localIPv4() -> String { "127.0.0.1" }
}
final class OSCReceiver {
    var onReady: (() -> Void)?
    var onControl: ((String, Int?) -> Void)?
    var onError: ((String) -> Void)?
    func start(port: UInt16, token: String, access: NetworkAccessConfiguration = .init()) throws {}
    func updateAccess(_ access: NetworkAccessConfiguration) {}
    func stop() {}
}
final class MIDIController {
    var onControl: ((String, Int?) -> Void)?
    func start() throws {}
    func stop() {}
}

private struct AppStoreTestFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
private func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw AppStoreTestFailure(message) }
}

@MainActor private extension AppStore {
    func apply(_ reading: ConductorUpdate) { receive(reading) }
    func recorded(projectID: UUID, sceneID: UUID?, route: SwitcherRoute = .init(), input: UInt64, start: Int64, duration: Int64, inputDescriptor: ATEMInput? = nil) {
        recordShot(projectID: projectID, sceneID: sceneID, route: route, input: input, start: start, duration: duration, inputDescriptor: inputDescriptor)
    }
    var reading: ConductorUpdate {
        .init(frame: frame, state: automationState, clock: clockState, snapshot: snapshot, message: nil,
              activeShotIDs: activeShotIDs, ltcActive: ltcActive, running: playing, recording: recording, transportCommandID: conductor.seekCommandRequests.last?.2)
    }
    var fake: Conductor { conductor }
    var fakeCapture: UnifiedCaptureController { capture }
    func drainCaptureControlForTest() async {
        await withCheckedContinuation { continuation in
            captureQueue.async { DispatchQueue.main.async { continuation.resume() } }
        }
    }
    var fakeRemote: RemoteServer? { remote }
    func publishRemoteTest() { publishRemote() }
    var queuedMediaSeek: Double? { pendingMediaSeek }
    var mediaSeekInFlight: Bool { mediaSeekPending }
    var testRecoveryURL: URL { recoveryURL }
    var testRecoverableURL: URL { recoverableURL }
    var audioConfigurationForTest: ProjectApplicationConfiguration { currentProjectConfiguration() }
}

@MainActor private func recordingStore() -> AppStore {
    let store = AppStore(initialProject: .demo())
    store.project = .init(
        name: "Recording regression", sources: [.init(id: 1, inputID: 1, name: "CAM 1"), .init(id: 2, inputID: 2, name: "CAM 2")],
        scenes: [.init(name: "Song", startFrame: 100, durationFrames: 100, shots: [
            .init(sourceID: 1, startFrame: 100, durationFrames: 100, notes: "Original Program"),
            .init(sourceID: 1, startFrame: 100, durationFrames: 100, route: .init(kind: .aux), notes: "Independent AUX")])])
    store.sceneID = store.project.scenes[0].id
    store.frame = 120
    return store
}

@main private struct AppStoreRegressions {
    @MainActor static func main() async {
        setbuf(stdout, nil)
        guard let testBundleID = Bundle.main.bundleIdentifier, testBundleID.hasPrefix("pl.kosa.KosaEdit.tests.AppStore.") else {
            print("FAIL: Test binary is missing its isolated bundle identifier"); exit(1)
        }
        let recoveryFile = FileManager.default.temporaryDirectory.appendingPathComponent("\(testBundleID)-recovery.kosaedit")
        defer { try? FileManager.default.removeItem(at: recoveryFile) }
        var passed = 0
        var failures = 0
        func test(_ name: String, _ body: @MainActor () throws -> Void) {
            do { try body(); passed += 1; print("PASS \(name)") }
            catch { failures += 1; print("FAIL \(name): \(error)") }
        }
        func testAsync(_ name: String, _ body: @MainActor () async throws -> Void) async {
            do { try await body(); passed += 1; print("PASS \(name)") }
            catch { failures += 1; print("FAIL \(name): \(error)") }
        }

        await runProjectUpgradeStoreRegression(test: test, testAsync: testAsync)

        test("workspace changes mark configuration for project save without reconfiguring show control") {
            let store = recordingStore()
            let original = store.project
            let updates = store.fake.updates
            var changes = 0
            let subscription = store.objectWillChange.sink { changes += 1 }
            store.workspace.setDockSizes([.left: 220, .right: 400])
            store.workspace.setCollapsed(.inspector, true)
            store.workspace.setLocation(.eventLog, to: .bottom)
            store.workspace.applyBuiltin(.compact)
            withExtendedLifetime(subscription) {}
            try require(store.project == original && store.dirty, "Layout editing changed timeline data or failed to mark configuration for save")
            try require(store.fake.updates == updates, "Layout editing reconfigured the show conductor")
            try require(changes <= 1, "Layout edits repeatedly invalidated the workspace instead of one dirty-state update")
        }
        test("equal stopped-clock readings do not publish view changes") {
            let store = AppStore(initialProject: .demo())
            let unchanged = store.reading
            var changes = 0
            let subscription = store.objectWillChange.sink { changes += 1 }
            for _ in 0..<60 { store.apply(unchanged) }
            withExtendedLifetime(subscription) {}
            try require(changes == 0, "Repeated equal readings published \(changes) changes")
        }

        test("a changed frame publishes only to the isolated clock") {
            let store = AppStore(initialProject: .demo())
            var reading = store.reading; reading.frame += 1
            var changes = 0; var clockChanges = 0
            let subscription = store.objectWillChange.sink { changes += 1 }
            let clockSubscription = store.playback.objectWillChange.sink { clockChanges += 1 }
            store.apply(reading)
            try require(store.frame == reading.frame, "The new frame did not reach the store")
            try require(changes == 0 && clockChanges == 1, "Clock changed workspace \(changes) times and clock \(clockChanges) times")
            store.apply(reading)
            withExtendedLifetime((subscription, clockSubscription)) {}
            try require(changes == 0 && clockChanges == 1, "Repeating the new frame republished unchanged state")
        }

        test("two thousand running clock samples never invalidate the editor") {
            let store = AppStore(initialProject: .demo()); var reading = store.reading
            reading.running = true; store.apply(reading)
            var workspaceChanges = 0; var clockChanges = 0
            let a = store.objectWillChange.sink { workspaceChanges += 1 }
            let b = store.playback.objectWillChange.sink { clockChanges += 1 }
            for i in 1...2000 { reading.frame = 90_000 + Int64(i); reading.sampledAt += 1 / 25.0; store.apply(reading) }
            try require(workspaceChanges == 0 && clockChanges == 2000, "Clock invalidated editor \(workspaceChanges) times")
            withExtendedLifetime((a, b)) {}
        }

        test("monitor-only LTC frames update their cell without workspace invalidations") {
            let store = AppStore(initialProject: .demo()); var reading = store.reading
            reading.ltcMonitoring = true; reading.ltcSignalPresent = true; store.apply(reading)
            var changes = 0; let a = store.objectWillChange.sink { changes += 1 }
            for i in 1...100 { reading.receivedLTCFrame = Int64(i); store.apply(reading) }
            try require(changes == 0 && store.receivedLTCFrame == 100 && !store.playing, "Raw LTC invalidated workspace or moved show clock")
            withExtendedLifetime(a) {}
        }

        test("queued samples from the previous frame rate cannot reinterpret the new clock") {
            let store = AppStore(initialProject: .demo()); var reading = store.reading; reading.frameRate = .fps25
            store.project.frameRate = .fps30; reading.frame += 123; store.apply(reading)
            try require(store.frame != reading.frame && store.playback.sample.rate == .fps30, "An old rate sample reached the new display")
        }

        test("seeking across an empty gap refreshes the isolated next-cue summary") {
            let store = recordingStore()
            store.project.scenes[0].shots = [Shot(sourceID: 1, startFrame: 140, durationFrames: 10)]
            var reading = store.reading; reading.frame = 120; reading.activeShotIDs = []; store.apply(reading)
            try require(store.cueSummary.next?.startFrame == 140, "Upcoming take was missing")
            var editorChanges = 0, summaryChanges = 0
            let a = store.objectWillChange.sink { editorChanges += 1 }
            let b = store.cueSummary.objectWillChange.sink { summaryChanges += 1 }
            reading.frame = 170; store.apply(reading)
            try require(store.cueSummary.next == nil && editorChanges == 0 && summaryChanges == 1, "Seek left the next summary stale or invalidated the editor")
            withExtendedLifetime((a, b)) {}
        }

        test("equal hardware snapshots are compared by value") {
            let store = AppStore(initialProject: .demo())
            var reading = store.reading
            reading.snapshot = .init(model: "ATEM test", inputs: [], program: [1], preview: [2], aux: [3])
            reading.activeShotIDs = [UUID()]
            store.apply(reading)
            var changes = 0
            let subscription = store.objectWillChange.sink { changes += 1 }
            for _ in 0..<20 {
                reading.snapshot = .init(model: "ATEM test", inputs: [], program: [1], preview: [2], aux: [3])
                store.apply(reading)
            }
            withExtendedLifetime(subscription) {}
            try require(changes == 0, "Equivalent snapshots published \(changes) changes")
        }

        test("direct project mutation supports undo and redo") {
            let store = recordingStore()
            let original = store.project
            store.mutate { $0.name = "Edited show name" }
            let edited = store.project
            try require(edited != original, "Mutation did not change the project")
            store.undo()
            try require(store.project == original, "Undo did not restore the original project")
            store.redo()
            try require(store.project == edited, "Redo did not restore the edited project")
            try require(store.dirty && store.fake.updates == 3, "Undo/redo did not synchronize edits with the conductor")
            store.flushRecovery()
            let recovered = try ProjectIO.load(from: store.testRecoveryURL)
            try require(recovered == edited, "Redo did not update recovery data")
        }

        test("undoing a new song restores a valid timeline selection") {
            let store = recordingStore(); let firstID = store.sceneID
            store.addScene()
            try require(store.sceneID != firstID && store.project.scenes.count == 2, "New song was not selected")
            store.undo()
            try require(store.sceneID == firstID && store.scene != nil && !store.shots.isEmpty, "Undo left the timeline on a deleted song")
            store.redo()
            try require(store.scene != nil && store.project.scenes.count == 2, "Redo lost timeline selection")
        }

        test("history restoration clears unavailable source and shot selections") {
            let store = recordingStore()
            store.mutate { $0.sources.append(.init(id: 3, inputID: 3, name: "New camera")) }
            store.selectedSourceID = 3; store.undo()
            try require(store.selectedSource != nil && store.selectedSourceID != 3, "Undo left a removed camera selected")
            store.addShot(.init(sourceID: 2, startFrame: 170, durationFrames: 10, route: .init(kind: .preview)))
            try require(store.selectedShot != nil, "New shot was not selected")
            store.undo()
            try require(store.selectedShotID == nil && store.selectedShot == nil, "Undo left a removed shot selected")
        }

        test("shot title binding mutation supports undo and redo") {
            let store = recordingStore()
            let original = store.project
            let shotID = store.shots.first { $0.route == .init() }!.id
            store.selectedShotID = shotID
            var editedShot = store.selectedShot!
            editedShot.title = "QA title edit"
            store.updateShot(editedShot)
            try require(store.selectedShot?.title == "QA title edit", "Title edit did not reach the selected shot")
            store.undo()
            try require(store.project == original && store.selectedShot?.title != "QA title edit", "Undo failed to restore the selected shot title")
            store.redo()
            try require(store.selectedShot?.title == "QA title edit", "Redo failed to restore the selected shot title")
        }

        test("repeated same-value title commit does not consume meaningful undo") {
            let store = recordingStore()
            let original = store.project
            let shotID = store.shots.first { $0.route == .init() }!.id
            store.selectedShotID = shotID
            var editedShot = store.selectedShot!
            editedShot.title = "QA title edit"
            store.updateShot(editedShot)
            store.updateShot(editedShot) // A text binding may commit its unchanged value again.
            store.undo()
            try require(store.project == original, "An unchanged binding commit consumed Undo without restoring the edited title")
        }

        test("new edit after undo clears redo history") {
            let store = recordingStore()
            store.mutate { $0.name = "A" }
            store.mutate { $0.name = "B" }
            store.undo()
            try require(store.project.name == "A", "Undo did not restore the previous edit")
            store.mutate { $0.name = "C" }
            let latest = store.project
            store.redo()
            try require(store.project == latest, "Redo replayed an abandoned history branch")
        }

        await testAsync("LTC level epsilon filters tiny changes but keeps real changes") {
            let store = AppStore(initialProject: .demo()); store.level = 0.5
            var changes = 0; var workspaceChanges = 0
            let workspaceSubscription = store.objectWillChange.sink { workspaceChanges += 1 }
            let subscription = store.audioMeter.objectWillChange.sink { changes += 1 }
            store.fake.onLevel?(0.501)
            try await Task.sleep(nanoseconds: 50_000_000)
            try require(changes == 0 && store.level == 0.5, "Tiny level noise republished the store")
            store.fake.onLevel?(0.51)
            try await Task.sleep(nanoseconds: 50_000_000)
            try require(changes == 1 && store.level == 0.51, "A real audio-level change was dropped")
            store.fake.onLevel?(0.51)
            try await Task.sleep(nanoseconds: 50_000_000)
            withExtendedLifetime((subscription, workspaceSubscription)) {}
            try require(workspaceChanges == 0, "Audio metering invalidated the whole workspace")
            try require(changes == 1, "An equal audio level republished the store")
        }

        await testAsync("backlogged clock display delivers latest state once") {
            let store = AppStore(initialProject: .demo()); let original = store.reading
            var changes = 0; var clockChanges = 0
            let subscription = store.objectWillChange.sink { changes += 1 }
            let clockSubscription = store.playback.objectWillChange.sink { clockChanges += 1 }
            for i in 1...2000 { var update = original; update.frame += Int64(i); store.fake.onUpdate?(update) }
            await drainMainQueue()
            try require(store.frame == original.frame + 2000 && changes == 0 && clockChanges == 1, "UI replayed obsolete readings: \(changes) workspace / \(clockChanges) clock changes")
            withExtendedLifetime(clockSubscription) {}
            withExtendedLifetime(subscription) {}
        }

        await testAsync("recording callbacks are preserved while display updates coalesce") {
            let store = recordingStore(); let projectID = store.project.id, sceneID = store.sceneID
            store.fake.onSessionRecord?(store.documentSessionID, projectID, sceneID, .init(), 2, 120, 10)
            store.fake.onSessionRecord?(store.documentSessionID, projectID, sceneID, .init(), 2, 140, 10)
            await drainMainQueue()
            try require(store.shots.filter { $0.notes == "Recorded manual switch" }.count == 2, "A recording event was lost")
            try require(store.fake.updates == 2, "Recording edits were not both synchronized")
        }

        test("capture frames update only the preview observer") {
            let store = AppStore(initialProject: .demo()); var workspaceChanges = 0, previewChanges = 0
            let a = store.objectWillChange.sink { workspaceChanges += 1 }
            let b = store.capturePreview.objectWillChange.sink { previewChanges += 1 }
            let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            store.captureImage = context.makeImage()!
            try require(workspaceChanges == 0 && previewChanges == 1, "Capture republished the workspace")
            withExtendedLifetime((a, b)) {}
        }

        test("display update from replaced project cannot overwrite current clock") {
            let store = AppStore(initialProject: .demo()); let original = store.reading
            var stale = original; stale.projectID = UUID(); stale.frame += 1000; stale.activeShotIDs = [UUID()]
            var changes = 0
            let subscription = store.objectWillChange.sink { changes += 1 }
            store.apply(stale)
            try require(store.frame == original.frame && store.activeShotIDs == original.activeShotIDs && changes == 0, "Stale project display replaced current state")
            withExtendedLifetime(subscription) {}
        }

        test("poll timestamps do not republish unchanged switcher state") {
            let store = AppStore(initialProject: .demo()); var update = store.reading; var changes = 0
            let subscription = store.objectWillChange.sink { changes += 1 }
            for i in 0..<100 { update.lastSuccessfulPollAt = Date(timeIntervalSince1970: Double(i)); store.apply(update) }
            try require(changes == 0 && store.switcherLastUpdated == update.lastSuccessfulPollAt, "Polling republished unchanged state")
            withExtendedLifetime(subscription) {}
        }

        test("project caches invalidate on nested edits and scene selection") {
            let store = recordingStore(); _ = store.validation; _ = store.shots; _ = store.source(1)
            let revision = store.projectRevision
            store.project.sources[0].name = "Renamed camera"
            try require(store.projectRevision > revision && store.source(1)?.name == "Renamed camera", "Source cache is stale")
            store.selectedShotID = store.shots[0].id
            store.project.scenes[0].shots[0].title = "Changed title"
            try require(store.selectedShot?.title == "Changed title", "Shot cache is stale")
            store.project.scenes[0].shots[0].sourceID = 999
            try require(store.validation.contains { $0.message.contains("unmapped source") }, "Validation cache is stale")
            store.project.scenes.append(.init(name: "Next", startFrame: 200, durationFrames: 100,
                                             shots: [.init(sourceID: 2, startFrame: 220, durationFrames: 10)]))
            store.sceneID = store.project.scenes[1].id; store.frame = 210
            try require(store.shots.count == 1 && store.nextShot?.startFrame == 220 && store.selectedShot == nil, "Scene cache mixed projects")
        }

        test("recorded block is selected and punch-in keeps routes valid") {
            let store = recordingStore()
            let aux = store.shots.first { $0.route.kind == .aux }!
            store.recorded(projectID: store.project.id, sceneID: store.sceneID, input: 2, start: 120, duration: 20)
            guard let selected = store.selectedShot else { throw AppStoreTestFailure("Recorded clip ID does not select an existing shot") }
            try require(selected.sourceID == 2 && selected.startFrame == 120 && selected.durationFrames == 20, "Inspector selected the wrong recorded clip")
            let program = store.shots.filter { $0.route == .init() }
            try require(program.map { "\($0.sourceID):\($0.startFrame):\($0.durationFrames)" } == ["1:100:20", "2:120:20", "1:140:60"], "Recorded punch-in did not trim the previous blocks correctly")
            try require(store.shots.first { $0.id == aux.id } == aux, "Recording changed the independent AUX route")
            try require(!store.validation.contains { $0.severity == .error }, "Recording introduced timeline validation errors")
            try require(store.dirty && store.fake.updates == 1, "Recording was not persisted and sent to the conductor")
        }

        test("cross-scene recording selects the clip in the visible scene") {
            let store = recordingStore()
            let second = ShowScene(name: "Song 2", startFrame: 200, durationFrames: 100)
            store.project.scenes.append(second); store.sceneID = second.id; store.frame = 210
            store.recorded(projectID: store.project.id, sceneID: store.project.scenes[0].id, input: 2, start: 180, duration: 50)
            guard let selected = store.selectedShot else { throw AppStoreTestFailure("Cross-scene recording selected an ID outside the visible scene") }
            try require(selected.startFrame == 200 && selected.durationFrames == 30, "Selected the wrong clipped recording interval")
            try require(store.project.scenes[0].shots.contains { $0.sourceID == 2 && $0.startFrame == 180 && $0.durationFrames == 20 }, "Recording did not clip at the first scene end")
            try require(!store.validation.contains { $0.severity == .error }, "Cross-scene recording introduced overlapping route blocks")
        }

        test("stale recording callback cannot mutate a replacement project") {
            let store = recordingStore()
            let original = store.project
            let selected = store.selectedShotID
            var changes = 0
            let subscription = store.objectWillChange.sink { changes += 1 }
            store.recorded(projectID: UUID(), sceneID: store.sceneID, input: 2, start: 120, duration: 20)
            withExtendedLifetime(subscription) {}
            try require(store.project == original && store.selectedShotID == selected, "An old recording callback changed the replacement project")
            try require(changes == 0 && !store.dirty && store.fake.updates == 0, "A stale callback published or saved an edit")
        }

        test("test bundle recovery namespace never offers production recovery") {
            let store = AppStore(initialProject: .demo())
            try require(store.testRecoveryURL == recoveryFile, "Recovery filename is not namespaced by bundle ID")
            // macOS resolves NSTemporaryDirectory independently of TMPDIR. The
            // unique test bundle filename keeps production autosave files intact.
            try? FileManager.default.removeItem(at: store.testRecoveryURL)
            try require(!store.hasRecovery && store.testRecoverableURL == store.testRecoveryURL, "Test bundle incorrectly offers the production legacy recovery")
            store.changed(); store.flushRecovery()
            try require(store.hasRecovery && store.testRecoverableURL == store.testRecoveryURL, "Namespaced recovery was not saved or detected")
        }

        test("camera reassignment is atomic and Undo restores all references") {
            let store = recordingStore(); let original = store.project
            store.removeSource(1, replacementID: 2)
            try require(store.project.sources.map(\.id) == [2], "Camera was not removed")
            try require(store.project.scenes.flatMap(\.shots).allSatisfy { $0.sourceID == 2 }, "Dangling shot mapping")
            store.undo()
            try require(store.project == original, "Undo failed to restore camera and shots atomically")
        }
        test("camera deletion confirmation cannot affect a replacement project with reused camera IDs") {
            let store = recordingStore(), requestedProjectID = store.project.id
            store.project.id = UUID()
            let replacement = store.project, updates = store.fake.updates, logCount = store.logs.count
            store.removeSource(1, replacementID: 2, expectedProjectID: requestedProjectID)
            try require(store.project == replacement && store.fake.updates == updates && store.logs.count == logCount && !store.dirty,
                        "A stale confirmation deleted a camera or published into the replacement project")
            store.removeSource(1, replacementID: 2, expectedProjectID: replacement.id)
            try require(store.project.sources.map(\.id) == [2], "Current-project confirmation did not complete the deletion")
            store.undo()
            try require(store.project == replacement, "Ignored stale confirmation consumed meaningful Undo")
        }
        test("used camera without a resolution cannot be deleted") {
            let store = recordingStore(); let original = store.project
            store.removeSource(1)
            try require(store.project == original && store.errorMessage != nil, "Used camera left a dangling mapping")
        }
        test("deleting camera with shots removes selection and Undo restores project") {
            let store = recordingStore(); let original = store.project
            store.selectedShotID = store.shots[0].id
            store.removeSource(1, removeShots: true)
            try require(store.selectedShotID == nil && store.shots.isEmpty, "Deleted shot remains selected")
            store.undo(); try require(store.project == original, "Undo failed after shot deletion")
        }
        test("audio channel is clamped when switching to a smaller interface") {
            let store = AppStore(initialProject: .demo())
            store.audioDevices = [.init(id: 7, name: "Two channel interface", channels: 2)]
            store.audioDeviceID = 7; store.audioChannel = 7; store.clampAudioChannel()
            try require(store.audioChannel == 1, "Channel exceeds selected interface")
        }
        test("received LTC remains separate from advancing internal clock") {
            let store = AppStore(initialProject: .demo()); var reading = store.reading
            reading.frame = 1000; reading.receivedLTCFrame = 900; reading.ltcActive = true; reading.clock = "Internal holdover"
            store.apply(reading)
            try require(store.frame == 1000 && store.receivedLTCFrame == 900, "Raw LTC confused with internal holdover")
            reading.receivedLTCFrame = nil; reading.ltcActive = false; store.apply(reading)
            try require(store.receivedLTCTimecode == "--:--:--:--", "Stopped LTC retains misleading received display")
        }

        test("duplicate shot finds free space without producing overlap") {
            let store = recordingStore()
            store.selectedShotID = store.shots.first { $0.route == .init() }!.id
            store.duplicateShot()
            try require(store.shots.filter { $0.route == .init() }.count == 2, "Duplicate was not inserted")
            try require(!store.validation.contains { $0.severity == .error }, "Duplicate created route overlap")
        }
        test("numeric duration edit rejects an output conflict without silently shortening the shot") {
            let store = recordingStore()
            store.project.scenes[0].shots = [.init(sourceID: 1, startFrame: 100, durationFrames: 20), .init(sourceID: 2, startFrame: 140, durationFrames: 60)]
            var shot = store.shots[0]; shot.durationFrames = 80; store.updateShot(shot)
            try require(store.shots[0].endFrame == 120 && store.errorMessage != nil, "Duration conflict silently changed the requested value or overlapped next shot")
        }
        await testAsync("reference video loads muted and follows trimmed source range") {
            guard let path = ProcessInfo.processInfo.environment["KOSA_TEST_REFERENCE_MOVIE"] else { throw AppStoreTestFailure("Missing generated video fixture") }
            let store = recordingStore(); store.frame = 100
            store.project.scenes[0].videoClip = .init(path: path, sourceInSeconds: 2, sourceOutSeconds: 6, timelineStartFrame: 100)
            store.loadMedia()
            for _ in 0..<60 where store.mediaPlayer == nil { try await Task.sleep(nanoseconds: 50_000_000) }
            try require(abs(store.mediaDuration - 10) < 0.05, "AVFoundation did not load source duration")
            try require(store.mediaPlayer?.isMuted == true, "Reference video must start muted")
            store.syncMedia(frame: 150, forceSeek: true)
            for _ in 0..<60 where abs((store.mediaPlayer?.currentTime().seconds ?? 0) - 4) > 0.05 { try await Task.sleep(nanoseconds: 50_000_000) }
            try require(store.mediaInRange && abs((store.mediaPlayer?.currentTime().seconds ?? 0) - 4) < 0.05, "Show frame did not seek trimmed source to 4 seconds")
            store.syncMedia(frame: 200, forceSeek: true)
            try require(!store.mediaInRange && store.mediaPlayer?.rate == 0, "Source Out should pause playback")
            let second = ShowScene(name: "Other song", startFrame: 400, durationFrames: 100)
            store.project.scenes.append(second); store.assignReferenceVideo(to: second.id)
            try require(store.project.scenes[1].videoClip?.timelineStartFrame == 400 && store.project.scenes[1].videoClip?.sourceInSeconds == 2, "Song assignment lost source range or placement")
        }

        test("camera removal cannot discard an open rehearsal take") {
            let store = recordingStore(); let original = store.project; store.recording = true
            store.removeSource(1, removeShots: true)
            try require(store.project == original && store.errorMessage != nil, "Camera mapping was deleted during REC")
            store.recorded(projectID: store.project.id, sceneID: store.sceneID, input: 1, start: 120, duration: 20)
            try require(store.selectedShot?.sourceID == 1, "Open take lost its source mapping")
        }

        test("monitor-only LTC updates UI without enabling the show clock") {
            let store = recordingStore(); var reading = store.reading
            reading.ltcMonitoring = true; reading.ltcSignalPresent = true; reading.receivedLTCFrame = 500
            store.apply(reading)
            try require(!store.ltcActive && store.ltcMonitoring && store.receivedLTCTimecode == store.tc(500), "Monitor-only TC is not visible")
        }
        test("marker edits validate song bounds and Undo restores the title") {
            let store = recordingStore(); let songID = store.sceneID!
            var marker = TimelineMarker(frame: 140, title: "Verse"); store.project.scenes[0].markers = [marker]
            marker.title = "Chorus"; marker.frame = 150
            try require(store.saveMarker(marker, sceneID: songID), "Valid marker rejected")
            store.undo(); try require(store.scene?.markers.first?.title == "Verse", "Marker Undo lost title")
            marker.frame = 250; try require(!store.saveMarker(marker, sceneID: songID), "Out-of-song marker accepted")
            marker.frame = 140; marker.title = " "; try require(!store.saveMarker(marker, sceneID: songID), "Empty title accepted")
        }
        test("remote camera validates output and dispatches the requested Preview route") {
            let store = recordingStore()
            store.project.settings.controlPermissions.managedRoutes.append(.init(kind: .preview, index: 1))
            try require(store.performRemoteCommand(.camera(sourceID: 2, route: .init(kind: .preview, index: 1))) == .accepted, "Valid Preview command rejected")
            try require(store.fake.manualRoutes.last == .init(kind: .preview, index: 1), "Remote route silently sent to Program")
            guard case .rejected = store.performRemoteCommand(.camera(sourceID: 2, route: .init(kind: .aux, index: 8))) else { throw AppStoreTestFailure("Unavailable AUX accepted") }
            guard case .rejected = store.performRemoteCommand(.camera(sourceID: 40, route: .init())) else { throw AppStoreTestFailure("Unmapped camera accepted") }
        }
        test("remote seeking and song changes respect REC and LTC clock") {
            let store = recordingStore(); store.recording = true
            guard case .conflict = store.performRemoteCommand(.selectSongIndex(index: 1)) else { throw AppStoreTestFailure("Song changed during REC") }
            guard case .conflict = store.performRemoteCommand(.seekFrame(frame: 100)) else { throw AppStoreTestFailure("Seek accepted during REC") }
            store.recording = false; store.ltcActive = true
            guard case .conflict = store.performRemoteCommand(.seekTimecode(timecode: "00:00:05:00")) else { throw AppStoreTestFailure("Seek accepted while LTC controls clock") }
            guard case .rejected = store.performRemoteCommand(.seekTimecode(timecode: "00:00:05:29")) else { throw AppStoreTestFailure("25fps invalid TC accepted") }
        }
        test("operator tally lists simultaneous Program Preview and AUX use") {
            let store = recordingStore(); store.snapshot = .init(model: "Test", inputs: [], program: [1, 2], preview: [1], aux: [1, 2])
            try require(store.cameraRoutesUsed(1) == ["PROGRAM · M/E 1", "PREVIEW · M/E 1", "AUX 1"], "Tally lost simultaneous routes")
        }

        test("live remote routing rejects inputs unavailable on the requested output") {
            let store = recordingStore(); store.simulation = false
            store.snapshot = .init(model: "Test", inputs: [], program: [1], preview: [1], aux: [], meCapabilities: [.init(index: 0, inputIDs: [1], transitions: [.cut], inTransition: false)])
            guard case .rejected = store.performRemoteCommand(.camera(sourceID: 2, route: .init())) else { throw AppStoreTestFailure("Unavailable camera input accepted") }
            try require(store.fake.manualRoutes.isEmpty, "Invalid route reached the conductor")
        }
        test("LTC stop dispatches explicitly before the asynchronous start reading") {
            let store = recordingStore(); store.ltcActive = false
            try require(store.performRemoteCommand(.ltcStop) == .accepted, "Explicit stop rejected")
            try require(store.fake.ltcStops == 1, "Stop was ignored because the UI had not received LTC start")
        }
        test("disconnected switcher never advertises stale camera tally") {
            let store = recordingStore(); store.snapshot = .init(model: "Test", inputs: [], program: [1], preview: [1], aux: [1], connected: false)
            try require(store.cameraRoutesUsed(1).isEmpty, "Stale tally was advertised as current")
        }
        test("remote cannot write a monitored unowned AUX or run disabled macros") {
            let store = recordingStore()
            guard case .conflict = store.performRemoteCommand(.camera(sourceID: 2, route: .init(kind: .aux))) else { throw AppStoreTestFailure("Unowned AUX was writable") }
            guard case .conflict = store.performRemoteCommand(.macro(index: 0)) else { throw AppStoreTestFailure("Disabled macro was writable") }
            try require(store.fake.manualRoutes.isEmpty, "Rejected route was dispatched")
        }
        test("rehearsal Preview punch-in leaves Program and AUX unchanged") {
            let store = recordingStore(), original = store.project.scenes[0].shots
            store.recorded(projectID: store.project.id, sceneID: store.sceneID, route: .init(kind: .preview), input: 2, start: 120, duration: 20)
            let remaining = store.project.scenes[0].shots.filter { $0.route.kind != .preview }
            try require(remaining.count == original.count && original.allSatisfy { old in remaining.contains(old) }, "Preview overwrote another route")
            try require(store.project.scenes[0].shots.filter { $0.route.kind == .preview }.count == 1, "Preview shot missing")
        }

        test("accepted camera choice updates NEXT without modifying the stored shot") {
            let store = recordingStore()
            store.project.scenes[0].shots = [.init(sourceID: 1, startFrame: 150, durationFrames: 40, alternativeSourceID: 2)]
            var reading = store.reading; reading.cameraChoiceSelections = [store.project.scenes[0].shots[0].id: 2]
            store.apply(reading)
            try require(store.nextShot?.sourceID == 2 && store.project.scenes[0].shots[0].sourceID == 1, "NEXT hid selected alternative or mutated timeline")
            try require(store.upcomingShots(sourceID: 2).count == 1 && store.upcomingShots(sourceID: 1).isEmpty, "Operator filter lost accepted camera")
        }
        test("operator limit skips a future cue selected for another camera") {
            let store = recordingStore()
            let chosenAway = Shot(sourceID: 1, startFrame: 150, durationFrames: 20, alternativeSourceID: 2)
            let next = Shot(sourceID: 2, startFrame: 180, durationFrames: 20)
            store.project.scenes[0].shots = [chosenAway, next]
            store.cameraChoiceSelections = [chosenAway.id: 1]
            try require(store.upcomingShots(sourceID: 2, limit: 1).map(\.id) == [next.id], "Candidate limit hid the camera's next actual cue")
            try require(store.upcomingShots(limit: 1).map(\.id) == [chosenAway.id], "Camera filter changed unfiltered cue ordering")
            try require(store.upcomingShots(sourceID: 2, limit: 0).isEmpty && store.upcomingShots(sourceID: 2, limit: -1).isEmpty, "Nonpositive result limit was ignored")
            try require(store.upcomingShots(sourceID: 2, limit: Int.max).map(\.id) == [next.id], "Large result limit overflowed or lost a cue")
        }
        test("operator default limit is applied after many accepted choices") {
            let store = recordingStore()
            let chosenAway = (0..<25).map { Shot(sourceID: 1, startFrame: 150 + Int64($0 * 10), durationFrames: 10, alternativeSourceID: 2) }
            let next = Shot(sourceID: 2, startFrame: 400, durationFrames: 10)
            store.project.scenes[0].durationFrames = 500
            store.project.scenes[0].shots = chosenAway + [next]
            store.cameraChoiceSelections = Dictionary(chosenAway.map { ($0.id, 1) }, uniquingKeysWith: { first, _ in first })
            try require(store.upcomingShots(sourceID: 2).map(\.id) == [next.id], "Twenty-five rejected alternatives exhausted the operator list")
            try require(store.upcomingShots(limit: 25).count == 25, "Unfiltered list exceeded its requested result limit")
        }
        test("operator limit skips a current shot actually using the alternate") {
            let store = recordingStore()
            let active = Shot(sourceID: 1, startFrame: 100, durationFrames: 40, alternativeSourceID: 2)
            let next = Shot(sourceID: 1, startFrame: 150, durationFrames: 30)
            store.project.scenes[0].shots = [active, next]
            store.activeShotIDs = [active.id]
            store.snapshot = .init(model: "Test", inputs: [], program: [2], preview: [1], aux: [])
            try require(store.upcomingShots(sourceID: 1, limit: 1).map(\.id) == [next.id], "Active alternate prevented the planned camera from seeing its next cue")
            try require(store.upcomingShots(sourceID: 2, limit: 1).first?.sourceID == 2, "Active alternate was removed from its actual camera operator")
        }
        test("alternate operator sees preparation and actual active alternate") {
            let store = recordingStore()
            let shot = Shot(sourceID: 1, startFrame: 150, durationFrames: 40, alternativeSourceID: 2)
            store.project.scenes[0].shots = [shot]
            try require(store.upcomingShots(sourceID: 2).first?.id == shot.id, "Alternate operator could not see upcoming cue")
            store.frame = 155; store.activeShotIDs = [shot.id]
            store.snapshot = .init(model: "Test", inputs: [], program: [2], preview: [1], aux: [])
            try require(store.upcomingShots(sourceID: 2).first?.sourceID == 2, "Active cue did not reflect actual alternate tally")
            try require(store.upcomingShots(sourceID: 1).isEmpty, "Inactive planned camera advertised as current")
        }
        test("project replacement dismisses stale camera choices immediately") {
            let store = recordingStore()
            let shot = Shot(sourceID: 1, startFrame: 150, durationFrames: 40, alternativeSourceID: 2)
            store.cameraChoices = [.init(projectID: store.project.id, sceneID: store.sceneID!, shot: shot, showFrame: 150)]
            store.cameraChoiceSelections = [shot.id: 2]
            store.project = .demo()
            try require(store.cameraChoices.isEmpty && store.cameraChoiceSelections.isEmpty, "Replacement left a stale live prompt")
        }

        await testAsync("remote snapshots capture coherent immutable values and expand feedback off main") {
            let store = recordingStore()
            let future = Shot(sourceID: 1, startFrame: 225, durationFrames: 50, title: "Old schedule label", alternativeSourceID: 2)
            store.project.scenes[0].shots.append(future)
            let request = CameraChoiceRequest(projectID: store.project.id, sceneID: store.sceneID!, shot: future, showFrame: 100)
            store.cameraChoices = [request]
            let updates = store.fake.updates
            try require(store.updateShotTitle("Current camera-choice label", shotID: future.id, sceneID: request.sceneID, projectID: request.projectID), "Metadata title setup failed")
            store.project.scenes[0].markers = (0..<20_000).map { .init(frame: 100 + Int64($0), title: "Marker \($0)") }
            store.project.scenes[0].durationFrames = 20_100
            store.project.settings.editWhileArmed = true
            store.project.sources[0].defaultShotTitle = "Snapshot REC title"
            store.setTimelineShotSelection([store.project.scenes[0].shots[0].id, future.id], primaryID: future.id)
            store.projectDocumentActivity = .saving
            let capturedSession = store.documentSessionID.uuidString
            _ = store.sortedMarkers
            store.automationState = "Armed"; store.toggleRemote()
            let server = try requireValue(store.fakeRemote, "Missing inert remote server")
            let start = ProcessInfo.processInfo.systemUptime
            store.publishRemoteTest()
            let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1_000
            print(String(format: "REMOTE_MAIN_CAPTURE markers=20000 ms=%.3f", elapsed))
            store.project.name = "Edited after capture"
            store.clearTimelineShotSelection(); store.projectDocumentActivity = .idle
            store.frame = 170
            try require(store.updateShotTitle("Edited after capture", shotID: future.id, sceneID: request.sceneID, projectID: request.projectID), "Live metadata edit failed")
            for _ in 0..<200 where server.lastState == nil { try await Task.sleep(nanoseconds: 10_000_000) }
            let data = try requireValue(server.lastState, "Snapshot worker did not deliver state")
            let state = try requireValue(try JSONSerialization.jsonObject(with: data) as? [String: Any], "Invalid feedback object")
            try require(!server.updatedOnMain, "Feedback preparation returned to the main run loop")
            try require(state["show"] as? String == "Recording regression" && state["frame"] as? Int == 120 && state["timecode"] as? String == store.tc(120), "Deferred feedback mixed fields from different show-clock snapshots")
            try require(state["automation"] as? String == "Armed" && (state["markers"] as? [[String: Any]])?.count == 20_000 && (state["outputs"] as? [[String: Any]])?.isEmpty == false, "Companion feedback lost ARM, marker or route fields")
            try require(state["apiVersion"] as? String == "0.7" && state["projectID"] as? String == store.project.id.uuidString && state["documentSessionID"] as? String == capturedSession, "Remote edit identity was lost from the immutable feedback snapshot")
            try require(state["editingAllowed"] as? Bool == false && state["selectedCueID"] as? String == future.id.uuidString && state["selectedCueCount"] as? Int == 2, "Busy editing permission or selection feedback mixed pre/post-capture values")
            try require((state["sources"] as? [[String: Any]])?.first?["defaultShotTitle"] as? String == "Snapshot REC title", "Camera default title missing from feedback")
            let decision = try requireValue((state["cameraChoices"] as? [[String: Any]])?.first, "Pending camera choice missing")
            try require(decision["title"] as? String == "Current camera-choice label" && decision["requestID"] as? String == request.id.uuidString && decision["cueID"] as? String == future.id.uuidString, "Feedback kept a stale title or mixed it with an edit after capture")
            try require(decision["primaryCamera"] as? Int == 1 && decision["alternativeCamera"] as? Int == 2 && decision["frame"] as? Int == 225 && decision["route"] as? String == future.route.label && store.fake.updates == updates, "Label refresh changed decision routing or refreshed the conductor")
            store.toggleRemote()
            store.flushRecovery()
        }
        await testAsync("rapid reference scrubs queue only the latest seek and cannot revive an out-of-range request") {
            guard let path = ProcessInfo.processInfo.environment["KOSA_TEST_REFERENCE_MOVIE"] else { throw AppStoreTestFailure("Missing generated video fixture") }
            let store = recordingStore(), player = AVPlayer(url: URL(fileURLWithPath: path))
            store.project.scenes[0].videoClip = .init(path: path, sourceInSeconds: 2, sourceOutSeconds: 6, timelineStartFrame: 100)
            store.mediaPlayer = player; store.mediaDuration = 10
            for frame in 101...150 { store.syncMedia(frame: Int64(frame), forceSeek: true) }
            try require(store.mediaSeekInFlight && store.queuedMediaSeek == 4, "Rapid scrubbing did not retain one latest target")
            for _ in 0..<100 where store.mediaSeekInFlight || abs(player.currentTime().seconds - 4) > 0.025 { try await Task.sleep(nanoseconds: 20_000_000) }
            try require(!store.mediaSeekInFlight && store.queuedMediaSeek == nil && abs(player.currentTime().seconds - 4) < 0.025, "Latest scrub target did not finish at the selected frame")
            store.syncMedia(frame: 125, forceSeek: true); store.syncMedia(frame: 140, forceSeek: true)
            store.syncMedia(frame: 200, forceSeek: true)
            try require(store.queuedMediaSeek == nil && !store.mediaInRange && player.rate == 0, "Leaving the source range retained a stale queued seek")
            player.pause(); store.mediaPlayer = nil
        }
        await testAsync("reference synchronization uses the exact subframe clock instead of its rounded frame") {
            guard let path = ProcessInfo.processInfo.environment["KOSA_TEST_REFERENCE_MOVIE"] else { throw AppStoreTestFailure("Missing generated video fixture") }
            let store = recordingStore(), player = AVPlayer(url: URL(fileURLWithPath: path))
            store.project.scenes[0].videoClip = .init(path: path, sourceInSeconds: 2, sourceOutSeconds: 6, timelineStartFrame: 100)
            store.mediaPlayer = player; store.mediaDuration = 10
            var update = store.reading
            update.frame = 125; update.visualPosition = 125.875; update.running = false
            store.apply(update); store.syncMedia(forceSeek: true)
            let expected = 3.035
            for _ in 0..<100 where store.mediaSeekInFlight || abs(player.currentTime().seconds - expected) > 0.005 { try await Task.sleep(nanoseconds: 20_000_000) }
            try require(abs(player.currentTime().seconds - expected) < 0.005, "Reference synchronization rounded the exact display phase")
            player.pause(); store.mediaPlayer = nil
        }
        test("queued media seek follows a newly acknowledged running clock instead of the old scrub target") {
            let store = recordingStore(), player = AVPlayer()
            store.mediaPlayer = player; store.mediaDuration = 10
            store.syncMedia(frame: 125, forceSeek: true); store.syncMedia(frame: 140, forceSeek: true)
            try require(store.queuedMediaSeek == 1.6, "Explicit pending target was lost before clock acknowledgement")
            var update = store.reading
            update.frame = 150; update.visualPosition = 150.75; update.running = true
            update.sampledAt = ProcessInfo.processInfo.systemUptime
            store.apply(update); store.syncMedia(frame: 150)
            try require(store.queuedMediaSeek == 2, "Latest acknowledged clock did not replace an obsolete queued media target")
            player.pause(); store.mediaPlayer = nil
        }

        runSetlistStoreRegressions(test: test)
        runPreferencesStoreRegressions(test: test)
        runManualPlaybackStoreRegressions(test: test)
        runProjectSettingsStoreRegressions(test: test)
        runSourceNamingStoreRegressions(test: test)
        await runRecordingDefaultTitleStoreRegressions(test: test, testAsync: testAsync)
        await runRecordingDiscoveredSourceStoreRegressions(test: test, testAsync: testAsync)
        runShuttleStoreRegressions(test: test)
        await runReferenceAudioStoreRegressions(test: test, testAsync: testAsync)
        await runSongAudioStoreRegressions(test: test, testAsync: testAsync)
        runWAVSongStoreRegressions(test: test)
        runTransportStatusStoreRegressions(test: test)
        runAudioRecordingStoreRegressions(test: test)
        await runRecordedAudioPlacementStoreRegressions(testAsync: testAsync)
        runRecordedAudioPlaybackStoreRegressions(test: test)
        await runProjectContextV095StoreRegressions(test: test, testAsync: testAsync)
        await runCaptureRecordingStoreRegressions(test: test, testAsync: testAsync)
        runAudioReferenceMatchStoreRegressions(test: test)
        runIntegrationV097StoreRegressions(test: test)
        runCueSelectionStoreRegressions(test: test)
        runShotEditorStoreRegressions(test: test)
        runShotDescriptionStoreRegressions(test: test)
        runShotDescriptionWorkflowStoreRegressions(test: test)
        runTimelineSelectionStoreRegressions(test: test)
        runTimelineCompanionStoreRegressions(test: test)
        await runProjectDocumentStoreRegressions(testAsync: testAsync)
        await runReferenceInspectionStoreRegressions(testAsync: testAsync)
        runMonitorStoreRegressions(test: test)
        await runProjectProtectionStoreRegressions(test: test, testAsync: testAsync)
        runReferenceRippleStoreRegressions(test: test)
        print("AppStore regressions: \(passed) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }

    @MainActor private static func drainMainQueue() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
}
