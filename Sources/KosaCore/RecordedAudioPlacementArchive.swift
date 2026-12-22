import Foundation

/// Completed recording coordinates retained in a project when editing is
/// temporarily locked, and for later explicit replacement of a song's audio.
public struct RecordedAudioPlacementArchive: Codable, Equatable, Sendable {
    public let id: UUID
    public let path: String
    public let sampleRate: Double
    public let sampleFrames: Int64
    public let channels: Int
    public let firstSampleAnchor: AudioTimecodeAnchor
    public let clockEvents: [RecordedAudioClockEvent]
    public let frameRate: FrameRate
    public init(id: UUID, path: String, sampleRate: Double, sampleFrames: Int64, channels: Int,
                firstSampleAnchor: AudioTimecodeAnchor, clockEvents: [RecordedAudioClockEvent], frameRate: FrameRate) {
        self.id = id; self.path = path; self.sampleRate = sampleRate; self.sampleFrames = sampleFrames
        self.channels = channels; self.firstSampleAnchor = firstSampleAnchor
        self.clockEvents = clockEvents; self.frameRate = frameRate
    }
    public var isValid: Bool {
        guard !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !path.contains("\0"),
              sampleRate.isFinite, (8_000...384_000).contains(sampleRate), sampleFrames > 0,
              (1...2).contains(channels), clockEvents.count <= 10_000,
              firstSampleAnchor.framePosition.isFinite, abs(firstSampleAnchor.framePosition) < Double(Int64.max),
              firstSampleAnchor.sampleReference(sampleRate: sampleRate) != nil,
              firstSampleAnchor.playbackSpeed.isFinite else { return false }
        return clockEvents.allSatisfy {
            $0.anchor.framePosition.isFinite && abs($0.anchor.framePosition) < Double(Int64.max) &&
            $0.anchor.sampleReference(sampleRate: sampleRate) != nil && $0.anchor.playbackSpeed.isFinite &&
            ($0.sampleFrame.map { $0 >= 0 && $0 <= sampleFrames } ?? true)
        }
    }
}
