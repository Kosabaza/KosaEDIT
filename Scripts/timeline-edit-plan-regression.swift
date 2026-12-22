import Foundation

@main enum TimelineEditPlanRegression {
    static func main() {
        var checks = 0, failures = 0
        func check(_ title: String, _ value: Bool) { checks += 1; if !value { failures += 1 }; print((value ? "PASS " : "FAIL ") + title) }
        let shot = Shot(sourceID: 1, startFrame: 100, durationFrames: 100, alternativeSourceID: 40)
        let next = Shot(sourceID: 2, startFrame: 400, durationFrames: 100)
        let plan = TimelineDragPlan(shot: shot, bounds: 0..<1000, neighbours: [shot,next], magnets: [300], magnetSnapFrames: 8)
        check("moving shot start attracts a frozen playhead target", plan.moving(to: 294, snapFrames: 0)?.startFrame == 300)
        check("moving shot end attracts the playhead independently of start", plan.moving(to: 194, snapFrames: 0)?.endFrame == 300)
        check("right trim attracts a playhead without enabling neighbour magnets", plan.resizing(to: 294, snapFrames: 0)?.endFrame == 300)
        let leftPlan = TimelineDragPlan(shot: shot, bounds: 0..<1000, neighbours: [shot,next], magnets: [150], magnetSnapFrames: 8)
        check("left trim attracts the playhead and preserves the original end", leftPlan.trimmingStart(to: 155, snapFrames: 0)?.startFrame == 150 && leftPlan.trimmingStart(to: 155, snapFrames: 0)?.endFrame == 200)
        check("playhead magnet does not also enable neighbour attraction", plan.resizing(to: 395, snapFrames: 0)?.endFrame == 395)
        check("neighbour attraction can still be enabled independently", plan.resizing(to: 395, snapFrames: 8)?.endFrame == 400)
        check("outside magnetic tolerance keeps the exact frame", plan.resizing(to: 290, snapFrames: 0)?.endFrame == 290)
        let blocked = TimelineDragPlan(shot: shot, bounds: 0..<1000, neighbours: [next], magnets: [450], magnetSnapFrames: 8)
        check("playhead snapping cannot overlap another camera on the output", blocked.moving(to: 446, snapFrames: 0)?.startFrame == 500)
        check("playhead snapping cannot resize through an occupied output", blocked.resizing(to: 446, snapFrames: 0)?.endFrame == 400)
        let session = TimelineShotDragSession(projectID: UUID(), sceneID: UUID(), kind: .move, plan: plan, pixelsPerSecond: 25, rate: .fps25, bpm: 120, snapToBeat: false, snapFrames: 0, cameraRows: [1,1,1,40,40,3], originalRow: 2, rowHeight: 62)
        let vertical = session.preview(delta: 0, verticalDelta: 62)
        check("vertical drag uses the real source ID rather than arithmetic camera numbers", vertical.sourceID == 40)
        check("vertical drag keeps output time duration title and transition", vertical.route == shot.route && vertical.startFrame == shot.startFrame && vertical.durationFrames == shot.durationFrames && vertical.title == shot.title && vertical.transition == shot.transition)
        check("choosing the former alternative clears a self-referencing fallback", vertical.alternativeSourceID == nil)
        check("less than half a camera row keeps the original assignment", session.preview(delta: 0, verticalDelta: 30).sourceID == 1)
        check("rounding across a camera row selects its exact destination", session.preview(delta: 0, verticalDelta: 32).sourceID == 40)
        check("drag can skip repeated route rows and several camera IDs", session.preview(delta: 0, verticalDelta: 186).sourceID == 3)
        check("negative vertical movement follows the ordered rows", session.preview(delta: 0, verticalDelta: -62).sourceID == 1)
        check("out-of-bounds vertical movement refuses an invalid camera", session.preview(delta: 0, verticalDelta: 1000).sourceID == shot.sourceID)
        check("vertical preview is anchored to initial rows across repeated samples", session.rowOffset(verticalDelta: 62) == 62 && session.rowOffset(verticalDelta: 62) == 62 && session.rowOffset(verticalDelta: 186) == 186)
        check("diagonal drag changes camera and position in one captured preview", session.preview(delta: 50, verticalDelta: 62).startFrame == 150 && session.preview(delta: 50, verticalDelta: 62).sourceID == 40)
        for invalid in [Double.nan, .infinity, -.infinity, Double.greatestFiniteMagnitude] {
            check("invalid vertical geometry cannot reach integer row conversion \(invalid)", session.preview(delta: 0, verticalDelta: invalid).sourceID == shot.sourceID && session.rowOffset(verticalDelta: invalid) == 0)
        }
        for invalidHeight in [Double.nan, .infinity, 0, -1] {
            var invalid = session; invalid.rowHeight = invalidHeight
            check("invalid row height cannot create a camera or nonfinite preview offset \(invalidHeight)", invalid.sourceID(verticalDelta: 62) == shot.sourceID && invalid.rowOffset(verticalDelta: 62) == 0)
        }
        var horizontalOnly = session; horizontalOnly.cameraRows = []
        check("output-oriented timelines remain horizontal-only", horizontalOnly.preview(delta: 0, verticalDelta: 62).sourceID == shot.sourceID && horizontalOnly.rowOffset(verticalDelta: 62) == 0)
        let trim = TimelineShotDragSession(projectID: UUID(), sceneID: UUID(), kind: .end, plan: plan, pixelsPerSecond: 25, rate: .fps25, bpm: 120, snapToBeat: false, snapFrames: 0, cameraRows: [1,40], originalRow: 0, rowHeight: 62)
        check("dragging a trim grip vertically never changes the camera", trim.preview(delta: 20, verticalDelta: 62).sourceID == shot.sourceID)
        let largeShots = (0..<25_000).map { index in Shot(sourceID: index % 40 + 1, startFrame: Int64(index * 25), durationFrames: 25, route: .init(kind: index % 3 == 0 ? .aux : .program, index: index % 3 == 0 ? index % 8 : index % 4)) }
        let largeScene = ShowScene(name: "Large ripple", startFrame: 0, durationFrames: 625_000, shots: largeShots)
        let largeProject = ShowProject(sources: (1...40).map { .init(id: $0, inputID: UInt64($0), name: "CAM \($0)") }, scenes: [largeScene])
        var elapsed = 0.0, valid = true, preservesIDs = true
        for _ in 0..<5 {
            let started = ProcessInfo.processInfo.systemUptime
            do {
                let changed = try TimelineRippleEdit.prepare(scene: largeScene, playhead: 312_513, direction: .previous, scope: .song, route: nil, rate: .fps25)
                var candidate = largeProject; candidate.scenes[0] = changed.scene
                valid = valid && ProjectIO.validate(candidate).allSatisfy { $0.severity != .error } && changed.scene.durationFrames == 624_987
                preservesIDs = preservesIDs && changed.scene.shots.map(\.id) == largeShots.map(\.id)
            } catch { valid = false }
            elapsed += ProcessInfo.processInfo.systemUptime - started
        }
        check("25,000-cue ripple plus route validation produces a valid project", valid)
        check("large ripple preserves cue identities and every independent output", preservesIDs)
        print(String(format: "25k-cue ripple + complete project validation: %.3f ms mean over five real edits; sorted output validation", elapsed / 5 * 1000))
        print("Timeline edit plan regression: \(checks - failures) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }
}
