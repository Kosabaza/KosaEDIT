import Foundation

/// Pixel-bounded overview of one lane. It represents temporal coverage, never
/// replaces the original shots or their exact frame-based interaction index.
public struct TimelineOverviewPlan: Sendable {
    public struct Run: Equatable, Sendable {
        public let columns: Range<Int>
        public let sourceID: Int
        public let enabled: Bool
    }
    public let frames: Range<Int64>
    public let pixelWidth: Double
    public let columnCount: Int
    public let runs: [Run]
    private struct Style: Hashable { let sourceID: Int; let enabled: Bool }
    private struct Score { var coverage: Double; var order: Int }
    private struct Interval { let style: Style; let end: Int; let order: Int }

    /// Partial edge columns accumulate coverage by source. Full-column spans
    /// enter a sweep heap, avoiding shots × pixels work even for imported overlaps.
    public init(shots: [Shot], frames: Range<Int64>, pixelWidth: Double, maximumColumns: Int = 4096) {
        self.frames = frames; self.pixelWidth = pixelWidth
        let span = Double(frames.upperBound) - Double(frames.lowerBound)
        guard !frames.isEmpty, span.isFinite, span > 0, pixelWidth.isFinite, pixelWidth > 0, maximumColumns > 0 else {
            columnCount = 0; runs = []; return
        }
        let count = Int(min(Double(min(4096, maximumColumns)), max(1, ceil(pixelWidth))))
        columnCount = count
        let columnSpan = span / Double(count)
        var edges = Array(repeating: [Style: Score](), count: count)
        var starts: [Int: [Interval]] = [:]
        func addEdge(_ column: Int, style: Style, coverage: Double, order: Int) {
            let previous = edges[column][style]
            edges[column][style] = .init(coverage: (previous?.coverage ?? 0) + max(0, coverage), order: max(previous?.order ?? -1, order))
        }
        // Stable start ordering is only a tie breaker. Dominant coverage does
        // not depend on input order, and a viewport-ending shot is half-open.
        let ordered = shots.enumerated().sorted {
            $0.element.startFrame == $1.element.startFrame ? $0.offset < $1.offset : $0.element.startFrame < $1.element.startFrame
        }
        for (order, entry) in ordered.enumerated() {
            let shot = entry.element
            let end = shot.startFrame.addingReportingOverflow(shot.durationFrames)
            guard shot.durationFrames > 0, !end.overflow, shot.startFrame < frames.upperBound, end.partialValue > frames.lowerBound else { continue }
            let lower = max(0, Double(max(shot.startFrame, frames.lowerBound)) - Double(frames.lowerBound))
            let upper = min(span, Double(min(end.partialValue, frames.upperBound)) - Double(frames.lowerBound))
            guard upper > lower else { continue }
            let first = max(0, min(count - 1, Int(floor(lower / columnSpan))))
            let last = max(first, min(count - 1, Int(ceil(upper / columnSpan)) - 1))
            let style = Style(sourceID: shot.sourceID, enabled: shot.enabled)
            if first == last { addEdge(first, style: style, coverage: (upper - lower) / columnSpan, order: order) }
            else {
                addEdge(first, style: style, coverage: (Double(first + 1) * columnSpan - lower) / columnSpan, order: order)
                addEdge(last, style: style, coverage: (upper - Double(last) * columnSpan) / columnSpan, order: order)
                if first + 1 < last { starts[first + 1, default: []].append(.init(style: style, end: last, order: order)) }
            }
        }
        var heap: [Interval] = []
        func push(_ interval: Interval) {
            heap.append(interval); var index = heap.count - 1
            while index > 0 {
                let parent = (index - 1) / 2
                guard heap[index].order > heap[parent].order else { break }
                heap.swapAt(index, parent); index = parent
            }
        }
        func pop() {
            guard !heap.isEmpty else { return }
            if heap.count == 1 { heap.removeLast(); return }
            let last = heap.removeLast(); heap[0] = last; var index = 0
            while index * 2 + 1 < heap.count {
                let left = index * 2 + 1, right = left + 1
                let child = right < heap.count && heap[right].order > heap[left].order ? right : left
                guard heap[child].order > heap[index].order else { break }
                heap.swapAt(index, child); index = child
            }
        }
        var result: [Run] = []
        var previousStyle: Style?, runStart = 0
        func appendRun(endingAt end: Int) {
            if let previousStyle { result.append(.init(columns: runStart..<end, sourceID: previousStyle.sourceID, enabled: previousStyle.enabled)) }
        }
        for column in 0..<count {
            for interval in starts[column] ?? [] { push(interval) }
            while let first = heap.first, first.end <= column { pop() }
            var winner = heap.first?.style
            var best = heap.first.map { Score(coverage: 1, order: $0.order) }
            for (style, score) in edges[column] {
                let coverage = min(1, score.coverage)
                let current = best?.coverage ?? 0
                let sameCoverage = abs(coverage - current) < 1e-10
                if winner == nil || coverage > current + 1e-10 || (sameCoverage && ((style.enabled && winner?.enabled == false) || (style.enabled == winner?.enabled && score.order > (best?.order ?? -1)))) {
                    winner = style; best = .init(coverage: coverage, order: score.order)
                }
            }
            if winner != previousStyle { appendRun(endingAt: column); previousStyle = winner; runStart = column }
        }
        appendRun(endingAt: count)
        runs = result
    }

    public func pixelRange(for run: Run) -> Range<Double> {
        guard columnCount > 0 else { return 0..<0 }
        return Double(run.columns.lowerBound) / Double(columnCount) * pixelWidth..<Double(run.columns.upperBound) / Double(columnCount) * pixelWidth
    }

    /// Exact clicked frame, independent of the color chosen for its pixel bin.
    public func frame(atPixel pixel: Double) -> Int64? {
        guard columnCount > 0, pixel.isFinite, pixel >= 0, pixel < pixelWidth else { return nil }
        let value = Double(frames.lowerBound) + pixel / pixelWidth * (Double(frames.upperBound) - Double(frames.lowerBound))
        if value <= Double(frames.lowerBound) { return frames.lowerBound }
        if value >= Double(frames.upperBound - 1) { return frames.upperBound - 1 }
        return Int64(value.rounded(.down))
    }
}
