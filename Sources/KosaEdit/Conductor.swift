import Foundation
import KosaCore
import KosaHardware

struct ConductorUpdate {
    var frame: Int64
    var state: String
    var clock: String
    var snapshot: ATEMSnapshot?
    var message: String?
    var activeShotIDs: Set<UUID>
    var ltcActive: Bool
    var running: Bool
    var recording: Bool
    var receivedLTCFrame: Int64? = nil
    var connecting: Bool = false
    var ltcMonitoring: Bool = false
    var ltcSignalPresent: Bool = false
    var connectedAt: Date? = nil
    var lastSuccessfulPollAt: Date? = nil
    var lastConnectionError: String? = nil
    var projectID: UUID? = nil
    var sampledAt: Double = ProcessInfo.processInfo.systemUptime
    var receivedLTCSampledAt: Double? = nil
    var frameRate: FrameRate? = nil
    var cameraChoices: [CameraChoiceRequest] = []
    var cameraChoiceSelections: [UUID: Int] = [:]
    var playbackSpeed: Double = 1
    var basePlaybackSpeed: Double = 1
    var transportCommandID: UUID? = nil
    var visualPosition: Double? = nil
    /// Confirms a specific cue-recording request, independently of clock commands.
    var recordingCommandID: UUID? = nil
    var documentSessionID: UUID? = nil
}

/// The show clock and cue engine run on a serial queue, independently of view drawing.
final class Conductor {
    private let queue = DispatchQueue(label: "pl.kosa.show.clock", qos: .userInteractive)
    private let hardwareQueue = PriorityHardwareQueue(label: "pl.kosa.show.switcher")
    private let performance = ShowPerformanceTrace()
    private let commandDispatch = SourceCommandDispatchTracker()
    private var lastTickUptime: Double?
    private var lastRoutingDrain = 0.0
    private var routingObservations: [SwitcherRoute: ATEMRoutingEvent] = [:]
    private var awaitingObservation: [SwitcherRoute: (id: UUID, input: UInt64, enqueued: Double)] = [:]
    private var recordingStartedAt = 0.0
    private var recordingInitialRoutes: Set<SwitcherRoute> = []
    private var delayedObservationIDs: Set<UUID> = []
    private let client = ATEMClient()
    private let audio = LTCAudioReceiver()
    private let ltcRecording = PCMRecordingSession()
    private var documentSessionID: UUID?
    private var audioClockHistory = [AudioTimecodeAnchor?](repeating: nil, count: 1_024)
    private var audioClockHistoryCursor = 0
    private var audioClockHistoryCount = 0
    private var timer: DispatchSourceTimer?
    private var showActivity: NSObjectProtocol?
    private var project: ShowProject
    private var engine: TimelineEngine
    private var sceneShotIndexes: [UUID: ShotIntervalIndex]
    private var sceneShotCoverages: [UUID: SceneShotCoverageIndex.Coverage]
    private var sceneShotCoverageIndex: SceneShotCoverageIndex
    private var cameraChoiceSchedule: CameraChoiceSchedule
    private var cameraChoices: [CameraChoiceRequest] = []
    private var cameraChoiceSelections: [UUID: Int] = [:]
    private var offeredCameraChoices: Set<UUID> = []
    private var lastCameraChoiceRevision: UInt64 = 0
    private var frame: Int64
    private var baseFrame: Int64
    private var baseSubframe: Double = 0
    private var baseTime = ProcessInfo.processInfo.systemUptime
    private var playbackSpeed: Double = 1
    private var basePlaybackSpeed: Double = 1
    private var temporarySpeedToken: UUID?
    private var transportCommandID: UUID?
    private var running = false
    private var usingLTC = false
    private var awaitingLTCAnchor = false
    private var monitoringLTC = false
    private var monitorInput: (UInt32, Int)?
    private var keepInternal = false
    private var pendingRelock: (Int64, Double)?
    private var lastLTCTime: Double?
    private var lastLTCReceipt: Double?
    private var lastLTCFrame: Int64?
    private var holdoverSince: Double?
    private var holdoverExpired = false
    private var clockLabel = "Internal clock"
    private var simulated = true
    private var snapshot: ATEMSnapshot?
    private var expectedOutputs: [SwitcherRoute: UInt64] = [:]
    private var pendingOutputs: Set<SwitcherRoute> = []
    private var pendingOutputTokens: [SwitcherRoute: UUID] = [:]
    private var lastPublish: Double = 0
    private var lastPoll: Double = 0
    private var lastReconnect: Double = 0
    private var host = ""
    private var reconnecting = false
    private var connecting = false
    private var pollInFlight = false
    private var metadataRefreshRequested = false
    private var reconnectShouldArm = false
    private var recording = false
    private var recordingCommandID: UUID?
    private var recordingProjectID: UUID?
    private var recordingSceneID: UUID?
    private struct RecordedInterval {
        var input: UInt64
        var start: Int64
        /// Keep the input metadata from the start of the take. The current
        /// snapshot may already describe another switcher when this closes.
        var descriptor: ATEMInput?
    }
    private var lastRecorded: [SwitcherRoute: RecordedInterval] = [:]
    private var connectedAt: Date?
    private var lastSuccessfulPollAt: Date?
    private var lastConnectionError: String?
    private var lockedPermissions: SwitcherControlPermissions
    private let generationLock = NSLock()
    private var outputGeneration: UInt64 = 0
    private var connectionGeneration: UInt64 = 0
    private var routeGenerations: [SwitcherRoute: UInt64] = [:]
    var onUpdate: ((ConductorUpdate) -> Void)?
    var onLog: ((String) -> Void)?
    var onRecord: ((UUID, UUID?, SwitcherRoute, UInt64, Int64, Int64) -> Void)?
    var onLevel: ((Float) -> Void)?
    var onSessionRecord: ((UUID?, UUID, UUID?, SwitcherRoute, UInt64, Int64, Int64) -> Void)?
    var onSessionSourceRecord: ((UUID?, UUID, UUID?, SwitcherRoute, UInt64, ATEMInput?, Int64, Int64) -> Void)?
    var onLTCRecordingStatus: ((PCMRecordingStatus) -> Void)?
    var onAudioClockEvent: ((AudioTimecodeAnchor) -> Void)?

    init(project: ShowProject, startsTimer: Bool = true, documentSessionID: UUID? = nil) {
        self.project = project; self.documentSessionID = documentSessionID
        lockedPermissions = project.settings.controlPermissions
        engine = TimelineEngine(project: project)
        sceneShotIndexes = Dictionary(project.scenes.map { ($0.id, ShotIntervalIndex($0.shots)) }, uniquingKeysWith: { first, _ in first })
        var seenSceneIDs = Set<UUID>()
        let coverages = project.scenes.compactMap { scene -> SceneShotCoverageIndex.Coverage? in
            guard seenSceneIDs.insert(scene.id).inserted else { return nil }
            return SceneShotCoverageIndex.Coverage(sceneID: scene.id, shots: scene.shots)
        }
        sceneShotCoverages = Dictionary(coverages.map { ($0.sceneID, $0) }, uniquingKeysWith: { first, _ in first })
        sceneShotCoverageIndex = SceneShotCoverageIndex(coverages: coverages)
        cameraChoiceSchedule = CameraChoiceSchedule(project: project)
        frame = project.scenes.first?.startFrame ?? 0
        baseFrame = frame
        rememberAudioClockAnchor(audioClockAnchor(at: baseTime))
        audio.onSessionFrame = { [weak self] frame, timestamp, session in self?.queue.async {
            guard let self, self.audio.sessionGeneration == session else { return }
            self.receiveLTC(frame, at: timestamp)
        } }
        ltcRecording.onStatus = { [weak self] status in self?.onLTCRecordingStatus?(status) }
        audio.onRawAudio = { [weak self] samples, rate, timestamp, _ in
            self?.ltcRecording.enqueue(interleaved: samples, sampleRate: rate, channels: 1, uptime: timestamp)
        }
        audio.onLevel = { [weak self] value in self?.onLevel?(value) }
        audio.onSessionError = { [weak self] text, session in self?.queue.async {
            guard let self, self.audio.sessionGeneration == session else { return }
            if text.hasPrefix("Audio device configuration changed") { self.monitoringLTC = false; self.lastLTCFrame = nil; self.ltcRecording.fail(text) }
            self.log(text); self.publish()
        } }
        if startsTimer {
            let t = DispatchSource.makeTimerSource(queue: queue)
            t.schedule(deadline: .now(), repeating: .milliseconds(5), leeway: .milliseconds(1))
            t.setEventHandler { [weak self] in self?.tick() }
            timer = t; t.resume()
        }
    }
    deinit { timer?.cancel(); audio.stop(); ltcRecording.stop(); if let showActivity { ProcessInfo.processInfo.endActivity(showActivity) } }

    func update(_ project: ShowProject, sceneID: UUID?, documentSessionID: UUID? = nil) {
        generationLock.lock()
        let permissionsChanged = lockedPermissions != project.settings.controlPermissions
        lockedPermissions = project.settings.controlPermissions
        if permissionsChanged { outputGeneration &+= 1 }
        generationLock.unlock()
        queue.async {
            let sessionChanged = documentSessionID != nil && self.documentSessionID != documentSessionID
            let rateChanged = self.project.frameRate != project.frameRate
            let projectChanged = self.project.id != project.id
            let virtualInputsChanged = self.project.sources != project.sources
            if self.project.id != project.id || rateChanged { self.resetPlaybackSpeed() }
            let contextChanged = sessionChanged || self.project.id != project.id || rateChanged || (!project.settings.autoScene && self.engine.selectedSceneID != sceneID)
            let recordingRoutesChanged = Set(self.project.settings.rehearsalRoutes) != Set(project.settings.rehearsalRoutes)
            let virtualTopologyChanged = self.simulated && (self.project.settings.virtualSwitcher.normalized != project.settings.virtualSwitcher.normalized || self.project.id != project.id)
            let restartRecording = self.recording && recordingRoutesChanged && !contextChanged && !virtualTopologyChanged
            if contextChanged || recordingRoutesChanged || virtualTopologyChanged { self.finishRecording() }
            if sessionChanged {
                self.ltcRecording.stop(); self.invalidateOutputs(); self.engine.disarm()
                self.running = false; self.usingLTC = false; self.awaitingLTCAnchor = false
                self.baseFrame = self.frame; self.baseSubframe = 0; self.baseTime = self.now
                self.clearLTCRecovery()
            }
            if let documentSessionID { self.documentSessionID = documentSessionID }
            if sessionChanged || rateChanged || projectChanged { self.audioClockHistoryCount = 0 }
            if permissionsChanged { self.invalidateOutputs(); self.engine.disarm(); self.log("Output permissions changed — automation disarmed") }
            if virtualTopologyChanged { self.invalidateOutputs(); self.engine.disarm(); self.log("Virtual switcher topology changed — automation disarmed") }
            let wasArmed = self.engine.state.isArmed
            let choiceRevision = self.engine.cameraChoiceRevision
            if self.project != project {
                let oldScenes = Dictionary(self.project.scenes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                self.project = project
                let newSceneIDs = Set(project.scenes.map(\.id))
                var coverages = self.sceneShotCoverages.filter { newSceneIDs.contains($0.key) }
                var seenSceneIDs = Set<UUID>()
                self.sceneShotIndexes = Dictionary(project.scenes.map { scene in
                    let index = oldScenes[scene.id]?.shots == scene.shots ? self.sceneShotIndexes[scene.id] : nil
                    if seenSceneIDs.insert(scene.id).inserted, index == nil {
                        coverages[scene.id] = SceneShotCoverageIndex.Coverage(sceneID: scene.id, shots: scene.shots)
                    }
                    return (scene.id, index ?? ShotIntervalIndex(scene.shots))
                }, uniquingKeysWith: { first, _ in first })
                if coverages != self.sceneShotCoverages {
                    self.sceneShotCoverages = coverages
                    self.sceneShotCoverageIndex = SceneShotCoverageIndex(coverages: Array(coverages.values))
                }
                self.engine.update(project: project)
                if self.engine.cameraChoiceRevision != choiceRevision {
                    self.cameraChoiceSchedule = CameraChoiceSchedule(project: project)
                } else {
                    self.cameraChoiceSchedule.refreshTitles(from: project)
                    // An open decision keeps its nonce and every scheduling
                    // field, so a reply already queued by the operator remains
                    // valid after a descriptive edit.
                    for index in self.cameraChoices.indices {
                        let request = self.cameraChoices[index]
                        guard let scene = project.scenes.first(where: { $0.id == request.sceneID }),
                              let shot = scene.shots.first(where: { $0.id == request.shotID }),
                              shot.title != request.title else { continue }
                        self.cameraChoices[index] = .init(id: request.id, projectID: request.projectID,
                            sceneID: request.sceneID, shot: shot, showFrame: request.showFrame)
                    }
                }
            }
            self.engine.selectedSceneID = sceneID
            if self.simulated { self.ensureVirtualSnapshot(reset: projectChanged, refreshInputs: virtualInputsChanged) }
            if contextChanged { self.cameraChoices.removeAll(); self.offeredCameraChoices.removeAll() }
            if restartRecording { self.beginRecording() }
            if rateChanged {
                self.invalidateOutputs(); self.engine.disarm(); self.running = false; self.usingLTC = false; self.awaitingLTCAnchor = false
                self.baseFrame = self.frame; self.baseSubframe = 0; self.baseTime = self.now
                self.clearLTCRecovery()
                self.ltcRecording.stop(); self.audio.stop(); self.monitoringLTC = false; self.lastLTCFrame = nil; self.lastLTCReceipt = nil
                self.clockLabel = "Internal clock"
                if let input = self.monitorInput { self.beginMonitoring(device: input.0, channel: input.1) }
                self.log("Frame rate changed — automation stopped; LTC monitor uses the new format.")
            }
            if sessionChanged || rateChanged || projectChanged { self.rememberAudioClockAnchor(self.audioClockAnchor(at: self.now)) }
            if wasArmed && !self.engine.state.isArmed { self.invalidateOutputs() }
        }
    }
    func setSimulation(_ enabled: Bool) {
        queue.async {
            self.invalidateOutputs(); self.invalidateConnection(); self.engine.disarm()
            self.closeRecordedIntervals(); self.simulated = enabled; self.snapshot = nil; self.host = ""; self.expectedOutputs.removeAll(); self.connectedAt = nil; self.lastSuccessfulPollAt = nil; self.lastConnectionError = nil
            if enabled { self.ensureVirtualSnapshot(); self.seedRecording() }
            self.hardwareQueue.async { self.client.disconnect() }
            self.log(enabled ? "Rehearsal mode — virtual outputs enabled" : "Live hardware mode — automation disarmed")
            self.publish()
        }
    }
    func play() { queue.async {
        guard !self.usingLTC else { return }
        self.transportCommandID = nil
        if !self.running { self.baseTime = self.now; self.running = self.playbackSpeed > 0 || self.frame > 0 || self.baseSubframe > 0; self.emitAudioClockEvent(at: self.now) }
        self.publish()
    } }
    /// J/L shuttle preserves the exact clock phase when changing direction.
    /// Armed reverse chases active sources with CUT and never replays macros.
    func shuttlePlayback(rate: Double, projectID: UUID? = nil, commandID: UUID? = nil) {
        queue.async {
            guard projectID == nil || projectID == self.project.id,
                  !self.usingLTC, !self.recording,
                  let speed = TimelinePlaybackSpeed.signedClamped(rate) else { return }
            self.temporarySpeedToken = nil; self.basePlaybackSpeed = speed
            self.changePlaybackSpeed(to: speed)
            if !self.running {
                self.baseTime = self.now
                self.running = speed > 0 || self.frame > 0 || self.baseSubframe > 0
            }
            self.execute(self.engine.tick(frame: self.frame, direction: self.playbackDirection))
            self.transportCommandID = commandID
            self.emitAudioClockEvent(at: self.now)
            self.publish()
        }
    }
    /// K pauses the internal clock without changing the current output or ARM.
    func pausePlayback(projectID: UUID? = nil, commandID: UUID? = nil) {
        queue.async {
            guard projectID == nil || projectID == self.project.id,
                  !self.usingLTC, !self.recording else { return }
            self.anchorCurrentPosition(at: self.now)
            self.execute(self.engine.tick(frame: self.frame, direction: self.playbackDirection))
            self.running = false; self.temporarySpeedToken = nil
            self.playbackSpeed = self.basePlaybackSpeed
            self.transportCommandID = commandID
            self.emitAudioClockEvent(at: self.now)
            self.publish()
        }
    }
    func setPlaybackSpeed(_ value: Double) {
        queue.async {
            guard !self.usingLTC, !self.recording, value.isFinite,
                  let speed = value == 0 ? TimelinePlaybackSpeed.minimum : TimelinePlaybackSpeed.signedClamped(value) else { return }
            self.transportCommandID = nil; self.temporarySpeedToken = nil; self.basePlaybackSpeed = speed
            self.changePlaybackSpeed(to: speed); self.publish()
        }
    }
    func beginTemporaryPlaybackSpeed(_ value: Double, token: UUID, projectID: UUID? = nil) {
        queue.async {
            guard projectID == nil || projectID == self.project.id,
                  !self.usingLTC, !self.recording,
                  let speed = TimelinePlaybackSpeed.signedClamped(value),
                  speed * self.basePlaybackSpeed > 0 else { return }
            self.transportCommandID = nil; self.temporarySpeedToken = token; self.changePlaybackSpeed(to: speed); self.publish()
        }
    }
    func endTemporaryPlaybackSpeed(token: UUID) {
        queue.async {
            guard self.temporarySpeedToken == token else { return }
            self.transportCommandID = nil; self.temporarySpeedToken = nil; self.changePlaybackSpeed(to: self.basePlaybackSpeed); self.publish()
        }
    }
    /// Reanchor at the precise old clock phase. Keeping its subframe prevents
    /// repeated rate changes from losing a fraction of a frame each time.
    private func changePlaybackSpeed(to speed: Double, evaluateCues: Bool = true) {
        guard playbackSpeed != speed else { return }
        let timestamp = now
        let directionChanged = (playbackSpeed < 0) != (speed < 0)
        if directionChanged { invalidateOutputs() }
        let wasRunning = running
        if running {
            let position = projectedPosition(at: timestamp)
            let next = Int64(position.rounded(.down))
            if recording && next < frame { closeRecordedIntervals(); frame = next; seedRecording() }
            frame = next
            baseFrame = next; baseSubframe = position - Double(next)
        }
        baseTime = timestamp; playbackSpeed = speed
        emitAudioClockEvent(at: timestamp)
        if evaluateCues && (wasRunning || directionChanged) { execute(engine.tick(frame: frame, direction: playbackDirection)) }
    }
    private var playbackDirection: TimelinePlaybackDirection { playbackSpeed < 0 ? .reverse : .forward }
    private func anchorCurrentPosition(at timestamp: Double) {
        if running {
            let position = projectedPosition(at: timestamp)
            frame = Int64(position.rounded(.down))
            baseFrame = frame; baseSubframe = position - Double(frame)
        }
        baseTime = timestamp
    }
    private func resetPlaybackSpeed() {
        transportCommandID = nil; temporarySpeedToken = nil; basePlaybackSpeed = 1; changePlaybackSpeed(to: 1, evaluateCues: false)
    }
    func stop(recordingCommandID: UUID? = nil) { queue.async {
        self.invalidateOutputs()
        self.anchorCurrentPosition(at: self.now)
        self.running = false; self.temporarySpeedToken = nil; self.playbackSpeed = self.basePlaybackSpeed
        self.transportCommandID = nil
        self.engine.disarm(); self.finishRecording(); self.recordingCommandID = recordingCommandID; self.emitAudioClockEvent(at: self.now); self.publish()
    } }
    func seek(_ newFrame: Int64, projectID: UUID? = nil, commandID: UUID? = nil) {
        queue.async {
            guard projectID == nil || projectID == self.project.id else { return }
            self.invalidateOutputs()
            self.closeRecordedIntervals()
            self.transportCommandID = commandID
            self.temporarySpeedToken = nil; self.playbackSpeed = self.basePlaybackSpeed
            self.frame = max(0, newFrame); self.seedRecording(); self.baseFrame = self.frame; self.baseSubframe = 0; self.baseTime = self.now
            self.emitAudioClockEvent(at: self.now)
            self.execute(self.engine.seek(to: self.frame)); self.publish()
        }
    }
    func arm() {
        queue.async {
            guard self.simulated || self.snapshot?.connected == true else { self.log("Connect a switcher before arming live outputs."); return }
            self.anchorCurrentPosition(at: self.now)
            self.invalidateOutputs(); self.execute(self.engine.arm(at: self.frame, direction: self.playbackDirection)); self.log(self.engine.state.isArmed ? "Automation armed" : "Arm rejected: \(self.engine.state)"); self.publish()
        }
    }
    func disarm() { queue.async { self.invalidateOutputs(); self.engine.disarm(); self.log("Automation disarmed"); self.publish() } }
    func resume() {
        queue.async {
            let clockOnly = self.pendingRelock != nil && self.engine.state == .disarmed
            guard clockOnly || self.simulated || self.snapshot?.connected == true else { self.log("Reconnect the switcher before resuming."); return }
            if let pending = self.pendingRelock {
                self.pendingRelock = nil; self.keepInternal = false
                self.reanchorToLTC(pending.0, at: pending.1, splitRecording: true)
            }
            if self.holdoverExpired { self.holdoverExpired = false; self.holdoverSince = self.now; self.baseFrame = self.frame; self.baseSubframe = 0; self.baseTime = self.now; self.running = true; self.clockLabel = "Internal holdover" }
            self.anchorCurrentPosition(at: self.now)
            self.invalidateOutputs(); if !clockOnly { self.execute(self.engine.resume(at: self.frame, direction: self.playbackDirection)) }; self.emitAudioClockEvent(at: self.now); self.log(clockOnly ? "Operator resumed LTC; automation stays disarmed" : "Operator resumed automation"); self.publish()
        }
    }
    func keepInternalClock() { queue.async { self.keepInternal = true; self.pendingRelock = nil; self.holdoverSince = nil; self.holdoverExpired = false; self.baseFrame = self.frame; self.baseSubframe = 0; self.baseTime = self.now; self.running = true; self.clockLabel = "Internal clock"; self.emitAudioClockEvent(at: self.now); if case .paused = self.engine.state { self.execute(self.engine.resume(at: self.frame, direction: self.playbackDirection)) }; self.publish() } }
    func manualSource(_ source: CameraSource, route: SwitcherRoute = .init()) {
        queue.async {
            guard self.project.settings.controlPermissions.permits(route) else { self.log("Output is monitor-only: \(route.label)"); return }
            self.engine.manualTakeover(at: self.frame, route: route)
            if case .paused = self.engine.state { self.invalidateOutputs() } else { self.invalidateRoute(route) }
            self.executeCommand(.source(inputID: source.inputID, route: route, transition: .cut, frames: 0))
            self.publish()
        }
    }
    func macro(_ index: Int) { queue.async { self.executeCommand(.macro(index: index)) } }
    func chooseCamera(requestID: UUID, sourceID: Int, projectID: UUID) {
        queue.async {
            self.refreshCameraChoices()
            guard projectID == self.project.id,
                  let request = self.cameraChoices.first(where: { $0.id == requestID }),
                  let source = self.project.sources.first(where: { $0.id == sourceID }),
                  self.project.settings.controlPermissions.permits(.source(inputID: source.inputID, route: request.route, transition: request.transition, frames: 0)),
                  self.engine.state.isArmed else { return }
            let showFrame = self.running ? self.projectedFrame : self.frame
            let current = Timecode.advancing(showFrame,
                by: Int64(self.project.settings.offsetFrames), rate: self.project.frameRate)
            let remaining = Timecode.forwardDistance(from: current, to: request.startFrame, rate: self.project.frameRate)
            let maximumLead = Int64((120 * self.project.frameRate.actual).rounded(.up))
            guard current < request.startFrame, remaining > 0, remaining <= maximumLead,
                  !(self.running && showFrame < self.frame) else {
                self.cameraChoices.removeAll { $0.id == requestID }
                self.log("Camera choice expired — planned camera used"); self.publish(); return
            }
            let available = self.snapshot?.availableInputIDs(for: request.route) ?? []
            guard self.simulated || available.isEmpty || available.contains(source.inputID) else {
                self.log("Alternative camera unavailable on " + request.route.label); return
            }
            guard self.engine.setCameraChoice(sourceID: sourceID, forShotID: request.shotID) else { return }
            self.cameraChoiceSelections[request.shotID] = sourceID
            self.cameraChoices.removeAll { $0.id == requestID }
            self.log("Camera choice: CAM \(sourceID) · \(request.route.label) · \(Timecode.format(request.startFrame, rate: self.project.frameRate))")
            self.publish()
        }
    }
    private func refreshCameraChoices() {
        if lastCameraChoiceRevision != engine.cameraChoiceRevision {
            cameraChoices.removeAll(); offeredCameraChoices.removeAll(); cameraChoiceSelections.removeAll(); lastCameraChoiceRevision = engine.cameraChoiceRevision
        }
        guard engine.state.isArmed, playbackSpeed > 0 else { cameraChoices.removeAll(); offeredCameraChoices.removeAll(); cameraChoiceSelections.removeAll(); return }
        let adjusted = Timecode.advancing(frame, by: Int64(project.settings.offsetFrames), rate: project.frameRate)
        let eligible = cameraChoiceSchedule.candidates(at: adjusted, sceneID: engine.selectedSceneID, autoScene: project.settings.autoScene)
            .filter { project.settings.controlPermissions.permits(.source(inputID: 0, route: $0.shot.route, transition: $0.shot.transition, frames: $0.shot.transitionFrames)) }
        let ids = Set(eligible.map { $0.shot.id })
        cameraChoices.removeAll { !ids.contains($0.shotID) }
        for candidate in eligible where offeredCameraChoices.insert(candidate.shot.id).inserted {
            cameraChoices.append(.init(projectID: project.id, sceneID: candidate.sceneID, shot: candidate.shot,
                showFrame: Timecode.advancing(candidate.shot.startFrame,
                    by: -(Int64(project.settings.offsetFrames) % project.frameRate.framesPerDay), rate: project.frameRate)))
        }
        cameraChoices.sort { a, b in a.startFrame == b.startFrame ? a.route.index < b.route.index : a.startFrame < b.startFrame }
    }
    func setRecording(_ enabled: Bool, projectID: UUID? = nil, commandID: UUID? = nil) {
        queue.async {
            guard projectID == nil || projectID == self.project.id else { return }
            if enabled { if !self.recording { self.beginRecording() } }
            else { self.finishRecording() }
            // Also acknowledge a rejected start (for example, no selected routes).
            self.recordingCommandID = commandID
            self.publish()
        }
    }
    private func beginRecording() {
        guard !project.settings.rehearsalRoutes.isEmpty else { log("Choose at least one output to record."); return }
        resetPlaybackSpeed()
        invalidateOutputs(); engine.disarm(); recording = true
        recordingProjectID = project.id; recordingSceneID = engine.selectedSceneID; lastRecorded.removeAll()
        recordingStartedAt = now
        if simulated { ensureVirtualSnapshot() }
        seedRecording(); log("Recording output changes: " + project.settings.rehearsalRoutes.map(\.label).joined(separator: ", "))
    }
    private func seedRecording() {
        guard recording else { return }
        if lastRecorded.isEmpty {
            recordingStartedAt = now
            // Seed from the newest physical source, but never backdate a take
            // using a notification from before this clock segment.
            if !simulated { consumeRoutingEvents() }
        }
        guard let snapshot, snapshot.connected else { return }
        for route in Set(project.settings.rehearsalRoutes) {
            if let input = snapshot.input(on: route) {
                lastRecorded[route] = .init(input: input, start: frame,
                    descriptor: snapshot.inputs.first { $0.id == input })
                recordingInitialRoutes.insert(route)
            }
        }
    }
    private func record(_ input: UInt64, route: SwitcherRoute, sourceSnapshot: ATEMSnapshot? = nil, at eventFrame: Int64? = nil) {
        let frame = eventFrame ?? self.frame
        guard recording, project.settings.rehearsalRoutes.contains(route) else { return }
        if let previous = lastRecorded[route], previous.input != input, frame > previous.start, let projectID = recordingProjectID {
            emitRecording(projectID: projectID, route: route, interval: previous, duration: frame - previous.start)
        }
        if lastRecorded[route]?.input != input || frame < (lastRecorded[route]?.start ?? frame) {
            // Lookup only when a take starts, never on the 5 ms clock path.
            let descriptor = (sourceSnapshot ?? snapshot)?.inputs.first { $0.id == input }
            lastRecorded[route] = .init(input: input, start: frame, descriptor: descriptor)
            recordingInitialRoutes.remove(route)
        }
    }
    private func closeRecordedIntervals() {
        if recording && !simulated { consumeRoutingEvents() }
        if let projectID = recordingProjectID {
            for (route, previous) in lastRecorded where frame > previous.start {
                emitRecording(projectID: projectID, route: route, interval: previous, duration: frame - previous.start)
            }
        }
        lastRecorded.removeAll(); recordingInitialRoutes.removeAll()
    }
    private func emitRecording(projectID: UUID, route: SwitcherRoute, interval: RecordedInterval, duration: Int64) {
        if let onSessionSourceRecord {
            onSessionSourceRecord(documentSessionID, projectID, recordingSceneID, route,
                interval.input, interval.descriptor, interval.start, duration)
        } else if let onSessionRecord {
            onSessionRecord(documentSessionID, projectID, recordingSceneID, route, interval.input, interval.start, duration)
        } else {
            onRecord?(projectID, recordingSceneID, route, interval.input, interval.start, duration)
        }
    }
    private func finishRecording() {
        closeRecordedIntervals(); recording = false; recordingProjectID = nil; recordingSceneID = nil
    }
    func refreshSnapshot() { queue.async {
        if !self.simulated, self.snapshot?.connected == true {
            self.metadataRefreshRequested = true
            if !self.pollInFlight { self.poll() }
        } else { self.publish() }
    } }
    private func ensureVirtualSnapshot(reset: Bool = false, refreshInputs: Bool = false) {
        let topology = project.settings.virtualSwitcher.normalized
        if !reset, !refreshInputs, let snapshot, snapshot.model == "Rehearsal outputs",
           snapshot.program.count == topology.meCount, snapshot.preview.count == topology.meCount,
           snapshot.aux.count == topology.auxCount { return }
        snapshot = project.settings.virtualSwitcher.snapshot(sources: project.sources, preserving: reset ? nil : snapshot)
    }
    func connect(_ address: String) {
        queue.async {
            self.invalidateOutputs(); let generation = self.invalidateConnection()
            self.closeRecordedIntervals(); self.host = address; self.engine.disarm(); self.snapshot = nil; self.expectedOutputs.removeAll(); self.connectedAt = nil; self.lastSuccessfulPollAt = nil; self.lastConnectionError = nil
            guard !self.simulated else { self.log("Switch to live hardware mode before connecting."); return }
            self.connecting = true; self.publish()
            self.hardwareQueue.async {
                guard generation == self.currentConnectionGeneration else { return }
                do {
                    let snapshot = try self.client.connect(host: address)
                    self.queue.async {
                        guard generation == self.currentConnectionGeneration, !self.simulated else { return }
                        self.connecting = false; self.snapshot = snapshot; self.connectedAt = Date(); self.lastSuccessfulPollAt = Date(); self.lastConnectionError = nil; self.seedRecording(); self.log("Connected: \(snapshot.model)"); self.publish()
                    }
                } catch {
                    self.queue.async {
                        guard generation == self.currentConnectionGeneration, !self.simulated else { return }
                        self.connecting = false; self.lastConnectionError = error.localizedDescription; self.log("ATEM: \(error.localizedDescription)"); self.publish()
                    }
                }
            }
        }
    }
    func disconnect() {
        queue.async {
            self.invalidateOutputs(); self.invalidateConnection(); self.engine.disarm()
            self.closeRecordedIntervals(); self.snapshot = nil; self.host = ""; self.expectedOutputs.removeAll(); self.connectedAt = nil; self.lastSuccessfulPollAt = nil; self.publish()
            self.hardwareQueue.async { self.client.disconnect() }
        }
    }
    func startLTCMonitor(device: UInt32, channel: Int) {
        queue.async { self.beginMonitoring(device: device, channel: channel); self.publish() }
    }
    private func beginMonitoring(device: UInt32, channel: Int) {
        if monitoringLTC, let input = monitorInput, input.0 == device, input.1 == channel, audio.isCapturing(deviceID: device, channel: channel, frameRate: project.frameRate) { return }
        ltcRecording.fail("LTC input changed. Recording stopped; the partial WAV is preserved."); audio.stop(); monitoringLTC = false; lastLTCFrame = nil; lastLTCTime = nil; lastLTCReceipt = nil
        monitorInput = (device, channel)
        do { try audio.start(deviceID: device, channel: channel, frameRate: project.frameRate); monitoringLTC = true; log("LTC monitor started") }
        catch { clockLabel = "Audio input failed"; log("Audio: \(error.localizedDescription)") }
    }
    func stopLTCMonitor() {
        queue.async {
            self.anchorCurrentPosition(at: self.now); self.transportCommandID = nil
            self.invalidateOutputs(); self.ltcRecording.stop(); self.audio.stop(); self.monitoringLTC = false; self.monitorInput = nil
            self.usingLTC = false; self.awaitingLTCAnchor = false; self.lastLTCFrame = nil; self.lastLTCTime = nil; self.lastLTCReceipt = nil; self.running = false
            self.clearLTCRecovery()
            self.engine.disarm(); self.clockLabel = "Internal clock"; self.emitAudioClockEvent(at: self.now); self.publish()
        }
    }
    func startLTC(device: UInt32, channel: Int) {
        queue.async {
            if self.usingLTC, self.monitoringLTC, let input = self.monitorInput, input.0 == device, input.1 == channel, self.audio.isCapturing(deviceID: device, channel: channel, frameRate: self.project.frameRate) { self.publish(); return }
            self.resetPlaybackSpeed()
            self.anchorCurrentPosition(at: self.now)
            self.invalidateOutputs(); self.engine.disarm(); self.holdoverSince = nil; self.holdoverExpired = false; self.keepInternal = false; self.pendingRelock = nil
            self.beginMonitoring(device: device, channel: channel)
            self.usingLTC = self.monitoringLTC; self.awaitingLTCAnchor = self.monitoringLTC; self.running = false
            if self.monitoringLTC {
                self.clockLabel = "Waiting for LTC"
                if !self.recording, let received = self.lastLTCFrame, let timestamp = self.lastLTCTime,
                   let receipt = self.lastLTCReceipt, self.now - receipt <= max(0.04, self.project.settings.ltcTimeoutSeconds) {
                    self.reanchorToLTC(received, at: timestamp, splitRecording: true)
                }
                if !self.running { self.emitAudioClockEvent(at: self.now) }
                self.log("Show clock follows LTC; automation stays disarmed")
            }
            self.publish()
        }
    }
    func stopLTC() { queue.async {
        guard self.usingLTC else { self.publish(); return }
        self.anchorCurrentPosition(at: self.now); self.transportCommandID = nil
        self.invalidateOutputs(); self.usingLTC = false; self.awaitingLTCAnchor = false; self.running = false
        self.engine.disarm(); self.clearLTCRecovery(); self.clockLabel = "Internal clock"
        self.emitAudioClockEvent(at: self.now); self.log("LTC clock stopped; input monitor continues"); self.publish()
    } }
    func startLTCRecording(url: URL, projectID: UUID, documentSessionID: UUID?, commandID: UUID? = nil) {
        queue.async {
            guard projectID == self.project.id, documentSessionID == nil || documentSessionID == self.documentSessionID,
                  self.monitoringLTC else {
                var status = PCMRecordingStatus(); status.phase = .failed; status.url = url; status.sessionID = commandID
                status.message = "Start the LTC input monitor before recording its signal."
                self.onLTCRecordingStatus?(status); return
            }
            do { try self.ltcRecording.start(url: url, description: "KosaEdit received LTC signal", sessionID: commandID ?? UUID()) }
            catch { var status = PCMRecordingStatus(); status.phase = .failed; status.url = url; status.sessionID = commandID; status.message = error.localizedDescription; self.onLTCRecordingStatus?(status) }
        }
    }
    func stopLTCRecording(completion: (() -> Void)? = nil) { queue.async { self.ltcRecording.stop(completion: completion) } }
    func audioTimecodeAnchor(at timestamp: Double, projectID: UUID, documentSessionID: UUID?, completion: @escaping (AudioTimecodeAnchor?) -> Void) {
        queue.async {
            guard projectID == self.project.id, documentSessionID == nil || documentSessionID == self.documentSessionID else { completion(nil); return }
            completion(self.calibratedAudioClockAnchor(at: timestamp))
        }
    }
    private func audioClockAnchor(at timestamp: Double) -> AudioTimecodeAnchor {
        // The capture block may precede the latest decoded LTC anchor. Signed
        // extrapolation preserves the first sample rather than the callback time.
        let position = running ? Double(baseFrame) + baseSubframe + (timestamp - baseTime) * project.frameRate.actual * playbackSpeed : Double(baseFrame) + baseSubframe
        return .init(framePosition: position, hostUptime: timestamp, frameRate: project.frameRate, clock: clockLabel, playbackSpeed: running ? playbackSpeed : 0)
    }
    private func rememberAudioClockAnchor(_ anchor: AudioTimecodeAnchor) {
        audioClockHistory[audioClockHistoryCursor] = anchor
        audioClockHistoryCursor = (audioClockHistoryCursor + 1) % audioClockHistory.count
        audioClockHistoryCount = min(audioClockHistory.count, audioClockHistoryCount + 1)
    }
    private func calibratedAudioClockAnchor(at timestamp: Double) -> AudioTimecodeAnchor {
        var selected: AudioTimecodeAnchor?
        for offset in 0..<audioClockHistoryCount {
            let index = (audioClockHistoryCursor - 1 - offset + audioClockHistory.count) % audioClockHistory.count
            guard let value = audioClockHistory[index], value.frameRate == project.frameRate, value.hostUptime <= timestamp else { continue }
            if selected == nil || value.hostUptime > selected!.hostUptime { selected = value }
        }
        guard let anchor = selected else { return audioClockAnchor(at: timestamp) }
        return .init(framePosition: anchor.framePosition + (timestamp - anchor.hostUptime) * anchor.frameRate.actual * anchor.playbackSpeed,
            hostUptime: timestamp, frameRate: anchor.frameRate, clock: anchor.clock, playbackSpeed: anchor.playbackSpeed)
    }
    private func emitAudioClockEvent(at timestamp: Double) {
        let anchor = audioClockAnchor(at: timestamp); rememberAudioClockAnchor(anchor); onAudioClockEvent?(anchor)
    }
    private func clearLTCRecovery() { holdoverSince = nil; holdoverExpired = false; pendingRelock = nil; keepInternal = false }
    private var now: Double { ProcessInfo.processInfo.systemUptime }
    private func projectedPosition(at timestamp: Double) -> Double {
        let elapsed = max(0, timestamp - baseTime)
        let value = Double(Timecode.normalized(baseFrame, rate: project.frameRate)) + baseSubframe + elapsed * project.frameRate.actual * playbackSpeed
        if playbackSpeed < 0 { return max(0, value) }
        return value.truncatingRemainder(dividingBy: Double(project.frameRate.framesPerDay))
    }
    private var projectedFrame: Int64 { Int64(projectedPosition(at: now).rounded(.down)) }

    /// A recording belongs to the show clock, not merely to consecutive LTC
    /// words. Close the known interval before changing that clock's coordinate.
    private func reanchorToLTC(_ received: Int64, at timestamp: Double, splitRecording: Bool) {
        if splitRecording { closeRecordedIntervals() }
        baseFrame = received; baseSubframe = 0; baseTime = timestamp; running = true; clockLabel = "LTC locked"
        frame = projectedFrame; awaitingLTCAnchor = false
        if !splitRecording { rememberAudioClockAnchor(audioClockAnchor(at: timestamp)) }
        if splitRecording { seedRecording(); emitAudioClockEvent(at: timestamp) }
    }

    private func receiveLTC(_ received: Int64, at timestamp: Double) {
        guard monitoringLTC else { return }
        let previouslyLost = holdoverSince != nil
        let adjusted = Timecode.normalized(received, rate: project.frameRate) // Timestamp marks the start of the decoded LTC frame.
        let discontinuity: Bool
        if let lastFrame = lastLTCFrame, let lastTime = lastLTCTime {
            let expected = Timecode.advancing(lastFrame, by: Int64(((timestamp - lastTime) * project.frameRate.actual).rounded()), rate: project.frameRate)
            let distance = abs(adjusted - expected)
            discontinuity = min(distance, project.frameRate.framesPerDay - distance) > 3
        } else { discontinuity = false }
        lastLTCFrame = adjusted; lastLTCTime = timestamp; lastLTCReceipt = now
        guard usingLTC else { return }
        if keepInternal { return }
        if previouslyLost {
            holdoverSince = nil
            holdoverExpired = false
            switch project.settings.relock {
            case .internalClock: keepInternal = true; clockLabel = "Internal clock"; log("LTC returned — staying on internal clock"); return
            case .ask: invalidateOutputs(); pendingRelock = (adjusted, timestamp); engine.pause(reason: "LTC returned — choose Resume LTC or Keep internal"); clockLabel = "Relock pending"; log("LTC returned — operator decision required"); return
            case .automatic: log("LTC returned — automatic relock")
            }
        }
        if pendingRelock != nil { pendingRelock = (adjusted, timestamp); return }
        let previousClockFrame = running ? projectedFrame : frame
        let newClockFrame = Timecode.advancing(adjusted, by: Int64(((now - timestamp) * project.frameRate.actual).rounded(.down)), rate: project.frameRate)
        let clockDistance = min(Timecode.forwardDistance(from: previousClockFrame, to: newClockFrame, rate: project.frameRate), Timecode.forwardDistance(from: newClockFrame, to: previousClockFrame, rate: project.frameRate))
        // Continuous automatic relock keeps one take. A frozen or divergent
        // clock, first following frame or signal jump starts a new interval.
        reanchorToLTC(adjusted, at: timestamp, splitRecording: discontinuity || awaitingLTCAnchor || (previouslyLost && clockDistance > 3))
        if discontinuity { invalidateOutputs(); execute(engine.tick(frame: frame, discontinuity: true)); log("Timecode discontinuity: \(Timecode.format(frame, rate: project.frameRate))") }
    }
    private func tick() {
        let current = now
        if let previous = lastTickUptime, current - previous > 0.020 { performance.append(.init(stage: .clockGap, uptime: current, showFrame: frame, milliseconds: (current - previous) * 1_000)) }
        lastTickUptime = current
        for (route, pending) in awaitingObservation where current - pending.enqueued > 0.25 {
            if delayedObservationIDs.insert(pending.id).inserted {
                performance.append(.init(stage: .commandDelayed, uptime: current, commandID: pending.id, route: route, inputID: pending.input,
                                         showFrame: frame, milliseconds: (current - pending.enqueued) * 1_000,
                                         detail: "Source command not yet confirmed; active SDK work is never interrupted"))
            }
        }
        if !simulated, snapshot?.connected == true, current - lastRoutingDrain >= 0.01 { lastRoutingDrain = current; consumeRoutingEvents() }
        if usingLTC, !keepInternal, pendingRelock == nil, let last = lastLTCReceipt, current - last > max(0.04, project.settings.ltcTimeoutSeconds), holdoverSince == nil {
            holdoverSince = current; clockLabel = "Internal holdover"; rememberAudioClockAnchor(audioClockAnchor(at: current)); log("LTC lost — continuing on internal clock")
        }
        if let lost = holdoverSince, !holdoverExpired, project.settings.holdoverLimitSeconds > 0, current - lost > project.settings.holdoverLimitSeconds {
            anchorCurrentPosition(at: current)
            invalidateOutputs(); engine.pause(reason: "LTC holdover limit exceeded"); running = false; holdoverExpired = true; clockLabel = "Holdover expired"; emitAudioClockEvent(at: current); log("Holdover limit reached — operator action required")
        }
        if running {
            let position = projectedPosition(at: current)
            let nextFrame = max(0, Int64(position.rounded(.down)))
            if recording && nextFrame < frame { closeRecordedIntervals(); frame = nextFrame; seedRecording() }
            frame = nextFrame
            execute(engine.tick(frame: frame, direction: playbackDirection))
            if playbackSpeed < 0 && position <= 0 {
                frame = 0; baseFrame = 0; baseSubframe = 0; baseTime = current; running = false; emitAudioClockEvent(at: current)
            }
        }
        if !simulated, snapshot?.connected == true, !pollInFlight, current - lastPoll >= (recording ? 0.04 : 0.12) { lastPoll = current; poll() }
        if !simulated, snapshot?.connected == false, project.settings.autoReconnect, !host.isEmpty, !reconnecting, current - lastReconnect > 3 { reconnect() }
        if current - lastPublish > 1.0/30 { publish(); lastPublish = current }
    }
    private func poll(refreshMetadata: Bool = false) {
        let generation = currentConnectionGeneration
        let refreshMetadata = refreshMetadata || metadataRefreshRequested
        metadataRefreshRequested = false
        pollInFlight = true
        hardwareQueue.async(priority: .background) {
            guard generation == self.currentConnectionGeneration else { return }
            do {
                let sampledAt = self.now
                let result = try self.client.snapshot(refreshMetadata: refreshMetadata)
                self.queue.async {
                    guard generation == self.currentConnectionGeneration, !self.simulated else { return }
                    self.pollInFlight = false; self.consumeRoutingEvents(); self.acceptSnapshot(result, sampledAt: sampledAt)
                }
            } catch {
                self.queue.async {
                    guard generation == self.currentConnectionGeneration, !self.simulated else { return }
                    self.pollInFlight = false; self.invalidateOutputs()
                    self.reconnectShouldArm = self.reconnectShouldArm || self.engine.state.isArmed
                    self.closeRecordedIntervals(); self.engine.pause(reason: "Switcher disconnected"); self.snapshot?.connected = false; self.lastConnectionError = error.localizedDescription; self.connectedAt = nil
                    self.log("Switcher disconnected: \(error.localizedDescription)")
                }
            }
        }
    }
    private func reconnect() {
        let shouldArm = reconnectShouldArm
        let generation = invalidateConnection()
        reconnectShouldArm = shouldArm
        reconnecting = true; lastReconnect = now
        let address = host
        hardwareQueue.async {
            guard generation == self.currentConnectionGeneration else { return }
            do {
                let result = try self.client.connect(host: address)
                self.queue.async {
                    guard generation == self.currentConnectionGeneration, !self.simulated else { return }
                    self.snapshot = result; self.reconnecting = false; self.expectedOutputs.removeAll(); self.connectedAt = Date(); self.lastSuccessfulPollAt = Date(); self.lastConnectionError = nil; self.seedRecording()
                    self.log("Switcher reconnected")
                    if self.reconnectShouldArm && self.engine.state != .disarmed { self.execute(self.engine.resume(at: self.frame, direction: self.playbackDirection)) }
                    self.reconnectShouldArm = false
                }
            } catch {
                self.queue.async {
                    guard generation == self.currentConnectionGeneration, !self.simulated else { return }
                    self.reconnecting = false
                }
            }
        }
    }
    private func acceptSnapshot(_ value: ATEMSnapshot, sampledAt capturedAt: Double? = nil) {
        let sampledAt = capturedAt ?? now
        var result = value
        // A notification may arrive while a blocking poll is in flight. Do not
        // overwrite its newer route with the poll's earlier observation.
        for event in routingObservations.values where event.uptime >= sampledAt { setInput(event.inputID, on: event.route, snapshot: &result) }
        lastSuccessfulPollAt = Date(); lastConnectionError = nil
        for route in result.outputRoutes {
            guard let input = result.input(on: route) else { continue }
            let observationTime = routingObservations[route].map { max(sampledAt, $0.uptime) } ?? sampledAt
            observePerformance(input: input, route: route, uptime: observationTime)
            let expected = expectedOutputs[route] == input
            if expected { expectedOutputs.removeValue(forKey: route) }
            if let previous = snapshot?.input(on: route), previous != input {
                if !expected, !pendingOutputs.contains(route), project.settings.controlPermissions.permits(route) {
                    engine.manualTakeover(at: frame, route: route)
                    if case .paused = engine.state { invalidateOutputs() } else if project.settings.takeover == .nextCue { invalidateRoute(route) }
                    log("Manual takeover detected on " + route.label)
                }
                record(input, route: route, sourceSnapshot: result)
            } else if recording && lastRecorded[route] == nil { record(input, route: route, sourceSnapshot: result) }
        }
        snapshot = result
    }
    private func execute(_ intents: [OutputIntent]) {
        for intent in intents {
            if let id = intent.shotID, case .source = intent.command { cameraChoiceSelections.removeValue(forKey: id) }
            executeCommand(intent.command, scheduledFrame: intent.frame); log("\(Timecode.format(intent.frame, rate: project.frameRate)) · \(intent.reason)")
        }
    }
    private func executeCommand(_ command: SwitcherCommand, scheduledFrame: Int64? = nil) {
        guard project.settings.controlPermissions.permits(command) else { log("Command blocked by output permissions"); return }
        guard simulated || snapshot?.connected == true else { engine.pause(reason: "No switcher connection"); log("Command rejected — switcher disconnected"); return }
        if simulated { ensureVirtualSnapshot() }
        if case let .source(_, route, _, _) = command, snapshot?.input(on: route) == nil { engine.pause(reason: "Output unavailable on this switcher"); log("Command rejected — output unavailable: " + route.label); return }
        let route: SwitcherRoute? = { if case let .source(_, route, _, _) = command { return route }; return nil }()
        let token = UUID()
        let enqueuedAt = now
        let inputID: UInt64? = { if case let .source(input, _, _, _) = command { return input }; return nil }()
        if let scheduledFrame { performance.append(.init(stage: .scheduled, uptime: enqueuedAt, commandID: token, route: route, inputID: inputID, showFrame: scheduledFrame)) }
        performance.append(.init(stage: .enqueued, uptime: enqueuedAt, commandID: token, route: route, inputID: inputID, showFrame: frame))
        if let route, let inputID {
            if let previous = awaitingObservation[route] { delayedObservationIDs.remove(previous.id) }
            awaitingObservation[route] = (token, inputID, enqueuedAt)
            commandDispatch.register(id: token, route: route)
        }
        var affected: [SwitcherRoute] = []
        if case let .source(input, route, transition, _) = command {
            affected.append(route); expectedOutputs[route] = input
            if route.kind == .program, transition != .cut {
                let preview = SwitcherRoute(kind: .preview, index: route.index)
                affected.append(preview); expectedOutputs[preview] = snapshot?.input(on: route)
            }
            for route in affected { pendingOutputs.insert(route); pendingOutputTokens[route] = token }
        }
        if simulated {
            let dispatchedAt = now
            performance.append(.init(stage: .sent, uptime: dispatchedAt, commandID: token, route: route, inputID: inputID, milliseconds: (dispatchedAt - enqueuedAt) * 1_000))
            if let route { commandDispatch.markDispatched(id: token, route: route, uptime: dispatchedAt) }
            if case let .source(input, route, transition, _) = command {
                let previous = snapshot?.input(on: route)
                switch route.kind {
                case .program:
                    if snapshot!.program.indices.contains(route.index) { snapshot!.program[route.index] = input }
                    if transition != .cut, let previous, snapshot!.preview.indices.contains(route.index) { snapshot!.preview[route.index] = previous; record(previous, route: .init(kind: .preview, index: route.index)) }
                case .preview: if snapshot!.preview.indices.contains(route.index) { snapshot!.preview[route.index] = input }
                case .aux: if snapshot!.aux.indices.contains(route.index) { snapshot!.aux[route.index] = input }
                }
                record(input, route: route)
                observePerformance(input: input, route: route, uptime: now)
                for route in affected { pendingOutputs.remove(route); pendingOutputTokens.removeValue(forKey: route); expectedOutputs.removeValue(forKey: route) }
            }
            return
        }
        let generation = currentGeneration
        let connection = currentConnectionGeneration
        let routeGeneration = route.map { self.routeGeneration($0) }
        hardwareQueue.async {
            let routeStillCurrent = route.map { routeGeneration == self.routeGeneration($0) } ?? true
            guard generation == self.currentGeneration, connection == self.currentConnectionGeneration, self.currentPermissions.permits(command), routeStillCurrent else {
                self.performance.append(.init(stage: .cancelled, uptime: self.now, commandID: token, route: route, inputID: inputID, detail: "Queued command invalidated before dispatch")); return
            }
            do {
                let dispatchedAt = self.now
                self.performance.append(.init(stage: .sent, uptime: dispatchedAt, commandID: token, route: route, inputID: inputID, milliseconds: (dispatchedAt - enqueuedAt) * 1_000))
                if let route { self.commandDispatch.markDispatched(id: token, route: route, uptime: dispatchedAt) }
                try self.client.execute(command)
                self.queue.asyncAfter(deadline: .now() + 0.35) {
                    guard generation == self.currentGeneration, connection == self.currentConnectionGeneration else { return }
                    for route in affected where self.pendingOutputTokens[route] == token { self.pendingOutputs.remove(route); self.pendingOutputTokens.removeValue(forKey: route) }
                }
            } catch {
                self.queue.async {
                    guard generation == self.currentGeneration, connection == self.currentConnectionGeneration else { return }
                    if let route, let routeGeneration, routeGeneration != self.routeGeneration(route) { return }
                    self.performance.append(.init(stage: .failed, uptime: self.now, commandID: token, route: route, inputID: inputID, detail: "SDK command failed"))
                    self.invalidateOutputs(); self.engine.pause(reason: error.localizedDescription); self.lastConnectionError = error.localizedDescription; self.log("Command failed: \(error.localizedDescription)")
                }
            }
        }
    }
    /// Diagnostic export is bounded and performs file I/O away from the clock.
    /// Completion runs on a utility worker; callers may marshal it to MainActor.
    func exportPerformanceDiagnostics(to url: URL, completion: @escaping (Result<Void, Error>) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            do { try self.performance.export(to: url); completion(.success(())) }
            catch { completion(.failure(error)) }
        }
    }
    func performanceSnapshot(completion: @escaping (ShowPerformanceReport) -> Void) {
        DispatchQueue.global(qos: .utility).async { completion(self.performance.report()) }
    }
    private func observePerformance(input: UInt64, route: SwitcherRoute, uptime: Double) {
        guard let awaiting = awaitingObservation[route], awaiting.input == input,
              commandDispatch.permitsObservation(id: awaiting.id, route: route, capturedAt: uptime) else { return }
        performance.append(.init(stage: .observed, uptime: uptime, commandID: awaiting.id, route: route, inputID: input,
                                 showFrame: frame, milliseconds: max(0, uptime - awaiting.enqueued) * 1_000))
        awaitingObservation.removeValue(forKey: route); delayedObservationIDs.remove(awaiting.id)
        commandDispatch.remove(id: awaiting.id, route: route)
    }
    private func setInput(_ input: UInt64, on route: SwitcherRoute, snapshot: inout ATEMSnapshot) {
        switch route.kind {
        case .program: if snapshot.program.indices.contains(route.index) { snapshot.program[route.index] = input }
        case .preview: if snapshot.preview.indices.contains(route.index) { snapshot.preview[route.index] = input }
        case .aux: if snapshot.aux.indices.contains(route.index) { snapshot.aux[route.index] = input }
        }
    }
    private func consumeRoutingEvents() {
        let batch = client.drainRoutingEvents()
        if batch.droppedCount > 0 {
            performance.append(.init(stage: .routingOverflow, uptime: now, showFrame: frame, detail: "Dropped routing notifications: \(batch.droppedCount)"))
            log("ATEM routing notification queue overflow — polling fallback remains active")
        }
        for event in batch.events.sorted(by: { $0.uptime < $1.uptime }) {
            guard event.uptime.isFinite, event.uptime <= now + 0.1,
                  routingObservations[event.route].map({ event.uptime >= $0.uptime }) ?? true else { continue }
            routingObservations[event.route] = event
            observePerformance(input: event.inputID, route: event.route, uptime: event.uptime)
            if recording, event.uptime < recordingStartedAt, recordingInitialRoutes.contains(event.route), var initial = lastRecorded[event.route] {
                // A pre-segment callback delayed by a concurrent drain can
                // refine the source at the segment boundary, never its time.
                initial.input = event.inputID
                initial.descriptor = snapshot?.inputs.first { $0.id == event.inputID }
                lastRecorded[event.route] = initial
            }
            if recording, event.uptime >= recordingStartedAt {
                let position = calibratedAudioClockAnchor(at: event.uptime).framePosition
                if position.isFinite, position >= 0, position < Double(Int64.max) {
                    record(event.inputID, route: event.route, at: Int64(position.rounded(.down)))
                }
            }
            guard var updated = snapshot, let previous = updated.input(on: event.route) else { continue }
            let expected = expectedOutputs[event.route] == event.inputID
            if expected { expectedOutputs.removeValue(forKey: event.route) }
            if previous != event.inputID, !expected, !pendingOutputs.contains(event.route), project.settings.controlPermissions.permits(event.route) {
                engine.manualTakeover(at: frame, route: event.route)
                if case .paused = engine.state { invalidateOutputs() } else if project.settings.takeover == .nextCue { invalidateRoute(event.route) }
                log("Manual takeover detected on " + event.route.label)
            }
            setInput(event.inputID, on: event.route, snapshot: &updated); snapshot = updated
        }
    }
    private var currentPermissions: SwitcherControlPermissions { generationLock.lock(); defer { generationLock.unlock() }; return lockedPermissions }
    private var currentGeneration: UInt64 { generationLock.lock(); defer { generationLock.unlock() }; return outputGeneration }
    private var currentConnectionGeneration: UInt64 { generationLock.lock(); defer { generationLock.unlock() }; return connectionGeneration }
    @discardableResult private func invalidateConnection() -> UInt64 {
        generationLock.lock(); connectionGeneration &+= 1; let value = connectionGeneration; generationLock.unlock()
        reconnecting = false; connecting = false; reconnectShouldArm = false; pollInFlight = false; metadataRefreshRequested = false
        routingObservations.removeAll(); awaitingObservation.removeAll(); delayedObservationIDs.removeAll(); commandDispatch.removeAll()
        return value
    }
    private func invalidateOutputs() { generationLock.lock(); outputGeneration &+= 1; generationLock.unlock(); pendingOutputs.removeAll(); pendingOutputTokens.removeAll(); expectedOutputs.removeAll(); awaitingObservation.removeAll(); delayedObservationIDs.removeAll(); commandDispatch.removeAll(); cameraChoices.removeAll(); offeredCameraChoices.removeAll() }
    private func routeGeneration(_ route: SwitcherRoute) -> UInt64 { generationLock.lock(); defer { generationLock.unlock() }; return routeGenerations[route] ?? 0 }
    private func invalidateRoute(_ route: SwitcherRoute) { generationLock.lock(); routeGenerations[route, default: 0] &+= 1; generationLock.unlock(); pendingOutputs.remove(route); pendingOutputTokens.removeValue(forKey: route); expectedOutputs.removeValue(forKey: route); if let pending = awaitingObservation.removeValue(forKey: route) { delayedObservationIDs.remove(pending.id); commandDispatch.remove(id: pending.id, route: route) } }
    private func publish() {
        refreshCameraChoices()
        let showRunning = running || monitoringLTC || usingLTC || recording || engine.state.isArmed
        if showRunning, showActivity == nil { showActivity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical], reason: "KosaEdit show clock and control") }
        else if !showRunning, let activity = showActivity { ProcessInfo.processInfo.endActivity(activity); showActivity = nil }
        let state: String
        switch engine.state { case .disarmed: state = "Disarmed"; case .armed: state = "Armed"; case .paused(let reason): state = reason }
        let adjusted = Timecode.advancing(frame, by: Int64(project.settings.offsetFrames), rate: project.frameRate)
        var activeIDs: Set<UUID> = []
        if project.settings.autoScene {
            for sceneID in sceneShotCoverageIndex.candidateSceneIDs(at: adjusted) {
                if let index = sceneShotIndexes[sceneID] { activeIDs.formUnion(index.activeIDs(at: adjusted)) }
            }
        } else { activeIDs = engine.selectedSceneID.flatMap { sceneShotIndexes[$0]?.activeIDs(at: adjusted) } ?? [] }
        let signalPresent = monitoringLTC && lastLTCReceipt.map { now - $0 <= max(0.04, project.settings.ltcTimeoutSeconds) } == true
        let timestamp = now
        var origin = timestamp
        if usingLTC && running {
            let framesPerSecond = project.frameRate.actual * playbackSpeed
            let elapsedFrames = max(0, Int64((baseSubframe + max(0, timestamp - baseTime) * framesPerSecond).rounded(.down)))
            let cycles = elapsedFrames / project.frameRate.framesPerDay
            let distance = Timecode.forwardDistance(from: baseFrame, to: frame, rate: project.frameRate)
            origin = baseTime + (Double(cycles * project.frameRate.framesPerDay + distance) - baseSubframe) / framesPerSecond
            // A publish can land between a day rollover and the next 5 ms tick.
            // The previous frame belongs to the previous cycle, not tomorrow.
            if origin > timestamp + 0.000_001 { origin -= Double(project.frameRate.framesPerDay) / framesPerSecond }
        }
        let visualPosition: Double? = usingLTC ? nil : (running ? projectedPosition(at: timestamp) : Double(baseFrame) + baseSubframe)
        onUpdate?(.init(frame: frame, state: state, clock: clockLabel, snapshot: snapshot, message: nil, activeShotIDs: activeIDs, ltcActive: usingLTC, running: running, recording: recording, receivedLTCFrame: signalPresent ? lastLTCFrame : nil, connecting: connecting || reconnecting, ltcMonitoring: monitoringLTC, ltcSignalPresent: signalPresent, connectedAt: connectedAt, lastSuccessfulPollAt: lastSuccessfulPollAt, lastConnectionError: lastConnectionError, projectID: project.id, sampledAt: origin, receivedLTCSampledAt: signalPresent ? lastLTCTime : nil, frameRate: project.frameRate, cameraChoices: cameraChoices, cameraChoiceSelections: cameraChoiceSelections, playbackSpeed: playbackSpeed, basePlaybackSpeed: basePlaybackSpeed, transportCommandID: transportCommandID, visualPosition: visualPosition, recordingCommandID: recordingCommandID, documentSessionID: documentSessionID))
    }
    private func log(_ text: String) { onLog?(text) }
}
