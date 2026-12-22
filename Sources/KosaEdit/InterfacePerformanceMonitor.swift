import Foundation

/// Measures main-run-loop availability without publishing into SwiftUI. A small
/// fixed history is exported only on request; the show clock never waits for it.
@MainActor final class InterfacePerformanceMonitor {
    private var timer: DispatchSourceTimer?
    private var last: Double?
    private var gaps: [Double] = []
    private var cursor = 0
    private var totalSamples: UInt64 = 0
    private var hitchCount: UInt64 = 0
    func start() {
        guard timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 0.1, repeating: 0.1, leeway: .milliseconds(5))
        timer.setEventHandler { [weak self] in self?.sample() }
        self.timer = timer; timer.resume()
    }
    func stop() { timer?.cancel(); timer = nil; last = nil }
    private func sample() {
        let now = ProcessInfo.processInfo.systemUptime
        defer { last = now }
        guard let last else { return }
        let extra = max(0, (now - last - 0.1) * 1000)
        if gaps.count < 3600 { gaps.append(extra) } else { gaps[cursor] = extra; cursor = (cursor + 1) % gaps.count }
        totalSamples &+= 1; if extra > 60 { hitchCount &+= 1 }
    }
    var report: [String: Any] {
        let sorted = gaps.sorted()
        func percentile(_ f: Double) -> Double { sorted.isEmpty ? 0 : sorted[min(sorted.count - 1, Int(Double(sorted.count - 1) * f))] }
        return ["formatVersion": 1, "pulseMilliseconds": 100, "totalSamples": totalSamples,
                "hitchesAbove60Milliseconds": hitchCount, "retainedSamples": gaps.count,
                "p95ExtraMilliseconds": percentile(0.95), "p99ExtraMilliseconds": percentile(0.99),
                "maximumExtraMilliseconds": sorted.last ?? 0]
    }
}
