import Foundation
import AppKit
import SwiftUI

private final class TimelineLiveResizeProbe: NSScrollView {
    override var inLiveResize: Bool { true }
}

@main
@MainActor
enum TimelineHostRegression {
    static func main() {
        // No window, project, device, network service or existing application is
        // opened. AppKit still lays out the actual production NSHostingViews.
        NSApplication.shared.setActivationPolicy(.prohibited)
        var failures = 0, checks = 0
        func check(_ name: String, _ value: @autoclosure () -> Bool) {
            checks += 1
            if value() { print("PASS " + name) } else { failures += 1; print("FAIL " + name) }
        }
        let scroll = TimelineNativeScrollView(frame: .init(x: 0, y: 0, width: 1200, height: 600))
        scroll.hasHorizontalScroller = true; scroll.hasVerticalScroller = true
        let labelScroll = TimelineLabelScrollView(frame: .init(x: 0, y: 0, width: 150, height: 600))
        let document = TimelineDocumentView(frame: .init(x: 0, y: 0, width: 1_400_000, height: 7628))
        let labelDocument = TimelineDocumentView(frame: .init(x: 0, y: 0, width: 150, height: 7628))
        let hosting = NSHostingView(rootView: AnyView(EmptyView())); hosting.sizingOptions = []
        let labelHosting = NSHostingView(rootView: AnyView(EmptyView())); labelHosting.sizingOptions = []
        let playhead = NativeTimelinePlayhead(); document.addSubview(hosting); document.addSubview(playhead); labelDocument.addSubview(labelHosting)
        scroll.documentView = document; labelScroll.documentView = labelDocument
        scroll.tile(); labelScroll.tile()
        let coordinator = SmoothTimelineScrollView<Text, Text>.Coordinator()
        coordinator.scrollView = scroll; coordinator.labelScrollView = labelScroll
        coordinator.document = document; coordinator.labelDocument = labelDocument
        coordinator.hosting = hosting; coordinator.labelHosting = labelHosting; coordinator.playhead = playhead
        coordinator.width = 1_400_000; coordinator.height = 7628; coordinator.pixelsPerSecond = 70
        let scene = ShowScene(name: "Concert", startFrame: 90000, durationFrames: 500000)
        coordinator.projection = .init(scenes: [scene]); coordinator.preferredSceneID = scene.id
        coordinator.revision = 1
        var trackRoots = 0, labelRoots = 0
        coordinator.buildContent = { viewport in trackRoots += 1; return AnyView(Text("Visible tracks").frame(width: viewport.rect.width, height: viewport.rect.height, alignment: .topLeading)) }
        coordinator.buildLabels = { viewport in labelRoots += 1; return AnyView(Text("Camera labels").frame(width: 150, height: viewport.rect.height, alignment: .topLeading)) }
        coordinator.observeBounds(); coordinator.updateViewport()
        hosting.layoutSubtreeIfNeeded(); labelHosting.layoutSubtreeIfNeeded()
        check("native timeline hosts a bounded region instead of the 1.4-million-pixel document", hosting.frame.width < 3000 && hosting.frame.height < 1400 && document.frame.width == 1_400_000)
        let initialRoots = trackRoots
        let initialX = playhead.frame.midX
        for sample in 0..<1800 {
            coordinator.setSample(frame: 90000 + Int64(sample), sampledAt: ProcessInfo.processInfo.systemUptime, running: true, rate: .fps25)
            coordinator.tick()
        }
        check("1,800 playback samples move native playhead without replacing NSHostingView root", trackRoots == initialRoots && playhead.frame.midX > initialX)
        check("clock samples do not rebuild camera labels", labelRoots == initialRoots)
        coordinator.follow = true
        let beforeFollow = trackRoots
        let labelsBeforeFollow = labelRoots
        let started = ProcessInfo.processInfo.systemUptime
        for displayTick in 0..<3600 {
            coordinator.setSample(frame: 90000 + Int64(Double(displayTick) * 25 / 60), sampledAt: ProcessInfo.processInfo.systemUptime, running: true, rate: .fps25)
            coordinator.tick()
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - started
        let followRoots = trackRoots - beforeFollow
        check("3,600 native following ticks rebuild fewer than 30 hosted roots", followRoots < 30 && followRoots > 0)
        check("horizontal following never rebuilds the frozen camera labels", labelRoots == labelsBeforeFollow)
        check("programmatic following does not accidentally trigger manual-scroll hold", coordinator.manualUntil == 0)
        scroll.contentView.scroll(to: .init(x: scroll.contentView.bounds.minX, y: 6500)); coordinator.updateViewport()
        hosting.layoutSubtreeIfNeeded(); labelHosting.layoutSubtreeIfNeeded()
        check("virtualized camera labels stay vertically aligned with tracks", abs(labelScroll.contentView.bounds.minY - scroll.contentView.bounds.minY) < 0.01 && hosting.frame.minY == labelHosting.frame.minY)
        check("vertical camera scrolling updates the label slice once", labelRoots == labelsBeforeFollow + 1)
        check("offscreen native host stays bounded at bottom of timeline", hosting.frame.height < 1400 && hosting.frame.minY > 5000)
        let requestedX = scroll.contentView.bounds.minX + 500
        scroll.contentView.scroll(to: .init(x: requestedX, y: scroll.contentView.bounds.minY))
        coordinator.updateViewport(); coordinator.tick()
        check("manual native scrollbar movement suspends following", coordinator.manualUntil > ProcessInfo.processInfo.systemUptime && abs(scroll.contentView.bounds.minX-requestedX) < 0.01)
        let beforeEdit = trackRoots
        coordinator.revision &+= 1; coordinator.updateViewport()
        check("editing replaces bounded native track root once", trackRoots == beforeEdit + 1)
        let labelsBeforeHighlight = labelRoots
        coordinator.revision &+= 1; coordinator.updateViewport()
        check("active shot changes leave camera labels mounted", labelRoots == labelsBeforeHighlight)
        coordinator.labelRevision &+= 1; coordinator.updateViewport()
        check("camera label content changes invalidate their own root", labelRoots == labelsBeforeHighlight + 1)
        check("offscreen host starts no animation timer", coordinator.timer == nil)
        let hiddenWindow = NSWindow(contentRect: .init(x: 0, y: 0, width: 1200, height: 600), styleMask: .borderless, backing: .buffered, defer: false)
        hiddenWindow.isReleasedWhenClosed = false; hiddenWindow.contentView = scroll
        coordinator.observeWindow(hiddenWindow)
        let hiddenPlayhead = playhead.frame
        let hiddenRoots = trackRoots
        coordinator.setSample(frame: 90000 + 5000, sampledAt: ProcessInfo.processInfo.systemUptime, running: true, rate: .fps25)
        coordinator.revision &+= 1; coordinator.updateViewport()
        check("hidden window retains latest clock without animation or track rebuild", coordinator.sampledFrame == 95000 && coordinator.timer == nil && playhead.frame == hiddenPlayhead && trackRoots == hiddenRoots)
        hiddenWindow.contentView = nil; coordinator.observeWindow(nil)
        check("reattaching offscreen host renders latest retained clock and revision", playhead.frame != hiddenPlayhead && trackRoots == hiddenRoots + 1)
        hiddenWindow.close(); coordinator.removeWindowObservers()
        coordinator.follow = false
        let speedRoots = trackRoots
        for speed in TimelinePlaybackSpeed.presets {
            coordinator.setSample(frame: 90000, sampledAt: 100, running: true, rate: .fps25, playbackSpeed: speed)
            coordinator.tick(at: 100.05)
            let sample = PlaybackState.Sample(frame: 90000, receivedLTCFrame: nil, sampledAt: 100,
                receivedLTCSampledAt: nil, running: true, rate: .fps25, playbackSpeed: speed)
            let expectedX = timelinePlayheadPosition(frame: sample.visualFrame(at: 100.05), projection: coordinator.projection,
                preferredSceneID: scene.id, rate: .fps25, pixelsPerSecond: 70)!
            check("native playhead matches coherent clock interpolation at \(speed)x", abs(playhead.frame.midX - expectedX) < 0.000_001)
        }
        check("manual speed changes keep the hosted track root stable", trackRoots == speedRoots)
        coordinator.setSample(frame: 90000, sampledAt: 100, running: false, rate: .fps25, playbackSpeed: 2)
        coordinator.tick(at: 1000)
        check("stopped native playhead ignores manual speed", playhead.frame.midX == 0)
        coordinator.projection = .init(scenes: [.init(name: "Midnight", startFrame: 0, durationFrames: 100)])
        coordinator.preferredSceneID = nil
        coordinator.setSample(frame: FrameRate.fps25.framesPerDay - 1, sampledAt: 100, running: true, rate: .fps25, playbackSpeed: 2)
        coordinator.tick(at: 100.03)
        check("native speed interpolation follows timecode midnight without a jump", abs(playhead.frame.midX - 1.4) < 0.000_001)
        let reverseRoots = trackRoots
        coordinator.projection = .init(scenes: [.init(name: "Reverse", startFrame: 0, durationFrames: 1000)])
        coordinator.preferredSceneID = nil
        for speed in TimelineShuttle.speeds {
            coordinator.setSample(frame: 100, sampledAt: 100, running: true, rate: .fps25, playbackSpeed: -speed, visualPosition: 100.75)
            coordinator.tick(at: 100.05)
            let expected = (100.75 - 0.05 * 25 * speed) / 25 * 70
            check("native reverse playhead preserves exact phase at \(speed)x", abs(playhead.frame.midX - expected) < 0.000_001)
        }
        check("reverse playback preserves the hosted track root", trackRoots == reverseRoots)
        coordinator.setSample(frame: 0, sampledAt: 100, running: true, rate: .fps25, playbackSpeed: -2, visualPosition: 0.25)
        coordinator.tick(at: 100.04)
        check("native reverse playhead stops at zero without a midnight jump", playhead.frame.midX == 0)
        coordinator.running = false; coordinator.follow = true; coordinator.canScrub = true
        let first = ShowScene(name: "A", startFrame: 100, durationFrames: 1000)
        let second = ShowScene(name: "B", startFrame: 100, durationFrames: 1000)
        coordinator.projection = .init(scenes: [first, second]); coordinator.preferredSceneID = first.id
        var targets: [TimelineProjection.Location] = []
        coordinator.onScrub = { targets.append($0) }
        scroll.contentView.scroll(to: .init(x: 200, y: 0))
        coordinator.scrubbing = true; coordinator.scrubPointerX = Double(scroll.contentView.bounds.width - 1); coordinator.lastScrubTime = 10
        coordinator.tickScrub(at: 10.05)
        check("held pointer at right edge scrolls even without a new mouse event", scroll.contentView.bounds.minX > 200 && targets.count == 1)
        let firstTarget = targets.last!, firstOffset = scroll.contentView.bounds.minX
        coordinator.tickScrub(at: 10.10)
        check("stationary right-edge scrub keeps moving the target", scroll.contentView.bounds.minX > firstOffset && targets.last!.frame > firstTarget.frame)
        coordinator.scrubPointerX = 0; coordinator.tickScrub(at: 10.15)
        check("left-edge scrub moves the viewport and cursor backwards", scroll.contentView.bounds.minX < firstOffset + 1 && targets.last!.frame < targets[targets.count - 2].frame)
        scroll.contentView.scroll(to: .init(x: 2700, y: 0)); coordinator.scrubPointerX = 200; coordinator.scrubToPointer()
        check("scrub projection selects the next setlist song with repeated source timecode", targets.last!.sceneID == second.id)
        let seekCount = targets.count; coordinator.scrubToPointer()
        check("same scrub frame is not repeatedly dispatched", targets.count == seekCount)
        coordinator.endScrub(); let stoppedOffset = scroll.contentView.bounds.minX
        coordinator.tickScrub(at: 20)
        check("releasing scrub stops auto scrolling immediately", scroll.contentView.bounds.minX == stoppedOffset && !coordinator.scrubbing)
        coordinator.scrubbing = true; coordinator.canScrub = false
        coordinator.tickScrub(at: 21)
        check("disabled LTC or REC scrub cannot move the view", scroll.contentView.bounds.minX == stoppedOffset)
        coordinator.endScrub(); coordinator.onScrub = nil
        coordinator.projection = .init(scenes: [scene]); coordinator.preferredSceneID = scene.id
        coordinator.pixelsPerSecond = 70
        coordinator.setSample(frame: scene.startFrame + 500, sampledAt: ProcessInfo.processInfo.systemUptime, running: false, rate: .fps25)
        scroll.contentView.scroll(to: .init(x: 1000, y: 0))
        let playheadZoom = coordinator.offsetForZoom(pixelsPerSecond: 140, contentWidth: 2_800_000)
        check("zoom anchors an onscreen playhead to its existing screen position", playheadZoom.map { abs($0 - 2400) < 0.001 } == true)
        coordinator.setSample(frame: scene.startFrame, sampledAt: ProcessInfo.processInfo.systemUptime, running: false, rate: .fps25)
        let centerZoom = coordinator.offsetForZoom(pixelsPerSecond: 140, contentWidth: 2_800_000)
        check("zoom uses the viewport center when the playhead is offscreen", centerZoom.map { abs($0 - (2000 + scroll.contentView.bounds.width / 2)) < 0.001 } == true)
        let visibleWidth = scroll.contentView.bounds.width
        let fit = TimelineZoom.fitted(durationFrames: scene.durationFrames, rate: .fps25, viewportWidth: visibleWidth - 12)
        check("fitting a long timeline returns the viewport to its beginning", coordinator.offsetForZoom(pixelsPerSecond: fit, contentWidth: visibleWidth) == 0)
        check("unchanged or invalid zoom does not relocate the viewport", coordinator.offsetForZoom(pixelsPerSecond: 70, contentWidth: 1_400_000) == nil && coordinator.offsetForZoom(pixelsPerSecond: .nan, contentWidth: 1_400_000) == nil)
        coordinator.pixelsPerSecond = fit; coordinator.width = visibleWidth
        document.frame.size.width = visibleWidth
        scroll.contentView.scroll(to: .zero); coordinator.updateViewport()
        check("fitted timeline exposes its whole duration without a minimum 900px document", Double(scene.durationFrames) / 25 * fit <= scroll.contentView.bounds.width && hosting.frame.minX == 0 && hosting.frame.width <= visibleWidth)
        var measuredWidths: [Double] = []
        coordinator.onViewportWidthChange = { measuredWidths.append($0) }
        coordinator.reportedViewportWidth = nil; coordinator.updateViewport()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        check("fit uses the actual native track viewport including scroller deductions", measuredWidths.last == scroll.contentView.bounds.width)
        scroll.frame.size.width = 500; scroll.tile(); coordinator.updateViewport()
        scroll.frame.size.width = 600; scroll.tile(); coordinator.updateViewport()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        check("deferred resize measurement ignores an obsolete intermediate width", measuredWidths.count == 2 && measuredWidths.last == scroll.contentView.bounds.width)
        coordinator.onViewportWidthChange = nil
        // Reveal is a display operation, including when the show clock is
        // running and the requested camera is below the native viewport.
        coordinator.width = 1_400_000; document.frame.size.width = coordinator.width
        let reveal = TimelineSelectionReveal(rect: .init(x: 100_000, y: 6000, width: 200, height: 62))
        let revealSample = coordinator.sampledFrame
        var revealSeeks = 0
        coordinator.onScrub = { _ in revealSeeks += 1 }
        coordinator.follow = true
        coordinator.revealSelection(reveal)
        check("Show selected scrolls to the requested time range and camera lane", scroll.contentView.bounds.intersects(reveal.rect) && scroll.contentView.bounds.minX > 90_000 && scroll.contentView.bounds.minY > 5000)
        check("Show selected retains the clock sample and dispatches no seeks", coordinator.sampledFrame == revealSample && revealSeeks == 0)
        let revealedOffset = scroll.contentView.bounds.origin
        let revealedRoots = trackRoots
        coordinator.revealSelection(reveal)
        check("A reveal request is consumed once without repeated root replacement", scroll.contentView.bounds.origin == revealedOffset && trackRoots == revealedRoots)
        check("Selection reveal suspends Follow until an explicit viewport action", coordinator.manualUntil.isInfinite)
        coordinator.onScrub = nil
        coordinator.timer?.invalidate()
        if let observation = coordinator.boundsObservation { NotificationCenter.default.removeObserver(observation) }
        let resizing = TimelineLiveResizeProbe(frame: .init(x: 0, y: 0, width: 800, height: 500))
        let resizeDocument = TimelineDocumentView(frame: .init(x: 0, y: 0, width: 10_000, height: 1000))
        resizing.documentView = resizeDocument; resizing.tile()
        let resizeHost = NSHostingView(rootView: AnyView(EmptyView())); resizeHost.sizingOptions = []
        resizeDocument.addSubview(resizeHost)
        let resizePlayhead = NativeTimelinePlayhead(); resizeDocument.addSubview(resizePlayhead)
        let resizeCoordinator = SmoothTimelineScrollView<Text, Text>.Coordinator()
        resizeCoordinator.scrollView = resizing; resizeCoordinator.document = resizeDocument; resizeCoordinator.hosting = resizeHost
        resizeCoordinator.playhead = resizePlayhead; resizeCoordinator.width = 10_000; resizeCoordinator.height = 1000
        resizeCoordinator.pixelsPerSecond = 70; resizeCoordinator.projection = .init(scenes: [scene])
        var resizeRoots = 0
        resizeCoordinator.buildContent = { _ in resizeRoots += 1; return AnyView(Text("Live resize tracks")) }
        resizeCoordinator.buildLabels = { _ in AnyView(Text("Live resize labels")) }
        resizeCoordinator.updateViewport(force: true)
        for _ in 0..<500 { resizeCoordinator.revision &+= 1; resizeCoordinator.updateViewport() }
        check("five hundred live-resize invalidations keep a single pending slice refresh", resizeRoots == 1 && resizeCoordinator.viewportWork != nil)
        let resizeTime = ProcessInfo.processInfo.systemUptime
        resizeCoordinator.sampledAt = resizeTime; resizeCoordinator.sampledFrame = scene.startFrame
        resizeCoordinator.running = true; resizeCoordinator.tick(at: resizeTime)
        let beforeResizeTick = resizePlayhead.frame.midX
        resizeCoordinator.tick(at: resizeTime + 0.1)
        check("native playhead keeps moving while SwiftUI live-resize work is pending", resizePlayhead.frame.midX > beforeResizeTick && resizeRoots == 1)
        RunLoop.main.run(until: Date().addingTimeInterval(0.06))
        check("one trailing live-resize refresh renders the latest content revision", resizeRoots == 2 && resizeCoordinator.viewportRevision.rebuildCount == 2 && resizeCoordinator.viewportWork == nil)
        resizeCoordinator.lastViewportBuildAt = ProcessInfo.processInfo.systemUptime
        resizeCoordinator.revision &+= 1; resizeCoordinator.updateViewport()
        let resizePendingBeforeDismantle = resizeCoordinator.viewportWork != nil
        SmoothTimelineScrollView<Text, Text>.dismantleNSView(NSView(), coordinator: resizeCoordinator)
        check("dismantling a timeline cancels the pending resize refresh", resizePendingBeforeDismantle && resizeCoordinator.viewportWork == nil && resizeCoordinator.hosting == nil)
        withExtendedLifetime(resizing) {}
        print(String(format: "Native host diagnostic: 3,600 following ticks %.3f ms, %d actual NSHostingView root replacements; not a display FPS measurement", elapsed * 1000, followRoots))
        print("Native timeline host regression: \(checks-failures) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }
}
