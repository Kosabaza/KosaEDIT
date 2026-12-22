import Foundation

/// Project-owned rehearsal topology. It never changes the physical switcher.
public struct VirtualSwitcherConfiguration: Codable, Equatable, Sendable {
    public var meCount: Int
    public var auxCount: Int
    public init(meCount: Int = 4, auxCount: Int = 8) {
        self.meCount = min(4, max(1, meCount))
        self.auxCount = min(64, max(0, auxCount))
    }
    public var normalized: Self { .init(meCount: meCount, auxCount: auxCount) }
    private enum CodingKeys: String, CodingKey { case meCount, auxCount }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(meCount: try values.decodeIfPresent(Int.self, forKey: .meCount) ?? 4,
                  auxCount: try values.decodeIfPresent(Int.self, forKey: .auxCount) ?? 8)
    }
    public var routes: [SwitcherRoute] {
        (0..<normalized.meCount).flatMap { [SwitcherRoute(kind: .program, index: $0), .init(kind: .preview, index: $0)] }
        + (0..<normalized.auxCount).map { .init(kind: .aux, index: $0) }
    }
    public func contains(_ route: SwitcherRoute) -> Bool {
        route.index >= 0 && route.index < (route.kind == .aux ? normalized.auxCount : normalized.meCount)
    }
    /// Surviving buses retain their routing. New buses begin at BLACK.
    public func snapshot(sources: [CameraSource], preserving previous: ATEMSnapshot? = nil) -> ATEMSnapshot {
        let value = normalized
        let old = previous?.model == "Rehearsal outputs" ? previous : nil
        func buses(_ values: [UInt64]?, count: Int) -> [UInt64] {
            (0..<count).map { values?.indices.contains($0) == true ? values![$0] : 0 }
        }
        let inputs = sources.map { ATEMInput(id: $0.inputID, name: $0.name, shortName: "\($0.id)") }
        let ids = Array(Set([UInt64(0)] + inputs.map(\.id))).sorted()
        return .init(model: "Rehearsal outputs", inputs: inputs,
            program: buses(old?.program, count: value.meCount), preview: buses(old?.preview, count: value.meCount),
            aux: buses(old?.aux, count: value.auxCount),
            meCapabilities: (0..<value.meCount).map { .init(index: $0, inputIDs: ids, transitions: TransitionKind.allCases) },
            auxCapabilities: (0..<value.auxCount).map { .init(index: $0, sdkID: UInt64($0), name: "AUX \($0 + 1)", inputIDs: ids) })
    }
}

/// Display selection is independent of output ownership and rehearsal capture.
/// nil means all available buses, including buses discovered after connection.
public struct SwitcherMonitorConfiguration: Codable, Equatable, Sendable {
    public var routes: [SwitcherRoute]?
    public init(routes: [SwitcherRoute]? = nil) {
        self.routes = routes.map { Array(Set($0.filter { $0.index >= 0 && $0.index < ($0.kind == .aux ? 64 : 4) })).sorted {
            let a = $0.kind == .program ? 0 : $0.kind == .preview ? 1 : 2
            let b = $1.kind == .program ? 0 : $1.kind == .preview ? 1 : 2
            return a == b ? $0.index < $1.index : a < b
        } }
    }
    private enum CodingKeys: String, CodingKey { case routes }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(routes: try values.decodeIfPresent([SwitcherRoute].self, forKey: .routes))
    }
    public func displays(_ route: SwitcherRoute) -> Bool { routes?.contains(route) ?? true }
    public mutating func set(_ route: SwitcherRoute, visible: Bool, available: [SwitcherRoute]) {
        var selected = routes ?? available
        selected.removeAll { $0 == route }
        if visible { selected.append(route) }
        self = .init(routes: selected)
    }
}
