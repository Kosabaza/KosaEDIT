import Foundation

/// The show clock remains authoritative. Native media owns a continuous stream:
/// decoder delay is not a reason to restart that stream or repeatedly change
/// its audio processing rate. Native playback retains the operator's exact
/// requested rate until a transport command or a genuine show-clock jump.
public struct ReferenceMediaSynchronization: Sendable {
    public struct Decision: Equatable, Sendable {
        public var seek: Double?
        public var rate: Double?
        public init(seek: Double? = nil, rate: Double? = nil) { self.seek = seek; self.rate = rate }
    }
    private var needsAlignment = true
    private var wasRunning = false
    private var lastRate = 1.0
    private var lastDesired: Double?
    private var lastSampleTime: Double?

    public init() {}
    public mutating func reset() { self = .init() }
    public mutating func seekStarted(at _: Double) { needsAlignment = false }
    /// A completed decoder seek cannot start a drift-correction cycle. The
    /// caller retains this hook alongside seekStarted for its async lifecycle.
    public mutating func seekFinished(at _: Double) {}

    public mutating func plan(desired: Double?, current: Double, running: Bool, rate: Double,
                              nativePlayback: Bool, frameRate: Double, ready: Bool,
                              seekPending: Bool, forceSeek: Bool, now: Double,
                              decoderPlaying _: Bool = true) -> Decision {
        guard now.isFinite, frameRate.isFinite, frameRate > 0, rate.isFinite, rate != 0 else { return .init(rate: 0) }
        guard let desired, desired.isFinite, desired >= 0 else {
            needsAlignment = true; wasRunning = false; lastDesired = nil; lastSampleTime = nil
            return .init(rate: 0)
        }
        let started = running && !wasRunning
        let directionChanged = (rate < 0) != (lastRate < 0)
        var clockJump = false
        if running, wasRunning, let previous = lastDesired, let timestamp = lastSampleTime {
            let elapsed = max(0, now - timestamp), movement = desired - previous
            let predicted = elapsed * lastRate
            clockJump = abs(movement) > 0.25 && abs(movement - predicted) > max(0.25, abs(predicted) * 0.1)
        }
        wasRunning = running; lastRate = rate
        lastDesired = desired; lastSampleTime = now
        guard ready else { return .init() }
        if forceSeek || clockJump {
            return .init(seek: desired, rate: running && nativePlayback ? rate : 0)
        }
        // K and deliberate J/L rate changes remain immediate during a seek.
        guard !seekPending else {
            return .init(rate: running && nativePlayback ? rate : 0)
        }
        let drift = desired - current
        if !running || !nativePlayback {
            let needsSeek = needsAlignment || !current.isFinite || abs(drift) > 0.5 / frameRate
            return .init(seek: needsSeek ? desired : nil, rate: 0)
        }
        if (needsAlignment || started || directionChanged) && (!current.isFinite || abs(drift) > 2 / frameRate) {
            return .init(seek: desired, rate: rate)
        }
        needsAlignment = false
        // Audio-clock drift and imprecise decoder samples are diagnostics,
        // including while following LTC. A fractional rate correction can
        // continually rebuild pitch processing even without any hard seek.
        // The adapter applies this request only when the transport changes;
        // buffer recovery is owned by the player's continuous stream.
        return .init(rate: rate)
    }
}
