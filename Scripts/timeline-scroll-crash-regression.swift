import AppKit
import Combine
import SwiftUI

/// AppKit may query visibility while rendering an offscreen fixture. Report a
/// logical visible window to production code, but prohibit every ordering path.
private final class ScrollCrashTestWindow: NSWindow {
    var orderAttempts = 0
    override var isVisible: Bool { true }
    var physicallyVisible: Bool { super.isVisible }
    override var occlusionState: NSWindow.OcclusionState { [.visible] }
    override func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) { orderAttempts += 1 }
    override func orderFront(_ sender: Any?) { orderAttempts += 1 }
    override func makeKeyAndOrderFront(_ sender: Any?) { orderAttempts += 1 }
    override func beginSheet(_ sheetWindow: NSWindow, completionHandler handler: ((NSApplication.ModalResponse) -> Void)? = nil) { orderAttempts += 1 }
}

/// Uses the production NSClipView, host, coordinator, PlaybackState and Combine
/// publisher. Only the hardware-free seek recipient is supplied by the fixture.
@MainActor private final class ScrollCrashFixture {
    let scroll = TimelineNativeScrollView(frame: .init(x: 0, y: 0, width: 320, height: 240))
    let labels = TimelineLabelScrollView(frame: .init(x: 0, y: 0, width: 150, height: 240))
    let document = TimelineDocumentView()
    let labelDocument = TimelineDocumentView()
    let host = NSHostingView(rootView: AnyView(EmptyView()))
    let labelHost = NSHostingView(rootView: AnyView(EmptyView()))
    let playhead = NativeTimelinePlayhead()
    let coordinator = SmoothTimelineScrollView<Text, Text>.Coordinator()
    let playback = PlaybackState()
    var subscription: AnyCancellable?
    var seeks: [TimelineProjection.Location] = []
    var depth = 0
    var maximumDepth = 0
    var recursionCapHits = 0
    var roots = 0
    var labelRoots = 0
    var nestedPulseAttempts = 0
    var nestedPulseMovedViewport = false
    var injectNestedInput = false
    let scene: ShowScene

    init(zoom: Double, duplicateTimecode: Bool = false) {
        scene = ShowScene(name: "Offscreen concert", startFrame: 90_000, durationFrames: 2_000_000)
        var scenes = [scene]
        if duplicateTimecode { scenes.append(ShowScene(name: "Same source TC", startFrame: 90_000, durationFrames: 2_000_000)) }
        let projection = TimelineProjection(scenes: scenes)
        let width = max(800, Double(projection.duration) / 25 * zoom)
        document.frame = .init(x: 0, y: 0, width: width, height: 4000)
        labelDocument.frame = .init(x: 0, y: 0, width: 150, height: 4000)
        host.sizingOptions = []; labelHost.sizingOptions = []
        document.addSubview(host); document.addSubview(playhead); labelDocument.addSubview(labelHost)
        scroll.hasHorizontalScroller = true; scroll.hasVerticalScroller = true
        scroll.horizontalScrollElasticity = .none; scroll.verticalScrollElasticity = .none
        labels.hasHorizontalScroller = false; labels.hasVerticalScroller = false
        scroll.documentView = document; labels.documentView = labelDocument
        scroll.tile(); labels.tile()
        coordinator.scrollView = scroll; coordinator.labelScrollView = labels
        coordinator.document = document; coordinator.labelDocument = labelDocument
        coordinator.hosting = host; coordinator.labelHosting = labelHost; coordinator.playhead = playhead
        coordinator.projection = projection; coordinator.preferredSceneID = scene.id
        coordinator.width = width; coordinator.height = 4000; coordinator.pixelsPerSecond = zoom
        coordinator.canScrub = true; coordinator.follow = true
        coordinator.buildContent = { [weak self] viewport in
            self?.roots += 1
            return AnyView(Text("Bounded tracks").frame(width: viewport.rect.width, height: viewport.rect.height))
        }
        coordinator.buildLabels = { [weak self] viewport in
            self?.labelRoots += 1
            return AnyView(Text("Camera labels").frame(width: 150, height: viewport.rect.height))
        }
        coordinator.onScrub = { [weak self] location in
            guard let self else { return }
            self.depth += 1; self.maximumDepth = max(self.maximumDepth, self.depth)
            defer { self.depth -= 1 }
            self.seeks.append(location)
            // The unpatched application overflows its stack. Stop the fixture
            // after eight nested callbacks so the failing test never crashes.
            guard self.depth < 8 else { self.recursionCapHits += 1; return }
            if self.injectNestedInput {
                self.nestedPulseAttempts += 1
                let before = self.scroll.contentView.bounds.origin
                let pointer = self.coordinator.scrubPointerX
                self.coordinator.scrubPointerX += 2
                let now = ProcessInfo.processInfo.systemUptime
                self.coordinator.tick(at: now + 0.02)
                self.coordinator.tickScrub(at: now + 0.03)
                self.coordinator.scrubToPointer()
                self.coordinator.scrubPointerX = pointer
                self.nestedPulseMovedViewport = self.nestedPulseMovedViewport || self.scroll.contentView.bounds.origin != before
            }
            self.coordinator.preferredSceneID = location.sceneID
            self.playback.apply(.init(frame: location.frame, receivedLTCFrame: nil,
                sampledAt: ProcessInfo.processInfo.systemUptime, receivedLTCSampledAt: nil,
                running: false, rate: .fps25))
        }
        subscription = playback.$sample.sink { [weak coordinator] sample in
            coordinator?.setSample(frame: sample.frame, sampledAt: sample.sampledAt, running: sample.running,
                rate: sample.rate, playbackSpeed: sample.playbackSpeed, visualPosition: sample.visualPosition)
        }
        coordinator.observeBounds(); coordinator.updateViewport()
    }

    func beginHeldEdge(right: Bool, fraction: Double = 0.4) {
        let clip = scroll.contentView
        clip.scroll(to: .init(x: max(0, document.frame.width - clip.bounds.width) * fraction, y: 0))
        scroll.reflectScrolledClipView(clip)
        coordinator.scrubbing = true; coordinator.lastScrubTarget = nil
        coordinator.scrubPointerX = right ? clip.bounds.width - 1 : 1
        coordinator.lastScrubTime = ProcessInfo.processInfo.systemUptime - 0.025
        maximumDepth = 0; seeks = []; recursionCapHits = 0
    }

    func stop() {
        subscription?.cancel(); subscription = nil
        SmoothTimelineScrollView<Text, Text>.dismantleNSView(NSView(), coordinator: coordinator)
    }
}

@main @MainActor private enum TimelineScrollCrashRegression {
    static func main() {
        setbuf(stdout, nil)
        NSApplication.shared.setActivationPolicy(.prohibited)
        var checks = 0, failures = 0
        func check(_ name: String, _ value: @autoclosure () -> Bool) {
            checks += 1
            if value() { print("PASS " + name) } else { failures += 1; print("FAIL " + name) }
        }

        for zoom in [0.01, 0.1, 1, 70] {
            for right in [true, false] {
                let fixture = ScrollCrashFixture(zoom: zoom)
                defer { fixture.stop() }
                let coordinator = fixture.coordinator
                let side = right ? "right" : "left"
                fixture.beginHeldEdge(right: right)
                let beforeSample = fixture.scroll.contentView.bounds.origin
                let beforeSampleScrubTime = coordinator.lastScrubTime
                fixture.playback.apply(.init(frame: 100_000, receivedLTCFrame: nil,
                    sampledAt: ProcessInfo.processInfo.systemUptime, receivedLTCSampledAt: nil,
                    running: true, rate: .fps25))
                check("\(zoom)x zoom \(side): incoming sample paints without advancing held-edge input", fixture.seeks.isEmpty && fixture.scroll.contentView.bounds.origin == beforeSample && coordinator.lastScrubTime == beforeSampleScrubTime)
                check("\(zoom)x zoom \(side): sample still updates clock and native playhead", coordinator.sampledFrame == 100_000 && coordinator.running && !fixture.playhead.isHidden)

                fixture.beginHeldEdge(right: right)
                let beforePulse = fixture.scroll.contentView.bounds.minX
                let now = ProcessInfo.processInfo.systemUptime
                coordinator.lastScrubTime = now - 0.025
                let expectedOffset = TimelineEdgeScroll.offset(current: beforePulse, pointerX: coordinator.scrubPointerX,
                    viewportWidth: fixture.scroll.contentView.bounds.width, documentWidth: coordinator.width, elapsed: 0.025)
                coordinator.tick(at: now)
                check("\(zoom)x zoom \(side): one pulse emits exactly one synchronous seek", fixture.seeks.count == 1 && fixture.maximumDepth == 1 && fixture.recursionCapHits == 0)
                check("\(zoom)x zoom \(side): seek acknowledgement cannot advance the native clip again", abs(fixture.scroll.contentView.bounds.minX - expectedOffset) < 0.001)
                check("\(zoom)x zoom \(side): accepted seek and displayed clock agree", fixture.seeks.last?.frame == fixture.playback.sample.frame && fixture.seeks.last?.frame == coordinator.sampledFrame)

                fixture.beginHeldEdge(right: right)
                fixture.injectNestedInput = true
                let directOffset = fixture.scroll.contentView.bounds.origin
                coordinator.scrubToPointer()
                check("\(zoom)x zoom \(side): callback cannot recursively issue timer or direct pointer input", fixture.seeks.count == 1 && fixture.maximumDepth == 1 && fixture.nestedPulseAttempts == 1 && !fixture.nestedPulseMovedViewport && fixture.scroll.contentView.bounds.origin == directOffset)
                fixture.injectNestedInput = false

                fixture.beginHeldEdge(right: right)
                coordinator.scrubToPointer()
                let directCount = fixture.seeks.count
                coordinator.scrubToPointer()
                check("\(zoom)x zoom \(side): unchanged pointer has no duplicate seek", fixture.seeks.count == directCount && directCount == 1)
            }
        }

        let stress = ScrollCrashFixture(zoom: 0.01)
        let stressStart = ProcessInfo.processInfo.systemUptime
        var invalidPulses = 0, backwardsPulses = 0, maximumCallbacks = 0, totalStressSeeks = 0
        for pulse in 0..<10_000 {
            let right = (pulse / 10) % 2 == 0
            if pulse % 10 == 0 { stress.beginHeldEdge(right: right, fraction: right ? 0.1 : 0.9) }
            let before = stress.scroll.contentView.bounds.minX
            let beforeCount = stress.seeks.count
            let now = ProcessInfo.processInfo.systemUptime
            stress.coordinator.lastScrubTime = now - 1.0 / 60
            stress.coordinator.tick(at: now)
            let callbacks = stress.seeks.count - beforeCount
            maximumCallbacks = max(maximumCallbacks, callbacks)
            totalStressSeeks += callbacks
            if callbacks > 1 || stress.maximumDepth > 1 || stress.recursionCapHits > 0 { invalidPulses += 1 }
            let after = stress.scroll.contentView.bounds.minX
            if right ? after < before : after > before { backwardsPulses += 1 }
        }
        let stressElapsed = ProcessInfo.processInfo.systemUptime - stressStart
        check("10,000 low-zoom edge pulses keep seek callback depth at one", invalidPulses == 0 && maximumCallbacks == 1)
        check("every stress pulse moves the clip and publishes its new seek", totalStressSeeks == 10_000)
        check("10,000 low-zoom edge pulses preserve requested scroll direction", backwardsPulses == 0)
        check("real hosting slices remain bounded during stress", stress.host.frame.width <= stress.scroll.contentView.bounds.width + 1536 && stress.host.frame.height < 1200)
        let afterStress = stress.scroll.contentView.bounds.origin, seekCount = stress.seeks.count
        stress.coordinator.endScrub(); stress.coordinator.follow = false
        stress.coordinator.tick(at: ProcessInfo.processInfo.systemUptime)
        check("release stops input immediately after synchronous seek feedback", stress.seeks.count == seekCount && stress.scroll.contentView.bounds.origin == afterStress)
        stress.stop()
        check("dismantling removes publisher callbacks, timer and scrub monitor", stress.subscription == nil && stress.coordinator.timer == nil && stress.coordinator.scrubMonitor == nil && stress.coordinator.boundsObservation == nil)
        let dismantledSeeks = stress.seeks.count, dismantledFrame = stress.coordinator.sampledFrame
        stress.coordinator.scrubbing = true; stress.coordinator.lastScrubTarget = nil
        stress.coordinator.scrubToPointer(); stress.coordinator.tickScrub(at: ProcessInfo.processInfo.systemUptime + 0.1)
        check("late cached pointer and timer calls cannot seek a dismantled timeline", stress.seeks.count == dismantledSeeks && !stress.coordinator.canScrub && stress.coordinator.onScrub == nil)
        stress.playback.setFrame(123_456)
        check("detached publisher cannot update a dismantled timeline clock", stress.coordinator.sampledFrame == dismantledFrame)

        let repeated = ScrollCrashFixture(zoom: 0.01, duplicateTimecode: true)
        repeated.beginHeldEdge(right: true, fraction: 0.7)
        repeated.coordinator.scrubToPointer()
        check("scrubbing repeated source timecode retains the projected second song", repeated.seeks.count == 1 && repeated.seeks.first?.sceneID == repeated.coordinator.projection.segments[1].sceneID && repeated.coordinator.preferredSceneID == repeated.coordinator.projection.segments[1].sceneID)
        repeated.coordinator.canScrub = false
        let disabledCount = repeated.seeks.count, disabledOffset = repeated.scroll.contentView.bounds.origin
        repeated.coordinator.scrubToPointer(); repeated.coordinator.tickScrub(at: ProcessInfo.processInfo.systemUptime + 0.1)
        check("disabled editing cannot seek or move the viewport", repeated.seeks.count == disabledCount && repeated.scroll.contentView.bounds.origin == disabledOffset)
        repeated.stop()

        let mouse = ScrollCrashFixture(zoom: 0.01)
        let window = ScrollCrashTestWindow(contentRect: .init(x: 0, y: 0, width: 320, height: 240), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = mouse.scroll
        mouse.scroll.contentView.scroll(to: .zero)
        func mouseEvent(_ type: NSEvent.EventType, x: Double) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: mouse.document.convert(.init(x: x, y: 20), to: nil), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!
        }
        mouse.coordinator.handleScrub(mouseEvent(.leftMouseDown, x: 80))
        check("real native ruler mouse-down retains active drag after its seek acknowledgement", mouse.coordinator.scrubbing && mouse.seeks.count == 1 && mouse.maximumDepth == 1)
        mouse.coordinator.handleScrub(mouseEvent(.leftMouseDragged, x: 120))
        check("real native ruler drag produces one new seek without an input feedback cycle", mouse.coordinator.scrubbing && mouse.seeks.count == 2 && mouse.maximumDepth == 1)
        mouse.coordinator.handleScrub(mouseEvent(.leftMouseUp, x: 120))
        check("real native mouse release ends the drag without a duplicate seek", !mouse.coordinator.scrubbing && mouse.seeks.count == 2)
        check("fixture never orders a window or activates the user's application", !window.physicallyVisible && window.orderAttempts == 0 && NSApplication.shared.activationPolicy() == .prohibited)
        mouse.stop(); window.contentView = nil; window.close()

        print(String(format: "Scroll diagnostic: 10,000 actual coordinator/clip/publisher pulses %.3f ms; maximum callbacks per pulse %d; not a display FPS measurement", stressElapsed * 1000, maximumCallbacks))
        print("Timeline scroll crash regression: \(checks - failures) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }
}
