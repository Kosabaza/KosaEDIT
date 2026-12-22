import AppKit
import SwiftUI

/// Geometry is prepared from the original indexed shots, including those drawn
/// as an overview. The native surface never substitutes a density bin for a shot.
struct TimelineMarqueeSelectionPlan: Equatable {
    struct Item: Equatable { let id: UUID; let rect: CGRect; var hitRect: CGRect? = nil }
    let bounds: CGRect
    let items: [Item]

    func isEmptyLane(_ point: CGPoint) -> Bool {
        bounds.contains(point) && !items.contains { ($0.hitRect ?? $0.rect).contains(point) }
    }
    func intersecting(_ rectangle: CGRect) -> [UUID] {
        items.filter { $0.rect.intersects(rectangle) }.sorted {
            if $0.rect.minY != $1.rect.minY { return $0.rect.minY < $1.rect.minY }
            if $0.rect.minX != $1.rect.minX { return $0.rect.minX < $1.rect.minX }
            return $0.id.uuidString < $1.id.uuidString
        }.map(\.id)
    }
}

/// Placed above the tracks, but returns nil over every shot. This leaves the
/// actual AppKit move/trim handles and double-click editor in the responder path.
struct TimelineMarqueeSelection: NSViewRepresentable {
    let plan: TimelineMarqueeSelectionPlan
    let identity: AnyHashable
    let selectedIDs: Set<UUID>
    let primaryID: UUID?
    let onCommit: (Set<UUID>, UUID?) -> Void
    let onDoubleClick: (CGPoint) -> Void

    func makeNSView(context: Context) -> TimelineMarqueeSelectionView { TimelineMarqueeSelectionView() }
    func updateNSView(_ view: TimelineMarqueeSelectionView, context: Context) {
        if view.identity != identity || view.plan != plan { view.cancelTracking() }
        view.identity = identity; view.plan = plan
        view.selectedIDs = selectedIDs; view.primaryID = primaryID
        view.onCommit = onCommit; view.onDoubleClick = onDoubleClick
        view.setAccessibilityIdentifier("timeline-marquee-selection")
    }
    static func dismantleNSView(_ view: TimelineMarqueeSelectionView, coordinator: ()) { view.cancelTracking() }
}

final class TimelineMarqueeSelectionView: NSView {
    var plan = TimelineMarqueeSelectionPlan(bounds: .zero, items: [])
    var identity: AnyHashable?
    var selectedIDs: Set<UUID> = []
    var primaryID: UUID?
    var onCommit: ((Set<UUID>, UUID?) -> Void)?
    var onDoubleClick: ((CGPoint) -> Void)?
    private(set) var selectionRectangle: CGRect?
    private var origin: CGPoint?
    private var extending = false
    private var originalIDs: Set<UUID> = []
    private var originalPrimaryID: UUID?
    private var cancelMonitor: Any?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { false }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        return plan.isEmptyLane(local) ? self : nil
    }
    override func mouseDown(with event: NSEvent) {
        cancelTracking()
        let point = convert(event.locationInWindow, from: nil)
        guard plan.isEmptyLane(point), window?.attachedSheet == nil, NSApp.modalWindow == nil else { return }
        if event.clickCount > 1 { onDoubleClick?(point); return }
        origin = point; extending = event.modifierFlags.contains(.shift)
        originalIDs = selectedIDs; originalPrimaryID = primaryID
        cancelMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handleCancelKey(event)
        }
    }
    override func mouseDragged(with event: NSEvent) {
        guard let origin else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard max(abs(point.x - origin.x), abs(point.y - origin.y)) >= 3 else { return }
        selectionRectangle = CGRect(x: min(origin.x, point.x), y: min(origin.y, point.y),
            width: max(1, abs(point.x - origin.x)), height: max(1, abs(point.y - origin.y))).intersection(plan.bounds)
        needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        guard origin != nil else { return }
        mouseDragged(with: event)
        let hits = selectionRectangle.map(plan.intersecting) ?? []
        let result = extending ? originalIDs.union(hits) : Set(hits)
        let primary = extending && originalPrimaryID.map(result.contains) == true ? originalPrimaryID : hits.first
        cancelTracking()
        onCommit?(result, primary)
    }
    func cancelTracking() {
        if let cancelMonitor { NSEvent.removeMonitor(cancelMonitor) }
        cancelMonitor = nil; origin = nil; selectionRectangle = nil; originalIDs = []; originalPrimaryID = nil
        needsDisplay = true
    }
    func handleCancelKey(_ event: NSEvent) -> NSEvent? {
        guard event.keyCode == 53, origin != nil, event.window === window else { return event }
        cancelTracking(); return nil
    }
    override func draw(_ dirtyRect: NSRect) {
        guard let rectangle = selectionRectangle, !rectangle.isNull else { return }
        let path = NSBezierPath(rect: rectangle.insetBy(dx: 0.5, dy: 0.5))
        NSColor.controlAccentColor.withAlphaComponent(0.18).setFill(); path.fill()
        NSColor.controlAccentColor.withAlphaComponent(0.95).setStroke(); path.lineWidth = 1; path.stroke()
    }
    deinit { if let cancelMonitor { NSEvent.removeMonitor(cancelMonitor) } }
}
