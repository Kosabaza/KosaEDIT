import Foundation

@main
enum TimelineRenderCacheRegression {
    static func main() {
        var failures = 0, passes = 0
        func check(_ name: String, _ value: @autoclosure () -> Bool) {
            if value() { passes += 1; print("PASS " + name) } else { failures += 1; print("FAIL " + name) }
        }
        let sources = (1...40).map { CameraSource(id: $0, inputID: UInt64($0), name: "CAM \($0)") }
        let scenes = (0..<20).map { song -> ShowScene in
            let start: Int64 = 90000 + Int64(song * 30000)
            let shots = (0..<1000).map { index in
                Shot(sourceID: index % 40 + 1, startFrame: start + Int64(index * 25), durationFrames: 25,
                     route: .init(kind: [.program, .preview, .aux][index % 3], index: 0), title: "Shot \(index)")
            }
            let markers = (0..<10).map { TimelineMarker(frame: start + Int64($0 * 2500), title: "Marker \($0)") }
            return .init(name: "Song \(song)", startFrame: start, durationFrames: 25000, shots: shots, markers: markers)
        }
        var project = ShowProject(sources: sources, scenes: scenes)
        let cache = TimelineRenderCache()
        let started = ProcessInfo.processInfo.systemUptime
        let data = cache.resolve(project: project, revision: 0, sceneID: scenes[0].id, wholeSetlist: true, cameras: true)
        let coldTime = ProcessInfo.processInfo.systemUptime - started
        check("all 20 songs and 20,000 shots retain indexed rows", data.scenes.count == 20 && data.laneShots.values.flatMap { $0.values }.reduce(0) { $0 + $1.count } == 20000)
        check("same camera keeps separate Program, Preview and AUX rows", data.lanes.filter { $0.source?.id == 1 }.count == 3)
        check("cached drag row geometry preserves camera duplicates for independent outputs", data.cameraRows.count == 120 && Array(data.cameraRows.prefix(6)) == [1, 1, 1, 2, 2, 2])
        check("cached original row locates the last camera AUX without searching other rows", data.laneRows[TimelineLane.key(sourceID: 40, route: .init(kind: .aux))] == 117)
        check("stored lane identities remain independent of editable camera names", TimelineLane(source: .init(id: 1, inputID: 1, name: "Renamed camera"), route: .init()).id == TimelineLane.key(sourceID: 1, route: .init()))
        check("marker edges are indexed once per song", data.markerEdges[scenes[0].id]?.count == 2000)
        check("all indexed rows retain their camera and route", data.scenes.allSatisfy { scene in data.lanes.allSatisfy { lane in (data.laneShots[scene.id]?[lane.id] ?? []).allSatisfy { $0.sourceID == lane.source?.id && $0.route == lane.route } } })

        let warmStarted = ProcessInfo.processInfo.systemUptime
        var total = 0
        for _ in 0..<10000 { total += cache.resolve(project: project, revision: 0, sceneID: scenes[0].id, wholeSetlist: true, cameras: true).lanes.count }
        let warmTime = ProcessInfo.processInfo.systemUptime - warmStarted
        check("10,000 playback lookups do not rebuild layout", cache.rebuildCount == 1 && total == data.lanes.count * 10000)
        _ = cache.resolve(project: project, revision: 0, sceneID: scenes[1].id, wholeSetlist: true, cameras: true)
        check("whole-setlist selection changes do not rebuild static indexes", cache.rebuildCount == 1)
        let selected = cache.resolve(project: project, revision: 0, sceneID: scenes[1].id, wholeSetlist: false, cameras: true)
        check("scope changes rebuild to the selected song", cache.rebuildCount == 2 && selected.scenes.map(\.id) == [scenes[1].id])
        let selectedOther = cache.resolve(project: project, revision: 0, sceneID: scenes[0].id, wholeSetlist: false, cameras: true)
        check("selected-song changes invalidate scope cache", cache.rebuildCount == 3 && selectedOther.scenes.map(\.id) == [scenes[0].id])
        let sequential = cache.resolve(project: project, revision: 0, sceneID: scenes[0].id, wholeSetlist: false, cameras: false)
        check("sequential layout groups by independent output routes", cache.rebuildCount == 4 && sequential.lanes.count == 3 && sequential.lanes.allSatisfy { $0.source == nil } && sequential.laneShots[scenes[0].id]?.values.reduce(0, { $0 + $1.count }) == 1000)
        check("route-only layout keeps an empty camera drag row map and all output positions", sequential.cameraRows.isEmpty && sequential.laneRows.count == 3)
        check("automatic scene selection checks neighbours across all songs", selected.neighbours(sceneID: scenes[1].id, route: .init()).count == scenes.reduce(0, { $0 + $1.shots.filter { $0.route == .init() }.count }))
        project.settings.autoScene = false
        project.sources[0].name = "Updated camera"
        project.scenes[0].shots[0].durationFrames = 20
        let edited = cache.resolve(project: project, revision: 1, sceneID: scenes[0].id, wholeSetlist: false, cameras: true)
        check("project revision updates source labels and shot ranges", edited.sources[1]?.name == "Updated camera" && edited.laneShots[scenes[0].id]?[TimelineLane.key(sourceID: 1, route: .init())]?.first?.durationFrames == 20)
        check("manual scene selection limits neighbours to selected song", edited.neighbours(sceneID: scenes[0].id, route: .init()).count == project.scenes[0].shots.filter { $0.route == .init() }.count)
        check("cache replacement does not mutate previous rendered snapshot", data.sources[1]?.name == "CAM 1" && data.scenes[0].shots[0].durationFrames == 25)
        let oldCount = cache.rebuildCount
        project.id = UUID()
        _ = cache.resolve(project: project, revision: 1, sceneID: scenes[0].id, wholeSetlist: false, cameras: true)
        check("new project identity invalidates even the same revision", cache.rebuildCount == oldCount + 1)

        let textCache = TimelineRenderCache()
        var textProject = ShowProject(sources: sources, scenes: scenes)
        let beforeText = textCache.resolve(project: textProject, revision: 0, sceneID: scenes[0].id, wholeSetlist: true, cameras: true)
        textProject.sources[0].name = "Text-only camera"
        textProject.scenes[0].shots[0].notes = "New notes"
        textProject.scenes[0].shots[0].title = "New title"
        let afterText = textCache.resolve(project: textProject, revision: 1, sceneID: scenes[0].id, wholeSetlist: true, cameras: true)
        check("metadata edit keeps sorted interval geometry", textCache.rebuildCount == 1 && textCache.metadataRefreshCount == 1 && afterText.projection == beforeText.projection)
        check("metadata refresh returns current visible labels", afterText.sources[1]?.name == "Text-only camera" && afterText.shotIndexes[scenes[0].id]?.values.contains(where: { $0.shot(id: textProject.scenes[0].shots[0].id)?.notes == "New notes" }) == true)
        check("metadata refresh preserves prior immutable snapshot", beforeText.scenes[0].shots[0].notes != "New notes")
        textProject.scenes[0].shots[0].durationFrames -= 1
        let oneSceneEdit = textCache.resolve(project: textProject, revision: 2, sceneID: scenes[0].id, wholeSetlist: true, cameras: true)
        check("real interval edit rebuilds geometry", textCache.rebuildCount == 2)
        check("interval edit rebuilds only its affected song", oneSceneEdit.reindexedSceneCount == 1)

        // Compare the previous view's per-source/per-scene filters to the cache
        // on the same dataset. Timing is diagnostic, never a flaky pass limit.
        let legacyStarted = ProcessInfo.processInfo.systemUptime
        var legacyTotal = 0
        for _ in 0..<10 {
            let all = scenes.flatMap(\.shots)
            let lanes = sources.flatMap { source -> [TimelineLane] in
                let shots = all.filter { $0.sourceID == source.id }
                return Array(Set(shots.map(\.route))).map { TimelineLane(source: source, route: $0) }
            }
            for scene in scenes { for lane in lanes { legacyTotal += scene.shots.filter { $0.sourceID == lane.source?.id && $0.route == lane.route }.count } }
        }
        let legacyTime = ProcessInfo.processInfo.systemUptime - legacyStarted
        check("legacy and indexed row totals match", legacyTotal == 200000)
        print(String(format: "20k-shot cache: cold build %.3f ms; 10,000 warm lookups %.3f ms (%.3f µs/lookup); legacy layout %.3f ms/refresh", coldTime * 1000, warmTime * 1000, warmTime * 1000000 / 10000, legacyTime * 1000 / 10))

        // Use exactly the viewport and indexed queries used by the native host,
        // rather than timing a cache lookup while still rendering every shot.
        let zoom = 70.0, rowHeight = 62.0
        let visible = CGRect(x: 1400, y: 188, width: 1200, height: 520)
        let viewport = TimelineViewport.prefetched(visible: visible, document: .init(width: 1_400_000, height: 188 + Double(data.lanes.count) * rowHeight))
        let visualFrames = Int64(floor(viewport.rect.minX / zoom * 25))..<Int64(ceil(viewport.rect.maxX / zoom * 25) + 1)
        func visibleWidgets(_ data: TimelineRenderData, _ viewport: TimelineViewport) -> (shots: Int, lanes: Int, segments: Int, markers: Int) {
            let rows = viewport.laneRange(count: data.lanes.count, rowHeight: rowHeight)
            var count = 0, markerCount = 0
            let segments = data.visibleSegments(frames: visualFrames)
            for segment in segments {
                let frames = (segment.sourceStart + max(0, visualFrames.lowerBound-segment.visualStart))..<(segment.sourceStart + min(segment.duration, visualFrames.upperBound-segment.visualStart))
                for row in rows { count += data.visibleShots(sceneID: segment.sceneID, laneID: data.lanes[row].id, frames: frames, retaining: nil).count }
                markerCount += data.visibleMarkers(sceneID: segment.sceneID, frames: frames).count
            }
            return (count, rows.count, segments.count, markerCount)
        }
        let widgets20k = visibleWidgets(data, viewport)
        check("viewport renders fewer than 100 shots and 20 rows from 20,000 shots", widgets20k.shots < 100 && widgets20k.lanes < 20 && widgets20k.shots > 0)
        let moreScenes = scenes.map { scene -> ShowScene in var copy = scene; copy.id = UUID(); return copy }
        let project40k = ShowProject(sources: sources, scenes: scenes + moreScenes)
        let data40k = TimelineRenderData(project: project40k, sceneID: scenes[0].id, wholeSetlist: true, cameras: true)
        let widgets40k = visibleWidgets(data40k, viewport)
        check("doubling concert to 40,000 shots does not increase viewport view count", widgets40k.shots == widgets20k.shots && widgets40k.lanes == widgets20k.lanes && widgets40k.segments == widgets20k.segments)
        check("visible shots match an exhaustive interval filter", data.lanes.allSatisfy { lane in
            let frames = (scenes[0].startFrame + visualFrames.lowerBound)..<(scenes[0].startFrame + visualFrames.upperBound)
            let expected = (data.laneShots[scenes[0].id]?[lane.id] ?? []).filter { $0.startFrame < frames.upperBound && $0.endFrame > frames.lowerBound }
            return Set(data.visibleShots(sceneID: scenes[0].id, laneID: lane.id, frames: frames, retaining: nil).map(\.id)) == Set(expected.map(\.id))
        })
        let long = Shot(sourceID: 1, startFrame: 0, durationFrames: 1000)
        let short = Shot(sourceID: 1, startFrame: 100, durationFrames: 10)
        let later = Shot(sourceID: 1, startFrame: 1100, durationFrames: 10)
        let intervals = TimelineShotIndex([short, later, long])
        check("long shots beginning before the viewport remain visible", intervals.intersecting(500..<510).map(\.id) == [long.id])
        check("shots ending at viewport boundary are excluded", intervals.intersecting(1000..<1100).isEmpty)
        check("offscreen selected shot is retained through dragging", Set(intervals.intersecting(500..<510, retaining: short.id).map(\.id)) == Set([long.id, short.id]))
        check("scene boundary renders adjoining horizontal songs", data.visibleSegments(frames: 24999..<25001).count == 2)
        check("vertical virtualization preserves bottom camera rows", TimelineViewport.prefetched(visible: .init(x: 0, y: 7000, width: 1200, height: 400), document: .init(width: 10000, height: 7628)).laneRange(count: 120, rowHeight: 62).upperBound == 120)
        var gate = TimelineViewportRevision()
        for _ in 0..<36000 { _ = gate.update(visible: visible, document: .init(width: 1_400_000, height: 7628), content: 1) }
        check("36,000 clock refreshes do not replace hosted tracks", gate.rebuildCount == 1)
        let prefetchRevisions = gate.rebuildCount
        let insidePrefetch = CGRect(x: 1550, y: 210, width: 1200, height: 520)
        check("a grid-boundary crossing inside the prefetch retains its rendered root", !gate.update(visible: insidePrefetch, document: .init(width: 1_400_000, height: 7628), content: 1) && gate.rebuildCount == prefetchRevisions)
        for tick in 0..<3600 {
            _ = gate.update(visible: .init(x: 1400 + Double(tick) * zoom / 60, y: 188, width: 1200, height: 520), document: .init(width: 1_400_000, height: 7628), content: 1)
        }
        check("one minute of 60 Hz following rebuilds fewer than 30 viewport roots", gate.rebuildCount < 30)
        check("every visible position remains inside its rendered viewport after following", gate.viewport?.rect.contains(CGRect(x: 1400 + Double(3599) * zoom / 60, y: 188, width: 1200, height: 520)) == true)
        let revisionsBefore = gate.rebuildCount
        _ = gate.update(visible: .init(x: 5600, y: 188, width: 1200, height: 520), document: .init(width: 1_400_000, height: 7628), content: 2)
        check("editing invalidates the viewport even without a scroll", gate.rebuildCount == revisionsBefore + 1)
        let documentRevisions = gate.rebuildCount
        _ = gate.update(visible: .init(x: 5600, y: 188, width: 1200, height: 520), document: .init(width: 1_400_001, height: 7628), content: 2)
        check("geometry-only document resize retains a slice covering the visible tracks", gate.rebuildCount == documentRevisions)
        let viewportStarted = ProcessInfo.processInfo.systemUptime
        var sampledWidgets = 0
        for _ in 0..<10000 { sampledWidgets += visibleWidgets(data40k, viewport).shots }
        let viewportTime = ProcessInfo.processInfo.systemUptime - viewportStarted
        check("viewport benchmark retains actual visible shot counts", sampledWidgets == widgets40k.shots * 10000)
        print(String(format: "40k-shot viewport: %d shots, %d lanes, %d songs; 10,000 viewport queries %.3f ms (%.3f µs/query); native host revisions %d per minute at 60 Hz", widgets40k.shots, widgets40k.lanes, widgets40k.segments, viewportTime * 1000, viewportTime * 1000000 / 10000, gate.rebuildCount - 1))
        let repeatedScenes = [ShowScene(name: "A", startFrame: 1000, durationFrames: 100), ShowScene(name: "B", startFrame: 1000, durationFrames: 100), ShowScene(name: "C", startFrame: 2000, durationFrames: 100)]
        let repeatedProjection = TimelineProjection(scenes: repeatedScenes)
        check("fractional playhead uses selected song when source time repeats", timelinePlayheadPosition(frame: 1000.5, projection: repeatedProjection, preferredSceneID: repeatedScenes[1].id, rate: .fps25, pixelsPerSecond: 25) == 100.5)
        check("source-time gaps hide playhead instead of crossing into next setlist song", timelinePlayheadPosition(frame: 1200, projection: repeatedProjection, preferredSceneID: repeatedScenes[0].id, rate: .fps25, pixelsPerSecond: 25) == nil)
        let midnight = ShowScene(name: "After midnight", startFrame: 0, durationFrames: 100)
        check("playhead interpolation follows 24-hour rollover", timelinePlayheadPosition(frame: Double(FrameRate.fps25.framesPerDay) + 0.5, projection: .init(scenes: [midnight]), preferredSceneID: midnight.id, rate: .fps25, pixelsPerSecond: 25) == 0.5)
        let dragShot = Shot(sourceID: 1, startFrame: 500, durationFrames: 25)
        let crowded = (0..<14000).map { i in Shot(sourceID: 1, startFrame: Int64(i*50), durationFrames: 25) }.filter { $0.startFrame != dragShot.startFrame }
        let dragBounds: Range<Int64> = 0..<700000
        let dragPlan = TimelineDragPlan(shot: dragShot, bounds: dragBounds, neighbours: crowded)
        check("drag plan preserves collision and magnet results on 14,000 neighbouring shots", (0..<500).allSatisfy { sample in
            let proposal = Int64((sample*1743)%710000)-5000
            return dragPlan.moving(to: proposal, snapFrames: 8) == TimelineEditing.move(dragShot, to: proposal, within: dragBounds, neighbours: crowded, snapFrames: 8)
        })
        check("resize plan preserves adjacent-shot prevention and magnet", (-50..<150).allSatisfy { sample in
            dragPlan.resizing(to: Int64(sample+500), snapFrames: 8) == TimelineEditing.resizeEnd(dragShot, to: Int64(sample+500), within: dragBounds, neighbours: crowded, snapFrames: 8)
        })
        let trimShot = Shot(sourceID: 1, startFrame: 100, durationFrames: 200)
        let before = Shot(sourceID: 2, startFrame: 0, durationFrames: 70)
        let after = Shot(sourceID: 2, startFrame: 350, durationFrames: 50)
        let simultaneous = [Shot(sourceID: 1, startFrame: 0, durationFrames: 500, route: .init(kind: .preview)),
                            Shot(sourceID: 1, startFrame: 0, durationFrames: 500, route: .init(kind: .aux))]
        let trimPlan = TimelineDragPlan(shot: trimShot, bounds: 0..<500, neighbours: [before, after] + simultaneous)
        check("left trim changes start while keeping the original end", trimPlan.trimmingStart(to: 150, snapFrames: 0)?.startFrame == 150 && trimPlan.trimmingStart(to: 150, snapFrames: 0)?.endFrame == 300)
        check("left trim clamps to a previous camera on the same output", trimPlan.trimmingStart(to: 0, snapFrames: 0)?.startFrame == 70)
        check("left trim magnet attracts the previous shot without changing other outputs", trimPlan.trimmingStart(to: 75, snapFrames: 8)?.startFrame == 70 && trimPlan.trimmingStart(to: 75, snapFrames: 0)?.startFrame == 75)
        check("left trim never removes the last frame", trimPlan.trimmingStart(to: 500, snapFrames: 0)?.durationFrames == 1)
        let freeTrimPlan = TimelineDragPlan(shot: trimShot, bounds: 50..<500, neighbours: simultaneous)
        check("both trim edges clamp to song boundaries and allow the same camera on Preview and AUX", freeTrimPlan.trimmingStart(to: 0, snapFrames: 0)?.startFrame == 50 && freeTrimPlan.resizing(to: 900, snapFrames: 0)?.endFrame == 500)
        let session = TimelineShotDragSession(projectID: UUID(), sceneID: UUID(), kind: .start, plan: trimPlan,
            pixelsPerSecond: 25, rate: .fps25, bpm: 120, snapToBeat: false, snapFrames: 0)
        check("mouse preview remains anchored to its original shot across repeated deltas", session.preview(delta: 50).startFrame == 150 && session.preview(delta: 80).startFrame == 180 && session.preview(delta: 80).endFrame == 300 && session.plan.shot == trimShot)
        let beatSession = TimelineShotDragSession(projectID: UUID(), sceneID: UUID(), kind: .end, plan: trimPlan,
            pixelsPerSecond: 25, rate: .fps25, bpm: 120, snapToBeat: true, snapFrames: 0)
        check("end trim applies beat snapping to the pointer delta", beatSession.preview(delta: 20).endFrame == 325 && beatSession.preview(delta: -20).endFrame == 275)
        check("invalid pointer geometry leaves a shot untouched", session.preview(delta: .nan) == trimShot && session.preview(delta: .infinity) == trimShot)
        let overlapping = [Shot(sourceID: 1, startFrame: 0, durationFrames: 700000)]
        let blockedPlan = TimelineDragPlan(shot: dragShot, bounds: dragBounds, neighbours: overlapping)
        check("invalid imported overlap refuses both move and resize", blockedPlan.moving(to: 1000, snapFrames: 8) == nil && blockedPlan.resizing(to: 550, snapFrames: 8) == nil)
        let markerEdges = crowded.flatMap { [$0.startFrame, $0.endFrame] }.sorted()
        check("binary marker magnets preserve nearest legal edge", (0..<500).allSatisfy { sample in
            let proposal = Int64((sample*1743)%700000)
            let expected = markerEdges.filter(dragBounds.contains).min { abs($0-proposal) < abs($1-proposal) }
            return timelineNearestEdge(proposal, edges: markerEdges, bounds: dragBounds) == expected
        })
        let dragStarted = ProcessInfo.processInfo.systemUptime
        var dragTotal: Int64 = 0
        for sample in 0..<10000 { dragTotal += dragPlan.moving(to: Int64((sample*1743)%700000), snapFrames: 8)?.startFrame ?? 0 }
        let dragTime = ProcessInfo.processInfo.systemUptime-dragStarted
        check("drag benchmark performs actual legal position queries", dragTotal > 0)
        print(String(format: "14k-neighbour drag plan: 10,000 mouse-position queries %.3f ms (%.3f µs/query)", dragTime*1000, dragTime*1000000/10000))
        let ordinaryGrid = TimelineGridPlan(pixels: 80..<500, pixelsPerSecond: 70, intervalSeconds: 0.5)
        check("beat grid preserves ordinary 120 BPM phase and spacing", ordinaryGrid?.firstPixel == 70 && ordinaryGrid?.stepPixels == 35 && ordinaryGrid?.count == 13)
        let extremeTempos = [1e6, 1e100, 1e300, Double.greatestFiniteMagnitude]
        check("extreme finite BPM has a pixel-bounded drawing budget", extremeTempos.allSatisfy { bpm in
            [10.0, 70, 220].allSatisfy { zoom in
                guard let interval = TimelineBeatGrid.intervalSeconds(bpm: bpm),
                      let grid = TimelineGridPlan(pixels: 1700..<37700, pixelsPerSecond: zoom, intervalSeconds: interval) else { return false }
                return grid.count <= 2048 && grid.stepPixels >= 6 && (0..<grid.count).allSatisfy { grid.pixel(at: $0).isFinite }
            }
        })
        check("extreme finite BPM snaps to representable frames without overflow", extremeTempos.allSatisfy { bpm in
            TimelineBeatGrid.frameDelta(pixels: 1700, pixelsPerSecond: 70, rate: .fps25, bpm: bpm, snapToBeat: true) == 607
        })
        check("invalid tempo falls back to frame snapping", [Double.nan, .infinity, -.infinity, 0, -1].allSatisfy { bpm in
            TimelineBeatGrid.intervalSeconds(bpm: bpm) == nil && TimelineBeatGrid.frameDelta(pixels: 35, pixelsPerSecond: 70, rate: .fps25, bpm: bpm, snapToBeat: true) == 13
        })
        check("invalid geometry never enters grid or gesture integer conversions", [Double.nan, .infinity, -.infinity, 0, -1].allSatisfy { zoom in
            TimelineGridPlan(pixels: 0..<100, pixelsPerSecond: zoom, intervalSeconds: 1) == nil && TimelineBeatGrid.frameDelta(pixels: 35, pixelsPerSecond: zoom, rate: .fps25, bpm: 120, snapToBeat: true) == nil
        })
        check("ordinary beat snapping retains existing positive and negative rounding", TimelineBeatGrid.frameDelta(pixels: 35, pixelsPerSecond: 70, rate: .fps25, bpm: 120, snapToBeat: true) == 12 && TimelineBeatGrid.frameDelta(pixels: -35, pixelsPerSecond: 70, rate: .fps25, bpm: 120, snapToBeat: true) == -12)
        let gridStarted = ProcessInfo.processInfo.systemUptime
        var actualLines = 0, linePositions = 0.0
        for sample in 0..<10000 {
            let left = Double(sample) * 0.1
            let grid = TimelineGridPlan(pixels: left..<(left + 1200), pixelsPerSecond: 70, intervalSeconds: 60 / 1e300)!
            actualLines += grid.count
            for index in 0..<grid.count { linePositions += grid.pixel(at: index) }
        }
        let gridTime = ProcessInfo.processInfo.systemUptime - gridStarted
        check("dense BPM grid benchmark evaluates actual bounded line positions", actualLines > 0 && actualLines <= 2020000 && linePositions.isFinite)
        print(String(format: "Extreme-BPM grid: 10,000 viewport plans + %d line positions %.3f ms (%.3f µs/viewport); bounded independently of BPM", actualLines, gridTime*1000, gridTime*1000000/10000))
        let sparseWide = [Shot(sourceID: 1, startFrame: 0, durationFrames: 2500), Shot(sourceID: 2, startFrame: 2500, durationFrames: 2500)]
        let sparsePolicy = TimelineInteractiveShotPlan(shots: sparseWide, pixelsPerFrame: 3.75 / 25, budget: 32)
        check("two 100-second shots remain mouse-editable below the old four-pixel zoom cutoff", !sparsePolicy.usesOverview && sparsePolicy.shots == sparseWide)
        let denseShort = (0..<20_000).map { Shot(sourceID: 1, startFrame: Int64($0 * 2), durationFrames: 1) }
        for zoom in [0.01, 3.75, 4, 25, 100] {
            let policy = TimelineInteractiveShotPlan(shots: denseShort, pixelsPerFrame: zoom / 25, budget: 16)
            check("20k one-frame shots keep density-based controls bounded at \(zoom) px/s", policy.usesOverview && policy.shots.count <= 15)
        }
        let wideOverlaps = (0..<2000).map { Shot(sourceID: 1, startFrame: 0, durationFrames: 1000, title: "Wide \($0)") }
        let widePolicy = TimelineInteractiveShotPlan(shots: wideOverlaps, pixelsPerFrame: 4 / 25, budget: 11)
        check("imported wide overlaps cannot exceed their allocated native block quota", widePolicy.usesOverview && widePolicy.shots.count == 10)
        let selectedIndex = TimelineShotIndex(wideOverlaps)
        check("selected overlay retrieves the exact nonrepresentative shot via indexed identity", selectedIndex.shot(id: wideOverlaps.last!.id) == wideOverlaps.last && selectedIndex.shot(id: UUID()) == nil)
        for (lanes, segments) in [(1, 1), (20, 3), (40, 25), (1000, 1000)] {
            let quota = TimelineInteractiveShotPlan.budget(lanes: lanes, segments: segments)
            check("aggregate shot control quota is bounded across \(lanes) lanes and \(segments) setlist segments", quota * lanes * segments <= TimelineInteractiveShotPlan.maximumBlocks)
        }
        print("Timeline render cache regression: \(passes) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }
}
