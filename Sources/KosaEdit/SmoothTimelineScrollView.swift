import SwiftUI
import AppKit
import Combine
import KosaCore

/// Hosts only a prefetched viewport, while AppKit owns both scroll axes and the
/// interpolated playhead. Playback never replaces the SwiftUI track root.
struct SmoothTimelineScrollView<Content: View, Labels: View>: NSViewRepresentable {
    let contentWidth: CGFloat
    let contentHeight: CGFloat
    let pixelsPerSecond: Double
    let playback: PlaybackState
    let projection: TimelineProjection
    let preferredSceneID: UUID?
    let follow: Bool
    let contentRevision: AnyHashable
    var labelContentRevision: AnyHashable? = nil
    var canScrub = false
    var onScrub: ((TimelineProjection.Location) -> Void)? = nil
    var onViewportWidthChange: ((Double) -> Void)? = nil
    var selectionReveal: TimelineSelectionReveal? = nil
    let content: (TimelineViewport) -> Content
    let labels: (TimelineViewport) -> Labels

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView {
        let container = TimelineScrollContainer()
        let view = container.timeline
        view.hasHorizontalScroller = true; view.hasVerticalScroller = true
        view.autohidesScrollers = false; view.drawsBackground = false; view.borderType = .noBorder
        view.horizontalScrollElasticity = .none; view.verticalScrollElasticity = .none
        let document = TimelineDocumentView(); document.wantsLayer = true
        let hosting = NSHostingView(rootView: AnyView(EmptyView())); hosting.sizingOptions = []
        let labelDocument = TimelineDocumentView()
        let labelHosting = NSHostingView(rootView: AnyView(EmptyView())); labelHosting.sizingOptions = []
        let playhead = NativeTimelinePlayhead(); playhead.wantsLayer = true
        document.addSubview(hosting); document.addSubview(playhead); labelDocument.addSubview(labelHosting)
        view.documentView = document; container.labels.documentView = labelDocument
        context.coordinator.scrollView = view; context.coordinator.labelScrollView = container.labels
        context.coordinator.document = document; context.coordinator.labelDocument = labelDocument
        context.coordinator.hosting = hosting; context.coordinator.labelHosting = labelHosting; context.coordinator.playhead = playhead
        view.onManualScroll = { [weak coordinator = context.coordinator] in coordinator?.manualUntil = ProcessInfo.processInfo.systemUptime + 1.5 }
        container.onLayout = { [weak coordinator = context.coordinator] in coordinator?.updateViewport() }
        container.onWindowChange = { [weak coordinator = context.coordinator] window in coordinator?.observeWindow(window) }
        container.labels.forwardWheel = { [weak view] event in view?.scrollWheel(with: event) }
        context.coordinator.observeBounds()
        return container
    }
    func updateNSView(_ view: NSView, context: Context) {
        let coordinator = context.coordinator
        let zoomOffset = coordinator.offsetForZoom(pixelsPerSecond: pixelsPerSecond, contentWidth: contentWidth)
        if coordinator.width != contentWidth || coordinator.height != contentHeight {
            coordinator.document?.frame = .init(x: 0, y: 0, width: contentWidth, height: contentHeight)
            coordinator.labelDocument?.frame = .init(x: 0, y: 0, width: 150, height: contentHeight)
        }
        coordinator.width = contentWidth; coordinator.height = contentHeight
        coordinator.pixelsPerSecond = pixelsPerSecond
        coordinator.onViewportWidthChange = onViewportWidthChange
        if let zoomOffset, let scroll = coordinator.scrollView {
            coordinator.manualUntil = ProcessInfo.processInfo.systemUptime + 1.5
            coordinator.clockScrollX = zoomOffset
            scroll.contentView.scroll(to: .init(x: zoomOffset, y: scroll.contentView.bounds.minY))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
        coordinator.projection = projection; coordinator.preferredSceneID = preferredSceneID
        coordinator.canScrub = canScrub; coordinator.onScrub = onScrub
        if !canScrub { coordinator.endScrub() }
        if coordinator.contentRevision != contentRevision {
            coordinator.contentRevision = contentRevision
            coordinator.revision &+= 1
        }
        let labelsRevision = labelContentRevision ?? contentRevision
        if coordinator.labelContentRevision != labelsRevision {
            coordinator.labelContentRevision = labelsRevision
            coordinator.labelRevision &+= 1
        }
        coordinator.buildContent = { viewport in AnyView(content(viewport).frame(width: viewport.rect.width, height: viewport.rect.height, alignment: .topLeading)) }
        coordinator.buildLabels = { viewport in AnyView(labels(viewport).frame(width: 150, height: viewport.rect.height, alignment: .topLeading)) }
        if coordinator.playback !== playback {
            coordinator.subscription?.cancel(); coordinator.playback = playback
            coordinator.subscription = playback.$sample.sink { [weak coordinator] sample in
                coordinator?.setSample(frame: sample.frame, sampledAt: sample.sampledAt, running: sample.running, rate: sample.rate, playbackSpeed: sample.playbackSpeed, visualPosition: sample.visualPosition)
            }
        } else {
            let sample = playback.sample
            coordinator.setSample(frame: sample.frame, sampledAt: sample.sampledAt, running: sample.running, rate: sample.rate, playbackSpeed: sample.playbackSpeed, visualPosition: sample.visualPosition)
        }
        if follow && !coordinator.follow { coordinator.manualUntil = 0 }
        coordinator.follow = follow
        coordinator.updateTimer(); coordinator.updateViewport(); coordinator.render()
        if let selectionReveal { coordinator.revealSelection(selectionReveal) }
    }
    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        coordinator.viewportWork?.cancel(); coordinator.viewportWork = nil
        coordinator.timer?.invalidate(); coordinator.timer = nil
        coordinator.subscription?.cancel(); coordinator.subscription = nil
        if let observation = coordinator.boundsObservation { NotificationCenter.default.removeObserver(observation) }
        coordinator.boundsObservation = nil
        coordinator.removeWindowObservers()
        coordinator.removeScrubMonitor()
        coordinator.canScrub = false; coordinator.onScrub = nil
        (coordinator.scrollView as? TimelineNativeScrollView)?.onManualScroll = nil
        (view as? TimelineScrollContainer)?.onLayout = nil
        (view as? TimelineScrollContainer)?.onWindowChange = nil
        coordinator.hosting = nil; coordinator.labelHosting = nil
        coordinator.buildContent = nil; coordinator.buildLabels = nil
        coordinator.onViewportWidthChange = nil
    }

    final class Coordinator {
        weak var scrollView: NSScrollView?
        weak var labelScrollView: NSScrollView?
        weak var document: NSView?
        weak var labelDocument: NSView?
        var hosting: NSHostingView<AnyView>?
        var labelHosting: NSHostingView<AnyView>?
        weak var playhead: NSView?
        weak var playback: PlaybackState?
        var subscription: AnyCancellable?
        var boundsObservation: NSObjectProtocol?
        var windowObservations: [NSObjectProtocol] = []
        var contentRevision: AnyHashable?
        var labelContentRevision: AnyHashable?
        var revision: UInt64 = 0
        var labelRevision: UInt64 = 0
        var viewportRevision = TimelineViewportRevision()
        var labelViewportRevision = TimelineViewportRevision()
        var buildContent: ((TimelineViewport) -> AnyView)?
        var buildLabels: ((TimelineViewport) -> AnyView)?
        var projection = TimelineProjection(scenes: [])
        var preferredSceneID: UUID?
        var timer: Timer?
        var timerRefresh = 0
        var width: CGFloat = 0
        var height: CGFloat = 0
        var sampledFrame: Int64 = 0
        var rate: FrameRate = .fps25
        var sampledAt = ProcessInfo.processInfo.systemUptime
        var pixelsPerSecond: Double = 0
        var playbackSpeed: Double = 1
        var visualPosition: Double?
        var running = false
        var follow = false
        var manualUntil: Double = 0
        var lastObservedX: Double?
        var clockScrollX: Double?
        var canScrub = false
        var onScrub: ((TimelineProjection.Location) -> Void)?
        var onViewportWidthChange: ((Double) -> Void)?
        var reportedViewportWidth: Double?
        var scrubMonitor: Any?
        var scrubbing = false
        var scrubPointerX: Double = 0
        var lastScrubTime: Double = 0
        var lastScrubTarget: TimelineProjection.Location?
        var viewportWork: DispatchWorkItem?
        var selectionRevealID: UUID?
        var lastViewportBuildAt = -Double.infinity
        private var ticking = false
        private var tickingScrub = false
        private var dispatchingScrub = false
        private var rendering = false

        func revealSelection(_ request: TimelineSelectionReveal) {
            guard selectionRevealID != request.id, let scroll = scrollView else { return }
            selectionRevealID = request.id
            // Explicit selection reveal changes the viewport only. Suppress
            // automatic following until the operator scrolls or enables Follow.
            manualUntil = .infinity
            let visible = scroll.contentView.bounds, target = request.rect
            let x = max(0, min(max(0, width - visible.width), target.midX - visible.width / 2))
            let y = max(0, min(max(0, height - visible.height), target.midY - visible.height / 2))
            clockScrollX = x
            scroll.contentView.scroll(to: .init(x: x, y: y))
            scroll.reflectScrolledClipView(scroll.contentView)
            updateViewport(force: true)
        }

        func removeScrubMonitor() {
            if let scrubMonitor { NSEvent.removeMonitor(scrubMonitor) }
            scrubMonitor = nil; endScrub()
        }
        func endScrub() {
            scrubbing = false; lastScrubTarget = nil
        }
        func handleScrub(_ event: NSEvent) {
            guard let scrollView, let document, let window = scrollView.window, event.window === window else { return }
            guard canScrub, window.attachedSheet == nil, NSApp.modalWindow == nil else { endScrub(); return }
            let point = document.convert(event.locationInWindow, from: nil)
            let clip = scrollView.contentView
            if event.type == .leftMouseDown {
                let onRuler = point.y >= 0 && point.y < 44
                let onPlayhead = playhead?.isHidden == false && abs(point.x - (playhead?.frame.midX ?? -.infinity)) <= 6
                guard (onRuler || onPlayhead), clip.bounds.contains(point), onScrub != nil else { return }
                scrubbing = true; lastScrubTime = ProcessInfo.processInfo.systemUptime
                manualUntil = lastScrubTime + 1.5; lastScrubTarget = nil
            }
            guard scrubbing else { return }
            scrubPointerX = point.x - clip.bounds.minX
            scrubToPointer()
            if event.type == .leftMouseUp { endScrub() }
            updateTimer()
        }
        func scrubToPointer() {
            guard !dispatchingScrub, canScrub, let clip = scrollView?.contentView, pixelsPerSecond > 0, pixelsPerSecond.isFinite else { return }
            let pixels = min(max(0, width), max(0, clip.bounds.minX + scrubPointerX))
            let visual = min(Double(max(0, projection.duration - 1)), max(0, pixels / pixelsPerSecond * rate.actual))
            guard visual.isFinite, visual < Double(Int64.max) else { return }
            guard let location = projection.location(at: Int64(visual.rounded(.down))), location != lastScrubTarget else { return }
            // Seeking publishes PlaybackState synchronously. Remember the
            // target before calling out, and never dispatch a nested seek.
            lastScrubTarget = location
            dispatchingScrub = true
            defer { dispatchingScrub = false }
            onScrub?(location)
        }
        func tickScrub(at now: Double) {
            guard !tickingScrub, !dispatchingScrub, scrubbing, canScrub, let scrollView else { return }
            tickingScrub = true
            defer { tickingScrub = false }
            if let window = scrollView.window, (window.attachedSheet != nil || NSApp.modalWindow != nil || NSEvent.pressedMouseButtons & 1 == 0) { endScrub(); updateTimer(); return }
            let clip = scrollView.contentView
            let target = TimelineEdgeScroll.offset(current: clip.bounds.minX, pointerX: scrubPointerX, viewportWidth: clip.bounds.width, documentWidth: width, elapsed: now - lastScrubTime)
            lastScrubTime = now; manualUntil = now + 1.5
            if abs(target - clip.bounds.minX) > 0.02 {
                clip.scroll(to: .init(x: target, y: clip.bounds.minY)); scrollView.reflectScrolledClipView(clip)
            }
            scrubToPointer()
        }

        func removeWindowObservers() {
            windowObservations.forEach(NotificationCenter.default.removeObserver)
            windowObservations.removeAll()
        }
        func observeWindow(_ window: NSWindow?) {
            removeWindowObservers()
            removeScrubMonitor()
            if let window {
                scrubMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in self?.handleScrub(event); return event }
                let notifications: [Notification.Name] = [NSWindow.didChangeOcclusionStateNotification, NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification]
                windowObservations = notifications.map { name in
                    NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                        self?.updateTimer(); self?.updateViewport(); self?.render()
                    }
                }
            }
            updateTimer(); updateViewport(); render()
        }
        private var visibleWindow: Bool {
            guard let window = scrollView?.window else { return false }
            return window.isVisible && !window.isMiniaturized && window.occlusionState.contains(.visible)
        }

        func observeBounds() {
            guard let clip = scrollView?.contentView else { return }
            clip.postsBoundsChangedNotifications = true
            boundsObservation = NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: clip, queue: .main) { [weak self] _ in
                guard let self, let current = self.scrollView?.contentView.bounds.minX else { return }
                if let previous = self.lastObservedX, abs(previous-current) > 0.02,
                   self.clockScrollX.map({ abs($0-current) > 0.02 }) ?? true {
                    // Includes dragging the native scrollbar, rather than only
                    // trackpad events. Following resumes after the same grace.
                    self.manualUntil = ProcessInfo.processInfo.systemUptime + 1.5
                }
                self.lastObservedX = current; self.updateViewport()
            }
        }
        func updateViewport(force: Bool = false) {
            // AppKit can issue several layout/bounds notifications per mouse
            // event during a live panel resize. Keep clock/scroll processing
            // immediate, but admit at most one SwiftUI slice build per 33 ms.
            // One trailing update always renders the final dimensions.
            if !force, scrollView?.inLiveResize == true,
               ProcessInfo.processInfo.systemUptime - lastViewportBuildAt < 1.0 / 30 {
                if viewportWork == nil {
                    let work = DispatchWorkItem { [weak self] in self?.viewportWork = nil; self?.updateViewport(force: true) }
                    viewportWork = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 30, execute: work)
                }
                return
            }
            viewportWork?.cancel(); viewportWork = nil
            if onViewportWidthChange != nil, let visibleWidth = scrollView?.contentView.bounds.width, visibleWidth > 0,
               reportedViewportWidth.map({ abs($0 - visibleWidth) > 0.5 }) ?? true {
                reportedViewportWidth = visibleWidth
                // Publishing SwiftUI state from AppKit layout must wait until
                // the current representable update has finished.
                DispatchQueue.main.async { [weak self] in
                    guard let self, let current = self.scrollView?.contentView.bounds.width,
                          abs(current - visibleWidth) < 0.5 else { return }
                    self.onViewportWidthChange?(visibleWidth)
                }
            }
            guard let scrollView, let buildContent, let buildLabels, width > 0, height > 0 else { return }
            if scrollView.window != nil && !visibleWindow { return }
            let visible = scrollView.contentView.bounds
            if viewportRevision.update(visible: visible, document: .init(width: width, height: height), content: revision), let viewport = viewportRevision.viewport {
                hosting?.rootView = buildContent(viewport); hosting?.frame = viewport.rect
                lastViewportBuildAt = ProcessInfo.processInfo.systemUptime
            }
            // Horizontal following moves camera tracks, while the frozen labels
            // only depend on the vertical slice and their own content revision.
            let labelVisible = CGRect(x: 0, y: visible.minY, width: 150, height: visible.height)
            if labelViewportRevision.update(visible: labelVisible, document: .init(width: 150, height: height), content: labelRevision), let viewport = labelViewportRevision.viewport {
                labelHosting?.rootView = buildLabels(viewport)
                labelHosting?.frame = .init(x: 0, y: viewport.rect.minY, width: 150, height: viewport.rect.height)
            }
            if let labelScrollView, labelScrollView.contentView.bounds.origin.y != visible.minY {
                labelScrollView.contentView.scroll(to: .init(x: 0, y: visible.minY))
            }
        }
        func offsetForZoom(pixelsPerSecond next: Double, contentWidth: Double) -> Double? {
            guard let clip = scrollView?.contentView, pixelsPerSecond > 0,
                  pixelsPerSecond.isFinite, next.isFinite, next > 0, next != pixelsPerSecond else { return nil }
            let visible = clip.bounds
            let playheadX = timelinePlayheadPosition(frame: visualFrame(at: ProcessInfo.processInfo.systemUptime),
                projection: projection, preferredSceneID: preferredSceneID, rate: rate, pixelsPerSecond: pixelsPerSecond)
            let anchor = playheadX.flatMap { visible.minX <= $0 && $0 <= visible.maxX ? $0 - visible.minX : nil } ?? visible.width / 2
            let target = (visible.minX + anchor) / pixelsPerSecond * next - anchor
            return min(max(0, contentWidth - visible.width), max(0, target))
        }
        func setSample(frame: Int64, sampledAt: Double, running: Bool, rate: FrameRate, playbackSpeed: Double = 1, visualPosition: Double? = nil) {
            self.sampledFrame = frame; self.rate = rate
            self.sampledAt = sampledAt; self.running = running
            self.playbackSpeed = TimelinePlaybackSpeed.validSignedOrNormal(playbackSpeed)
            self.visualPosition = visualPosition
            // Samples can arrive inside onScrub -> seek -> Published.send.
            // Paint the incoming position only; input/animation pulses own
            // edge scrolling, so acknowledging a seek cannot create another.
            updateTimer(); render()
        }
        func visualFrame(at uptime: Double) -> Double {
            // Reuse the same bounded prediction as the native timecode cell,
            // including fractional phase, speed changes and midnight rollover.
            PlaybackState.Sample(frame: sampledFrame, receivedLTCFrame: nil, sampledAt: sampledAt,
                receivedLTCSampledAt: nil, running: running, rate: rate, playbackSpeed: playbackSpeed, visualPosition: visualPosition)
                .visualFrame(at: uptime)
        }
        func updateTimer() {
            if (running || scrubbing) && visibleWindow {
                let refresh = max(60, min(120, scrollView?.window?.screen?.maximumFramesPerSecond ?? 60))
                guard timer == nil || timerRefresh != refresh else { return }
                timer?.invalidate(); timerRefresh = refresh
                let timer = Timer(timeInterval: 1.0 / Double(refresh), repeats: true) { [weak self] _ in self?.tick() }
                self.timer = timer; RunLoop.main.add(timer, forMode: .common)
            } else { timer?.invalidate(); timer = nil; timerRefresh = 0 }
        }
        func tick(at now: Double = ProcessInfo.processInfo.systemUptime) {
            guard !ticking, !dispatchingScrub, let scrollView,
                  scrollView.window == nil || visibleWindow else { return }
            ticking = true
            defer { ticking = false }
            tickScrub(at: now)
            render(at: now)
        }
        func render(at now: Double = ProcessInfo.processInfo.systemUptime) {
            guard !rendering else { return }
            rendering = true
            defer { rendering = false }
            guard let scrollView, scrollView.window == nil || visibleWindow else { return }
            let position = timelinePlayheadPosition(frame: visualFrame(at: now), projection: projection, preferredSceneID: preferredSceneID, rate: rate, pixelsPerSecond: pixelsPerSecond)
            if let position {
                let x = min(width, max(0, position))
                let frame = NSRect(x: x - 6, y: 0, width: 12, height: height)
                if playhead?.frame != frame { playhead?.frame = frame }
                if playhead?.isHidden == true { playhead?.isHidden = false }
            } else if playhead?.isHidden == false { playhead?.isHidden = true }
            guard !scrubbing, follow, now >= manualUntil, let position else { return }
            if let window = scrollView.window, NSApplication.shared.currentEvent?.window === window, NSEvent.pressedMouseButtons & 1 != 0 {
                // Keep the hosting slice stable while a ruler, marker or shot
                // is being dragged. The playhead itself continues to animate.
                return
            }
            let clip = scrollView.contentView
            let viewport = clip.bounds.width
            guard viewport > 0 else { return }
            let target = min(max(0, width - viewport), max(0, position - viewport * 0.45))
            // The scroll and playhead use the same prediction and timestamp.
            // No 90 ms easing lag accumulates behind the running clock.
            guard abs(target - clip.bounds.origin.x) > 0.02 else { return }
            clockScrollX = target
            clip.scroll(to: .init(x: target, y: clip.bounds.origin.y)); scrollView.reflectScrolledClipView(clip)
        }
    }
}

private final class TimelineDocumentView: NSView { override var isFlipped: Bool { true } }

private final class NativeTimelinePlayhead: NSView {
    override var isFlipped: Bool { true }
    // Keep playhead dragging separate from a shot underneath the red line.
    // The coordinator monitors its pointer events and owns scrubbing.
    override func mouseDown(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {}
    override func draw(_ dirtyRect: NSRect) {
        NSColor(red: 1, green: 106.0 / 255, blue: 130.0 / 255, alpha: 1).setFill()
        let triangle = NSBezierPath()
        triangle.move(to: .init(x: 1, y: 0)); triangle.line(to: .init(x: 11, y: 0)); triangle.line(to: .init(x: 6, y: 9)); triangle.close(); triangle.fill()
        NSRect(x: 5.5, y: 9, width: 1, height: max(0, bounds.height - 9)).fill()
    }
}

private final class TimelineNativeScrollView: NSScrollView {
    var onManualScroll: (() -> Void)?
    override func scrollWheel(with event: NSEvent) {
        if abs(event.scrollingDeltaX) > 0.05 || event.modifierFlags.contains(.shift) { onManualScroll?() }
        super.scrollWheel(with: event)
    }
}
private final class TimelineLabelScrollView: NSScrollView {
    var forwardWheel: ((NSEvent) -> Void)?
    override func scrollWheel(with event: NSEvent) { forwardWheel?(event) }
}
private final class TimelineScrollContainer: NSView {
    let timeline = TimelineNativeScrollView()
    let labels = TimelineLabelScrollView()
    var onLayout: (() -> Void)?
    var onWindowChange: ((NSWindow?) -> Void)?
    override var isFlipped: Bool { true }
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        labels.drawsBackground = false; labels.borderType = .noBorder
        labels.hasVerticalScroller = false; labels.hasHorizontalScroller = false; labels.verticalScrollElasticity = .none
        addSubview(labels); addSubview(timeline)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); onWindowChange?(window) }
    override func layout() {
        super.layout()
        let timelineFrame = NSRect(x: 150, y: 0, width: max(0, bounds.width - 150), height: bounds.height)
        if timeline.frame != timelineFrame { timeline.frame = timelineFrame; timeline.tile() }
        let labelsFrame = NSRect(x: 0, y: 0, width: 150, height: timeline.contentView.frame.height)
        if labels.frame != labelsFrame { labels.frame = labelsFrame; labels.tile() }
        onLayout?()
    }
}
