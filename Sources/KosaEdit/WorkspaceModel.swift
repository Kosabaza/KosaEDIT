import Foundation
import Combine

enum WorkspacePanel: String, Codable, CaseIterable, Identifiable {
    case setlist = "Setlist"
    case cameras = "Cameras"
    case inspector = "Inspector"
    case mixer = "Switcher status"
    case ltc = "LTC input"
    case network = "Network server"
    case capture = "Capture / recording"
    case eventLog = "Event log"
    case referenceMedia = "Reference media"

    var id: String { rawValue }
    var legacyName: String {
        switch self {
        case .setlist: return "setlist"
        case .cameras: return "cameras"
        case .inspector: return "inspector"
        case .mixer: return "mixer"
        case .ltc: return "ltc"
        case .network: return "network"
        case .capture: return "capture"
        case .eventLog: return "eventLog"
        case .referenceMedia: return "referenceMedia"
        }
    }
    var defaultLocation: WorkspaceLocation {
        switch self {
        case .setlist, .cameras, .ltc: return .left
        case .inspector, .referenceMedia, .capture: return .right
        case .mixer, .network, .eventLog: return .bottom
        }
    }
    var defaultLength: Double {
        switch self {
        case .setlist: return 180
        case .cameras: return 220
        case .inspector: return 340
        case .ltc: return 250
        case .referenceMedia: return 250
        case .capture: return 250
        case .mixer: return 380
        case .network: return 260
        case .eventLog: return 360
        }
    }
}

enum WorkspaceLocation: String, Codable, CaseIterable, Identifiable {
    case left, right, top, bottom, floating, hidden
    var id: String { rawValue }
    var titleKey: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

enum WorkspaceDensity: String, Codable, CaseIterable, Identifiable {
    case compact, comfortable
    var id: String { rawValue }
    var titleKey: String { self == .compact ? "Compact panel headers" : "Comfortable panel headers" }
    var headerHeight: Double { self == .compact ? 30 : 38 }
}

/// Stored without an AppKit dependency so old and portable layouts remain readable.
struct WorkspaceWindowGeometry: Codable, Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    func sanitized() -> Self {
        .init(x: x.isFinite ? min(100_000, max(-100_000, x)) : 0,
              y: y.isFinite ? min(100_000, max(-100_000, y)) : 0,
              width: WorkspaceSizing.finiteDimension(width, fallback: 440, minimum: 280, maximum: 4_000),
              height: WorkspaceSizing.finiteDimension(height, fallback: 500, minimum: 180, maximum: 4_000))
    }
    /// Keeps a window on the display containing most of it; only a disconnected display falls back to the owner.
    func fitted(to screens: [Self], fallback: Self, minimumWidth: Double = 280, minimumHeight: Double = 180) -> Self {
        let valid = screens.filter { [$0.x, $0.y, $0.width, $0.height].allSatisfy(\.isFinite) && $0.width > 0 && $0.height > 0 }
        let requested = Self(x: x.isFinite ? x : fallback.x, y: y.isFinite ? y : fallback.y,
            width: WorkspaceSizing.finiteDimension(width, fallback: 440, minimum: minimumWidth, maximum: 4_000),
            height: WorkspaceSizing.finiteDimension(height, fallback: 500, minimum: minimumHeight, maximum: 4_000))
        func intersection(_ screen: Self) -> Double {
            max(0, min(requested.x + requested.width, screen.x + screen.width) - max(requested.x, screen.x)) *
                max(0, min(requested.y + requested.height, screen.y + screen.height) - max(requested.y, screen.y))
        }
        let candidate = valid.max { intersection($0) < intersection($1) }
        let screen = candidate.flatMap { intersection($0) > 0 ? $0 : nil } ?? fallback
        let safeScreen = Self(x: screen.x.isFinite ? screen.x : 0, y: screen.y.isFinite ? screen.y : 0,
                              width: screen.width.isFinite && screen.width > 0 ? screen.width : 1440,
                              height: screen.height.isFinite && screen.height > 0 ? screen.height : 900)
        let width = min(requested.width, safeScreen.width), height = min(requested.height, safeScreen.height)
        return .init(x: min(max(requested.x, safeScreen.x), safeScreen.x + safeScreen.width - width),
                     y: min(max(requested.y, safeScreen.y), safeScreen.y + safeScreen.height - height), width: width, height: height)
    }
}

struct WorkspacePanelState: Codable, Equatable, Identifiable {
    var panel: WorkspacePanel
    var location: WorkspaceLocation
    var collapsed: Bool
    /// Preferred height in side docks, preferred width in horizontal docks.
    var length: Double
    var windowGeometry: WorkspaceWindowGeometry?
    var lastVisibleLocation: WorkspaceLocation
    var id: WorkspacePanel { panel }
    init(panel: WorkspacePanel, location: WorkspaceLocation? = nil, collapsed: Bool = false, length: Double? = nil, windowGeometry: WorkspaceWindowGeometry? = nil) {
        self.panel = panel
        self.location = location ?? panel.defaultLocation
        self.collapsed = collapsed
        self.length = length ?? panel.defaultLength
        self.windowGeometry = windowGeometry
        self.lastVisibleLocation = self.location == .hidden ? panel.defaultLocation : self.location
    }
    private enum CodingKeys: String, CodingKey { case panel, location, collapsed, length, windowGeometry, lastVisibleLocation }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        panel = try values.decode(WorkspacePanel.self, forKey: .panel)
        location = (try? values.decode(WorkspaceLocation.self, forKey: .location)) ?? panel.defaultLocation
        collapsed = (try? values.decode(Bool.self, forKey: .collapsed)) ?? false
        length = (try? values.decode(Double.self, forKey: .length)) ?? panel.defaultLength
        windowGeometry = (try? values.decode(WorkspaceWindowGeometry.self, forKey: .windowGeometry))?.sanitized()
        lastVisibleLocation = (try? values.decode(WorkspaceLocation.self, forKey: .lastVisibleLocation)) ?? (location == .hidden ? panel.defaultLocation : location)
    }
}

enum WorkspaceGroupLayout: String, Codable, CaseIterable, Identifiable {
    case tabs, vertical, horizontal
    var id: String { rawValue }
    var titleKey: String { switch self { case .tabs: return "Tabs"; case .vertical: return "Vertical split"; case .horizontal: return "Horizontal split" } }
}

struct WorkspaceWindowGroup: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var name: String
    var panels: [WorkspacePanel]
    var layout: WorkspaceGroupLayout = .tabs
    var selectedPanel: WorkspacePanel?
    var windowGeometry: WorkspaceWindowGeometry?
    var hidden = false
    private enum CodingKeys: String, CodingKey { case id, name, panels, layout, selectedPanel, windowGeometry, hidden }
    init(id: UUID = UUID(), name: String, panels: [WorkspacePanel], layout: WorkspaceGroupLayout = .tabs, selectedPanel: WorkspacePanel? = nil, windowGeometry: WorkspaceWindowGeometry? = nil, hidden: Bool = false) {
        self.id = id; self.name = name; self.panels = panels; self.layout = layout; self.selectedPanel = selectedPanel; self.windowGeometry = windowGeometry; self.hidden = hidden
    }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = (try? values.decode(String.self, forKey: .name)) ?? "Panel group"
        panels = ((try? values.decode([String].self, forKey: .panels)) ?? []).compactMap(WorkspacePanel.init(rawValue:))
        layout = (try? values.decode(WorkspaceGroupLayout.self, forKey: .layout)) ?? .tabs
        selectedPanel = try? values.decode(WorkspacePanel.self, forKey: .selectedPanel)
        windowGeometry = try? values.decode(WorkspaceWindowGeometry.self, forKey: .windowGeometry)
        hidden = (try? values.decode(Bool.self, forKey: .hidden)) ?? false
    }
}

struct WorkspaceConfiguration: Codable, Equatable {
    var panels: [WorkspacePanelState]
    var leftWidth: Double
    var rightWidth: Double
    var topHeight: Double
    var bottomHeight: Double
    var fitPanels: Bool
    var locked: Bool
    var showLiveCues: Bool
    var showStatusBar: Bool
    var density: WorkspaceDensity
    var collapsedPanelWidth: Double
    var windowGroups: [WorkspaceWindowGroup]

    static var standard: WorkspaceConfiguration {
        WorkspaceConfiguration(
            panels: WorkspacePanel.allCases.map { WorkspacePanelState(panel: $0) },
            leftWidth: 240, rightWidth: 320, topHeight: 140, bottomHeight: 180,
            fitPanels: true, locked: false, showLiveCues: true, showStatusBar: true)
    }

    private enum CodingKeys: String, CodingKey {
        case panels, leftWidth, rightWidth, topHeight, bottomHeight, fitPanels, locked, showLiveCues, showStatusBar, density, collapsedPanelWidth, windowGroups
    }
    init(panels: [WorkspacePanelState], leftWidth: Double, rightWidth: Double, topHeight: Double, bottomHeight: Double,
         fitPanels: Bool, locked: Bool, showLiveCues: Bool, showStatusBar: Bool, density: WorkspaceDensity = .compact, collapsedPanelWidth: Double = 200, windowGroups: [WorkspaceWindowGroup] = []) {
        self.panels = panels; self.leftWidth = leftWidth; self.rightWidth = rightWidth
        self.topHeight = topHeight; self.bottomHeight = bottomHeight; self.fitPanels = fitPanels
        self.locked = locked; self.showLiveCues = showLiveCues; self.showStatusBar = showStatusBar
        self.density = density
        self.collapsedPanelWidth = collapsedPanelWidth
        self.windowGroups = windowGroups
    }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Self.standard
        // Decode panel entries individually: a panel added by a future version must not erase known positions.
        if var entries = try? values.nestedUnkeyedContainer(forKey: .panels) {
            var decoded: [WorkspacePanelState] = []
            while !entries.isAtEnd {
                let entry = try entries.superDecoder()
                if let panel = try? WorkspacePanelState(from: entry) { decoded.append(panel) }
            }
            panels = decoded
        } else { panels = defaults.panels }
        leftWidth = (try? values.decode(Double.self, forKey: .leftWidth)) ?? defaults.leftWidth
        rightWidth = (try? values.decode(Double.self, forKey: .rightWidth)) ?? defaults.rightWidth
        topHeight = (try? values.decode(Double.self, forKey: .topHeight)) ?? defaults.topHeight
        bottomHeight = (try? values.decode(Double.self, forKey: .bottomHeight)) ?? defaults.bottomHeight
        fitPanels = (try? values.decode(Bool.self, forKey: .fitPanels)) ?? defaults.fitPanels
        locked = (try? values.decode(Bool.self, forKey: .locked)) ?? defaults.locked
        showLiveCues = (try? values.decode(Bool.self, forKey: .showLiveCues)) ?? defaults.showLiveCues
        showStatusBar = (try? values.decode(Bool.self, forKey: .showStatusBar)) ?? defaults.showStatusBar
        density = (try? values.decode(WorkspaceDensity.self, forKey: .density)) ?? defaults.density
        collapsedPanelWidth = (try? values.decode(Double.self, forKey: .collapsedPanelWidth)) ?? defaults.collapsedPanelWidth
        windowGroups = []
        if var entries = try? values.nestedUnkeyedContainer(forKey: .windowGroups) {
            while !entries.isAtEnd {
                let entry = try entries.superDecoder()
                if let group = try? WorkspaceWindowGroup(from: entry) { windowGroups.append(group) }
            }
        }
        self = sanitized()
    }

    func sanitized() -> WorkspaceConfiguration {
        var result = self
        var seen = Set<WorkspacePanel>()
        result.panels = panels.compactMap { state in
            guard seen.insert(state.panel).inserted else { return nil }
            var value = state
            value.length = WorkspaceSizing.finiteDimension(value.length, fallback: value.panel.defaultLength, minimum: 90, maximum: 4_000)
            value.windowGeometry = value.windowGeometry?.sanitized()
            if value.location != .hidden { value.lastVisibleLocation = value.location }
            else if value.lastVisibleLocation == .hidden { value.lastVisibleLocation = value.panel.defaultLocation }
            return value
        }
        result.panels += WorkspacePanel.allCases.filter { !seen.contains($0) }.map { WorkspacePanelState(panel: $0) }
        result.leftWidth = WorkspaceSizing.finiteDimension(leftWidth, fallback: 240, minimum: 160, maximum: 1_600)
        result.rightWidth = WorkspaceSizing.finiteDimension(rightWidth, fallback: 320, minimum: 160, maximum: 1_600)
        result.topHeight = WorkspaceSizing.finiteDimension(topHeight, fallback: 140, minimum: 70, maximum: 1_200)
        result.bottomHeight = WorkspaceSizing.finiteDimension(bottomHeight, fallback: 180, minimum: 70, maximum: 1_200)
        result.collapsedPanelWidth = WorkspaceSizing.finiteDimension(collapsedPanelWidth, fallback: 200, minimum: 140, maximum: 500)
        var groupIDs = Set<UUID>(), groupedPanels = Set<WorkspacePanel>()
        let floatingPanels = Set(result.panels.filter { $0.location == .floating }.map(\.panel))
        result.windowGroups = windowGroups.compactMap { group in
            guard groupIDs.insert(group.id).inserted else { return nil }
            var safe = group
            safe.name = String(group.name.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ").prefix(80))
            if safe.name.isEmpty { safe.name = "Panel group" }
            safe.panels = group.panels.filter { floatingPanels.contains($0) && groupedPanels.insert($0).inserted }
            guard !safe.panels.isEmpty else { return nil }
            if safe.selectedPanel == nil || !safe.panels.contains(safe.selectedPanel!) { safe.selectedPanel = safe.panels.first }
            safe.windowGeometry = safe.windowGeometry?.sanitized()
            return safe
        }
        return result
    }
}

enum WorkspaceBuiltinPreset: String, CaseIterable, Identifiable {
    case editing, live, compact
    var id: String { rawValue }
    var titleKey: String {
        switch self {
        case .editing: return "Editing preset"
        case .live: return "Live preset"
        case .compact: return "Compact preset"
        }
    }
    var configuration: WorkspaceConfiguration {
        var result = WorkspaceConfiguration.standard
        switch self {
        case .editing: break
        case .live:
            result.leftWidth = 240; result.rightWidth = 280; result.bottomHeight = 200
            result.panels = result.panels.map {
                var state = $0
                switch state.panel {
                case .setlist, .cameras: state.location = .left
                case .mixer, .ltc, .network: state.location = .bottom
                case .capture: state.location = .right
                case .eventLog: state.location = .right; state.collapsed = true
                case .inspector, .referenceMedia: state.location = .hidden
                }
                return state
            }
        case .compact:
            result.leftWidth = 210; result.rightWidth = 240; result.bottomHeight = 150
            result.showLiveCues = false
            result.panels = result.panels.map {
                var state = $0
                switch state.panel {
                case .setlist: state.location = .left; state.length = 170
                case .cameras: state.location = .left; state.length = 220
                case .ltc: state.location = .left; state.collapsed = true
                case .mixer: state.location = .bottom
                case .inspector: state.location = .right
                case .network, .capture, .eventLog, .referenceMedia: state.location = .hidden
                }
                return state
            }
        }
        return result
    }
}

struct WorkspacePreset: Codable, Equatable, Identifiable {
    var id: UUID
    var name: String
    var configuration: WorkspaceConfiguration
}

struct WorkspacePortableLayout: Codable, Equatable {
    var format: String = "KosaEdit.workspace"
    var version: Int = 1
    var name: String
    var configuration: WorkspaceConfiguration
}

enum WorkspaceImportError: LocalizedError {
    case invalidFormat, unsupportedVersion, tooLarge
    var errorDescription: String? {
        switch self {
        case .invalidFormat: return "This file is not a KosaEdit workspace layout."
        case .unsupportedVersion: return "This workspace layout needs a newer KosaEdit version."
        case .tooLarge: return "The workspace layout file is too large."
        }
    }
}

@MainActor
final class WorkspaceLayoutStore: ObservableObject {
    static let configurationKey = "workspace.configuration.v2"
    static let presetsKey = "workspace.presets.v2"
    @Published private(set) var configuration: WorkspaceConfiguration
    @Published private(set) var presets: [WorkspacePreset]
    @Published private(set) var draggedPanel: WorkspacePanel?
    /// Identity belongs to a single in-process mouse drag, never to saved data.
    private(set) var dragSessionID: UUID?
    private let defaults: UserDefaults
    private var geometryFlushers: [UUID: () -> Void] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.configurationKey), let saved = try? JSONDecoder().decode(WorkspaceConfiguration.self, from: data) {
            configuration = saved.sanitized()
        } else {
            configuration = Self.migrateLegacy(defaults: defaults)
        }
        if let data = defaults.data(forKey: Self.presetsKey), let saved = try? JSONDecoder().decode([WorkspacePreset].self, from: data) {
            var seen = Set<UUID>()
            presets = saved.compactMap {
                let name = Self.normalizedPresetName($0.name)
                guard seen.insert($0.id).inserted, !name.isEmpty else { return nil }
                var preset = $0
                preset.name = name
                preset.configuration = preset.configuration.sanitized()
                return preset
            }
        } else { presets = [] }
        // Loading is read-only. The first actual edit writes the migrated, versioned snapshot.
    }

    func registerGeometryFlusher(_ id: UUID, _ flusher: @escaping () -> Void) { geometryFlushers[id] = flusher }
    func unregisterGeometryFlusher(_ id: UUID) { geometryFlushers.removeValue(forKey: id) }
    /// A project save captures the last window movement even inside the debounce interval.
    func flushWindowGeometry() { for flusher in Array(geometryFlushers.values) { flusher() } }
    func panels(in location: WorkspaceLocation) -> [WorkspacePanelState] { configuration.panels.filter { $0.location == location } }
    var timelineFocused: Bool { defaults.bool(forKey: "workspace.timelineFocus") }
    func state(for panel: WorkspacePanel) -> WorkspacePanelState {
        configuration.panels.first { $0.panel == panel } ?? WorkspacePanelState(panel: panel)
    }
    func setLocation(_ panel: WorkspacePanel, to location: WorkspaceLocation) {
        edit { value in
            guard let index = value.panels.firstIndex(where: { $0.panel == panel }) else { return }
            value.windowGroups.indices.forEach { value.windowGroups[$0].panels.removeAll { $0 == panel } }
            value.panels[index].location = location
            if location != .hidden { value.panels[index].lastVisibleLocation = location }
        }
    }
    func setVisible(_ panel: WorkspacePanel, _ visible: Bool) {
        setLocation(panel, to: visible ? state(for: panel).lastVisibleLocation : .hidden)
        if visible { setCollapsed(panel, false) }
    }
    /// Atomic repositioning prevents an intermediate dock update from losing the intended insertion point.
    func place(_ panel: WorkspacePanel, in location: WorkspaceLocation, before: WorkspacePanel? = nil) {
        guard before != panel else { return }
        edit { value in
            guard let index = value.panels.firstIndex(where: { $0.panel == panel }) else { return }
            value.windowGroups.indices.forEach { value.windowGroups[$0].panels.removeAll { $0 == panel } }
            var moving = value.panels.remove(at: index)
            moving.location = location
            if location != .hidden { moving.lastVisibleLocation = location }
            let insertion = before.flatMap { target in value.panels.firstIndex { $0.panel == target && $0.location == location } }
                ?? value.panels.lastIndex(where: { $0.location == location }).map { $0 + 1 }
                ?? value.panels.count
            value.panels.insert(moving, at: insertion)
        }
    }
    func group(for panel: WorkspacePanel) -> WorkspaceWindowGroup? { configuration.windowGroups.first { $0.panels.contains(panel) } }
    func group(_ id: UUID) -> WorkspaceWindowGroup? { configuration.windowGroups.first { $0.id == id } }
    @discardableResult func createGroup(name: String, panels: [WorkspacePanel]) -> UUID? {
        let members = panels.filter { panel in configuration.panels.contains { $0.panel == panel } }
        guard !members.isEmpty else { return nil }
        let id = UUID()
        edit { value in
            for panel in members {
                for index in value.windowGroups.indices { value.windowGroups[index].panels.removeAll { $0 == panel } }
                if let index = value.panels.firstIndex(where: { $0.panel == panel }) {
                    value.panels[index].location = .floating; value.panels[index].lastVisibleLocation = .floating; value.panels[index].collapsed = false
                }
            }
            value.windowGroups.append(.init(id: id, name: name, panels: members, selectedPanel: members.first))
        }
        return id
    }
    func attach(_ panel: WorkspacePanel, to groupID: UUID, before: WorkspacePanel? = nil) {
        guard group(groupID) != nil, before != panel else { return }
        edit { value in
            for index in value.windowGroups.indices { value.windowGroups[index].panels.removeAll { $0 == panel } }
            guard let index = value.windowGroups.firstIndex(where: { $0.id == groupID }), let panelIndex = value.panels.firstIndex(where: { $0.panel == panel }) else { return }
            let insertion = before.flatMap { value.windowGroups[index].panels.firstIndex(of: $0) } ?? value.windowGroups[index].panels.count
            value.windowGroups[index].panels.insert(panel, at: insertion)
            value.windowGroups[index].selectedPanel = panel; value.windowGroups[index].hidden = false
            value.panels[panelIndex].location = .floating; value.panels[panelIndex].lastVisibleLocation = .floating; value.panels[panelIndex].collapsed = false
        }
    }
    func updateGroup(_ id: UUID, _ mutation: (inout WorkspaceWindowGroup) -> Void) {
        edit { value in guard let index = value.windowGroups.firstIndex(where: { $0.id == id }) else { return }; mutation(&value.windowGroups[index]) }
    }
    func moveInGroup(_ panel: WorkspacePanel, by offset: Int) {
        guard let group = group(for: panel), let index = group.panels.firstIndex(of: panel), offset != 0 else { return }
        updateGroup(group.id) { value in
            let moving = value.panels.remove(at: index); value.panels.insert(moving, at: max(0, min(value.panels.count, index + offset)))
        }
    }
    func dissolveGroup(_ id: UUID, dock: Bool) {
        edit { value in
            guard let group = value.windowGroups.first(where: { $0.id == id }) else { return }
            value.windowGroups.removeAll { $0.id == id }
            if dock { for index in value.panels.indices where group.panels.contains(value.panels[index].panel) {
                value.panels[index].location = value.panels[index].panel.defaultLocation; value.panels[index].lastVisibleLocation = value.panels[index].location
            } }
        }
    }
    func setWindowGeometry(_ panel: WorkspacePanel, _ geometry: WorkspaceWindowGeometry) {
        edit { value in
            guard let index = value.panels.firstIndex(where: { $0.panel == panel }) else { return }
            value.panels[index].windowGeometry = geometry.sanitized()
        }
    }
    @discardableResult func beginDragging(_ panel: WorkspacePanel) -> UUID? {
        guard !configuration.locked, state(for: panel).location != .hidden else { return nil }
        let sessionID = UUID(); dragSessionID = sessionID; draggedPanel = panel
        return sessionID
    }
    func endDragging(sessionID: UUID? = nil) {
        if let sessionID, dragSessionID != sessionID { return }
        dragSessionID = nil
        if draggedPanel != nil { draggedPanel = nil }
    }
    /// Apply a local drop synchronously, while AppKit still owns the session.
    /// The source's later end callback cannot clear a newer drag session.
    @discardableResult func completeDragging(sessionID: UUID, location: WorkspaceLocation,
                                              target: WorkspacePanel?, insertBefore: Bool, groupID: UUID? = nil) -> Bool {
        guard dragSessionID == sessionID, let panel = draggedPanel, !configuration.locked,
              state(for: panel).location != .hidden, target != panel,
              groupID == nil || group(groupID!) != nil else { return false }
        if let target {
            let targets = groupID.flatMap { group($0)?.panels } ?? panels(in: location).map(\.panel)
            guard targets.contains(target) else { return false }
        }
        var insertion = target
        if !insertBefore, let target {
            let ordered = (groupID.flatMap { group($0)?.panels } ?? panels(in: location).map(\.panel)).filter { $0 != panel }
            if let index = ordered.firstIndex(of: target) { insertion = index + 1 < ordered.count ? ordered[index + 1] : nil }
        }
        defer { endDragging(sessionID: sessionID) }
        if let groupID { attach(panel, to: groupID, before: insertion) }
        else { place(panel, in: location, before: insertion) }
        if location == .floating { setCollapsed(panel, false) }
        return true
    }
    func setCollapsed(_ panel: WorkspacePanel, _ collapsed: Bool) {
        edit { value in guard let index = value.panels.firstIndex(where: { $0.panel == panel }) else { return }; value.panels[index].collapsed = collapsed }
    }
    func setLength(_ panel: WorkspacePanel, _ length: Double) {
        edit { value in guard let index = value.panels.firstIndex(where: { $0.panel == panel }) else { return }; value.panels[index].length = length }
    }
    func setPanelLengths(_ lengths: [WorkspacePanel: Double]) {
        edit { value in
            for index in value.panels.indices {
                if let length = lengths[value.panels[index].panel] { value.panels[index].length = length }
            }
        }
    }
    func move(_ panel: WorkspacePanel, by offset: Int) {
        guard offset != 0 else { return }
        if group(for: panel) != nil { moveInGroup(panel, by: offset); return }
        edit { value in
            guard let index = value.panels.firstIndex(where: { $0.panel == panel }) else { return }
            let location = value.panels[index].location
            let siblings = value.panels.indices.filter { value.panels[$0].location == location }
            guard let current = siblings.firstIndex(of: index) else { return }
            let destination = max(0, min(siblings.count - 1, current + offset))
            guard current != destination else { return }
            var ordered = siblings.map { value.panels[$0] }
            let moving = ordered.remove(at: current)
            ordered.insert(moving, at: destination)
            for (index, state) in zip(siblings, ordered) { value.panels[index] = state }
        }
    }
    func setDockSize(_ location: WorkspaceLocation, _ size: Double) {
        setDockSizes([location: size])
    }
    func setDockSizes(_ sizes: [WorkspaceLocation: Double]) {
        edit { value in
            for (location, size) in sizes {
                switch location {
                case .left: value.leftWidth = size
                case .right: value.rightWidth = size
                case .top: value.topHeight = size
                case .bottom: value.bottomHeight = size
                case .hidden, .floating: break
                }
            }
        }
    }
    func setFitPanels(_ enabled: Bool) { edit { $0.fitPanels = enabled } }
    func setLocked(_ enabled: Bool) { if enabled { endDragging() }; edit { $0.locked = enabled } }
    func setShowLiveCues(_ enabled: Bool) { edit { $0.showLiveCues = enabled } }
    func setShowStatusBar(_ enabled: Bool) { edit { $0.showStatusBar = enabled } }
    func setDensity(_ density: WorkspaceDensity) { edit { $0.density = density } }
    func setCollapsedPanelWidth(_ width: Double) { edit { $0.collapsedPanelWidth = width } }
    func expandAll() { edit { value in for index in value.panels.indices { value.panels[index].collapsed = false } } }
    func applyBuiltin(_ preset: WorkspaceBuiltinPreset) { endDragging(); replace(preset.configuration); defaults.set(false, forKey: "workspace.timelineFocus") }
    func resetLayout() { endDragging(); replace(.standard); defaults.set(false, forKey: "workspace.timelineFocus") }
    func restoreProjectConfiguration(_ value: WorkspaceConfiguration) { endDragging(); replace(value) }
    @discardableResult func savePreset(name: String) -> Bool {
        let trimmed = Self.normalizedPresetName(name)
        guard !trimmed.isEmpty else { return false }
        var updated = presets
        if let index = updated.firstIndex(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            updated[index].name = trimmed; updated[index].configuration = configuration
        } else { updated.append(WorkspacePreset(id: UUID(), name: trimmed, configuration: configuration)) }
        guard updated != presets else { return true }
        presets = updated
        persistPresets()
        return true
    }
    func applyPreset(_ id: UUID) {
        guard let preset = presets.first(where: { $0.id == id }) else { return }
        endDragging(); replace(preset.configuration)
        defaults.set(false, forKey: "workspace.timelineFocus")
    }
    func deletePreset(_ id: UUID) {
        let updated = presets.filter { $0.id != id }
        guard updated != presets else { return }
        presets = updated; persistPresets()
    }
    func exportLayout(name: String) throws -> Data {
        var portable = configuration
        // Window positions are specific to this Mac's displays; export sizes only.
        for index in portable.panels.indices {
            if var geometry = portable.panels[index].windowGeometry {
                geometry.x = 0; geometry.y = 0; portable.panels[index].windowGeometry = geometry
            }
        }
        for index in portable.windowGroups.indices {
            if var geometry = portable.windowGroups[index].windowGeometry { geometry.x = 0; geometry.y = 0; portable.windowGroups[index].windowGeometry = geometry }
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(WorkspacePortableLayout(name: Self.normalizedPresetName(name), configuration: portable))
    }
    @discardableResult func importLayout(_ data: Data) throws -> String {
        guard data.count <= 1_048_576 else { throw WorkspaceImportError.tooLarge }
        guard let portable = try? JSONDecoder().decode(WorkspacePortableLayout.self, from: data), portable.format == "KosaEdit.workspace" else { throw WorkspaceImportError.invalidFormat }
        guard portable.version == 1 else { throw WorkspaceImportError.unsupportedVersion }
        var configuration = portable.configuration.sanitized()
        // An imported position must never hide a panel on a disconnected monitor.
        for index in configuration.panels.indices {
            if var geometry = configuration.panels[index].windowGeometry {
                geometry.x = 0; geometry.y = 0; configuration.panels[index].windowGeometry = geometry
            }
        }
        for index in configuration.windowGroups.indices {
            if var geometry = configuration.windowGroups[index].windowGeometry { geometry.x = 0; geometry.y = 0; configuration.windowGroups[index].windowGeometry = geometry }
        }
        endDragging(); replace(configuration)
        defaults.set(false, forKey: "workspace.timelineFocus")
        return Self.normalizedPresetName(portable.name)
    }
    private func edit(_ mutation: (inout WorkspaceConfiguration) -> Void) {
        var updated = configuration; mutation(&updated); replace(updated)
    }
    private func replace(_ value: WorkspaceConfiguration) {
        let safe = value.sanitized()
        guard safe != configuration else { return }
        configuration = safe
        if let data = try? JSONEncoder().encode(safe) { defaults.set(data, forKey: Self.configurationKey) }
    }
    private func persistPresets() {
        if let data = try? JSONEncoder().encode(presets) { defaults.set(data, forKey: Self.presetsKey) }
    }
    static func normalizedPresetName(_ name: String) -> String {
        String(name.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ").prefix(80))
    }
    private static func migrateLegacy(defaults: UserDefaults) -> WorkspaceConfiguration {
        var value = WorkspaceConfiguration.standard
        for index in value.panels.indices {
            let panel = value.panels[index].panel
            if let saved = defaults.string(forKey: "workspace.panel.\(panel.legacyName)"), let location = WorkspaceLocation(rawValue: saved) { value.panels[index].location = location }
            value.panels[index].collapsed = defaults.bool(forKey: "workspace.collapsed.\(panel.legacyName)")
        }
        if defaults.object(forKey: "workspace.leftWidth") != nil { value.leftWidth = defaults.double(forKey: "workspace.leftWidth") }
        if defaults.object(forKey: "workspace.rightWidth") != nil { value.rightWidth = defaults.double(forKey: "workspace.rightWidth") }
        if defaults.object(forKey: "workspace.topHeight") != nil { value.topHeight = defaults.double(forKey: "workspace.topHeight") }
        if defaults.object(forKey: "workspace.bottomHeight") != nil { value.bottomHeight = defaults.double(forKey: "workspace.bottomHeight") }
        return value.sanitized()
    }
}

struct WorkspaceAxisSizes: Equatable {
    var first: Double
    var second: Double
    var center: Double
}

struct WorkspacePanelSizes: Equatable {
    var lengths: [Double]
    var contentLength: Double
    var overflow: Bool
}

enum WorkspaceSizing {
    static func finiteDimension(_ value: Double, fallback: Double, minimum: Double, maximum: Double) -> Double {
        min(maximum, max(minimum, value.isFinite ? value : fallback))
    }
    static func fitSideWidths(left: Double, right: Double, availableWidth: Double, leftVisible: Bool, rightVisible: Bool,
                              centralMinimum: Double = 360, splitter: Double = 7) -> WorkspaceAxisSizes {
        fitAxis(first: left, second: right, available: availableWidth, firstVisible: leftVisible, secondVisible: rightVisible,
                centralMinimum: centralMinimum, dockMinimum: 160, splitter: splitter)
    }
    static func fitVerticalHeights(top: Double, bottom: Double, availableHeight: Double, topVisible: Bool, bottomVisible: Bool,
                                  centralMinimum: Double = 400, splitter: Double = 7) -> WorkspaceAxisSizes {
        fitAxis(first: top, second: bottom, available: availableHeight, firstVisible: topVisible, secondVisible: bottomVisible,
                centralMinimum: centralMinimum, dockMinimum: 70, splitter: splitter)
    }
    /// Transfers room from the opposite dock only after the timeline reaches its minimum.
    /// Every preview uses the original displayed sizes, so reversing the drag restores that layout.
    static func resizingAxis(start: WorkspaceAxisSizes, firstSelected: Bool, delta: Double, availableLength: Double,
                             firstVisible: Bool, secondVisible: Bool, centralMinimum: Double, dockMinimum: Double,
                             splitter: Double = 7) -> WorkspaceAxisSizes {
        let available = max(0, availableLength.isFinite ? availableLength : 0)
        let count = (firstVisible ? 1 : 0) + (secondVisible ? 1 : 0)
        guard count > 0 else { return WorkspaceAxisSizes(first: 0, second: 0, center: available) }
        let dockFloor = max(0, dockMinimum.isFinite ? dockMinimum : 0)
        let centerMinimum = max(0, centralMinimum.isFinite ? centralMinimum : 0)
        let separator = max(0, splitter.isFinite ? splitter : 7)
        let usable = max(0, available - min(available, Double(count) * separator))
        let minimumTotal = centerMinimum + dockFloor * Double(count)
        let scale = minimumTotal > 0 ? min(1, usable / minimumTotal) : 1
        let centerFloor = centerMinimum * scale
        let firstFloor = firstVisible ? dockFloor * scale : 0
        let secondFloor = secondVisible ? dockFloor * scale : 0
        let budget = max(0, usable - centerFloor)
        let initial = fitAxis(first: start.first, second: start.second, available: available,
                              firstVisible: firstVisible, secondVisible: secondVisible,
                              centralMinimum: centerMinimum, dockMinimum: dockFloor, splitter: separator)
        var first = initial.first, second = initial.second
        let delta = delta.isFinite ? delta : 0
        if firstSelected, firstVisible {
            first = min(max(firstFloor, initial.first + delta), max(firstFloor, budget - secondFloor))
            second = max(secondFloor, min(initial.second, budget - first))
        } else if !firstSelected, secondVisible {
            second = min(max(secondFloor, initial.second + delta), max(secondFloor, budget - firstFloor))
            first = max(firstFloor, min(initial.first, budget - second))
        }
        return WorkspaceAxisSizes(first: first, second: second, center: max(0, usable - first - second))
    }
    private static func fitAxis(first: Double, second: Double, available: Double, firstVisible: Bool, secondVisible: Bool,
                                centralMinimum: Double, dockMinimum: Double, splitter: Double) -> WorkspaceAxisSizes {
        let available = max(0, available.isFinite ? available : 0)
        let count = (firstVisible ? 1 : 0) + (secondVisible ? 1 : 0)
        guard count > 0 else { return WorkspaceAxisSizes(first: 0, second: 0, center: available) }
        let separator = max(0, splitter.isFinite ? splitter : 7)
        // Even an exceptionally small window remains finite and never lays docks beyond its bounds.
        let separators = min(available, Double(count) * separator)
        let usable = max(0, available - separators)
        let requestedCenter = max(0, centralMinimum.isFinite ? centralMinimum : 0)
        let minimumTotal = requestedCenter + dockMinimum * Double(count)
        let scale = minimumTotal > 0 ? min(1, usable / minimumTotal) : 1
        let centerFloor = requestedCenter * scale
        let dockBudget = max(0, usable - centerFloor)
        let floor = dockMinimum * scale
        var a = firstVisible ? finiteDimension(first, fallback: dockMinimum, minimum: floor, maximum: max(floor, dockBudget)) : 0
        var b = secondVisible ? finiteDimension(second, fallback: dockMinimum, minimum: floor, maximum: max(floor, dockBudget)) : 0
        if a + b > dockBudget {
            let remainder = max(0, dockBudget - floor * Double(count))
            let flexible = max(0, a - (firstVisible ? floor : 0)) + max(0, b - (secondVisible ? floor : 0))
            if flexible > 0 {
                a = firstVisible ? floor + remainder * max(0, a - floor) / flexible : 0
                b = secondVisible ? floor + remainder * max(0, b - floor) / flexible : 0
            } else { a = firstVisible ? floor : 0; b = secondVisible ? floor : 0 }
        }
        return WorkspaceAxisSizes(first: a, second: b, center: max(0, usable - a - b))
    }
    static func distribute(_ panels: [WorkspacePanelState], availableLength: Double, autoFit: Bool,
                           expandedMinimum: Double = 90, collapsedLength: Double = 30, splitter: Double = 7) -> WorkspacePanelSizes {
        guard !panels.isEmpty else { return WorkspacePanelSizes(lengths: [], contentLength: 0, overflow: false) }
        let available = max(0, availableLength.isFinite ? availableLength : 0)
        let expandedMin = max(1, expandedMinimum.isFinite ? expandedMinimum : 90)
        let collapsed = max(1, collapsedLength.isFinite ? collapsedLength : 30)
        let gaps = max(0, splitter.isFinite ? splitter : 7) * Double(max(0, panels.count - 1))
        let minimums = panels.map { $0.collapsed ? collapsed : expandedMin }
        var lengths = panels.enumerated().map { index, state in
            state.collapsed ? collapsed : finiteDimension(state.length, fallback: state.panel.defaultLength, minimum: minimums[index], maximum: 4_000)
        }
        let minimumTotal = minimums.reduce(0, +)
        let budget = max(0, available - gaps)
        if autoFit && panels.contains(where: { !$0.collapsed }) {
            if budget < minimumTotal { lengths = minimums }
            else {
                let extras = lengths.enumerated().map { index, length in panels[index].collapsed ? 0 : max(0, length - minimums[index]) }
                let totalExtra = extras.reduce(0, +)
                let extraBudget = budget - minimumTotal
                let expandedCount = Double(panels.filter { !$0.collapsed }.count)
                lengths = minimums.enumerated().map { index, value in
                    guard !panels[index].collapsed else { return collapsed }
                    return value + (totalExtra > 0 ? extraBudget * extras[index] / totalExtra : extraBudget / expandedCount)
                }
            }
        }
        let content = lengths.reduce(0, +) + gaps
        return WorkspacePanelSizes(lengths: lengths, contentLength: content, overflow: content > available + 0.5)
    }
}
