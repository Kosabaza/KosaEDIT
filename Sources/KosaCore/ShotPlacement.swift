import Foundation

public enum ShotPlacementMode: String, CaseIterable, Sendable {
    case exact = "Keep requested position"
    case nearestGap = "Move to nearest free gap"
    case replaceRange = "Replace this time range"
}

public enum ShotPlacement {
    public static func prepared(_ shot: Shot, scene: ShowScene, neighbours: [Shot], mode: ShotPlacementMode, untilNextCut: Bool = false) throws -> Shot {
        guard scene.startFrame >= 0, scene.durationFrames > 0, scene.startFrame <= Int64.max - scene.durationFrames else { throw ProjectIOError.invalid("The song has an invalid time range.") }
        let end = scene.startFrame + scene.durationFrames
        guard shot.startFrame >= scene.startFrame, shot.startFrame < end, shot.durationFrames > 0 else { throw ProjectIOError.invalid("Use a start time inside the song and a positive duration.") }
        var result = shot
        if untilNextCut {
            let next = neighbours.filter { $0.enabled && $0.id != shot.id && $0.route == shot.route && $0.startFrame > shot.startFrame }.map(\.startFrame).min() ?? end
            result.durationFrames = min(end, next) - shot.startFrame
        }
        let maximumDuration = mode == .nearestGap ? scene.durationFrames : end - result.startFrame
        guard result.durationFrames <= maximumDuration else { throw ProjectIOError.invalid("The shot ends outside the song. Shorten it or use Until next cut.") }
        guard result.route.index >= 0, result.route.index <= (result.route.kind == .aux ? 63 : 3), result.transitionFrames >= 0,
              result.cameraChoiceLeadSeconds.isFinite, result.cameraChoiceLeadSeconds >= 0, result.cameraChoiceLeadSeconds <= 120,
              result.macroIndex.map({ $0 >= 0 && $0 < 100 }) ?? true else { throw ProjectIOError.invalid("Check the output, transition, macro and camera-choice settings.") }
        if result.route.kind != .program { result.transition = .cut; result.alternativeSourceID = nil }
        if result.transition != .cut && result.transitionFrames == 0 { throw ProjectIOError.invalid("Use a positive transition duration.") }
        if result.alternativeSourceID == result.sourceID { result.alternativeSourceID = nil }
        let collisions = neighbours.filter { $0.id != result.id && $0.route == result.route && $0.startFrame < result.endFrame && $0.endFrame > result.startFrame }
        switch mode {
        case .exact:
            guard collisions.isEmpty else { throw ProjectIOError.invalid("This time range is occupied on the selected output. Choose Replace this time range or another position.") }
        case .nearestGap:
            guard let moved = TimelineEditing.move(result, to: result.startFrame, within: scene.startFrame..<end, neighbours: neighbours) else { throw ProjectIOError.invalid("There is no free space for this shot on the selected output.") }
            result = moved
        case .replaceRange:
            let ownIDs = Set(scene.shots.map(\.id))
            guard collisions.allSatisfy({ ownIDs.contains($0.id) }) else { throw ProjectIOError.invalid("This output is occupied by another song. Change the position or output.") }
        }
        return result
    }
    public static func applying(_ shot: Shot, to scene: ShowScene, mode: ShotPlacementMode) -> ShowScene {
        var result = scene
        result.shots.removeAll { $0.id == shot.id }
        if mode == .replaceRange { return RehearsalRecording.inserting(shot, into: result) }
        result.shots.append(shot)
        result.shots.sort { $0.startFrame == $1.startFrame ? $0.id.uuidString < $1.id.uuidString : $0.startFrame < $1.startFrame }
        return result
    }
}
