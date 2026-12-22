import Foundation
import Testing
import KosaCore

@Suite struct HardwareSchedulingTests {
    @Test func queuedControlPrecedesTelemetryWithoutInterruptingTheSDK() {
        let queue = PriorityHardwareQueue(label: "KosaEdit.Tests.SDKPriority")
        let entered = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
        let lock = NSLock(); var sequence: [Int] = []
        queue.async { entered.signal(); release.wait(); lock.lock(); sequence.append(0); lock.unlock() }
        #expect(entered.wait(timeout: .now() + 2) == .success)
        queue.async(priority: .background) { lock.lock(); sequence.append(3); lock.unlock() }
        queue.async { lock.lock(); sequence.append(1); lock.unlock() }
        queue.async { lock.lock(); sequence.append(2); lock.unlock() }
        release.signal(); queue.sync {}
        #expect(sequence == [0, 1, 2, 3])
    }
    @Test func synchronousBodyRemainsOnTheSerializedWorker() {
        let queue = PriorityHardwareQueue(label: "KosaEdit.Tests.SDKSync")
        let entered = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0), finished = DispatchSemaphore(value: 0)
        let next = DispatchSemaphore(value: 0)
        DispatchQueue.global().async { queue.sync { entered.signal(); release.wait() }; finished.signal() }
        #expect(entered.wait(timeout: .now() + 2) == .success)
        queue.async { next.signal() }
        #expect(next.wait(timeout: .now() + 0.02) == .timedOut)
        release.signal()
        #expect(finished.wait(timeout: .now() + 2) == .success)
        #expect(next.wait(timeout: .now() + 2) == .success)
    }
    @Test func diagnosticsExposeSlowQueuedCommandsWithoutReplayingThem() {
        let trace = ShowPerformanceTrace(); let token = UUID(); let now = ProcessInfo.processInfo.systemUptime
        trace.append(.init(stage: .enqueued, uptime: now - 1, commandID: token))
        trace.append(.init(stage: .commandDelayed, commandID: token, milliseconds: 1_000))
        let waiting = trace.report()
        #expect(waiting.queuedCommandCount == 1 && waiting.delayedCommandCount == 1)
        #expect((waiting.oldestQueuedCommandMilliseconds ?? 0) >= 1_000)
        trace.append(.init(stage: .cancelled, commandID: token))
        #expect(trace.report().queuedCommandCount == 0)
    }
    @Test func routingConfirmationRequiresMatchingSynchronousDispatchMarker() {
        let tracker = SourceCommandDispatchTracker(maximumRoutes: 2), route = SwitcherRoute()
        let first = UUID(), second = UUID()
        tracker.register(id: first, route: route)
        #expect(!tracker.permitsObservation(id: first, route: route, capturedAt: 200))
        tracker.markDispatched(id: first, route: route, uptime: 100)
        #expect(!tracker.permitsObservation(id: first, route: route, capturedAt: 99))
        #expect(tracker.permitsObservation(id: first, route: route, capturedAt: 100))
        tracker.register(id: second, route: route)
        tracker.markDispatched(id: first, route: route, uptime: 101)
        #expect(!tracker.permitsObservation(id: second, route: route, capturedAt: 102))
        tracker.markDispatched(id: second, route: route, uptime: 102)
        tracker.remove(id: first, route: route)
        #expect(tracker.permitsObservation(id: second, route: route, capturedAt: 103))
        tracker.register(id: UUID(), route: .init(kind: .aux, index: 0))
        tracker.register(id: UUID(), route: .init(kind: .aux, index: 1))
        #expect(!tracker.permitsObservation(id: second, route: route, capturedAt: 104))
    }
    @Test func boundedDiagnosticsPreserveChronologyAndReportPercentiles() throws {
        let trace = ShowPerformanceTrace(capacity: 16)
        for value in 0..<40 { trace.append(.init(stage: .sent, uptime: Double(value), milliseconds: Double(value))) }
        let report = trace.report()
        #expect(report.events.count == 16)
        #expect(report.events.first?.uptime == 24 && report.events.last?.uptime == 39)
        #expect(report.overwrittenEventCount == 24)
        #expect(report.queueLatencyP95Milliseconds == 39 && report.queueLatencyP99Milliseconds == 39)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("diagnostics.json"); try trace.export(to: url)
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let saved = try decoder.decode(ShowPerformanceReport.self, from: Data(contentsOf: url))
        #expect(saved.events == report.events && saved.formatVersion == 1)
    }
}
