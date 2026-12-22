import Foundation

public struct RecordedAudioPlacementIssue: Equatable, Sendable, LocalizedError {
    public enum Kind: String, Sendable {
        case existingAudio, multipleSegments, unsupportedClock, unmappedClockEvent
        case outsideSetlist, incompleteFrame, overlappingSegments, frameRateMismatch
    }
    public let kind: Kind
    public let sceneID: UUID?
    public let sceneName: String?
    public let sourceStartSample: Int64
    public let sourceEndSample: Int64
    public var errorDescription: String? {
        switch kind {
        case .existingAudio: return "Existing song audio was preserved. Use Replace audio in selected song to assign this recording."
        case .multipleSegments: return "More than one recording segment intersects this song. The first was placed; later segments need manual assignment."
        case .unsupportedClock: return "Paused, reverse, or non-1x recording sections need manual placement."
        case .unmappedClockEvent: return "A clock change could not be mapped to an audio sample. This recording needs manual placement."
        case .outsideSetlist: return "Some recorded audio is outside the setlist and was not attached."
        case .incompleteFrame: return "A recording section is shorter than a complete timeline frame and was not attached."
        case .overlappingSegments: return "A recorded clock section overlaps an earlier section and needs manual assignment."
        case .frameRateMismatch: return "A recording section uses a different project frame rate and needs manual placement."
        }
    }
}

public enum RecordedAudioPlacementError: Error, Equatable, LocalizedError {
    case invalidRecording, missingSong
    public var errorDescription: String? {
        switch self {
        case .invalidRecording: return "The recording does not contain valid sample and timecode coordinates."
        case .missingSong: return "This song no longer exists."
        }
    }
}

public struct RecordedAudioPlacementPlan: Sendable {
    public let project: ShowProject
    public let placedSceneIDs: [UUID]
    public let createdSceneIDs: [UUID]
    public let issues: [RecordedAudioPlacementIssue]
    public let isChanged: Bool
}

/// Prepare all edits without touching the live project, playback or media.
/// Only exact sample-mapped, forward 1x intervals can become normal audio clips.
public enum RecordedAudioPlacement {
    private struct Span {
        var sourceStart: Int64
        var sourceEnd: Int64
        var anchor: AudioTimecodeAnchor
    }
    private struct Piece {
        let startFrame: Int64
        let endFrame: Int64
        let sourceIn: Double
        let sourceOut: Double
        let sourceStart: Int64
        let sourceEnd: Int64
    }

    public static func prepare(project original: ShowProject, path: String, sampleRate: Double,
                               sampleFrames: Int64, anchor: AudioTimecodeAnchor, events: [RecordedAudioClockEvent] = [],
                               createdSongDescription: String = "Automatically created from recorded rehearsal audio.",
                               replacingExistingAudioForSceneID: UUID? = nil) throws -> RecordedAudioPlacementPlan {
        guard !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !path.contains("\0"),
              sampleRate.isFinite, (8_000...384_000).contains(sampleRate), sampleFrames > 0,
              events.count <= 10_000, valid(anchor),
              Double(sampleFrames) / sampleRate * original.frameRate.actual / Double(original.frameRate.framesPerDay) <= 10_000 else {
            throw RecordedAudioPlacementError.invalidRecording
        }
        if let selected = replacingExistingAudioForSceneID,
           !original.scenes.contains(where: { $0.id == selected }) { throw RecordedAudioPlacementError.missingSong }
        var result = original, placed: [UUID] = [], created: [UUID] = [], issues: [RecordedAudioPlacementIssue] = []
        func issue(_ kind: RecordedAudioPlacementIssue.Kind, scene: ShowScene? = nil, start: Int64 = 0, end: Int64? = nil) {
            issues.append(.init(kind: kind, sceneID: scene?.id, sceneName: scene?.name,
                                sourceStartSample: start, sourceEndSample: end ?? sampleFrames))
        }
        // A missing coordinate could lie anywhere in the source. Attaching the
        // unaffected-looking prefix would still risk crossing that unknown jump.
        guard events.allSatisfy({ event in
            guard let position = event.sampleFrame else { return false }
            return position >= 0 && position <= sampleFrames && valid(event.anchor)
        }) else {
            issue(.unmappedClockEvent)
            return .init(project: original, placedSceneIDs: [], createdSceneIDs: [], issues: issues, isChanged: false)
        }
        var points: [(sample: Int64, anchor: AudioTimecodeAnchor)] = [(0, anchor)]
        for indexed in events.enumerated().sorted(by: {
            let a = $0.element.sampleFrame!, b = $1.element.sampleFrame!
            return a == b ? $0.offset < $1.offset : a < b
        }) {
            let event = indexed.element, sample = event.sampleFrame!
            if points.last?.sample == sample { points[points.count - 1] = (sample, event.anchor) }
            else { points.append((sample, event.anchor)) }
        }
        var spans: [Span] = []
        for index in points.indices {
            let current = points[index], end = index + 1 < points.count ? points[index + 1].sample : sampleFrames
            guard current.sample < end else { continue }
            if var previous = spans.last, previous.sourceEnd == current.sample,
               previous.anchor.frameRate == current.anchor.frameRate,
               previous.anchor.playbackSpeed == 1 && current.anchor.playbackSpeed == 1 {
                let expected = previous.anchor.framePosition + Double(current.sample - previous.sourceStart) / sampleRate * current.anchor.frameRate.actual
                let delta = wrappedDifference(current.anchor.framePosition, expected, rate: current.anchor.frameRate)
                if abs(delta) < 0.000_001 {
                    previous.sourceEnd = end; spans[spans.count - 1] = previous; continue
                }
            }
            spans.append(.init(sourceStart: current.sample, sourceEnd: end, anchor: current.anchor))
        }
        let normalizedPath = URL(fileURLWithPath: path).standardizedFileURL.path
        let emptySetlist = original.scenes.isEmpty && replacingExistingAudioForSceneID == nil
        var assigned = Set<UUID>()
        for span in spans {
            guard span.anchor.frameRate == original.frameRate else {
                issue(.frameRateMismatch, start: span.sourceStart, end: span.sourceEnd); continue
            }
            guard span.anchor.playbackSpeed == 1 else {
                issue(.unsupportedClock, start: span.sourceStart, end: span.sourceEnd); continue
            }
            let pieces = pieces(span, sampleRate: sampleRate, rate: original.frameRate)
            if pieces.isEmpty { issue(.incompleteFrame, start: span.sourceStart, end: span.sourceEnd); continue }
            for piece in pieces {
                if emptySetlist {
                    if result.scenes.contains(where: { $0.startFrame < piece.endFrame && $0.startFrame + $0.durationFrames > piece.startFrame }) {
                        issue(.overlappingSegments, start: piece.sourceStart, end: piece.sourceEnd); continue
                    }
                    let base = URL(fileURLWithPath: normalizedPath).deletingPathExtension().lastPathComponent
                    let name = String((base.isEmpty ? "Recorded audio" : base).prefix(190)) + (created.isEmpty ? "" : " · \(created.count + 1)")
                    let clip = ReferenceAudioClip(path: normalizedPath, sourceInSeconds: piece.sourceIn,
                        sourceOutSeconds: piece.sourceOut, timelineStartFrame: piece.startFrame)
                    let scene = ShowScene(name: name, startFrame: piece.startFrame, durationFrames: piece.endFrame - piece.startFrame,
                        audioPath: normalizedPath, audioPlaybackSource: .songAudio,
                        songDescription: try SongMetadata.normalizedDescription(createdSongDescription), audioClip: clip)
                    result.scenes.append(scene); created.append(scene.id); placed.append(scene.id); assigned.insert(scene.id)
                    continue
                }
                var coverage: [Range<Int64>] = []
                for index in original.scenes.indices {
                    let scene = original.scenes[index]
                    if let target = replacingExistingAudioForSceneID, target != scene.id { continue }
                    guard scene.startFrame >= 0, scene.durationFrames > 0,
                          scene.durationFrames <= original.frameRate.framesPerDay - scene.startFrame else { continue }
                    let start = max(scene.startFrame, piece.startFrame), end = min(scene.startFrame + scene.durationFrames, piece.endFrame)
                    guard start < end else { continue }
                    coverage.append(start..<end)
                    if assigned.contains(scene.id) { issue(.multipleSegments, scene: scene, start: piece.sourceStart, end: piece.sourceEnd); continue }
                    if replacingExistingAudioForSceneID != scene.id, let existing = scene.effectiveAudioClip,
                       URL(fileURLWithPath: existing.path).standardizedFileURL.path != normalizedPath {
                        issue(.existingAudio, scene: scene, start: piece.sourceStart, end: piece.sourceEnd); continue
                    }
                    let clip = ReferenceAudioClip(path: normalizedPath,
                        sourceInSeconds: piece.sourceIn + Double(start - piece.startFrame) / original.frameRate.actual,
                        sourceOutSeconds: piece.sourceIn + Double(end - piece.startFrame) / original.frameRate.actual,
                        timelineStartFrame: start)
                    result.scenes[index].audioPath = normalizedPath; result.scenes[index].audioClip = clip
                    assigned.insert(scene.id); placed.append(scene.id)
                }
                if replacingExistingAudioForSceneID == nil && !covers(coverage, whole: piece.startFrame..<piece.endFrame) {
                    issue(.outsideSetlist, start: piece.sourceStart, end: piece.sourceEnd)
                }
            }
        }
        return .init(project: result, placedSceneIDs: placed, createdSceneIDs: created, issues: issues, isChanged: result != original)
    }

    private static func valid(_ anchor: AudioTimecodeAnchor) -> Bool {
        anchor.framePosition.isFinite && abs(anchor.framePosition) < Double(Int64.max) && anchor.hostUptime.isFinite && anchor.playbackSpeed.isFinite
    }
    private static func wrappedDifference(_ actual: Double, _ expected: Double, rate: FrameRate) -> Double {
        let day = Double(rate.framesPerDay), difference = (actual - expected).truncatingRemainder(dividingBy: day)
        return difference > day / 2 ? difference - day : difference < -day / 2 ? difference + day : difference
    }
    private static func pieces(_ span: Span, sampleRate: Double, rate: FrameRate) -> [Piece] {
        let day = Double(rate.framesPerDay)
        var position = (span.anchor.framePosition.truncatingRemainder(dividingBy: day) + day).truncatingRemainder(dividingBy: day)
        var source = Double(span.sourceStart) / sampleRate
        let sourceEnd = Double(span.sourceEnd) / sampleRate
        var result: [Piece] = []
        while source < sourceEnd && result.count <= 10_000 {
            let seconds = min(sourceEnd - source, (day - position) / rate.actual)
            guard seconds > 0, seconds.isFinite else { break }
            let start = Int64(ceil(position - 0.000_000_001))
            let end = min(rate.framesPerDay, Int64(floor(position + seconds * rate.actual + 0.000_000_001)))
            if start < end {
                result.append(.init(startFrame: start, endFrame: end,
                    sourceIn: max(source, source + (Double(start) - position) / rate.actual),
                    sourceOut: min(sourceEnd, source + (Double(end) - position) / rate.actual),
                    sourceStart: span.sourceStart, sourceEnd: span.sourceEnd))
            }
            source += seconds; position = 0
        }
        return result
    }
    private static func covers(_ ranges: [Range<Int64>], whole: Range<Int64>) -> Bool {
        var end = whole.lowerBound
        for range in ranges.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if range.lowerBound > end { return false }
            end = max(end, range.upperBound)
        }
        return end >= whole.upperBound
    }
}
