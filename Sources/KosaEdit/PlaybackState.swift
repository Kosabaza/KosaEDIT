import Foundation
import Combine
import KosaCore

/// High frequency clock samples have their own observation boundary. A frame
/// must never invalidate the editor, inspector, menus or project validation.
@MainActor final class PlaybackState: ObservableObject {
    struct Sample: Equatable {
        var frame: Int64
        var receivedLTCFrame: Int64?
        /// Monotonic origin of `frame`, supplied by the show clock rather than
        /// the time at which a delayed main-queue callback happened to arrive.
        var sampledAt: Double
        var receivedLTCSampledAt: Double?
        var running: Bool
        var rate: FrameRate
        var playbackSpeed: Double = 1
        /// Exact manual clock phase; absent in legacy/LTC integer samples.
        var visualPosition: Double? = nil

        func visualFrame(at uptime: Double) -> Double {
            let position = visualPosition.flatMap { $0.isFinite ? $0 : nil } ?? Double(frame)
            guard running else { return position }
            let horizon = max(2 / rate.actual, 2.0 / 30)
            let elapsed = min(horizon, max(0, uptime - sampledAt))
            let speed = TimelinePlaybackSpeed.validSignedOrNormal(playbackSpeed)
            let value = position + elapsed * rate.actual * speed
            if speed < 0 { return max(0, min(Double(rate.framesPerDay) - 0.000_001, value)) }
            return value.truncatingRemainder(dividingBy: Double(rate.framesPerDay))
        }
        func displayFrame(at uptime: Double) -> Int64 { Int64(visualFrame(at: uptime).rounded(.down)) }
    }

    @Published private(set) var sample = Sample(frame: 90_000, receivedLTCFrame: nil,
        sampledAt: ProcessInfo.processInfo.systemUptime, receivedLTCSampledAt: nil, running: false, rate: .fps25)

    func apply(_ value: Sample) {
        // Idle producers can send diagnostics periodically without repainting
        // a stopped clock just because the sample timestamp changed.
        if !value.running && !sample.running && value.frame == sample.frame &&
            value.receivedLTCFrame == sample.receivedLTCFrame && value.rate == sample.rate &&
            value.playbackSpeed == sample.playbackSpeed && value.visualPosition == sample.visualPosition { return }
        guard value != sample else { return }
        sample = value
    }
    func setFrame(_ value: Int64) {
        var next = sample; next.frame = value; next.visualPosition = nil; next.sampledAt = ProcessInfo.processInfo.systemUptime; apply(next)
    }
    func setReceivedFrame(_ value: Int64?) {
        var next = sample; next.receivedLTCFrame = value
        next.receivedLTCSampledAt = value == nil ? nil : ProcessInfo.processInfo.systemUptime; apply(next)
    }
    func setRate(_ value: FrameRate) {
        guard sample.rate != value else { return }
        var next = sample; next.rate = value; next.visualPosition = nil; next.sampledAt = ProcessInfo.processInfo.systemUptime; apply(next)
    }
    func setRunning(_ value: Bool) {
        guard sample.running != value else { return }
        var next = sample
        let timestamp = ProcessInfo.processInfo.systemUptime
        if next.running {
            let position = next.visualFrame(at: timestamp)
            next.frame = Int64(position.rounded(.down)); next.visualPosition = position
        }
        next.running = value; next.sampledAt = timestamp; apply(next)
    }
}

/// Cue summaries publish only when the upcoming take changes, including seeks
/// across gaps where the set of active shots can remain empty.
@MainActor final class CueSummaryState: ObservableObject {
    @Published private(set) var next: Shot?
    func setNext(_ value: Shot?) { if next != value { next = value } }
}
