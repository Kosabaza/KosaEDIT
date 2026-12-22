import Foundation

public enum AutomationState: Equatable, Sendable {
    case disarmed
    case armed
    case paused(reason: String)
    public var label: String {
        switch self { case .disarmed: "DISARMED"; case .armed: "ARMED"; case .paused: "PAUSED" }
    }
    public var isArmed: Bool { if case .armed = self { return true }; return false }
}

public enum TimelinePlaybackDirection: Int, Sendable {
    case reverse = -1
    case forward = 1
}

public struct OutputIntent: Equatable, Sendable {
    public var command: SwitcherCommand
    public var shotID: UUID?
    public var frame: Int64
    public var reason: String
    public init(command: SwitcherCommand, shotID: UUID?, frame: Int64, reason: String) {
        self.command = command; self.shotID = shotID; self.frame = frame; self.reason = reason
    }
}

/// The engine produces intents only. The caller must confirm capability/mapping and dispatch them.
/// All calls belong to a single owner (normally the application's MainActor).
public final class TimelineEngine {
    public private(set) var project: ShowProject
    public private(set) var state: AutomationState = .disarmed
    public private(set) var currentFrame: Int64 = 0
    public private(set) var playbackDirection: TimelinePlaybackDirection = .forward
    /// Changes when a new pass or control topology invalidates live answers.
    /// Descriptive edits and recording a source choice preserve this revision.
    public private(set) var cameraChoiceRevision: UInt64 = 0
    public var selectedSceneID: UUID? { didSet { if selectedSceneID != oldValue { rebuildLanes() } } }
    private var lastFrame: Int64?
    private var emitted: Set<UUID> = []
    private var activeByRoute: [SwitcherRoute: UUID] = [:]
    private var gapRoutes: Set<SwitcherRoute> = []
    private var waitingForCue: [SwitcherRoute: Int64] = [:]
    private var waitingShotIDs: [SwitcherRoute: UUID] = [:]
    private var lanes: [SwitcherRoute: [Shot]] = [:]
    private var laneCandidateIndexes: [SwitcherRoute: Int] = [:]
#if DEBUG
    private(set) var laneBinarySearchCount: UInt64 = 0
    private(set) var laneCacheHitCount: UInt64 = 0
#endif
    private var orderedRoutes: [SwitcherRoute] = []
    private var sourceInputs: [Int: UInt64] = [:]
    private var cameraChoiceShots: [UUID: Shot] = [:]
    private var cameraChoices: [UUID: Int] = [:]
    private struct SceneLanes {
        var inputShots: [Shot]
        let day: Int64
        let revision: UInt64
        let lanes: [SwitcherRoute: [Shot]]
    }
    private struct LaneComponent: Equatable { let sceneID: UUID; let revision: UInt64 }
    private var sceneLanes: [UUID: SceneLanes] = [:]
    private var laneRevision: UInt64 = 0
    private var components: [LaneComponent] = []
    private var cachedValidation: [ProjectValidationIssue]?
    private var validationProject: ShowProject?

    public init(project: ShowProject) { self.project = project; self.selectedSceneID = project.scenes.first?.id; rebuildLanes() }
    public func update(project: ShowProject) {
        if self.project.id != project.id || self.project.frameRate != project.frameRate || self.project.settings.offsetFrames != project.settings.offsetFrames {
            clearCameraChoices()
        }
        if cachedValidation != nil && !validationEquivalent(validationProject ?? self.project, project) { cachedValidation = nil; validationProject = nil }
        self.project = project
        if !project.scenes.contains(where: { $0.id == selectedSceneID }) { selectedSceneID = project.scenes.first?.id }
        rebuildLanes()
        if state.isArmed, let error = validation().first(where: { $0.severity == .error }) {
            state = .paused(reason: "Project validation: \(error.message)")
        }
    }
    public func disarm() { state = .disarmed; resetPass() }
    public func pause(reason: String) { if state != .disarmed { state = .paused(reason: reason) } }

    /// Selects a source for a future cue in the current armed pass. The caller
    /// owns its prompt deadline/epoch; this final guard rejects answers after
    /// a take/disarm and verifies that the configured alternative still exists.
    @discardableResult public func setCameraChoice(sourceID: Int, forShotID shotID: UUID) -> Bool {
        guard state.isArmed, playbackDirection == .forward, let shot = cameraChoiceShots[shotID],
              currentFrame < shot.startFrame, !emitted.contains(shotID),
              sourceID == shot.sourceID || sourceID == shot.alternativeSourceID,
              sourceInputs[sourceID] != nil else { return false }
        cameraChoices[shotID] = sourceID
        return true
    }
    public func choiceSourceID(forShotID shotID: UUID) -> Int? { cameraChoices[shotID] }

    @discardableResult public func arm(at frame: Int64, direction: TimelinePlaybackDirection = .forward) -> [OutputIntent] {
        playbackDirection = direction
        resetPass(); currentFrame = adjusted(frame)
        if let error = validation().first(where: { $0.severity == .error }) {
            state = .paused(reason: "Project validation: \(error.message)")
            return []
        }
        state = .armed
        return evaluate(frame: adjusted(frame), reason: "Arm / chase")
    }
    @discardableResult public func resume(at frame: Int64, direction: TimelinePlaybackDirection = .forward) -> [OutputIntent] {
        arm(at: frame, direction: direction)
    }

    /// A seek only issues commands at its destination, never all the cues crossed along the way.
    @discardableResult public func seek(to frame: Int64) -> [OutputIntent] {
        clearCameraChoices()
        currentFrame = adjusted(frame)
        guard state != .disarmed else { lastFrame = currentFrame; return [] }
        switch project.settings.seek {
        case .ask:
            state = .paused(reason: "Timecode jumped to \(Timecode.format(currentFrame, rate: project.frameRate)); operator resume required")
            lastFrame = currentFrame
            return []
        case .chase:
            guard state.isArmed else { lastFrame = currentFrame; return [] }
            resetPass()
            return evaluate(frame: currentFrame, reason: "Seek / chase")
        }
    }

    @discardableResult public func tick(frame: Int64, discontinuity: Bool = false, direction: TimelinePlaybackDirection = .forward) -> [OutputIntent] {
        let target = adjusted(frame)
        currentFrame = target
        let directionChanged = playbackDirection != direction
        if directionChanged {
            playbackDirection = direction
            lastFrame = nil; emitted.removeAll(); activeByRoute.removeAll(); gapRoutes.removeAll()
            clearCameraChoices()
        }
        guard state.isArmed else { return [] }
        if discontinuity { return seek(to: frame) }
        if directionChanged { return evaluate(frame: target, reason: "Playback direction / chase", cutOnly: true) }
        if direction == .reverse {
            guard target != lastFrame else { return [] }
            return evaluate(frame: target, reason: "Reverse timeline cue")
        }
        if let previous = lastFrame, target < previous {
            // A normal midnight rollover starts a new pass; other reverse motion is an explicit seek.
            let margin = Int64(project.frameRate.nominal * 2)
            if previous >= project.frameRate.framesPerDay - margin && target < margin { resetPass() }
            else { return seek(to: frame) }
        }
        guard target != lastFrame else { return [] }
        return evaluate(frame: target, reason: "Timeline cue")
    }

    public func manualTakeover(at frame: Int64, route: SwitcherRoute? = nil) {
        guard state.isArmed else { return }
        switch project.settings.takeover {
        case .pause: state = .paused(reason: "Manual takeover; operator resume required")
        case .ignore: break
        case .nextCue:
            let routes = route.map { [$0] } ?? orderedRoutes
            let target = adjusted(frame)
            for route in routes {
                waitingForCue[route] = target
                waitingShotIDs.removeValue(forKey: route)
                if let lane = lanes[route] {
                    let index = candidateIndex(in: lane, route: route, frame: target)
                    if index >= 0, target < lane[index].endFrame { waitingShotIDs[route] = lane[index].id }
                }
            }
        }
    }

    private func adjusted(_ frame: Int64) -> Int64 { Timecode.advancing(frame, by: Int64(project.settings.offsetFrames), rate: project.frameRate) }
    private func resetPass() {
        lastFrame = nil; emitted.removeAll(); activeByRoute.removeAll(); gapRoutes.removeAll(); waitingForCue.removeAll(); waitingShotIDs.removeAll()
        clearCameraChoices()
    }
    private func clearCameraChoices() { cameraChoices.removeAll(); cameraChoiceRevision &+= 1 }
    private func rebuildLanes() {
        let scenes: [ShowScene]
        if project.settings.autoScene { scenes = project.scenes }
        else { scenes = project.scenes.filter { $0.id == selectedSceneID } }
        let day = project.frameRate.framesPerDay
        let IDs = Set(project.scenes.map(\.id)); sceneLanes = sceneLanes.filter { IDs.contains($0.key) }
        var updated: [LaneComponent] = []; updated.reserveCapacity(scenes.count)
        for scene in scenes {
            if var cached = sceneLanes[scene.id], cached.day == day, schedulingEquivalent(cached.inputShots, scene.shots) {
                // Keep the latest input identity even for descriptions-only
                // changes, while retaining the existing sorted control lanes.
                cached.inputShots = scene.shots; sceneLanes[scene.id] = cached
            } else {
                let valid = scene.shots.filter { $0.enabled && $0.startFrame >= 0 && $0.durationFrames > 0 && $0.durationFrames <= day - min($0.startFrame, day) }
                laneRevision &+= 1
                let sorted = Dictionary(grouping: valid, by: \.route).mapValues { $0.sorted(by: precedes) }
                sceneLanes[scene.id] = .init(inputShots: scene.shots, day: day, revision: laneRevision, lanes: sorted)
            }
            if let cached = sceneLanes[scene.id] { updated.append(.init(sceneID: scene.id, revision: cached.revision)) }
        }
        if updated != components {
            clearCameraChoices()
            components = updated
            var merged: [SwitcherRoute: [Shot]] = [:]
            for component in updated {
                guard let cached = sceneLanes[component.sceneID] else { continue }
                for (route, shots) in cached.lanes {
                    if merged[route]?.isEmpty != false { merged[route] = shots }
                    else if let tail = merged[route]?.last, let head = shots.first, !precedes(head, tail) {
                        // A normal setlist has consecutive songs. Appending
                        // their sorted lanes needs no per-shot comparisons.
                        merged[route, default: []].append(contentsOf: shots)
                    } else { merged[route] = merge(merged[route] ?? [], shots) }
                }
            }
            lanes = merged
            laneCandidateIndexes.removeAll(keepingCapacity: true)
            if playbackDirection == .reverse { activeByRoute.removeAll(); gapRoutes.removeAll() }
            orderedRoutes = lanes.keys.sorted { ($0.kind.rawValue, $0.index) < ($1.kind.rawValue, $1.index) }
            cameraChoiceShots = Dictionary(lanes.values.flatMap { $0 }.filter {
                $0.route.kind == .program && $0.alternativeSourceID != nil
            }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        }
        let updatedInputs = Dictionary(project.sources.map { ($0.id, $0.inputID) }, uniquingKeysWith: { first, _ in first })
        if sourceInputs != updatedInputs {
            clearCameraChoices()
            if playbackDirection == .reverse { activeByRoute.removeAll(); gapRoutes.removeAll() }
        }
        sourceInputs = updatedInputs
    }
    private func precedes(_ lhs: Shot, _ rhs: Shot) -> Bool {
        lhs.startFrame == rhs.startFrame ? lhs.id.uuidString < rhs.id.uuidString : lhs.startFrame < rhs.startFrame
    }
    private func merge(_ lhs: [Shot], _ rhs: [Shot]) -> [Shot] {
        var result: [Shot] = []; result.reserveCapacity(lhs.count + rhs.count)
        var left = 0, right = 0
        while left < lhs.count && right < rhs.count {
            if precedes(rhs[right], lhs[left]) { result.append(rhs[right]); right += 1 }
            else { result.append(lhs[left]); left += 1 }
        }
        result.append(contentsOf: lhs[left...]); result.append(contentsOf: rhs[right...])
        return result
    }
    private func schedulingEquivalent(_ lhs: [Shot], _ rhs: [Shot]) -> Bool {
        if lhs == rhs { return true }
        guard lhs.count == rhs.count else { return false }
        return zip(lhs, rhs).allSatisfy { a, b in
            a.id == b.id && a.sourceID == b.sourceID && a.alternativeSourceID == b.alternativeSourceID && a.cameraChoiceLeadSeconds == b.cameraChoiceLeadSeconds && a.startFrame == b.startFrame && a.durationFrames == b.durationFrames &&
            a.transition == b.transition && a.transitionFrames == b.transitionFrames && a.route == b.route && a.enabled == b.enabled && a.macroIndex == b.macroIndex
        }
    }
    private func validation() -> [ProjectValidationIssue] {
        if let cachedValidation { return cachedValidation }
        let result = ProjectIO.validate(project); cachedValidation = result; validationProject = project; return result
    }
    /// Mirrors the inputs read by ProjectIO.validate. Labels can be ignored
    /// only for a cached error-free result: renaming cannot introduce errors.
    /// New topology or extended ranges invalidate. Trims contained in the
    /// validated intervals preserve the overlap proof; descriptions/media paths
    /// must not sort/validate a 40,000-cue show on the 5 ms clock queue.
    private func validationEquivalent(_ lhs: ShowProject, _ rhs: ShowProject) -> Bool {
        guard lhs.schemaVersion == rhs.schemaVersion, lhs.frameRate == rhs.frameRate,
              lhs.settings.autoScene == rhs.settings.autoScene,
              lhs.settings.ltcTimeoutSeconds == rhs.settings.ltcTimeoutSeconds,
              lhs.settings.holdoverLimitSeconds == rhs.settings.holdoverLimitSeconds,
              lhs.sources.map(\.id) == rhs.sources.map(\.id), lhs.scenes.count == rhs.scenes.count else { return false }
        let labelsMatter = cachedValidation?.contains(where: { $0.severity == .error }) != false
        let knownSources = Set(rhs.sources.map(\.id))
        for (a, b) in zip(lhs.scenes, rhs.scenes) {
            guard a.id == b.id, (!labelsMatter || a.name == b.name), a.startFrame == b.startFrame, a.durationFrames == b.durationFrames,
                  (a.bpm.isFinite && a.bpm > 0) == (b.bpm.isFinite && b.bpm > 0),
                  labelsMatter ? a.effectiveVideoClip?.validSourceRange == b.effectiveVideoClip?.validSourceRange : b.effectiveVideoClip?.validSourceRange != false else { return false }
            if labelsMatter {
                guard schedulingEquivalent(a.shots, b.shots), zip(a.shots, b.shots).allSatisfy({ $0.title == $1.title }), a.markers.count == b.markers.count,
                      zip(a.markers, b.markers).allSatisfy({ $0.frame == $1.frame && $0.title == $1.title }) else { return false }
            } else {
                guard errorFreeShotsRemainValid(a.shots, b.shots, sources: knownSources) else { return false }
                // Added/moved markers can reuse an error-free result only if
                // every marker still lies inside the unchanged scene range.
                guard b.durationFrames > 0, b.startFrame <= Int64.max - b.durationFrames else { return false }
                let end = b.startFrame + b.durationFrames
                guard b.markers.allSatisfy({ $0.frame >= b.startFrame && $0.frame < end }) else { return false }
            }
        }
        return true
    }
    private func errorFreeShotsRemainValid(_ lhs: [Shot], _ rhs: [Shot], sources: Set<Int>) -> Bool {
        if lhs == rhs { return true }
        guard lhs.count == rhs.count else { return false }
        return zip(lhs, rhs).allSatisfy { a, b in
            // Intervals contained in the last validated range preserve range
            // and overlap checks, including trimming and then restoring a cue.
            // Extensions/new IDs/routes/enabled changes use the full validator.
            a.id == b.id && b.durationFrames > 0 && b.startFrame >= a.startFrame && b.startFrame <= a.endFrame && b.durationFrames <= a.endFrame - b.startFrame && a.route == b.route && a.enabled == b.enabled &&
            sources.contains(b.sourceID) && (b.alternativeSourceID.map { sources.contains($0) && $0 != b.sourceID && b.route.kind == .program } ?? true) &&
            b.cameraChoiceLeadSeconds.isFinite && (0...120).contains(b.cameraChoiceLeadSeconds) &&
            (b.macroIndex == nil || b.macroIndex! >= 0) && b.transitionFrames >= 0 &&
            (b.transition == .cut || (b.transitionFrames > 0 && b.route.kind == .program))
        }
    }
    /// Most clock ticks remain between the same two cue starts. Retain that
    /// interval, including gaps, and search the lane only after a boundary.
    private func candidateIndex(in lane: [Shot], route: SwitcherRoute, frame: Int64) -> Int {
        if let index = laneCandidateIndexes[route] {
            if index < 0, lane.first.map({ frame < $0.startFrame }) ?? true {
#if DEBUG
                laneCacheHitCount &+= 1
#endif
                return -1
            }
            if lane.indices.contains(index), lane[index].startFrame <= frame,
               index + 1 == lane.count || frame < lane[index + 1].startFrame {
#if DEBUG
                laneCacheHitCount &+= 1
#endif
                return index
            }
        }
#if DEBUG
        laneBinarySearchCount &+= 1
#endif
        var lower = 0, upper = lane.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if lane[middle].startFrame <= frame { lower = middle + 1 } else { upper = middle }
        }
        let result = lower - 1
        laneCandidateIndexes[route] = result
        return result
    }
    private func evaluate(frame: Int64, reason: String, cutOnly: Bool = false) -> [OutputIntent] {
        currentFrame = frame
        let reverse = playbackDirection == .reverse
        var result: [OutputIntent] = []
        for route in orderedRoutes {
            guard let lane = lanes[route] else { continue }
            let index = candidateIndex(in: lane, route: route, frame: frame)
            let candidate = index >= 0 ? lane[index] : nil
            let active = candidate.flatMap { frame < $0.endFrame ? $0 : nil }
            if let boundary = waitingForCue[route] {
                guard let active, reverse ? active.id != waitingShotIDs[route] : active.startFrame > boundary else { continue }
                waitingForCue.removeValue(forKey: route)
                waitingShotIDs.removeValue(forKey: route)
            }
            if let active {
                gapRoutes.remove(route)
                let changed = reverse ? activeByRoute[route] != active.id : !emitted.contains(active.id)
                let sourceID = reverse ? active.sourceID : cameraChoices[active.id] ?? active.sourceID
                if changed, let input = sourceInputs[sourceID] {
                    let transition: TransitionKind = reverse || cutOnly ? .cut : active.transition
                    let transitionFrames = reverse || cutOnly ? 0 : active.transitionFrames
                    result.append(.init(command: .source(inputID: input, route: route, transition: transition, frames: transitionFrames), shotID: active.id, frame: frame, reason: reason))
                    if !reverse && !cutOnly, frame == active.startFrame, let macro = active.macroIndex {
                        result.append(.init(command: .macro(index: macro), shotID: active.id, frame: frame, reason: "Timeline boundary macro"))
                    }
                    if !reverse { emitted.insert(active.id) }
                    cameraChoices.removeValue(forKey: active.id)
                }
                activeByRoute[route] = active.id
            } else {
                activeByRoute.removeValue(forKey: route)
                if project.settings.gap == .black && !gapRoutes.contains(route) {
                    result.append(.init(command: .source(inputID: 0, route: route, transition: .cut, frames: 0), shotID: nil, frame: frame, reason: "Timeline gap / BLACK"))
                    gapRoutes.insert(route)
                }
            }
        }
        lastFrame = frame
        return result
    }
}

public enum ClockMode: String, Sendable { case idle = "No timecode", ltc = "LTC", holdover = "Internal holdover", relockPending = "LTC return pending", stopped = "Holdover expired" }
public struct ClockReading: Equatable, Sendable {
    public var frame: Int64
    public var mode: ClockMode
    public var discontinuity: Bool
    public init(frame: Int64, mode: ClockMode, discontinuity: Bool = false) { self.frame = frame; self.mode = mode; self.discontinuity = discontinuity }
}

/// Core clock policy, testable without audio hardware. `now` must be monotonic seconds.
/// On loss, time keeps advancing from the last received LTC frame. Relock policy controls recovery.
public final class ClockFollower {
    public var rate: FrameRate
    public var settings: AutomationSettings
    public private(set) var mode: ClockMode = .idle
    private var anchorFrame: Int64 = 0
    private var anchorTime: TimeInterval = 0
    private var lastLTCTime: TimeInterval?
    private var latestLTCFrame: Int64?
    private var pendingFrame: Int64?
    private var pendingTime: TimeInterval?
    private var frozenFrame: Int64?
    public init(rate: FrameRate, settings: AutomationSettings = .init()) { self.rate = rate; self.settings = settings }
    public func reset() { mode = .idle; lastLTCTime = nil; latestLTCFrame = nil; pendingFrame = nil; pendingTime = nil; frozenFrame = nil }
    @discardableResult public func receive(frame: Int64, now: TimeInterval) -> ClockReading {
        let newFrame = Timecode.normalized(frame, rate: rate)
        let predicted = poll(now: now).frame
        let wasRecovering = mode == .holdover || mode == .relockPending || mode == .stopped
        let distance = min(Timecode.forwardDistance(from: predicted, to: newFrame, rate: rate), Timecode.forwardDistance(from: newFrame, to: predicted, rate: rate))
        let jump = latestLTCFrame != nil && distance > 2
        lastLTCTime = now; latestLTCFrame = newFrame
        if wasRecovering {
            switch settings.relock {
            case .automatic: anchorFrame = newFrame; anchorTime = now; frozenFrame = nil; mode = .ltc
            case .ask: pendingFrame = newFrame; pendingTime = now; mode = .relockPending
            case .internalClock: mode = frozenFrame == nil ? .holdover : .stopped
            }
        } else { anchorFrame = newFrame; anchorTime = now; frozenFrame = nil; mode = .ltc }
        return .init(frame: mode == .ltc ? newFrame : predicted, mode: mode, discontinuity: mode == .ltc && jump)
    }
    @discardableResult public func acceptLTC(now: TimeInterval) -> ClockReading {
        if let frame = pendingFrame ?? latestLTCFrame, let time = pendingTime ?? lastLTCTime {
            anchorFrame = frame; anchorTime = time; frozenFrame = nil; mode = .ltc
            self.pendingFrame = nil; self.pendingTime = nil
        }
        return poll(now: now)
    }
    public func poll(now: TimeInterval) -> ClockReading {
        guard let lastLTCTime else { return .init(frame: 0, mode: .idle) }
        if let frozenFrame { return .init(frame: frozenFrame, mode: mode) }
        let age = max(0, now - lastLTCTime)
        if mode == .ltc && age > settings.ltcTimeoutSeconds { mode = .holdover }
        let holdoverAge = max(0, age - settings.ltcTimeoutSeconds)
        var elapsed = max(0, now - anchorTime)
        if settings.holdoverLimitSeconds > 0 && holdoverAge > settings.holdoverLimitSeconds {
            mode = .stopped
            elapsed = max(0, lastLTCTime - anchorTime) + settings.ltcTimeoutSeconds + settings.holdoverLimitSeconds
        }
        let frames = Int64(floor(elapsed * Double(rate.frameDurationDenominator) / Double(rate.frameDurationNumerator)))
        let frame = Timecode.advancing(anchorFrame, by: frames, rate: rate)
        if mode == .stopped { frozenFrame = frame }
        return .init(frame: frame, mode: mode)
    }
}
