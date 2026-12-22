import Foundation

/// Time-based edge scrolling: holding the pointer still keeps moving the view.
public enum TimelineEdgeScroll {
    public static func velocity(pointerX: Double, viewportWidth: Double) -> Double {
        guard pointerX.isFinite, viewportWidth.isFinite, viewportWidth > 0 else { return 0 }
        let edge = min(56, viewportWidth / 3)
        if pointerX < edge { return -900 * min(1, max(0, (edge - pointerX) / edge)) }
        if pointerX > viewportWidth - edge { return 900 * min(1, max(0, (pointerX - viewportWidth + edge) / edge)) }
        return 0
    }
    public static func offset(current: Double, pointerX: Double, viewportWidth: Double, documentWidth: Double, elapsed: Double) -> Double {
        guard current.isFinite, documentWidth.isFinite, viewportWidth.isFinite, viewportWidth > 0, elapsed.isFinite else { return 0 }
        let maximum = max(0, documentWidth - viewportWidth)
        return min(maximum, max(0, current + velocity(pointerX: pointerX, viewportWidth: viewportWidth) * min(0.05, max(0, elapsed))))
    }
}
