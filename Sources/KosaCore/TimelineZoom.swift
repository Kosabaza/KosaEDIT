import Foundation

/// Pixels per second, shared by all timeline presentations and project storage.
public enum TimelineZoom {
    public enum Command: Sendable { case zoomIn, zoomOut }
    public static let minimum = 0.000001
    public static let maximum = 160.0
    private static let step = 1.25

    public static func clamped(_ value: Double) -> Double {
        guard value.isFinite else { return 65 }
        return min(maximum, max(minimum, value))
    }

    public static func adjusted(_ value: Double, command: Command) -> Double {
        let current = clamped(value)
        return clamped(command == .zoomIn ? current * step : current / step)
    }

    public static func fitted(durationFrames: Int64, rate: FrameRate, viewportWidth: Double) -> Double {
        guard durationFrames > 0, viewportWidth.isFinite, viewportWidth > 0 else { return 65 }
        return clamped(viewportWidth / (Double(durationFrames) / rate.actual))
    }

    /// Logarithmic sliders make a multi-hour overview and frame detail reachable.
    public static func sliderPosition(_ value: Double) -> Double {
        (log(clamped(value)) - log(minimum)) / (log(maximum) - log(minimum))
    }

    public static func fromSliderPosition(_ value: Double) -> Double {
        guard value.isFinite else { return 65 }
        let position = min(1, max(0, value))
        return clamped(exp(log(minimum) + position * (log(maximum) - log(minimum))))
    }

    /// Sparse labels preserve the ruler drawing budget when the whole show fits.
    public static func rulerInterval(pixelsPerSecond: Double) -> Double {
        let target = 90 / clamped(pixelsPerSecond)
        let candidates: [Double] = [2, 5, 10, 15, 30, 60, 120, 300, 600, 900, 1800, 3600, 7200, 21600, 43200, 86400]
        return candidates.first(where: { $0 >= target }) ?? ceil(target / 86400) * 86400
    }
}
