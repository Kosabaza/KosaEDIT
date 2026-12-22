import Foundation

public enum TimelineShuttleCommand: Equatable, Sendable {
    case reverse, pause, forward
}

public enum TimelineShuttle {
    public static let speeds: [Double] = [1, 1.25, 1.5, 2, 3, 4, 6, 8]

    public static func nextRate(_ command: TimelineShuttleCommand, currentRate: Double, running: Bool) -> Double {
        guard command != .pause else { return 0 }
        let direction = command == .reverse ? -1.0 : 1.0
        guard running, currentRate.isFinite, currentRate != 0 else { return direction }
        let magnitude = min(TimelinePlaybackSpeed.maximum, abs(currentRate))
        if currentRate * direction < 0 {
            // The opposite shuttle key brakes accelerated playback first.
            // Only the following press at normal speed changes direction.
            guard magnitude > 1 + 0.000_001 else { return direction }
            let slower = speeds.last { $0 < magnitude - 0.000_001 } ?? 1
            return (currentRate < 0 ? -1 : 1) * slower
        }
        return direction * (speeds.first { $0 > magnitude + 0.000_001 } ?? TimelinePlaybackSpeed.maximum)
    }
}
