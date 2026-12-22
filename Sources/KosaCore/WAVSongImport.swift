import Foundation

/// Provenance only. An LTC-only WAV is never a listening/reference-audio path.
/// Sample positions describe the original file and do not change when a song
/// is moved or its suggested start timecode is overridden by the operator.
public struct WAVLTCReference: Codable, Equatable, Sendable {
    public var path: String
    /// Zero-based source channel, matching the audio input channel convention.
    public var channel: Int
    public var frameRate: FrameRate
    public var sampleRate: Double
    public var sampleCount: Int64
    public var firstDecodedFrame: Int64
    public var firstSampleIndex: Int64
    public var detectedStartFrame: Int64
    public init(path: String, channel: Int, frameRate: FrameRate, sampleRate: Double, sampleCount: Int64,
                firstDecodedFrame: Int64, firstSampleIndex: Int64, detectedStartFrame: Int64) {
        self.path = path; self.channel = channel; self.frameRate = frameRate
        self.sampleRate = sampleRate; self.sampleCount = sampleCount
        self.firstDecodedFrame = firstDecodedFrame; self.firstSampleIndex = firstSampleIndex
        self.detectedStartFrame = detectedStartFrame
    }
    public var isValid: Bool {
        !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && channel >= 0 && channel < 64 &&
        sampleRate.isFinite && sampleRate >= 8_000 && sampleRate <= 384_000 && sampleCount > 0 &&
        firstSampleIndex >= 0 && firstSampleIndex < sampleCount && firstDecodedFrame >= 0 &&
        firstDecodedFrame < frameRate.framesPerDay && detectedStartFrame >= 0 && detectedStartFrame < frameRate.framesPerDay
    }
}

public struct WAVLTCInspection: Equatable, Sendable {
    public let reference: WAVLTCReference
    public let suggestedName: String
    public let channelCount: Int
    public let durationSeconds: Double
    public let durationFrames: Int64
    public let decodedFrameCount: Int64
    public let lastDecodedFrame: Int64
    public let lastSampleIndex: Int64
    public let midnightWrapCount: Int
    public let diagnostics: [String]
    public init(reference: WAVLTCReference, suggestedName: String, channelCount: Int, durationSeconds: Double,
                durationFrames: Int64, decodedFrameCount: Int64, lastDecodedFrame: Int64,
                lastSampleIndex: Int64, midnightWrapCount: Int = 0, diagnostics: [String] = []) {
        self.reference = reference; self.suggestedName = suggestedName; self.channelCount = channelCount
        self.durationSeconds = durationSeconds; self.durationFrames = durationFrames
        self.decodedFrameCount = decodedFrameCount; self.lastDecodedFrame = lastDecodedFrame
        self.lastSampleIndex = lastSampleIndex; self.midnightWrapCount = midnightWrapCount
        self.diagnostics = diagnostics
    }
    public var detectedStartFrame: Int64 { reference.detectedStartFrame }
    public var selectedChannel: Int { reference.channel }
}

public struct WAVSongImportRequest: Equatable, Sendable {
    public var inspection: WAVLTCInspection
    public var name: String
    public var startFrame: Int64
    public var durationFrames: Int64
    public init(inspection: WAVLTCInspection, name: String? = nil, startFrame: Int64? = nil, durationFrames: Int64? = nil) {
        self.inspection = inspection; self.name = name ?? inspection.suggestedName
        self.startFrame = startFrame ?? inspection.detectedStartFrame
        self.durationFrames = durationFrames ?? inspection.durationFrames
    }
}

public enum WAVSongImportError: Error, Equatable, LocalizedError {
    case emptyBatch, invalidInspection, frameRateChanged, emptyName, nameTooLong, invalidRange(String), overlap(String, String), invalidProject(String)
    public var errorDescription: String? {
        switch self {
        case .emptyBatch: return "Select at least one LTC WAV file."
        case .invalidInspection: return "The LTC WAV inspection is invalid. Scan the file again."
        case .frameRateChanged: return "The project frame rate changed. Scan the LTC WAV files again."
        case .emptyName: return "Enter a song name."
        case .nameTooLong: return "The song name is too long; use up to 200 characters."
        case .invalidRange(let name): return "Song '\(name)' has an invalid timecode range or crosses midnight. Change its start or duration before importing."
        case .overlap(let name, let other): return "Song '\(name)' overlaps '\(other)'. Change its start or duration before importing."
        case .invalidProject(let message): return message
        }
    }
}

/// Pure, atomic planning. Neither overlap handling nor names depend on file
/// access, playback, or the order in which asynchronous scans finish.
public enum WAVSongImport {
    /// Index permutation for the scan preview. A missing/failed inspection
    /// keeps its slot so errors remain visible; decoded rows are chronological.
    /// The caller supplies rows in their original file-selection order, which
    /// gives equal LTC addresses a stable order independent of scan completion.
    public static func decodedPreviewOrder(_ inspections: [WAVLTCInspection?]) -> [Int] {
        let decoded = inspections.indices.filter { inspections[$0] != nil }.sorted {
            let first = inspections[$0]!.detectedStartFrame
            let second = inspections[$1]!.detectedStartFrame
            return first == second ? $0 < $1 : first < second
        }
        var iterator = decoded.makeIterator()
        return inspections.indices.map { inspections[$0] == nil ? $0 : iterator.next()! }
    }

    public static func prepare(requests: [WAVSongImportRequest], project: ShowProject) throws -> [ShowScene] {
        guard !requests.isEmpty else { throw WAVSongImportError.emptyBatch }
        let day = project.frameRate.framesPerDay
        var scenes: [ShowScene] = []
        // Start TC can be edited after scanning. Respect that explicit placement
        // while keeping the newly imported batch chronological; never reorder
        // songs already arranged by the operator in the existing setlist.
        let chronological = requests.enumerated().sorted {
            $0.element.startFrame == $1.element.startFrame
                ? $0.offset < $1.offset : $0.element.startFrame < $1.element.startFrame
        }
        for (_, request) in chronological {
            let inspection = request.inspection
            let reference = inspection.reference
            guard reference.isValid, inspection.channelCount > reference.channel,
                  inspection.channelCount <= 64, inspection.durationSeconds.isFinite, inspection.durationSeconds > 0,
                  inspection.durationFrames > 0, inspection.decodedFrameCount >= 3,
                  inspection.lastDecodedFrame >= 0, inspection.lastDecodedFrame < reference.frameRate.framesPerDay,
                  inspection.lastSampleIndex > reference.firstSampleIndex, inspection.lastSampleIndex < reference.sampleCount,
                  inspection.midnightWrapCount >= 0 else { throw WAVSongImportError.invalidInspection }
            guard reference.frameRate == project.frameRate else { throw WAVSongImportError.frameRateChanged }
            let name = request.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { throw WAVSongImportError.emptyName }
            guard name.count <= 200 else { throw WAVSongImportError.nameTooLong }
            guard request.startFrame >= 0, request.startFrame < day,
                  request.durationFrames > 0, request.durationFrames <= day - request.startFrame else { throw WAVSongImportError.invalidRange(name) }
            let scene = ShowScene(name: name, startFrame: request.startFrame, durationFrames: request.durationFrames,
                                  ltcReference: reference)
            for other in project.scenes + scenes {
                guard other.startFrame >= 0, other.startFrame < day, other.durationFrames > 0,
                      other.durationFrames <= day - other.startFrame else { continue }
                if scene.startFrame < other.startFrame + other.durationFrames && other.startFrame < scene.startFrame + scene.durationFrames {
                    throw WAVSongImportError.overlap(name, other.name)
                }
            }
            scenes.append(scene)
        }
        var candidate = project
        candidate.scenes.append(contentsOf: scenes)
        let errors = ProjectIO.validate(candidate).filter { $0.severity == .error }
        guard errors.isEmpty else { throw WAVSongImportError.invalidProject(errors.map(\.message).joined(separator: "\n")) }
        return scenes
    }
}
