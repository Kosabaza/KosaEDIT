import Foundation

public struct ShowPerformanceEvent: Codable, Equatable, Sendable {
    public enum Stage: String, Codable, Sendable { case scheduled, enqueued, sent, observed, failed, cancelled, commandDelayed, clockGap, routingOverflow }
    public var stage: Stage
    public var uptime: Double
    public var commandID: UUID?
    public var route: SwitcherRoute?
    public var inputID: UInt64?
    public var showFrame: Int64?
    public var milliseconds: Double?
    public var detail: String?
    public init(stage: Stage, uptime: Double = ProcessInfo.processInfo.systemUptime, commandID: UUID? = nil,
                route: SwitcherRoute? = nil, inputID: UInt64? = nil, showFrame: Int64? = nil,
                milliseconds: Double? = nil, detail: String? = nil) {
        self.stage = stage; self.uptime = uptime; self.commandID = commandID; self.route = route
        self.inputID = inputID; self.showFrame = showFrame; self.milliseconds = milliseconds; self.detail = detail
    }
}

public struct ShowPerformanceReport: Codable, Sendable {
    public var formatVersion = 1
    public var exportedAt: Date
    public var events: [ShowPerformanceEvent]
    public var overwrittenEventCount: UInt64
    public var queueLatencyP95Milliseconds: Double?
    public var queueLatencyP99Milliseconds: Double?
    public var observationLatencyP95Milliseconds: Double?
    public var clockGapCount: Int
    public var delayedCommandCount: Int
    public var queuedCommandCount: Int
    public var oldestQueuedCommandMilliseconds: Double?
}

/// Bounded in-memory production trace. No file I/O or percentile calculations on
/// the show-clock path; export contains no host addresses, project text or tokens.
public final class ShowPerformanceTrace: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [ShowPerformanceEvent?]
    private var cursor = 0
    private var count = 0
    private var overwritten: UInt64 = 0
    public init(capacity: Int = 8_192) { storage = Array(repeating: nil, count: max(16, capacity)) }
    public func append(_ event: ShowPerformanceEvent) {
        lock.lock(); defer { lock.unlock() }
        if count == storage.count { overwritten &+= 1 } else { count += 1 }
        storage[cursor] = event; cursor = (cursor + 1) % storage.count
    }
    public func report() -> ShowPerformanceReport {
        lock.lock()
        let start = (cursor - count + storage.count) % storage.count
        let events = (0..<count).compactMap { storage[(start + $0) % storage.count] }
        let overwritten = overwritten
        lock.unlock()
        let queue = events.filter { $0.stage == .sent }.compactMap(\.milliseconds).sorted()
        let observed = events.filter { $0.stage == .observed }.compactMap(\.milliseconds).sorted()
        func percentile(_ values: [Double], _ fraction: Double) -> Double? {
            guard !values.isEmpty else { return nil }
            return values[min(values.count - 1, max(0, Int(ceil(Double(values.count) * fraction)) - 1))]
        }
        let grouped = Dictionary(grouping: events.compactMap { event -> ShowPerformanceEvent? in event.commandID == nil ? nil : event }, by: { $0.commandID! })
        let pending = grouped.values.compactMap { entries -> Double? in
            guard let queued = entries.first(where: { $0.stage == .enqueued }),
                  !entries.contains(where: { $0.stage == .sent || $0.stage == .failed || $0.stage == .cancelled }) else { return nil }
            return queued.uptime
        }
        let oldest = pending.min().map { max(0, ProcessInfo.processInfo.systemUptime - $0) * 1_000 }
        return .init(exportedAt: Date(), events: events, overwrittenEventCount: overwritten,
                     queueLatencyP95Milliseconds: percentile(queue, 0.95), queueLatencyP99Milliseconds: percentile(queue, 0.99),
                     observationLatencyP95Milliseconds: percentile(observed, 0.95), clockGapCount: events.filter { $0.stage == .clockGap }.count,
                     delayedCommandCount: events.filter { $0.stage == .commandDelayed }.count,
                     queuedCommandCount: pending.count, oldestQueuedCommandMilliseconds: oldest)
    }
    public func export(to url: URL) throws {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]; encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(report()).write(to: url, options: .atomic)
    }
}
