import Foundation

/// A viewport grid has a fixed drawing budget. Dense beat grids retain an
/// integer multiple of the original beat spacing, keeping ordinary beats and
/// their phase intact without drawing thousands of indistinguishable lines.
public struct TimelineGridPlan: Equatable, Sendable {
    public let firstPixel: Double
    public let stepPixels: Double
    public let count: Int
    private let origin: Double

    public init?(pixels: Range<Double>, pixelsPerSecond: Double, intervalSeconds: Double,
                 minimumPixelSpacing: Double = 6, maximumLineCount: Int = 2048) {
        guard pixels.lowerBound.isFinite, pixels.upperBound.isFinite,
              pixels.upperBound > pixels.lowerBound, pixelsPerSecond.isFinite, pixelsPerSecond > 0,
              intervalSeconds.isFinite, intervalSeconds > 0,
              minimumPixelSpacing.isFinite, minimumPixelSpacing > 0 else { return nil }
        let width = pixels.upperBound - pixels.lowerBound
        guard width.isFinite else { return nil }
        let limit = min(4096, max(3, maximumLineCount))
        let minimum = max(minimumPixelSpacing, width / Double(limit - 2))
        let original = intervalSeconds * pixelsPerSecond
        guard original.isFinite, original > 0 else { return nil }
        let multiple = max(1, (minimum / original).rounded(.up))
        let spacing = multiple.isFinite ? original * multiple : minimum
        guard spacing.isFinite, spacing > 0 else { return nil }
        let first = floor(max(0, pixels.lowerBound) / spacing) * spacing
        let intervals = floor((pixels.upperBound - first) / spacing)
        guard first.isFinite, intervals.isFinite, intervals >= 0 else { return nil }
        firstPixel = first; stepPixels = spacing
        count = min(limit, Int(min(Double(limit - 1), intervals)) + 1)
        origin = pixels.lowerBound
    }

    /// Pixel position relative to the viewport, rather than the entire song.
    public func pixel(at index: Int) -> Double { (firstPixel - origin) + Double(index) * stepPixels }
}

public enum TimelineBeatGrid {
    public static func intervalSeconds(bpm: Double) -> Double? {
        guard bpm.isFinite, bpm > 0 else { return nil }
        return 60 / max(1, bpm)
    }

    /// Beat snapping below one timecode frame cannot represent additional
    /// positions. Use the actual frame grid instead of dividing by tiny beats.
    public static func frameDelta(pixels: Double, pixelsPerSecond: Double, rate: FrameRate,
                                  bpm: Double, snapToBeat: Bool) -> Int64? {
        guard pixels.isFinite, pixelsPerSecond.isFinite, pixelsPerSecond > 0 else { return nil }
        let raw = pixels / pixelsPerSecond * rate.actual
        guard raw.isFinite else { return nil }
        let value: Double
        let beat = bpm.isFinite && bpm > 0 ? rate.actual * 60 / max(1, bpm) : 0
        if snapToBeat, beat >= 1 {
            value = (raw / beat).rounded() * beat
        } else { value = raw.rounded() }
        guard value.isFinite, value >= Double(Int64.min), value < Double(Int64.max) else { return nil }
        return Int64(value)
    }
}
