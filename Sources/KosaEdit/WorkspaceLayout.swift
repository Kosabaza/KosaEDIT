import SwiftUI
import AppKit
import UniformTypeIdentifiers
import KosaCore

/// Layout state has its own observation boundary; show-clock samples never
/// recompute the docks. Native timeline hosting stays independent of the shell.
struct WorkspaceView<Content: View>: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject var workspace: WorkspaceLayoutStore
    @AppStorage("workspace.timelineFocus") private var timelineFocus = false
    @GestureState private var leftDrag = 0.0
    @GestureState private var rightDrag = 0.0
    @GestureState private var topDrag = 0.0
    @GestureState private var bottomDrag = 0.0
    @State private var resizingDock: WorkspaceLocation?
    @State private var dockStart = WorkspaceAxisSizes(first: 0, second: 0, center: 0)
    let content: Content
    init(workspace: WorkspaceLayoutStore, @ViewBuilder content: () -> Content) {
        self.workspace = workspace; self.content = content()
    }
    private func visible(_ location: WorkspaceLocation) -> Bool { !timelineFocus && !workspace.panels(in: location).isEmpty }
    private func collapsedRow(_ location: WorkspaceLocation) -> Bool {
        let panels = workspace.panels(in: location)
        return visible(location) && panels.allSatisfy(\.collapsed)
    }
    private func collapsedHeight(_ location: WorkspaceLocation, width: Double) -> Double {
        let sizing = WorkspaceSizing.distribute(workspace.panels(in: location), availableLength: width,
            autoFit: true, expandedMinimum: 180, collapsedLength: workspace.configuration.collapsedPanelWidth)
        return workspace.configuration.density.headerHeight + (sizing.overflow ? 14 : 0)
    }
    private func dockSizes(horizontal: Bool, available: Double, crossAvailable: Double = 0, start: WorkspaceAxisSizes? = nil, delta: Double = 0, firstSelected: Bool = true) -> WorkspaceAxisSizes {
        let config = workspace.configuration
        let first: WorkspaceLocation = horizontal ? .top : .left
        let second: WorkspaceLocation = horizontal ? .bottom : .right
        let firstCollapsed = horizontal && collapsedRow(first)
        let secondCollapsed = horizontal && collapsedRow(second)
        let firstCollapsedHeight = firstCollapsed ? collapsedHeight(first, width: crossAvailable) : 0
        let secondCollapsedHeight = secondCollapsed ? collapsedHeight(second, width: crossAvailable) : 0
        let reserved = (firstCollapsed ? firstCollapsedHeight + 7 : 0) + (secondCollapsed ? secondCollapsedHeight + 7 : 0)
        let firstVisible = visible(first) && !firstCollapsed
        let secondVisible = visible(second) && !secondCollapsed
        var sizes: WorkspaceAxisSizes
        if let start {
            let selectedStart = firstSelected ? start.first : start.second
            let boundedDelta = min(delta, (horizontal ? 1200 : 1600) - selectedStart)
            sizes = WorkspaceSizing.resizingAxis(start: start, firstSelected: firstSelected, delta: boundedDelta,
                availableLength: max(0, available - reserved), firstVisible: firstVisible, secondVisible: secondVisible,
                centralMinimum: horizontal ? 400 : 360, dockMinimum: horizontal ? 70 : 160)
        } else if horizontal {
            sizes = WorkspaceSizing.fitVerticalHeights(top: config.topHeight, bottom: config.bottomHeight,
                availableHeight: max(0, available - reserved), topVisible: firstVisible, bottomVisible: secondVisible)
        } else {
            sizes = WorkspaceSizing.fitSideWidths(left: config.leftWidth, right: config.rightWidth,
                availableWidth: available, leftVisible: firstVisible, rightVisible: secondVisible)
        }
        if firstCollapsed { sizes.first = firstCollapsedHeight }
        if secondCollapsed { sizes.second = secondCollapsedHeight }
        return sizes
    }
    var body: some View {
        GeometryReader { geometry in
            let sizingSides = resizingDock == .left || resizingDock == .right
            let sizingRows = resizingDock == .top || resizingDock == .bottom
            let widths = dockSizes(horizontal: false, available: geometry.size.width, start: sizingSides ? dockStart : nil,
                delta: resizingDock == .right ? rightDrag : leftDrag, firstSelected: resizingDock != .right)
            let heights = dockSizes(horizontal: true, available: geometry.size.height, crossAvailable: geometry.size.width, start: sizingRows ? dockStart : nil,
                delta: resizingDock == .bottom ? bottomDrag : topDrag, firstSelected: resizingDock != .bottom)
            VStack(spacing: 0) {
                if visible(.top) {
                    dock(.top).frame(height: heights.first)
                    dockDivider(.top, axis: heights, available: geometry.size.height, crossAvailable: geometry.size.width)
                }
                HStack(spacing: 0) {
                    if visible(.left) {
                        dock(.left).frame(width: widths.first)
                        dockDivider(.left, axis: widths, available: geometry.size.width)
                    }
                    content.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    if visible(.right) {
                        dockDivider(.right, axis: widths, available: geometry.size.width)
                        dock(.right).frame(width: widths.second)
                    }
                }.frame(minHeight: 0, maxHeight: .infinity)
                if visible(.bottom) {
                    dockDivider(.bottom, axis: heights, available: geometry.size.height, crossAvailable: geometry.size.width)
                    dock(.bottom).frame(height: heights.second)
                }
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .overlay {
            if workspace.draggedPanel != nil, !workspace.configuration.locked, !timelineFocus {
                WorkspaceEdgeDropTargets(workspace: workspace).environmentObject(store)
            }
        }
        .sheet(isPresented: $store.showWorkspaceSettings) { WorkspaceSettingsView(workspace: workspace).environmentObject(store) }
    }
    private func dock(_ location: WorkspaceLocation) -> some View {
        WorkspaceDockView(workspace: workspace, location: location) { panel in
            WorkspacePanelContentView(panel: panel).environmentObject(store)
        }.environmentObject(store)
    }
    private func dockDivider(_ location: WorkspaceLocation, axis: WorkspaceAxisSizes, available: Double, crossAvailable: Double = 0) -> some View {
        let horizontal = location == .top || location == .bottom
        let locked = workspace.configuration.locked || (horizontal && collapsedRow(location))
        return WorkspaceResizeHandle(horizontal: horizontal, locked: locked, title: store.tr("Resize dock"))
            .gesture(DragGesture(minimumDistance: 1)
                .updating(location == .left ? $leftDrag : location == .right ? $rightDrag : location == .top ? $topDrag : $bottomDrag) { value, state, _ in
                    guard !locked else { return }
                    let translation = horizontal ? value.translation.height : value.translation.width
                    state = (location == .right || location == .bottom) ? -translation : translation
                }.onChanged { value in
                    guard !locked, resizingDock == nil else { return }
                    resizingDock = location; dockStart = axis
                }.onEnded { value in
                    defer { resizingDock = nil }
                    guard !locked, resizingDock == location else { return }
                    let delta = horizontal ? value.translation.height : value.translation.width
                    let first: WorkspaceLocation = horizontal ? .top : .left
                    let second: WorkspaceLocation = horizontal ? .bottom : .right
                    let result = dockSizes(horizontal: horizontal, available: available, crossAvailable: crossAvailable, start: dockStart,
                        delta: (location == .right || location == .bottom) ? -delta : delta, firstSelected: location == first)
                    var sizes: [WorkspaceLocation: Double] = [:]
                    if visible(first), !(horizontal && collapsedRow(first)) { sizes[first] = result.first }
                    if visible(second), !(horizontal && collapsedRow(second)) { sizes[second] = result.second }
                    workspace.setDockSizes(sizes)
                })
    }
}

struct WorkspacePanelContentView: View {
    let panel: WorkspacePanel
    var body: some View {
        Group {
            switch panel {
            case .setlist: SetlistPanelView()
            case .cameras: SourcesPanelView()
            case .inspector: InspectorView()
            case .mixer: SwitcherStatusPanelView()
            case .ltc: LTCStatusPanelView()
            case .network: NetworkStatusPanelView()
            case .capture: CaptureStatusPanelView()
            case .eventLog: EventLogPanelView()
            case .referenceMedia: ReferenceMediaPanelView()
            }
        }.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
    }
}

private struct WorkspaceDockView<PanelContent: View>: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject var workspace: WorkspaceLayoutStore
    let location: WorkspaceLocation
    let content: (WorkspacePanel) -> PanelContent
    @State private var resizing: WorkspacePanel?
    @State private var resizeStart: [Double] = []
    @State private var resizeDelta = 0.0
    private var horizontal: Bool { location == .top || location == .bottom }
    private var panels: [WorkspacePanelState] { workspace.panels(in: location) }
    var body: some View {
        GeometryReader { geometry in
            let ordered = panels
            let sizes = WorkspaceSizing.distribute(ordered, availableLength: horizontal ? geometry.size.width : geometry.size.height,
                autoFit: workspace.configuration.fitPanels, expandedMinimum: horizontal ? 180 : 90, collapsedLength: horizontal ? workspace.configuration.collapsedPanelWidth : workspace.configuration.density.headerHeight)
            let lengths = preview(ordered, sizes.lengths)
            ScrollView(horizontal ? .horizontal : .vertical) {
                let cross = max(0, (horizontal ? geometry.size.height : geometry.size.width) - (sizes.overflow ? 14 : 0))
                Group {
                    if horizontal {
                        HStack(spacing: 0) { cells(ordered, lengths: lengths, cross: cross) }
                    } else {
                        VStack(spacing: 0) { cells(ordered, lengths: lengths, cross: cross) }
                    }
                }
            }.scrollIndicators(sizes.overflow ? .visible : .hidden)
        }.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity).background(Theme.panel)
            .onDrop(of: [WorkspacePanelDrag.type], delegate: WorkspaceDockDrop(workspace: workspace, location: location, before: nil))
    }
    @ViewBuilder private func cells(_ ordered: [WorkspacePanelState], lengths: [Double], cross: Double) -> some View {
        ForEach(Array(ordered.enumerated()), id: \.element.id) { index, state in
            WorkspacePanelContainer(workspace: workspace, state: state) { content(state.panel) }
                .frame(width: horizontal ? lengths[index] : cross, height: horizontal ? cross : lengths[index])
            if index < ordered.count - 1 {
                WorkspaceResizeHandle(horizontal: !horizontal, locked: workspace.configuration.locked || state.collapsed || ordered[index+1].collapsed, title: store.tr("Resize panel"))
                    .gesture(DragGesture(minimumDistance: 1).onChanged { value in
                        guard !workspace.configuration.locked, !state.collapsed, !ordered[index+1].collapsed else { return }
                        if resizing != state.panel { resizing = state.panel; resizeStart = lengths; resizeDelta = 0 }
                        resizeDelta = horizontal ? value.translation.width : value.translation.height
                    }.onEnded { value in
                        guard resizing == state.panel else { return }
                        let finalDelta = horizontal ? value.translation.width : value.translation.height
                        let result = preview(ordered, resizeStart, delta: finalDelta)
                        if !workspace.configuration.locked {
                            workspace.setPanelLengths(Dictionary(uniqueKeysWithValues: ordered.indices.filter { !ordered[$0].collapsed }.map { (ordered[$0].panel, result[$0]) }))
                        }
                        resizing = nil; resizeDelta = 0; resizeStart = []
                    })
            }
        }
    }
    private func preview(_ states: [WorkspacePanelState], _ original: [Double], delta: Double? = nil) -> [Double] {
        guard let resizing, resizeStart.count == states.count, let index = states.firstIndex(where: { $0.panel == resizing }), index+1 < states.count else { return original }
        var result = resizeStart
        let minimum = horizontal ? 180.0 : 90.0
        let fittedDelta = max(minimum - result[index], min(result[index+1] - minimum, delta ?? resizeDelta))
        result[index] += fittedDelta; result[index+1] -= fittedDelta; return result
    }
}

struct WorkspacePanelContainer<Content: View>: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject var workspace: WorkspaceLayoutStore
    let state: WorkspacePanelState
    let content: Content
    @State private var dropBefore: Bool?
    private var horizontalDrop: Bool {
        state.location == .top || state.location == .bottom || workspace.group(for: state.panel)?.layout == .horizontal
    }
    init(workspace: WorkspaceLayoutStore, state: WorkspacePanelState, @ViewBuilder content: () -> Content) {
        self.workspace = workspace; self.state = state; self.content = content()
    }
    var body: some View {
        GeometryReader { geometry in
          VStack(spacing: 0) {
            HStack(spacing: 6) {
                WorkspacePanelDragHandle(workspace: workspace, panel: state.panel, title: store.tr(state.panel.rawValue))
                    .frame(minWidth: 28, maxWidth: .infinity, maxHeight: .infinity).help(store.tr("Drag to move panel"))
                Button { store.openSettings(for: state.panel) } label: { Image(systemName: "gearshape") }
                    .buttonStyle(.plain).help(store.tr("Settings") + " · " + store.tr(state.panel.rawValue))
                    .accessibilityLabel(store.tr("Settings") + " · " + store.tr(state.panel.rawValue))
                Menu { options } label: { Image(systemName: "ellipsis") }.menuStyle(.borderlessButton).fixedSize()
                    .help(store.tr("Panel options")).accessibilityLabel(store.tr("Panel options") + " · " + store.tr(state.panel.rawValue))
                WorkspacePanelCollapseButton(collapsed: state.collapsed,
                    label: store.tr(state.collapsed ? "Expand panel" : "Minimize panel") + " · " + store.tr(state.panel.rawValue),
                    identifier: "workspace-minimize-" + state.panel.legacyName) {
                        workspace.setCollapsed(state.panel, !workspace.state(for: state.panel).collapsed)
                    }.frame(width: 30, height: 28)
            }.padding(.horizontal, 8).frame(height: workspace.configuration.density.headerHeight).background(Theme.panel)
            if !state.collapsed {
                Divider().overlay(Theme.border)
                content.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity).clipped()
            }
          }.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top).background(Theme.panel)
            .overlay(alignment: horizontalDrop ? (dropBefore == false ? .trailing : .leading) : (dropBefore == false ? .bottom : .top)) {
                if dropBefore != nil {
                    Rectangle().fill(Theme.accent).frame(width: horizontalDrop ? 4 : nil, height: horizontalDrop ? nil : 4).allowsHitTesting(false)
                }
            }
            .onDrop(of: [WorkspacePanelDrag.type], delegate: WorkspaceDockDrop(workspace: workspace, location: state.location, before: state.panel,
                horizontal: horizontalDrop,
                length: horizontalDrop ? geometry.size.width : geometry.size.height,
                target: $dropBefore, groupID: workspace.group(for: state.panel)?.id))
        }
    }
    @ViewBuilder private var options: some View {
        Button(store.tr(state.collapsed ? "Expand panel" : "Minimize panel")) { workspace.setCollapsed(state.panel, !state.collapsed) }
        if state.location == .floating {
            Button(store.tr("Dock panel")) { workspace.setLocation(state.panel, to: state.panel.defaultLocation) }
        } else {
            Button(store.tr("Float panel")) { workspace.setLocation(state.panel, to: .floating); workspace.setCollapsed(state.panel, false) }
        }
        if workspace.group(for: state.panel) != nil {
            Button(store.tr("Separate panel from group")) { workspace.setLocation(state.panel, to: .floating) }
            Button(store.tr("Move earlier in group")) { workspace.moveInGroup(state.panel, by: -1) }
            Button(store.tr("Move later in group")) { workspace.moveInGroup(state.panel, by: 1) }
        }
        Menu(store.tr("Join window group")) {
            Button(store.tr("New window group…")) { workspace.createGroup(name: store.tr(state.panel.rawValue), panels: [state.panel]) }
            ForEach(workspace.configuration.windowGroups) { group in
                Button(group.name) { workspace.attach(state.panel, to: group.id) }.disabled(group.panels.contains(state.panel))
            }
        }
        Menu(store.tr("Move to")) { ForEach(WorkspaceLocation.allCases) { location in
            Button(store.tr(location.titleKey)) { workspace.setLocation(state.panel, to: location) }
        } }
        Button(store.tr("Move earlier")) { workspace.move(state.panel, by: -1) }
        Button(store.tr("Move later")) { workspace.move(state.panel, by: 1) }
        Divider()
        Button(store.tr("Grow panel")) { workspace.setLength(state.panel, state.length + 60) }
        Button(store.tr("Shrink panel")) { workspace.setLength(state.panel, state.length - 60) }
        Button(store.tr("Hidden")) { workspace.setLocation(state.panel, to: .hidden) }
    }
}

private struct WorkspaceResizeHandle: View {
    var horizontal: Bool
    var locked: Bool
    var title: String
    var body: some View {
        ZStack {
            Theme.border
            RoundedRectangle(cornerRadius: 2).fill(Theme.muted.opacity(locked ? 0.2 : 0.7))
                .frame(width: horizontal ? 38 : 2, height: horizontal ? 2 : 38)
        }.frame(width: horizontal ? nil : 7, height: horizontal ? 7 : nil)
            .contentShape(Rectangle()).help(title).accessibilityLabel(title)
            .onHover { inside in (inside && !locked ? (horizontal ? NSCursor.resizeUpDown : NSCursor.resizeLeftRight) : NSCursor.arrow).set() }
    }
}

enum WorkspacePanelDrag {
    static let type = UTType(exportedAs: "pl.kosa.KosaEdit.workspace-panel")
    static func provider(_ panel: WorkspacePanel, allowed: Bool) -> NSItemProvider {
        let provider = NSItemProvider()
        if allowed { provider.registerDataRepresentation(forTypeIdentifier: type.identifier, visibility: .ownProcess) { complete in
            complete(Data(panel.rawValue.utf8), nil); return nil
        } }
        return provider
    }
}
struct WorkspaceDockDrop: DropDelegate {
    let workspace: WorkspaceLayoutStore
    let location: WorkspaceLocation
    let before: WorkspacePanel?
    var horizontal = false
    var length: Double = 0
    var target: Binding<Bool?> = .constant(nil)
    var groupID: UUID? = nil
    func validateDrop(info: DropInfo) -> Bool {
        !workspace.configuration.locked && workspace.draggedPanel != nil && workspace.draggedPanel != before &&
            workspace.dragSessionID != nil && info.hasItemsConforming(to: [WorkspacePanelDrag.type])
    }
    func dropEntered(info: DropInfo) { if validateDrop(info: info) { updateTarget(info) } else { target.wrappedValue = nil } }
    func dropExited(info: DropInfo) { target.wrappedValue = nil }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard validateDrop(info: info) else { target.wrappedValue = nil; return DropProposal(operation: .forbidden) }
        updateTarget(info); return DropProposal(operation: .move)
    }
    private func updateTarget(_ info: DropInfo) {
        target.wrappedValue = before == nil || (horizontal ? info.location.x : info.location.y) < length / 2
    }
    func performDrop(info: DropInfo) -> Bool {
        defer { target.wrappedValue = nil }
        guard validateDrop(info: info), let sessionID = workspace.dragSessionID else { return false }
        // Every source is an in-process native handle. Loading its own payload
        // asynchronously let AppKit end the drag and remove/recreate targets
        // before the insertion was committed.
        return workspace.completeDragging(sessionID: sessionID, location: location, target: before,
            insertBefore: before == nil || (horizontal ? info.location.x : info.location.y) < length / 2,
            groupID: groupID)
    }
}

private struct WorkspaceEdgeDropTargets: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject var workspace: WorkspaceLayoutStore
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // An occupied dock already owns panel-sized insertion targets.
                // A broad edge overlay would cover its headers and turn every
                // intended reorder into an append at the end of that dock.
                if workspace.panels(in: .top).isEmpty {
                    target(.top).frame(width: max(0, geometry.size.width - 200), height: 38).position(x: geometry.size.width / 2, y: 25)
                }
                if workspace.panels(in: .bottom).isEmpty {
                    target(.bottom).frame(width: max(0, geometry.size.width - 200), height: 38).position(x: geometry.size.width / 2, y: geometry.size.height - 25)
                }
                if workspace.panels(in: .left).isEmpty {
                    target(.left).frame(width: 68, height: max(0, geometry.size.height - 120)).position(x: 40, y: geometry.size.height / 2)
                }
                if workspace.panels(in: .right).isEmpty {
                    target(.right).frame(width: 68, height: max(0, geometry.size.height - 120)).position(x: geometry.size.width - 40, y: geometry.size.height / 2)
                }
                target(.floating).frame(width: 150, height: 38).position(x: geometry.size.width / 2, y: 76)
            }
        }
    }
    private func target(_ location: WorkspaceLocation) -> some View {
        WorkspaceDropTarget(workspace: workspace, location: location, title: store.tr(location == .floating ? "Float panel" : location.titleKey))
    }
}

private struct WorkspaceDropTarget: View {
    @ObservedObject var workspace: WorkspaceLayoutStore
    let location: WorkspaceLocation
    let title: String
    @State private var targeted: Bool?
    var body: some View {
        Text(title).font(.system(size: 12, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.accent.opacity(targeted == true ? 0.5 : 0.22), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.accent, style: StrokeStyle(lineWidth: 1, dash: [4])))
            .onDrop(of: [WorkspacePanelDrag.type], delegate: WorkspaceDockDrop(workspace: workspace, location: location, before: nil, target: $targeted))
    }
}

struct WorkspaceMenuItems: View {
    @ObservedObject var workspace: WorkspaceLayoutStore
    let store: AppStore
    var body: some View {
        Button(store.tr("Customize workspace…")) { store.showWorkspaceSettings = true }
        Menu(store.tr("Show panels")) {
            ForEach(WorkspacePanel.allCases) { panel in
                let state = workspace.state(for: panel)
                Toggle(store.tr(panel.rawValue), isOn: Binding(get: { state.location != .hidden }, set: { visible in
                    workspace.setVisible(panel, visible)
                }))
            }
        }
        if !workspace.configuration.windowGroups.isEmpty {
            Menu(store.tr("Window groups")) {
                ForEach(workspace.configuration.windowGroups) { group in
                    Toggle(group.name, isOn: Binding(get: { !group.hidden }, set: { visible in workspace.updateGroup(group.id) { $0.hidden = !visible } }))
                }
            }
        }
        Menu(store.tr("Workspace layouts")) {
            ForEach(WorkspaceBuiltinPreset.allCases) { preset in Button(store.tr(preset.titleKey)) { workspace.applyBuiltin(preset) } }
            if !workspace.presets.isEmpty {
                Divider()
                ForEach(workspace.presets) { preset in Button(preset.name) { workspace.applyPreset(preset.id) } }
            }
        }
        Toggle(store.tr("Lock workspace"), isOn: Binding(get: { workspace.configuration.locked }, set: { workspace.setLocked($0) }))
        Button(store.tr("Expand all panels")) { workspace.expandAll() }
        Button(store.tr("Reset layout")) { workspace.resetLayout() }
    }
}

struct SetlistPanelView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        SetlistPanelContent(store: store, projectRevision: store.projectRevision, documentSessionID: store.documentSessionID,
            sceneID: store.sceneID, canEdit: store.canEdit, recording: store.recording,
            language: store.language, translationRevision: store.translationRevision)
            .equatable()
    }
}

/// Song labels, edit menus and drag targets depend on document/selection state,
/// not the Program/Preview/AUX tally. Keep their tree stable during live cuts.
private struct SetlistPanelContent: View, Equatable {
    let store: AppStore
    let projectRevision: UInt64
    let documentSessionID: UUID
    let sceneID: UUID?
    let canEdit: Bool
    let recording: Bool
    let language: String
    let translationRevision: UInt64

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.store === rhs.store && lhs.projectRevision == rhs.projectRevision && lhs.documentSessionID == rhs.documentSessionID && lhs.sceneID == rhs.sceneID &&
            lhs.canEdit == rhs.canEdit && lhs.recording == rhs.recording && lhs.language == rhs.language &&
            lhs.translationRevision == rhs.translationRevision
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(store.tr("scene").uppercased()).font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.muted)
                    Spacer(minLength: 0)
                    Button { store.showSetlistEditor = true } label: { Image(systemName: "list.bullet.rectangle") }.help(store.tr("Setlist manager…"))
                    Button { store.openWAVSongImport() } label: { Image(systemName: "waveform.badge.plus") }.help(store.tr("Import songs from LTC WAV…")).disabled(!store.canEdit || store.recording)
                    Button { _ = store.addSetlistSong() } label: { Image(systemName: "plus") }.disabled(!store.canEdit)
                }.padding(8)
                ForEach(Array(store.project.scenes.enumerated()), id: \.element.id) { index, scene in
                    Button { store.selectScene(scene.id) } label: {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "line.3.horizontal").font(.system(size: 9)).foregroundStyle(Theme.muted)
                            if let color = scene.colorLabel { Circle().fill(Color(hex: color.colorHex)).frame(width: 10, height: 10).padding(.top, 3) }
                            Text(String(format: "%02d", index + 1)).font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.muted)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(scene.name).font(.system(size: 12, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                                Text(store.tc(scene.startFrame)).font(.system(size: 10, design: .monospaced)).foregroundStyle(Theme.muted)
                            }
                            Spacer(minLength: 0)
                        }.padding(8).frame(maxWidth: .infinity, alignment: .leading).background(store.sceneID == scene.id ? Theme.accent.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 5))
                    }.buttonStyle(.plain)
                        .modifier(SetlistSongNavigationGesture(store: store, sceneID: scene.id))
                        .onDrag { SetlistSongDrag.provider(projectID: store.project.id, sceneID: scene.id, documentSessionID: store.documentSessionID) }
                        .onDrop(of: [SetlistSongDrag.type], delegate: SetlistSongDrop(store: store, before: scene.id))
                        .contextMenu {
                            Button(store.tr("Edit song…")) { store.setlistEditingSceneID = scene.id; store.showSetlistEditor = true }
                            Button(store.tr("Duplicate song")) { _ = store.duplicateSetlistSong(scene.id) }.disabled(!store.canEdit)
                        }
                }
                Text(store.tr("Drop a song here to move it to the end")).font(.system(size: 9)).foregroundStyle(Theme.muted).multilineTextAlignment(.center).padding(8).frame(maxWidth: .infinity).contentShape(Rectangle())
                    .onDrop(of: [SetlistSongDrag.type], delegate: SetlistSongDrop(store: store, before: nil))
            }.padding(6).frame(maxWidth: .infinity, alignment: .leading)
        }.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity).background(Theme.panel)
    }
}

struct SourcesPanelView: View {
    @EnvironmentObject var store: AppStore
    var showsRecordingTitles = false
    @State private var showDefaultShotNames = false
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(store.tr("sources").uppercased()); Spacer()
                if !showsRecordingTitles {
                    Button { showDefaultShotNames.toggle() } label: { Image(systemName: "text.badge.plus") }
                        .help(store.tr("Default shot names"))
                        .accessibilityLabel(store.tr("Default shot names"))
                        .accessibilityIdentifier("camera-default-shot-names-toggle")
                }
                Button { store.addSource() } label: { Image(systemName: "plus") }.disabled(!store.canEdit)
            }.font(.system(size: 10, weight: .bold)).padding(12)
            if showsRecordingTitles || showDefaultShotNames {
                Text(store.tr("New recorded shots use these names on Program, Preview and AUX. Existing shots keep their titles."))
                    .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12).padding(.bottom, 8)
            }
            ScrollView { LazyVStack(spacing: 4) { ForEach(store.project.sources) { source in
                VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("\(source.id)").font(.system(size: 11, weight: .bold, design: .monospaced)).frame(width: 25, height: 28).background(Color(hex: source.colorHex).opacity(0.18), in: RoundedRectangle(cornerRadius: 4)).foregroundStyle(Color(hex: source.colorHex))
                    VStack(alignment: .leading, spacing: 3) { SourceNameLabel(sourceID: source.id); Text(source.operatorName).font(.system(size: 9)).foregroundStyle(Theme.muted).lineLimit(1).help(source.operatorName) }.frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    Spacer(minLength: 0)
                    if store.onAirSource?.id == source.id { Circle().fill(Theme.red).frame(width: 6, height: 6) }
                    Button { store.manualCamera(source) } label: { Image(systemName: "arrow.up.right") }.buttonStyle(.borderless).help(store.tr("Manual CUT · M/E 1"))
                }
                if showsRecordingTitles || showDefaultShotNames {
                    SourceDefaultShotTitleField(sourceID: source.id).id("\(store.project.id)-\(source.id)")
                }
                }.padding(6).background(store.selectedSourceID == source.id ? Theme.accent.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 5)).contentShape(Rectangle()).onTapGesture { store.selectedSourceID = source.id; store.selectedShotID = nil }
                    .contextMenu {
                        Button(store.tr("Rename camera…")) { store.requestRenameSource(source.id) }
                        Button(store.tr("Delete camera…")) { store.requestDeleteSource(source.id) }.disabled(!store.canEdit)
                    }
            } }.padding(.horizontal, 6) }
        }.background(Theme.panel)
    }
}

struct LTCStatusPanelView: View {
    @EnvironmentObject var store: AppStore
    @State private var recordingExpanded = false
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                if geometry.size.width >= 430 || (geometry.size.width >= 320 && geometry.size.height <= 180) {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            signalHeader
                            timecode
                            signalStatus
                            AudioLevelMeterView(state: store.audioMeter)
                        }.frame(width: min(190, max(geometry.size.width < 430 ? 110 : 142, geometry.size.width * 0.32)), alignment: .leading)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) { devicePicker; channelPicker.frame(width: 92) }
                            HStack(alignment: .top, spacing: 6) { followButton(compact: geometry.size.width < 430); monitorButton(compact: geometry.size.width < 430) }
                            recordingDisclosure
                        }.frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    }.padding(8).frame(maxWidth: .infinity, alignment: .topLeading)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        signalHeader
                        timecode
                        signalStatus
                        devicePicker
                        if let device = store.audioDevices.first(where: { $0.id == store.audioDeviceID }) {
                            Text(device.name).font(.system(size: 9)).foregroundStyle(Theme.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        channelPicker
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .top, spacing: 6) { followButton(compact: false); monitorButton(compact: false) }.fixedSize(horizontal: true, vertical: false)
                            VStack(alignment: .leading, spacing: 6) { followButton(compact: false); monitorButton(compact: false) }
                        }
                        AudioLevelMeterView(state: store.audioMeter)
                        recordingDisclosure
                    }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
                }
            }.font(.system(size: 10)).controlSize(.small)
        }.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .background(Theme.panel).buttonStyle(DockPanelActionStyle())
    }
    private var signalHeader: some View {
        HStack(spacing: 6) {
            Image(systemName: "waveform")
            Text(store.tr("ltc")).fontWeight(.bold)
            Spacer(minLength: 0)
            Circle().fill(store.ltcSignalPresent ? Theme.green : store.ltcMonitoring ? .orange : Theme.muted).frame(width: 8, height: 8)
        }
    }
    private var timecode: some View {
        ClockDisplay(playback: store.playback, content: .receivedLTC, fontSize: 21).frame(height: 28)
    }
    private var signalStatus: some View {
        Text(store.ltcStatusText).foregroundStyle(store.ltcSignalPresent ? Theme.green : .orange)
            .fixedSize(horizontal: false, vertical: true)
    }
    private var devicePicker: some View {
        Picker(store.tr("Device"), selection: $store.audioDeviceID) {
            ForEach(store.audioDevices) { Text($0.name).tag($0.id) }
        }.labelsHidden().frame(minWidth: 0, maxWidth: .infinity)
            .help(store.audioDevices.first(where: { $0.id == store.audioDeviceID })?.name ?? store.tr("Device"))
            .disabled(store.ltcActive).onChange(of: store.audioDeviceID) { _, _ in store.audioInputChanged() }
    }
    private var channelPicker: some View {
        Picker(store.tr("Input channel"), selection: $store.audioChannel) {
            ForEach(0..<max(1, store.audioDevices.first(where: { $0.id == store.audioDeviceID })?.channels ?? 1), id: \.self) {
                Text("\(store.tr("Channel")) \($0 + 1)").tag($0)
            }
        }.labelsHidden().disabled(store.ltcActive)
            .onChange(of: store.audioChannel) { _, _ in store.audioInputChanged() }
    }
    private func followButton(compact: Bool) -> some View {
        Button { store.toggleLTC() } label: {
            if compact { Image(systemName: "link").frame(width: 14, height: 14).foregroundStyle(store.ltcActive ? Theme.green : Color.primary) }
            else { Text(store.tr(store.ltcActive ? "Stop following LTC" : "Follow LTC")).fixedSize(horizontal: false, vertical: true) }
        }.disabled(store.audioDevices.isEmpty)
            .help(store.tr(store.ltcActive ? "Stop following LTC" : "Follow LTC"))
            .accessibilityLabel(store.tr(store.ltcActive ? "Stop following LTC" : "Follow LTC"))
    }
    private func monitorButton(compact: Bool) -> some View {
        Button { store.toggleLTCMonitoring() } label: {
            if compact { Image(systemName: "waveform").frame(width: 14, height: 14).foregroundStyle(store.ltcMonitoring ? Theme.green : Color.primary) }
            else { Text(store.tr(store.ltcMonitoring ? "Stop monitor" : "Enable monitor")).fixedSize(horizontal: false, vertical: true) }
        }.disabled(store.ltcActive || store.audioDevices.isEmpty)
            .help(store.tr(store.ltcMonitoring ? "Stop monitor" : "Enable monitor"))
            .accessibilityLabel(store.tr(store.ltcMonitoring ? "Stop monitor" : "Enable monitor"))
    }
    private var recordingDisclosure: some View {
        DisclosureGroup(store.tr("Audio file recording"), isExpanded: $recordingExpanded) { AudioRecordingPanelView() }
    }
}
