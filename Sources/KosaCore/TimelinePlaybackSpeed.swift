import Foundation

/// Manual playback speeds are bounded independently of the project's frame
/// rate. LTC, including internal holdover, always advances at real time.
public enum TimelinePlaybackSpeed {
    public static let minimum = 0.25
    public static let maximum = 8.0
    public static let presets: [Double] = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4, 6, 8]

    public static func clamped(_ value: Double) -> Double? {
        guard value.isFinite else { return nil }
        return min(maximum, max(minimum, value))
    }

    public static func validOrNormal(_ value: Double) -> Double { clamped(value) ?? 1 }

    /// Signed transport rates use the same magnitude limits. Zero is a pause
    /// command and cannot become the clock's rate or a division denominator.
    public static func signedClamped(_ value: Double) -> Double? {
        guard value.isFinite, value != 0 else { return nil }
        return (value < 0 ? -1 : 1) * min(maximum, max(minimum, abs(value)))
    }
    public static func validSignedOrNormal(_ value: Double) -> Double { signedClamped(value) ?? 1 }
}
