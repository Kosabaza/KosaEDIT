import Foundation

/// Ripple edits remove timeline time only inside the selected song. Other
/// songs retain their absolute timecode, even when a setlist view is displayed.
public enum TimelineRippleDirection: String, Codable, Sendable { case previous, next }
public enum TimelineRippleScope: String, Codable, CaseIterable, Sendable {
    case song = "All outputs in this song"
    case route = "Selected output only"
}
public struct TimelineRippleResult: Equatable, Sendable {
    public let scene: ShowScene
    public let removedRange: Range<Int64>
    public let scope: TimelineRippleScope
    public var playhead: Int64 { removedRange.lowerBound }
}
public enum TimelineRippleEdit {
    public static func prepare(scene: ShowScene, playhead: Int64, direction: TimelineRippleDirection,
                               scope: TimelineRippleScope, route: SwitcherRoute?, rate: FrameRate) throws -> TimelineRippleResult {
        guard scene.startFrame >= 0, scene.durationFrames > 1,
              scene.durationFrames <= rate.framesPerDay - scene.startFrame,
              playhead >= scene.startFrame, playhead <= scene.startFrame + scene.durationFrames else {
            throw ProjectIOError.invalid("Move the playhead inside the song before ripple trimming.")
        }
        if scope == .route && route == nil { throw ProjectIOError.invalid("Select a shot to choose the output for ripple trimming.") }
        let affected = scene.shots.filter { scope == .song || $0.route == route }
        guard !affected.isEmpty else { throw ProjectIOError.invalid("There are no shots on the selected output to ripple trim.") }
        let end = scene.startFrame + scene.durationFrames
        guard scene.shots.allSatisfy({ $0.startFrame >= scene.startFrame && $0.startFrame < end && $0.durationFrames > 0 && $0.durationFrames <= end - $0.startFrame }) else {
            throw ProjectIOError.invalid("The song contains an invalid shot range. Fix it before ripple trimming.")
        }
        let edges = ([scene.startFrame, end] + affected.flatMap { [$0.startFrame, $0.endFrame] }).filter { $0 >= scene.startFrame && $0 <= end }
        let removed: Range<Int64>
        switch direction {
        case .previous:
            guard let start = edges.filter({ $0 < playhead }).max() else { throw ProjectIOError.invalid("There is no previous edit before the playhead.") }
            removed = start..<playhead
        case .next:
            guard let finish = edges.filter({ $0 > playhead }).min() else { throw ProjectIOError.invalid("There is no next edit after the playhead.") }
            removed = playhead..<finish
        }
        let count = removed.upperBound - removed.lowerBound
        guard count > 0, scope == .route || count < scene.durationFrames else {
            throw ProjectIOError.invalid("Ripple trimming must leave at least one frame in the song.")
        }
        var result = scene
        if scope == .song {
            // Reference video is a fixed rehearsal source, not a ripple track.
            // Presence alone decides this policy: MXF, missing files, proxies
            // and unknown metadata must not require media inspection to edit.
            let hasReferenceVideo = scene.videoClip != nil || scene.videoPath != nil
            if !hasReferenceVideo {
                guard scene.effectiveAudioClip == nil else {
                    throw ProjectIOError.invalid("This song has reference audio. Use Selected output only, or unlink the audio before ripple trimming all outputs.")
                }
                result.durationFrames -= count
            }
            result.markers = result.markers.map { marker in
                var copy = marker
                if marker.frame >= removed.upperBound { copy.frame -= count }
                else if removed.contains(marker.frame) { copy.frame = removed.lowerBound }
                copy.frame = min(copy.frame, result.startFrame + result.durationFrames - 1)
                return copy
            }
        }
        result.shots = scene.shots.compactMap { shot in
            guard scope == .song || shot.route == route else { return shot }
            var changed = shot
            if shot.startFrame >= removed.upperBound { changed.startFrame -= count; return changed }
            guard shot.endFrame > removed.lowerBound else { return shot }
            let start = min(shot.startFrame, removed.lowerBound)
            let finish = shot.endFrame > removed.upperBound ? shot.endFrame - count : removed.lowerBound
            guard finish > start else { return nil }
            changed.startFrame = start; changed.durationFrames = finish - start
            return changed
        }
        return .init(scene: result, removedRange: removed, scope: scope)
    }
}

/// Private pasteboard payload: absolute source timing is replaced by the target
/// playhead, while all other cue parameters remain intact. No implicit rate
/// conversion or camera-ID remapping is attempted across projects.
public struct TimelineShotClipboard: Codable, Equatable, Sendable {
    public var version: Int
    public var projectID: UUID
    public var frameRate: FrameRate
    public var shot: Shot
    public init(projectID: UUID, frameRate: FrameRate, shot: Shot) {
        version = 1; self.projectID = projectID; self.frameRate = frameRate; self.shot = shot
    }
    public func pasted(in project: ShowProject, scene: ShowScene, at frame: Int64, neighbours: [Shot]) throws -> Shot {
        guard version == 1, projectID == project.id, frameRate == project.frameRate else {
            throw ProjectIOError.invalid("This shot was copied from another project or frame rate. Copy it again in the current project.")
        }
        guard project.sources.contains(where: { $0.id == shot.sourceID }),
              shot.alternativeSourceID.map({ id in project.sources.contains(where: { $0.id == id }) }) ?? true else {
            throw ProjectIOError.invalid("Choose cameras that still exist in this project.")
        }
        var copied = shot; copied.id = UUID(); copied.startFrame = frame
        return try ShotPlacement.prepared(copied, scene: scene, neighbours: neighbours, mode: .exact)
    }
}
