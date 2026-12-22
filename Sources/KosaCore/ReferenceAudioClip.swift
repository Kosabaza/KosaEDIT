import Foundation

/// A file segment anchored to project timecode. Source coordinates stay in
/// seconds of the original recording when songs are moved or duplicated.
public struct ReferenceAudioClip: Codable, Equatable, Sendable {
    public var path: String
    public var sourceInSeconds: Double
    public var sourceOutSeconds: Double?
    public var timelineStartFrame: Int64
    public init(path: String, sourceInSeconds: Double = 0, sourceOutSeconds: Double? = nil, timelineStartFrame: Int64) {
        self.path = path; self.sourceInSeconds = sourceInSeconds
        self.sourceOutSeconds = sourceOutSeconds; self.timelineStartFrame = timelineStartFrame
    }
    public var validSourceRange: Bool {
        !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && timelineStartFrame >= 0 &&
        sourceInSeconds.isFinite && sourceInSeconds >= 0 &&
        (sourceOutSeconds.map { $0.isFinite && $0 > sourceInSeconds } ?? true)
    }
    public func timelineRange(in scene: ShowScene, rate: FrameRate, assetDurationSeconds: Double? = nil) -> Range<Int64>? {
        guard validSourceRange, scene.startFrame >= 0, scene.durationFrames > 0,
              scene.startFrame <= Int64.max - scene.durationFrames else { return nil }
        let start = max(scene.startFrame, timelineStartFrame)
        var end = scene.startFrame + scene.durationFrames
        let sourceEnd = [sourceOutSeconds, assetDurationSeconds].compactMap { $0 }.filter { $0.isFinite && $0 >= 0 }.min()
        if let sourceEnd {
            let available = (sourceEnd - sourceInSeconds) * rate.actual
            guard available > 0, available < Double(Int64.max) else { return nil }
            let count = Int64(available.rounded(.up))
            guard timelineStartFrame <= Int64.max - count else { return nil }
            end = min(end, timelineStartFrame + count)
        }
        return start < end ? start..<end : nil
    }
    public func sourceSeconds(at frame: Int64, in scene: ShowScene, rate: FrameRate, assetDurationSeconds: Double? = nil) -> Double? {
        sourceSeconds(atPosition: Double(frame), in: scene, rate: rate, assetDurationSeconds: assetDurationSeconds)
    }
    public func sourceSeconds(atPosition position: Double, in scene: ShowScene, rate: FrameRate, assetDurationSeconds: Double? = nil) -> Double? {
        guard position.isFinite, let range = timelineRange(in: scene, rate: rate, assetDurationSeconds: assetDurationSeconds),
              position >= Double(range.lowerBound), position < Double(range.upperBound) else { return nil }
        let source = sourceInSeconds + (position - Double(timelineStartFrame)) / rate.actual
        guard source.isFinite, source >= sourceInSeconds,
              sourceOutSeconds.map({ source < $0 }) ?? true,
              assetDurationSeconds.map({ source < $0 }) ?? true else { return nil }
        return source
    }
}
