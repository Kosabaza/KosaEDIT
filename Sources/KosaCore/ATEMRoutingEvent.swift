import Foundation

/// Source captured by an SDK route notification. Uptime is reception time on the
/// host, not the switcher's video-frame timestamp or a promise of frame accuracy.
public struct ATEMRoutingEvent: Codable, Equatable, Sendable {
    public var route: SwitcherRoute
    public var inputID: UInt64
    public var uptime: Double
    public init(route: SwitcherRoute, inputID: UInt64, uptime: Double) {
        self.route = route; self.inputID = inputID; self.uptime = uptime
    }
}
public struct ATEMRoutingEvents: Sendable {
    public var events: [ATEMRoutingEvent]
    public var droppedCount: UInt64
    public var supported: Bool
    public init(events: [ATEMRoutingEvent] = [], droppedCount: UInt64 = 0, supported: Bool = false) {
        self.events = events; self.droppedCount = droppedCount; self.supported = supported
    }
}
