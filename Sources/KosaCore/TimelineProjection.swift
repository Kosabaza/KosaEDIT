import Foundation

/// A display-only arrangement of songs. Project timecodes are never rewritten.
/// Setlist order determines the horizontal order, including songs with repeated
/// or non-monotonic source timecodes.
public struct TimelineProjection: Equatable, Sendable {
    public struct Segment: Identifiable, Equatable, Sendable {
        public let sceneID: UUID
        public let sourceStart: Int64
        public let duration: Int64
        public let visualStart: Int64
        public var id: UUID { sceneID }
        public var visualEnd: Int64 { visualStart + duration }
        public func visualFrame(for frame: Int64) -> Int64 { visualStart + (frame - sourceStart) }
    }
    public struct Location: Equatable, Sendable {
        public let sceneID: UUID
        public let frame: Int64
        public init(sceneID: UUID, frame: Int64) {
            self.sceneID = sceneID; self.frame = frame
        }
    }
    public let segments: [Segment]
    public let duration: Int64

    public init(scenes: [ShowScene]) {
        var cursor: Int64 = 0
        var result: [Segment] = []
        for scene in scenes where scene.durationFrames > 0 {
            guard scene.startFrame >= 0, scene.startFrame <= Int64.max - scene.durationFrames,
                  cursor <= Int64.max - scene.durationFrames else { continue }
            result.append(.init(sceneID: scene.id, sourceStart: scene.startFrame,
                                duration: scene.durationFrames, visualStart: cursor))
            cursor += scene.durationFrames
        }
        segments = result
        duration = cursor
    }

    /// A boundary belongs to the next song; positions outside the display clamp.
    public func location(at visualFrame: Int64) -> Location? {
        guard duration > 0 else { return nil }
        let clamped = min(duration - 1, max(0, visualFrame))
        guard let segment = segments.first(where: { $0.visualStart <= clamped && clamped < $0.visualEnd }) else { return nil }
        return .init(sceneID: segment.sceneID, frame: segment.sourceStart + (clamped - segment.visualStart))
    }

    /// Selection disambiguates songs that share the same absolute timecode.
    public func visualFrame(for frame: Int64, preferredSceneID: UUID? = nil) -> Int64? {
        let contains: (Segment) -> Bool = { frame >= $0.sourceStart && frame - $0.sourceStart < $0.duration }
        let segment = segments.first(where: { $0.sceneID == preferredSceneID && contains($0) }) ?? segments.first(where: contains)
        return segment?.visualFrame(for: frame)
    }
}
