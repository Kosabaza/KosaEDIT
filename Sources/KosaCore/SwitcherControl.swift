import Foundation

/// Monitoring never requires ownership. Ownership gates every output command.
public struct SwitcherControlPermissions: Codable, Equatable, Sendable {
    public var managedRoutes: [SwitcherRoute]
    public var allowMacros: Bool
    public init(managedRoutes: [SwitcherRoute] = [.init(), .init(kind: .preview)], allowMacros: Bool = false) {
        self.managedRoutes = Array(Set(managedRoutes)).sorted { $0.label < $1.label }
        self.allowMacros = allowMacros
    }
    public func permits(_ route: SwitcherRoute) -> Bool { route.index >= 0 && managedRoutes.contains(route) }
    public func permits(_ command: SwitcherCommand) -> Bool {
        switch command {
        case .macro: return allowMacros
        case let .source(_, route, transition, _):
            // ATEM AUTO transitions also set and swap Preview on this M/E.
            return permits(route) && (route.kind != .program || transition == .cut || permits(.init(kind: .preview, index: route.index)))
        }
    }
}

public extension ATEMSnapshot {
    var outputRoutes: [SwitcherRoute] {
        program.indices.map { .init(kind: .program, index: $0) }
        + preview.indices.map { .init(kind: .preview, index: $0) }
        + aux.indices.map { .init(kind: .aux, index: $0) }
    }
    func input(on route: SwitcherRoute) -> UInt64? {
        let values = route.kind == .program ? program : route.kind == .preview ? preview : aux
        return values.indices.contains(route.index) ? values[route.index] : nil
    }
}
