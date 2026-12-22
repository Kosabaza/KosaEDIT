import Foundation

/// Presentation and editing policy only. Neither hiding nor locking a lane
/// changes the automation engine, switcher permissions, or recording routes.
public struct TimelineLaneConfiguration: Codable, Equatable, Sendable {
    public var lockedLaneIDs: Set<String>
    public var hiddenLaneIDs: Set<String>
    public init(lockedLaneIDs: Set<String> = [], hiddenLaneIDs: Set<String> = []) {
        self.lockedLaneIDs = lockedLaneIDs; self.hiddenLaneIDs = hiddenLaneIDs
    }
    public static func key(sourceID: Int?, route: SwitcherRoute) -> String {
        "\(sourceID.map(String.init) ?? "route")-\(route.kind.rawValue)-\(route.index)"
    }
    public func isLocked(sourceID: Int?, route: SwitcherRoute) -> Bool {
        lockedLaneIDs.contains(Self.key(sourceID: nil, route: route)) ||
            lockedLaneIDs.contains(Self.key(sourceID: sourceID, route: route))
    }
    public func isHidden(sourceID: Int?, route: SwitcherRoute) -> Bool {
        hiddenLaneIDs.contains(Self.key(sourceID: nil, route: route)) ||
            hiddenLaneIDs.contains(Self.key(sourceID: sourceID, route: route))
    }
}
