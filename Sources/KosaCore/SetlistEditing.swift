import Foundation

public enum SetlistTimingMode: String, CaseIterable, Identifiable, Sendable {
    case moveContents = "Move shots, markers and media with song"
    case boundariesOnly = "Change song boundaries only"
    public var id: String { rawValue }
}

public struct SetlistSongEdit: Equatable, Sendable {
    public var name: String
    public var startFrame: Int64
    public var durationFrames: Int64
    public var bpm: Double
    public var timingMode: SetlistTimingMode
    /// Nil preserves existing metadata for old callers; an empty description
    /// and an explicit colour update remove the corresponding value.
    public var songDescription: String?
    public var colorLabel: SongColorLabel?
    public var updatesColorLabel: Bool
    public init(name: String, startFrame: Int64, durationFrames: Int64, bpm: Double,
                timingMode: SetlistTimingMode = .moveContents, songDescription: String? = nil,
                colorLabel: SongColorLabel? = nil, updatesColorLabel: Bool = false) {
        self.name = name; self.startFrame = startFrame; self.durationFrames = durationFrames
        self.bpm = bpm; self.timingMode = timingMode
        self.songDescription = songDescription; self.colorLabel = colorLabel; self.updatesColorLabel = updatesColorLabel
    }
}

public enum SetlistEditingError: Error, LocalizedError, Equatable {
    case missingSong, emptyName, invalidBPM, invalidRange, contentOutsideDay, invalidGap
    public var errorDescription: String? {
        switch self {
        case .missingSong: return "This song no longer exists."
        case .emptyName: return "Enter a song name."
        case .invalidBPM: return "Song tempo must be a positive finite number."
        case .invalidRange: return "Use a positive song duration within one timecode day."
        case .contentOutsideDay: return "The change would move a shot, marker or media placement outside the timecode day."
        case .invalidGap: return "The gap between songs must be zero or positive."
        }
    }
}

public struct SetlistContentWarnings: Equatable, Sendable {
    public let shotsOutsideSong: Int
    public let markersOutsideSong: Int
    public let referenceVideoOutsideSong: Bool
    public let overlappingSongs: Int
    public var isEmpty: Bool { shotsOutsideSong == 0 && markersOutsideSong == 0 && !referenceVideoOutsideSong && overlappingSongs == 0 }
}

/// Setlist order and physical timecode are independent. Moving a row never
/// silently retimes live cues; arranging songs is an explicit, atomic edit.
public enum SetlistEditing {
    public static func editing(_ sceneID: UUID, in original: ShowProject, edit: SetlistSongEdit) throws -> ShowProject {
        guard let index = original.scenes.firstIndex(where: { $0.id == sceneID }) else { throw SetlistEditingError.missingSong }
        var result = original
        result.scenes[index] = try editedScene(original.scenes[index], edit: edit, rate: original.frameRate)
        return result
    }

    private static func editedScene(_ previous: ShowScene, edit: SetlistSongEdit, rate: FrameRate) throws -> ShowScene {
        let name = edit.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw SetlistEditingError.emptyName }
        guard edit.bpm.isFinite, edit.bpm > 0 else { throw SetlistEditingError.invalidBPM }
        try validRange(start: edit.startFrame, duration: edit.durationFrames, rate: rate)
        var scene = previous
        if edit.timingMode == .moveContents {
            let delta = edit.startFrame.subtractingReportingOverflow(previous.startFrame)
            guard !delta.overflow else { throw SetlistEditingError.contentOutsideDay }
            scene = try shifted(scene, by: delta.partialValue, rate: rate)
        }
        scene.name = name; scene.startFrame = edit.startFrame; scene.durationFrames = edit.durationFrames; scene.bpm = edit.bpm
        if let description = edit.songDescription { scene.songDescription = try SongMetadata.normalizedDescription(description) }
        if edit.updatesColorLabel { scene.colorLabel = edit.colorLabel }
        try validContent(scene, rate: rate)
        return scene
    }

    public static func adding(to original: ShowProject, name: String, startFrame: Int64, durationFrames: Int64,
                              bpm: Double = 120, after sceneID: UUID? = nil) throws -> ShowProject {
        var result = original
        let scene = ShowScene(name: name, startFrame: startFrame, durationFrames: durationFrames, bpm: bpm)
        if let sceneID {
            guard let index = result.scenes.firstIndex(where: { $0.id == sceneID }) else { throw SetlistEditingError.missingSong }
            result.scenes.insert(scene, at: index + 1)
        } else { result.scenes.append(scene) }
        return try editing(scene.id, in: result, edit: .init(name: name, startFrame: startFrame, durationFrames: durationFrames, bpm: bpm))
    }

    public static func duplicating(_ sceneID: UUID, in original: ShowProject, startFrame: Int64? = nil,
                                  name: String? = nil) throws -> ShowProject {
        guard let index = original.scenes.firstIndex(where: { $0.id == sceneID }) else { throw SetlistEditingError.missingSong }
        let previous = original.scenes[index]
        try validRange(start: previous.startFrame, duration: previous.durationFrames, rate: original.frameRate)
        let start = startFrame ?? (previous.startFrame + previous.durationFrames)
        try validRange(start: start, duration: previous.durationFrames, rate: original.frameRate)
        var scene = try shifted(previous, by: start - previous.startFrame, rate: original.frameRate)
        scene.id = UUID(); scene.name = name ?? (previous.name + " · Copy")
        scene.shots = scene.shots.map { shot in var copy = shot; copy.id = UUID(); return copy }
        scene.markers = scene.markers.map { marker in var copy = marker; copy.id = UUID(); return copy }
        var result = original; result.scenes.insert(scene, at: index + 1)
        return try editing(scene.id, in: result, edit: .init(name: scene.name, startFrame: start, durationFrames: scene.durationFrames, bpm: scene.bpm))
    }

    public static func removing(_ sceneID: UUID, from original: ShowProject) throws -> ShowProject {
        guard original.scenes.contains(where: { $0.id == sceneID }) else { throw SetlistEditingError.missingSong }
        var result = original; result.scenes.removeAll { $0.id == sceneID }; return result
    }

    /// Nil inserts at the end. A self-drop is intentionally a no-op.
    public static func moving(_ sceneID: UUID, in original: ShowProject, before targetID: UUID?) throws -> ShowProject {
        guard let source = original.scenes.first(where: { $0.id == sceneID }) else { throw SetlistEditingError.missingSong }
        if let targetID, !original.scenes.contains(where: { $0.id == targetID }) { throw SetlistEditingError.missingSong }
        if targetID == sceneID { return original }
        var result = original; result.scenes.removeAll { $0.id == sceneID }
        let index = targetID.flatMap { id in result.scenes.firstIndex { $0.id == id } } ?? result.scenes.endIndex
        result.scenes.insert(source, at: index); return result
    }

    /// Reflow uses the visible setlist order. All timecode/content changes are
    /// validated before a project is returned, so failure leaves Undo untouched.
    public static func arranging(_ original: ShowProject, from startFrame: Int64, gapFrames: Int64 = 0) throws -> ShowProject {
        guard gapFrames >= 0 else { throw SetlistEditingError.invalidGap }
        guard startFrame >= 0, startFrame < original.frameRate.framesPerDay else { throw SetlistEditingError.invalidRange }
        var result = original
        var cursor = startFrame
        for (index, scene) in original.scenes.enumerated() {
            result.scenes[index] = try editedScene(scene, edit: .init(name: scene.name, startFrame: cursor, durationFrames: scene.durationFrames, bpm: scene.bpm), rate: original.frameRate)
            let end = cursor + scene.durationFrames // editing has checked this sum.
            if index < original.scenes.count - 1 {
                let next = end.addingReportingOverflow(gapFrames)
                guard !next.overflow, next.partialValue < original.frameRate.framesPerDay else { throw SetlistEditingError.invalidRange }
                cursor = next.partialValue
            }
        }
        return result
    }

    public static func warnings(for sceneID: UUID, in project: ShowProject) -> SetlistContentWarnings? {
        guard let scene = project.scenes.first(where: { $0.id == sceneID }), isValidRange(start: scene.startFrame, duration: scene.durationFrames, rate: project.frameRate) else { return nil }
        let end = scene.startFrame + scene.durationFrames
        let shots = scene.shots.filter { shot in
            !isValidRange(start: shot.startFrame, duration: shot.durationFrames, rate: project.frameRate) ||
            shot.startFrame < scene.startFrame || shot.startFrame + shot.durationFrames > end
        }.count
        let markers = scene.markers.filter { $0.frame < scene.startFrame || $0.frame >= end }.count
        let clip = scene.effectiveVideoClip
        let outside = clip.map { $0.timelineRange(in: scene, rate: project.frameRate) == nil } ?? false
        let overlaps = project.scenes.filter { other in
            other.id != scene.id && isValidRange(start: other.startFrame, duration: other.durationFrames, rate: project.frameRate) &&
            other.startFrame < end && other.startFrame + other.durationFrames > scene.startFrame
        }.count
        return .init(shotsOutsideSong: shots, markersOutsideSong: markers, referenceVideoOutsideSong: outside, overlappingSongs: overlaps)
    }

    public static func boundaryTimecode(_ frame: Int64, rate: FrameRate) -> String {
        frame == rate.framesPerDay ? (rate.dropFrame ? "24:00:00;00" : "24:00:00:00") : Timecode.format(frame, rate: rate)
    }

    public static func parseBoundaryTimecode(_ text: String, rate: FrameRate, allowDayEnd: Bool = false) throws -> Int64 {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if allowDayEnd, value == "24:00:00:00" || (value == "24:00:00;00" && rate.dropFrame) { return rate.framesPerDay }
        return try Timecode.parse(value, rate: rate)
    }

    private static func validRange(start: Int64, duration: Int64, rate: FrameRate) throws {
        guard isValidRange(start: start, duration: duration, rate: rate) else { throw SetlistEditingError.invalidRange }
    }
    private static func isValidRange(start: Int64, duration: Int64, rate: FrameRate) -> Bool {
        start >= 0 && start < rate.framesPerDay && duration > 0 && duration <= rate.framesPerDay - start
    }
    private static func shifted(_ original: ShowScene, by delta: Int64, rate: FrameRate) throws -> ShowScene {
        func shift(_ frame: Int64) throws -> Int64 {
            let sum = frame.addingReportingOverflow(delta)
            guard !sum.overflow, sum.partialValue >= 0, sum.partialValue < rate.framesPerDay else { throw SetlistEditingError.contentOutsideDay }
            return sum.partialValue
        }
        var scene = original
        scene.startFrame = try shift(original.startFrame)
        for index in scene.shots.indices { scene.shots[index].startFrame = try shift(original.shots[index].startFrame) }
        for index in scene.markers.indices { scene.markers[index].frame = try shift(original.markers[index].frame) }
        if var clip = scene.videoClip { clip.timelineStartFrame = try shift(clip.timelineStartFrame); scene.videoClip = clip }
        if var clip = scene.audioClip { clip.timelineStartFrame = try shift(clip.timelineStartFrame); scene.audioClip = clip }
        // Legacy videoPath has an implicit placement at scene.startFrame and
        // therefore moves with the scene without a lossy model conversion.
        try validContent(scene, rate: rate)
        return scene
    }
    private static func validContent(_ scene: ShowScene, rate: FrameRate) throws {
        guard scene.shots.allSatisfy({ isValidRange(start: $0.startFrame, duration: $0.durationFrames, rate: rate) }),
              scene.markers.allSatisfy({ $0.frame >= 0 && $0.frame < rate.framesPerDay }),
              scene.audioClip.map({ $0.validSourceRange && $0.timelineStartFrame < rate.framesPerDay }) ?? true,
              scene.videoClip.map({ $0.validSourceRange && $0.timelineStartFrame < rate.framesPerDay }) ?? true else { throw SetlistEditingError.contentOutsideDay }
    }
}
