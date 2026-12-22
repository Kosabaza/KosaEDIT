import Foundation

/// Correlates observed routing with a dispatch that has actually started. One
/// entry per route is shared by the show clock and the serialized SDK worker;
/// no marker is posted asynchronously, so SDK events cannot outrun it.
public final class SourceCommandDispatchTracker: @unchecked Sendable {
    private struct Entry { var id: UUID; var sequence: UInt64; var dispatchedAt: Double? }
    private let lock = NSLock()
    private var entries: [SwitcherRoute: Entry] = [:]
    private var sequence: UInt64 = 0
    private let maximumRoutes: Int
    public init(maximumRoutes: Int = 256) { self.maximumRoutes = max(1, maximumRoutes) }
    public func register(id: UUID, route: SwitcherRoute) {
        lock.lock(); defer { lock.unlock() }
        if entries[route] == nil, entries.count >= maximumRoutes, let oldest = entries.min(by: { $0.value.sequence < $1.value.sequence })?.key {
            entries.removeValue(forKey: oldest)
        }
        sequence &+= 1; entries[route] = .init(id: id, sequence: sequence, dispatchedAt: nil)
    }
    /// Call synchronously immediately before executing the SDK command, after
    /// appending its sent trace event. Older jobs cannot mark a newer command.
    public func markDispatched(id: UUID, route: SwitcherRoute, uptime: Double) {
        guard uptime.isFinite else { return }
        lock.lock(); defer { lock.unlock() }
        guard entries[route]?.id == id else { return }
        entries[route]?.dispatchedAt = uptime
    }
    public func permitsObservation(id: UUID, route: SwitcherRoute, capturedAt: Double) -> Bool {
        guard capturedAt.isFinite else { return false }
        lock.lock(); defer { lock.unlock() }
        guard let entry = entries[route], entry.id == id, let dispatchedAt = entry.dispatchedAt else { return false }
        return capturedAt >= dispatchedAt
    }
    public func remove(id: UUID, route: SwitcherRoute) {
        lock.lock(); defer { lock.unlock() }
        if entries[route]?.id == id { entries.removeValue(forKey: route) }
    }
    public func removeAll() { lock.lock(); entries.removeAll(); lock.unlock() }
}
