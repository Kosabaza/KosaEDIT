import Foundation

public enum CaptureVideoCodec: String, Codable, CaseIterable, Identifiable, Sendable {
    case h264 = "H.264", hevc = "HEVC", proRes422 = "ProRes 422"
    public var id: String { rawValue }
}
public enum CaptureVideoQuality: String, Codable, CaseIterable, Identifiable, Sendable {
    case standard = "Standard", high = "High"
    public var id: String { rawValue }
}
public enum CaptureAudioChannels: String, Codable, CaseIterable, Identifiable, Sendable {
    case source = "All source channels", stereo = "Stereo", mono = "Mono", none = "No audio · video only"
    public var id: String { rawValue }
    public func count(sourceChannels: Int) -> Int {
        switch self { case .source: return sourceChannels; case .stereo: return min(2, sourceChannels); case .mono: return 1; case .none: return 0 }
    }
}
public enum CaptureVideoResolution: String, Codable, CaseIterable, Identifiable, Sendable {
    case deviceDefault = "Device default", hd720 = "720p", hd1080 = "1080p"
    public var id: String { rawValue }
}
public struct CaptureRecordingOptions: Codable, Equatable, Sendable {
    public var videoCodec: CaptureVideoCodec
    public var videoQuality: CaptureVideoQuality
    public var audioChannels: CaptureAudioChannels
    public var captureResolution: CaptureVideoResolution
    public var minimumFreeDiskMB: Int
    public var signalTimeoutSeconds: Double
    /// Zero means operator-controlled recording duration.
    public var maximumDurationSeconds: Double
    public init(videoCodec: CaptureVideoCodec = .h264, videoQuality: CaptureVideoQuality = .standard,
                audioChannels: CaptureAudioChannels = .source, captureResolution: CaptureVideoResolution = .hd720, minimumFreeDiskMB: Int = 1024,
                signalTimeoutSeconds: Double = 3, maximumDurationSeconds: Double = 0) {
        self.videoCodec = videoCodec; self.videoQuality = videoQuality; self.audioChannels = audioChannels
        self.captureResolution = captureResolution
        self.minimumFreeDiskMB = min(102_400, max(0, minimumFreeDiskMB))
        self.signalTimeoutSeconds = signalTimeoutSeconds.isFinite ? min(30, max(1, signalTimeoutSeconds)) : 3
        self.maximumDurationSeconds = maximumDurationSeconds.isFinite ? min(86_400, max(0, maximumDurationSeconds)) : 0
    }
    public var normalized: Self { .init(videoCodec: videoCodec, videoQuality: videoQuality, audioChannels: audioChannels,
        captureResolution: captureResolution,
        minimumFreeDiskMB: minimumFreeDiskMB, signalTimeoutSeconds: signalTimeoutSeconds, maximumDurationSeconds: maximumDurationSeconds) }
    private enum CodingKeys: String, CodingKey { case videoCodec, videoQuality, audioChannels, captureResolution, minimumFreeDiskMB, signalTimeoutSeconds, maximumDurationSeconds }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(videoCodec: try values.decodeIfPresent(CaptureVideoCodec.self, forKey: .videoCodec) ?? .h264,
            videoQuality: try values.decodeIfPresent(CaptureVideoQuality.self, forKey: .videoQuality) ?? .standard,
            audioChannels: try values.decodeIfPresent(CaptureAudioChannels.self, forKey: .audioChannels) ?? .source,
            captureResolution: try values.decodeIfPresent(CaptureVideoResolution.self, forKey: .captureResolution) ?? .hd720,
            minimumFreeDiskMB: try values.decodeIfPresent(Int.self, forKey: .minimumFreeDiskMB) ?? 1024,
            signalTimeoutSeconds: try values.decodeIfPresent(Double.self, forKey: .signalTimeoutSeconds) ?? 3,
            maximumDurationSeconds: try values.decodeIfPresent(Double.self, forKey: .maximumDurationSeconds) ?? 0)
    }
}
