import Foundation
import CoreGraphics
import KosaCore

/// One-shot viewport request, independent of playback and application state.
/// The native scroll host consumes each id once.
struct TimelineSelectionReveal: Equatable {
    let id = UUID()
    let rect: CGRect
}

/// A bounded, prefetched slice of the document. Native scrolling moves this
/// slice without asking SwiftUI to lay out the complete concert.
struct TimelineViewport: Equatable {
    let rect: CGRect

    static func prefetched(visible: CGRect, document: CGSize) -> TimelineViewport {
        let xStep = 512.0
        let yStep = 256.0
        let x = max(0, floor(visible.minX / xStep) * xStep - xStep)
        let y = max(0, floor(visible.minY / yStep) * yStep - yStep)
        let right = min(document.width, ceil(visible.maxX / xStep) * xStep + xStep)
        let bottom = min(document.height, ceil(visible.maxY / yStep) * yStep + yStep)
        return .init(rect: CGRect(x: x, y: y, width: max(1, right - x), height: max(1, bottom - y)))
    }

    func laneRange(count: Int, rowHeight: Double, headerHeight: Double = 188) -> Range<Int> {
        guard count > 0, rowHeight > 0, rect.maxY > headerHeight else { return 0..<0 }
        let first = max(0, min(count, Int(floor((rect.minY - headerHeight) / rowHeight))))
        let end = max(first, min(count, Int(ceil((rect.maxY - headerHeight) / rowHeight))))
        return first..<end
    }

    func intersectsRow(top: Double, height: Double) -> Bool {
        top < rect.maxY && top + height > rect.minY
    }
}

/// The same invalidation gate is used by the native host and its regression
/// harness. Clock samples deliberately never participate in track revisions.
struct TimelineViewportRevision {
    private(set) var viewport: TimelineViewport?
    private var content: AnyHashable?
    private var document: CGSize?
    private(set) var rebuildCount = 0

    mutating func update(visible: CGRect, document: CGSize, content: AnyHashable) -> Bool {
        // Keep the already-rendered prefetch until the visible rectangle leaves
        // it. Crossing a grid boundary inside that slice needs no new SwiftUI
        // root and should not interrupt native scrolling.
        if self.content == content, let viewport, viewport.rect.contains(visible),
           viewport.rect.maxX <= document.width, viewport.rect.maxY <= document.height {
            // Fitting a short timeline changes its document width with every
            // panel-resize pixel. A covering slice still has the same content;
            // let AppKit clip it until growth exposes an unrendered region.
            self.document = document
            return false
        }
        let next = TimelineViewport.prefetched(visible: visible, document: document)
        guard viewport != next || self.content != content || self.document != document else { return false }
        viewport = next; self.content = content; self.document = document; rebuildCount += 1
        return true
    }
}

/// Lower-bound search shared by shot, marker and song indexes.
func timelineLowerBound<T>(_ values: [T], _ isBefore: (T) -> Bool) -> Int {
    var lower = 0, upper = values.count
    while lower < upper {
        let middle = lower + (upper - lower) / 2
        if isBefore(values[middle]) { lower = middle + 1 } else { upper = middle }
    }
    return lower
}

/// Maps an interpolated source frame after 24-hour normalization. Fractional
/// positions stay smooth; source-time gaps never masquerade as the next song.
func timelinePlayheadPosition(frame: Double, projection: TimelineProjection, preferredSceneID: UUID?, rate: FrameRate, pixelsPerSecond: Double) -> Double? {
    let day = Double(rate.framesPerDay)
    let normalized = (frame.truncatingRemainder(dividingBy: day) + day).truncatingRemainder(dividingBy: day)
    let integral = Int64(normalized.rounded(.down))
    guard let visual = projection.visualFrame(for: integral, preferredSceneID: preferredSceneID) else { return nil }
    return (Double(visual) + (normalized - Double(integral))) * (pixelsPerSecond / rate.actual)
}
