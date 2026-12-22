import Foundation
import KosaCore

// Frozen pre-cache implementation used only to compare state and intent sequences.
final class LegacyTimelineEngine {
    public private(set) var project: ShowProject
    public private(set) var state: AutomationState = .disarmed
    public private(set) var currentFrame: Int64 = 0
    public var selectedSceneID: UUID? { didSet { if selectedSceneID != oldValue { rebuildLanes() } } }
    private var lastFrame: Int64?
    private var emitted: Set<UUID> = []
    private var activeByRoute: [SwitcherRoute: UUID] = [:]
    private var gapRoutes: Set<SwitcherRoute> = []
    private var waitingForCue: [SwitcherRoute: Int64] = [:]
    private var lanes: [SwitcherRoute: [Shot]] = [:]
    private var orderedRoutes: [SwitcherRoute] = []
    private var sourceInputs: [Int: UInt64] = [:]

    public init(project: ShowProject) { self.project = project; self.selectedSceneID = project.scenes.first?.id; rebuildLanes() }
    public func update(project: ShowProject) {
        self.project = project
        if !project.scenes.contains(where: { $0.id == selectedSceneID }) { selectedSceneID = project.scenes.first?.id }
        rebuildLanes()
        if state.isArmed, let error = ProjectIO.validate(project).first(where: { $0.severity == .error }) {
            state = .paused(reason: "Project validation: \(error.message)")
        }
    }
    public func disarm() { state = .disarmed; resetPass() }
    public func pause(reason: String) { if state != .disarmed { state = .paused(reason: reason) } }

    @discardableResult public func arm(at frame: Int64) -> [OutputIntent] {
        resetPass(); currentFrame = adjusted(frame)
        if let error = ProjectIO.validate(project).first(where: { $0.severity == .error }) {
            state = .paused(reason: "Project validation: \(error.message)")
            return []
        }
        state = .armed
        return evaluate(frame: adjusted(frame), reason: "Arm / chase")
    }
    @discardableResult public func resume(at frame: Int64) -> [OutputIntent] {
        arm(at: frame)
    }

    /// A seek only issues commands at its destination, never all the cues crossed along the way.
    @discardableResult public func seek(to frame: Int64) -> [OutputIntent] {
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

    @discardableResult public func tick(frame: Int64, discontinuity: Bool = false) -> [OutputIntent] {
        let target = adjusted(frame)
        currentFrame = target
        guard state.isArmed else { return [] }
        if discontinuity { return seek(to: frame) }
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
            for lane in routes { waitingForCue[lane] = adjusted(frame) }
        }
    }

    private func adjusted(_ frame: Int64) -> Int64 { Timecode.advancing(frame, by: Int64(project.settings.offsetFrames), rate: project.frameRate) }
    private func resetPass() {
        lastFrame = nil; emitted.removeAll(); activeByRoute.removeAll(); gapRoutes.removeAll(); waitingForCue.removeAll()
    }
    private func rebuildLanes() {
        let scenes: [ShowScene]
        if project.settings.autoScene { scenes = project.scenes }
        else { scenes = project.scenes.filter { $0.id == selectedSceneID } }
        let shots = scenes.flatMap(\.shots).filter { $0.enabled && $0.startFrame >= 0 && $0.durationFrames > 0 && $0.durationFrames <= project.frameRate.framesPerDay - min($0.startFrame, project.frameRate.framesPerDay) }
        lanes = Dictionary(grouping: shots, by: \.route).mapValues { $0.sorted { $0.startFrame == $1.startFrame ? $0.id.uuidString < $1.id.uuidString : $0.startFrame < $1.startFrame } }
        orderedRoutes = lanes.keys.sorted { ($0.kind.rawValue, $0.index) < ($1.kind.rawValue, $1.index) }
        sourceInputs = Dictionary(project.sources.map { ($0.id, $0.inputID) }, uniquingKeysWith: { first, _ in first })
    }
    private func evaluate(frame: Int64, reason: String) -> [OutputIntent] {
        currentFrame = frame
        var result: [OutputIntent] = []
        for route in orderedRoutes {
            guard let lane = lanes[route] else { continue }
            // Binary search keeps each 5ms clock tick independent of the show's total cue count.
            var lower = 0, upper = lane.count
            while lower < upper {
                let middle = lower + (upper - lower) / 2
                if lane[middle].startFrame <= frame { lower = middle + 1 } else { upper = middle }
            }
            let candidate = lower > 0 ? lane[lower - 1] : nil
            let active = candidate.flatMap { frame < $0.endFrame ? $0 : nil }
            if let boundary = waitingForCue[route] {
                guard let active, active.startFrame > boundary else { continue }
                waitingForCue.removeValue(forKey: route)
            }
            if let active {
                gapRoutes.remove(route)
                if !emitted.contains(active.id), let input = sourceInputs[active.sourceID] {
                    result.append(.init(command: .source(inputID: input, route: route, transition: active.transition, frames: active.transitionFrames), shotID: active.id, frame: frame, reason: reason))
                    if frame == active.startFrame, let macro = active.macroIndex {
                        result.append(.init(command: .macro(index: macro), shotID: active.id, frame: frame, reason: "Timeline boundary macro"))
                    }
                    emitted.insert(active.id)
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

