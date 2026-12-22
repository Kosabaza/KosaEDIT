import Foundation

public struct HyperDeckChaseConfiguration: Codable, Equatable, Sendable {
    public enum Target: String, Codable, CaseIterable, Sendable { case timeline, clip }
    public var target: Target
    public var clipID: Int
    public var projectAnchorFrame: Int64
    public var deckAnchorFrame: Int64
    public var offsetFrames: Int64
    public var toleranceFrames: Int
    public var correctionInterval: Double
    public init(target: Target = .timeline, clipID: Int = 1, projectAnchorFrame: Int64 = 0, deckAnchorFrame: Int64 = 0,
                offsetFrames: Int64 = 0, toleranceFrames: Int = 8, correctionInterval: Double = 2) {
        self.target = target; self.clipID = clipID; self.projectAnchorFrame = projectAnchorFrame; self.deckAnchorFrame = deckAnchorFrame
        self.offsetFrames = offsetFrames; self.toleranceFrames = toleranceFrames; self.correctionInterval = correctionInterval
    }
    enum CodingKeys: String, CodingKey { case target, clipID, projectAnchorFrame, deckAnchorFrame, offsetFrames, toleranceFrames, correctionInterval }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        target = try c.decodeIfPresent(Target.self, forKey: .target) ?? .timeline
        clipID = try c.decodeIfPresent(Int.self, forKey: .clipID) ?? 1
        projectAnchorFrame = try c.decodeIfPresent(Int64.self, forKey: .projectAnchorFrame) ?? 0
        deckAnchorFrame = try c.decodeIfPresent(Int64.self, forKey: .deckAnchorFrame) ?? 0
        offsetFrames = try c.decodeIfPresent(Int64.self, forKey: .offsetFrames) ?? 0
        toleranceFrames = try c.decodeIfPresent(Int.self, forKey: .toleranceFrames) ?? 8
        correctionInterval = try c.decodeIfPresent(Double.self, forKey: .correctionInterval) ?? 2
    }
    public var normalized: Self {
        .init(target: target, clipID: max(1, clipID), projectAnchorFrame: min(10_000_000, max(0, projectAnchorFrame)),
              deckAnchorFrame: min(10_000_000, max(0, deckAnchorFrame)), offsetFrames: min(10_000_000, max(-10_000_000, offsetFrames)),
              toleranceFrames: min(250, max(1, toleranceFrames)), correctionInterval: correctionInterval.isFinite ? min(30, max(0.5, correctionInterval)) : 2)
    }
}

/// Immutable show-clock sample, independent of the view tree. Does not authorize recording.
public struct HyperDeckTimelineSample: Equatable, Sendable {
    public var frame: Int64
    public var rate: FrameRate
    public var running: Bool
    public var speed: Double
    public var sampledAt: Double
    public var documentSessionID: UUID
    public init(frame: Int64, rate: FrameRate, running: Bool, speed: Double, sampledAt: Double, documentSessionID: UUID) {
        self.frame = frame; self.rate = rate; self.running = running; self.speed = speed; self.sampledAt = sampledAt; self.documentSessionID = documentSessionID
    }
}

/// State-transition planner. Stable running samples do not emit per-frame seeks.
public struct HyperDeckChasePlanner: Sendable {
    private var previous: HyperDeckTimelineSample?
    private var lastCorrection = -Double.infinity
    private var outsideMapping = false
    public init() {}
    public mutating func reset() { self = .init() }
    public mutating func commands(sample: HyperDeckTimelineSample, configuration: HyperDeckChaseConfiguration,
                                  deckPosition: Double?, now: Double) -> [HyperDeckCommand] {
        guard sample.speed.isFinite, sample.sampledAt.isFinite, now.isFinite, now >= sample.sampledAt - 0.1, now - sample.sampledAt < 2,
              sample.frame >= 0, sample.frame <= 10_000_000, (0.25...8).contains(abs(sample.speed)) else { return [] }
        let c = configuration.normalized
        let elapsed = sample.running ? min(0.5, max(0, now - sample.sampledAt)) * sample.rate.actual * sample.speed : 0
        let position = Double(c.deckAnchorFrame) + Double(sample.frame - c.projectAnchorFrame) + Double(c.offsetFrames) + elapsed
        guard position >= 0, position <= 10_000_000 else {
            previous = nil
            if !outsideMapping { outsideMapping = true; return [.stop] }
            return []
        }
        outsideMapping = false
        let target = Int64(position.rounded(.down))
        let seek: HyperDeckCommand = c.target == .clip ? .gotoClipFrame(clipID: c.clipID, frame: target) : .gotoTimelineFrame(target)
        let speed = Int((sample.speed * 100).rounded())
        let play: HyperDeckCommand = .play(speed: speed, loop: false, singleClip: c.target == .clip)
        let first = previous == nil || previous?.documentSessionID != sample.documentSessionID || previous?.rate != sample.rate
        let runningChanged = previous?.running != sample.running
        let speedChanged = previous?.speed != sample.speed
        var discontinuity = false
        if let old = previous, !first {
            let dt = sample.sampledAt - old.sampledAt
            let expected = Double(old.frame) + (old.running ? max(0, dt) * old.rate.actual * old.speed : 0)
            discontinuity = dt < 0 || abs(Double(sample.frame) - expected) > Double(max(3, c.toleranceFrames))
        }
        previous = sample
        if first || discontinuity || runningChanged {
            lastCorrection = now
            return sample.running ? [seek, play] : [.stop, seek]
        }
        if sample.running && speedChanged { return [play] }
        // Corrections use fresh deck telemetry only. A paused clock never repeatedly seeks.
        if sample.running, let deckPosition, deckPosition.isFinite,
           abs(position - deckPosition) > Double(c.toleranceFrames), now - lastCorrection >= c.correctionInterval {
            lastCorrection = now; return [seek, play]
        }
        return []
    }
}
