import Foundation

/// Independent microphone/line recording. Channels are zero-based in projects.
public struct AudioRecordingOptions: Codable, Equatable, Sendable {
    public var deviceUID: String
    public var deviceName: String
    public var channel: Int
    public var channelCount: Int
    public var directoryPath: String
    public var automaticallyPlaceOnTimeline: Bool
    public init(deviceUID: String = "", deviceName: String = "", channel: Int = 0,
                channelCount: Int = 1, directoryPath: String = "", automaticallyPlaceOnTimeline: Bool = true) {
        self.deviceUID = deviceUID; self.deviceName = deviceName
        self.channel = channel; self.channelCount = channelCount; self.directoryPath = directoryPath
        self.automaticallyPlaceOnTimeline = automaticallyPlaceOnTimeline
    }
    private enum CodingKeys: String, CodingKey { case deviceUID, deviceName, channel, channelCount, directoryPath, automaticallyPlaceOnTimeline }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        deviceUID = try values.decodeIfPresent(String.self, forKey: .deviceUID) ?? ""
        deviceName = try values.decodeIfPresent(String.self, forKey: .deviceName) ?? ""
        channel = try values.decodeIfPresent(Int.self, forKey: .channel) ?? 0
        channelCount = try values.decodeIfPresent(Int.self, forKey: .channelCount) ?? 1
        directoryPath = try values.decodeIfPresent(String.self, forKey: .directoryPath) ?? ""
        automaticallyPlaceOnTimeline = try values.decodeIfPresent(Bool.self, forKey: .automaticallyPlaceOnTimeline) ?? true
    }
    public var normalized: Self {
        .init(deviceUID: deviceUID, deviceName: deviceName, channel: min(63, max(0, channel)),
              channelCount: min(2, max(1, channelCount)), directoryPath: directoryPath, automaticallyPlaceOnTimeline: automaticallyPlaceOnTimeline)
    }
}

/// A timeline clock change located in the physical WAV's sample coordinate.
/// nil marks an event that could not be safely located; placement must report
/// it rather than guessing a continuous source/timeline relationship.
public struct RecordedAudioClockEvent: Codable, Equatable, Sendable {
    public let anchor: AudioTimecodeAnchor
    public let sampleFrame: Int64?
    public init(anchor: AudioTimecodeAnchor, sampleFrame: Int64?) { self.anchor = anchor; self.sampleFrame = sampleFrame }
}

/// Clock coordinate calibrated against the same monotonic clock as CoreAudio.
public struct AudioTimecodeAnchor: Codable, Equatable, Sendable {
    public let framePosition: Double
    public let hostUptime: Double
    public let frameRate: FrameRate
    public let clock: String
    public let playbackSpeed: Double
    public init(framePosition: Double, hostUptime: Double, frameRate: FrameRate, clock: String, playbackSpeed: Double = 1) {
        self.framePosition = framePosition; self.hostUptime = hostUptime
        self.frameRate = frameRate; self.clock = clock; self.playbackSpeed = playbackSpeed
    }
    public func sampleReference(sampleRate: Double) -> UInt64? {
        guard framePosition.isFinite, abs(framePosition) < Double(Int64.max), hostUptime.isFinite, sampleRate.isFinite,
              (8_000...384_000).contains(sampleRate) else { return nil }
        let day = Double(frameRate.framesPerDay)
        let position = (framePosition.truncatingRemainder(dividingBy: day) + day).truncatingRemainder(dividingBy: day)
        let sample = position * Double(frameRate.frameDurationNumerator) / Double(frameRate.frameDurationDenominator) * sampleRate
        guard sample.isFinite, sample >= 0, sample < Double(UInt64.max) else { return nil }
        return UInt64(sample.rounded())
    }
}
