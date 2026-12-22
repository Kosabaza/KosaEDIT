import Foundation

/// Project-owned credentials. Tokens are never included in remote state or diagnostics.
public struct NetworkAccessConfiguration: Codable, Equatable, Sendable {
    public var directorToken: String
    public var companionToken: String
    public var allowLegacyControl: Bool
    public var operatorGrants: [NetworkOperatorGrant]

    public init(directorToken: String = newToken(), companionToken: String = newToken(),
                allowLegacyControl: Bool = true, operatorGrants: [NetworkOperatorGrant] = []) {
        self.directorToken = directorToken; self.companionToken = companionToken
        self.allowLegacyControl = allowLegacyControl; self.operatorGrants = operatorGrants
    }

    public static func newToken() -> String { UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased() }

    public func authenticate(_ credential: String, legacyControllerToken: String) -> NetworkAccessPrincipal? {
        guard credential.utf8.count >= 16 else { return nil }
        var matches: [NetworkAccessPrincipal] = []
        if Self.matches(credential, directorToken) { matches.append(.init(role: .director)) }
        if Self.matches(credential, companionToken) { matches.append(.init(role: .companion)) }
        if allowLegacyControl && Self.matches(credential, legacyControllerToken) { matches.append(.init(role: .legacyController)) }
        for grant in operatorGrants.prefix(64) where Self.matches(credential, grant.token) {
            guard grant.sourceID == nil || grant.sourceID! > 0 else { continue }
            matches.append(.init(role: .operatorMonitor, sourceID: grant.sourceID))
        }
        // Duplicate credentials must never silently promote a monitor to controller.
        return matches.count == 1 ? matches[0] : nil
    }

    private static func matches(_ lhs: String, _ rhs: String) -> Bool {
        let a = Array(lhs.utf8), b = Array(rhs.utf8)
        guard a.count == b.count, b.count >= 16 else { return false }
        return zip(a, b).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }
}

public struct NetworkOperatorGrant: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var label: String
    public var token: String
    /// nil permits the existing all-upcoming-cameras operator view.
    public var sourceID: Int?
    public init(id: UUID = UUID(), label: String, sourceID: Int? = nil, token: String = NetworkAccessConfiguration.newToken()) {
        self.id = id; self.label = label; self.sourceID = sourceID; self.token = token
    }
}

public struct NetworkAccessPrincipal: Equatable, Sendable {
    public enum Role: String, Codable, Sendable { case operatorMonitor, director, companion, legacyController }
    public var role: Role
    public var sourceID: Int?
    public init(role: Role, sourceID: Int? = nil) { self.role = role; self.sourceID = sourceID }
    public var canControl: Bool { role == .companion || role == .legacyController }
    public var cacheKey: String { "\(role.rawValue):\(sourceID.map(String.init) ?? "all")" }
    public var payload: [String: Any] {
        ["role": role.rawValue, "canControl": canControl, "readOnly": !canControl, "cameraID": sourceID as Any? ?? NSNull()]
    }
}

public enum NetworkMonitorProjection {
    /// A whitelist deliberately prevents future control/configuration fields from leaking to monitors.
    public static func state(_ data: Data, for principal: NetworkAccessPrincipal) -> Data {
        guard var source = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return Data("{}".utf8) }
        if !principal.canControl {
            let keys: Set<String> = ["apiVersion", "projectID", "show", "scene", "sceneDescription", "sceneColor", "sceneID", "timecode", "frame", "fps", "automation", "clock", "running", "recording", "playbackSpeed", "basePlaybackSpeed", "ltcActive", "ltcMonitoring", "ltcSignalPresent", "receivedTimecode", "rehearsal", "switcherConnected", "switcherStatus", "sources", "cues", "markers", "publishedAt", "monitorViews"]
            source = source.filter { keys.contains($0.key) }
            if let camera = principal.sourceID {
                source["sources"] = (source["sources"] as? [[String: Any]] ?? []).filter { integer($0["id"]) == camera }
                source["cues"] = (source["cues"] as? [[String: Any]] ?? []).filter {
                    integer($0["camera"]) == camera || (integer($0["alternativeCamera"]) == camera && ($0["active"] as? Bool != true))
                }
                var views = source["monitorViews"] as? [String: Any] ?? [:]
                views["operatorScope"] = "selectedCamera"; source["monitorViews"] = views
            }
            // Physical input IDs and recording defaults are controller configuration.
            source["sources"] = (source["sources"] as? [[String: Any]] ?? []).map { item in
                item.filter { ["id", "name", "operator", "routesUsed", "plannedRoutes"].contains($0.key) }
            }
        }
        source["access"] = principal.payload
        return (try? JSONSerialization.data(withJSONObject: source)) ?? Data("{}".utf8)
    }
    private static func integer(_ value: Any?) -> Int? { (value as? NSNumber)?.intValue }
}
