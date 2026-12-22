import Foundation

public enum RehearsalRecording {
    /// Punches a recorded block into one route. Existing blocks are trimmed or split;
    /// unrelated routes and adjacent (non-overlapping) blocks remain unchanged.
    public static func inserting(_ shot: Shot, into scene: ShowScene) -> ShowScene {
        guard shot.startFrame >= 0, shot.durationFrames > 0, shot.startFrame <= Int64.max - shot.durationFrames else { return scene }
        var result = scene
        var retained: [Shot] = []
        let start = shot.startFrame, end = shot.endFrame
        for previous in scene.shots {
            guard previous.route == shot.route, previous.startFrame >= 0, previous.durationFrames > 0,
                  previous.startFrame <= Int64.max - previous.durationFrames,
                  previous.startFrame < end, previous.endFrame > start else { retained.append(previous); continue }
            if previous.startFrame < start {
                var left = previous
                left.durationFrames = start - previous.startFrame
                retained.append(left)
            }
            if previous.endFrame > end {
                var right = previous
                right.id = UUID()
                right.macroIndex = nil // The original start side effect is not repeated by a punch-in fragment.
                right.startFrame = end
                right.durationFrames = previous.endFrame - end
                retained.append(right)
            }
        }
        retained.append(shot)
        result.shots = retained.sorted { $0.startFrame == $1.startFrame ? $0.id.uuidString < $1.id.uuidString : $0.startFrame < $1.startFrame }
        let originalEnd = scene.durationFrames > 0 && scene.startFrame <= Int64.max - scene.durationFrames ? scene.endFrameForRecording : scene.startFrame
        result.startFrame = min(scene.startFrame, start)
        let latestEnd = max(originalEnd, end)
        if result.startFrame >= 0 && latestEnd >= result.startFrame { result.durationFrames = latestEnd - result.startFrame }
        return result
    }
}

private extension ShowScene {
    var endFrameForRecording: Int64 { startFrame + durationFrames }
}
