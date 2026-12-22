import SwiftUI
import AppKit
import Combine

/// The grip and panel title are one native hit region. Buttons keep independent
/// regions, so moving a panel never begins from a setting, menu or collapse click.
struct WorkspacePanelDragHandle: NSViewRepresentable {
    let workspace: WorkspaceLayoutStore
    let panel: WorkspacePanel
    let title: String
    func makeNSView(context: Context) -> HandleView { HandleView() }
    func updateNSView(_ view: HandleView, context: Context) {
        view.workspace = workspace; view.panel = panel; view.label = title
        view.setAccessibilityLabel(title); view.toolTip = title
        view.needsDisplay = true; view.window?.invalidateCursorRects(for: view)
    }
    class HandleView: NSView, NSDraggingSource {
        weak var workspace: WorkspaceLayoutStore?
        var panel: WorkspacePanel = .setlist
        var label = ""
        private var initialEvent: NSEvent?
        private var activeSessionID: UUID?
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func draw(_ dirtyRect: NSRect) {
            NSColor.secondaryLabelColor.setStroke()
            let path = NSBezierPath(); path.lineWidth = 1.5
            for y in [-4.0, 0.0, 4.0] {
                path.move(to: .init(x: 5, y: bounds.midY + y)); path.line(to: .init(x: 15, y: bounds.midY + y))
            }
            path.stroke()
            let paragraph = NSMutableParagraphStyle(); paragraph.lineBreakMode = .byTruncatingTail
            (label as NSString).draw(in: .init(x: 23, y: bounds.midY - 7, width: max(0, bounds.width - 25), height: 14),
                withAttributes: [.font: NSFont.systemFont(ofSize: 10, weight: .semibold),
                    .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph])
        }
        override func resetCursorRects() {
            addCursorRect(bounds, cursor: workspace?.configuration.locked == false ? .openHand : .arrow)
        }
        override func mouseDown(with event: NSEvent) {
            guard event.type == .leftMouseDown, workspace?.configuration.locked == false else { initialEvent = nil; return }
            initialEvent = event
        }
        override func mouseUp(with event: NSEvent) { initialEvent = nil }
        override func mouseDragged(with event: NSEvent) {
            guard event.type == .leftMouseDragged, let initialEvent, let workspace, !workspace.configuration.locked,
                  hypot(event.locationInWindow.x - initialEvent.locationInWindow.x, event.locationInWindow.y - initialEvent.locationInWindow.y) >= 3 else { return }
            self.initialEvent = nil
            let pasteboard = NSPasteboardItem()
            pasteboard.setData(Data(panel.rawValue.utf8), forType: .init(WorkspacePanelDrag.type.identifier))
            let item = NSDraggingItem(pasteboardWriter: pasteboard)
            let image = NSImage(size: .init(width: 200, height: 32), flipped: false) { rectangle in
                NSColor.windowBackgroundColor.withAlphaComponent(0.95).setFill(); NSBezierPath(roundedRect: rectangle, xRadius: 6, yRadius: 6).fill()
                (self.label as NSString).draw(in: .init(x: 12, y: 8, width: 176, height: 18), withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: NSColor.labelColor])
                return true
            }
            item.setDraggingFrame(.init(origin: convert(event.locationInWindow, from: nil), size: image.size), contents: image)
            guard let sessionID = workspace.beginDragging(panel) else { return }
            activeSessionID = sessionID
            startDraggingSession(item: item, event: event)
        }
        /// Separate the native session from item preparation so an unordered
        /// native test can verify real mouse routing without launching an OS drag.
        func startDraggingSession(item: NSDraggingItem, event: NSEvent) {
            beginDraggingSession(with: [item], event: event, source: self)
        }
        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            guard let workspace, !workspace.configuration.locked, workspace.dragSessionID == activeSessionID else { return [] }
            return context == .withinApplication ? .move : []
        }
        func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
            if let activeSessionID { workspace?.endDragging(sessionID: activeSessionID) }
            activeSessionID = nil
        }
    }
}

/// A native 30 × 28 target also remains reachable in a collapsed panel header.
struct WorkspacePanelCollapseButton: NSViewRepresentable {
    let collapsed: Bool
    let label: String
    let identifier: String
    let action: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(action: action) }
    func makeNSView(context: Context) -> ControlButton {
        let button = ControlButton(); button.setButtonType(.momentaryPushIn)
        button.isBordered = false; button.imagePosition = .imageOnly
        button.target = context.coordinator; button.action = #selector(Coordinator.performAction)
        return button
    }
    func updateNSView(_ button: ControlButton, context: Context) {
        context.coordinator.action = action
        button.image = NSImage(systemSymbolName: collapsed ? "chevron.down" : "minus", accessibilityDescription: label)
        button.image?.size = .init(width: 16, height: 16)
        button.imageScaling = .scaleProportionallyDown
        button.identifier = .init(identifier); button.toolTip = label
        button.setAccessibilityLabel(label)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: ControlButton, context: Context) -> CGSize? {
        .init(width: 30, height: 28)
    }
    final class ControlButton: NSButton {
        override var intrinsicContentSize: NSSize { .init(width: 30, height: 28) }
        override var alignmentRectInsets: NSEdgeInsets { .init(top: 0, left: 0, bottom: 0, right: 0) }
    }
    final class Coordinator: NSObject {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
        @objc func performAction() { action() }
    }
}

/// A separate observation boundary hosts optional panels; clock publications do not create or reorder windows.
struct FloatingWorkspacePanelsHost: NSViewRepresentable {
    let store: AppStore
    @ObservedObject var workspace: WorkspaceLayoutStore
    func makeCoordinator() -> Coordinator { Coordinator(store: store, workspace: workspace) }
    func makeNSView(context: Context) -> OwnerView {
        let view = OwnerView(); view.coordinator = context.coordinator; return view
    }
    func updateNSView(_ view: OwnerView, context: Context) {
        context.coordinator.attach(to: view.window)
        context.coordinator.synchronize()
    }
    static func dismantleNSView(_ view: OwnerView, coordinator: Coordinator) { coordinator.dispose() }
    final class OwnerView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        weak var coordinator: Coordinator?
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); coordinator?.attach(to: window) }
    }
    @MainActor final class Coordinator: NSObject, NSWindowDelegate {
        private weak var store: AppStore?
        private weak var workspace: WorkspaceLayoutStore?
        private weak var owner: NSWindow?
        private(set) var panels: [WorkspacePanel: NSPanel] = [:]
        private(set) var groups: [UUID: NSPanel] = [:]
        private var groupStates: [UUID: WorkspaceWindowGroup] = [:]
        private var groupGeometryWork: [UUID: DispatchWorkItem] = [:]
        private var collapsed: [WorkspacePanel: Bool] = [:]
        private var appliedGeometry: [WorkspacePanel: WorkspaceWindowGeometry] = [:]
        private var displayedStates: [WorkspacePanel: WorkspacePanelState] = [:]
        private var subscription: AnyCancellable?
        private var notifications: [NSObjectProtocol] = []
        private var changingWindows = false
        private let geometryFlusherID = UUID()
        private var windowProjectID: UUID?
        private var geometryWork: [WorkspacePanel: DispatchWorkItem] = [:]
        init(store: AppStore, workspace: WorkspaceLayoutStore) {
            self.store = store; self.workspace = workspace
            super.init()
            windowProjectID = store.project.id
            workspace.registerGeometryFlusher(geometryFlusherID) { [weak self] in self?.flushPendingGeometry() }
            subscription = workspace.$configuration.dropFirst().sink { [weak self] _ in
                // @Published publishes before assignment; reconcile after the final state is installed.
                DispatchQueue.main.async { self?.synchronize() }
            }
        }
        func attach(to window: NSWindow?) {
            guard owner !== window else { return }
            disposeWindows(); removeNotifications(); owner = window
            guard let window else { return }
            for name in [NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification,
                         NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
                         NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification,
                         NSWindow.didChangeOcclusionStateNotification] {
                notifications.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    Task { @MainActor [weak self] in self?.synchronize() }
                })
            }
            notifications.append(NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in self?.disposeWindows() }
            })
            synchronize()
        }
        func synchronize() {
            guard !changingWindows, let store, let workspace, let owner else { return }
            changingWindows = true; defer { changingWindows = false }
            if windowProjectID != store.project.id { disposeWindows(); windowProjectID = store.project.id }
            synchronizeGroups(store: store, workspace: workspace, owner: owner)
            let grouped = Set(workspace.configuration.windowGroups.flatMap(\.panels))
            let states = workspace.panels(in: .floating).filter { !grouped.contains($0.panel) }
            let desired = Set(states.map(\.panel))
            for panel in Array(panels.keys) where !desired.contains(panel) { removeWindow(panel) }
            for state in states {
                let panel = panels[state.panel] ?? makeWindow(for: state, owner: owner)
                panel.title = store.tr(state.panel.rawValue)
                var displayedState = state; displayedState.windowGeometry = nil
                if displayedStates[state.panel] != displayedState {
                    let root = AnyView(WorkspacePanelContainer(workspace: workspace, state: state) {
                        WorkspacePanelContentView(panel: state.panel).environmentObject(store)
                    }.environmentObject(store).preferredColorScheme(.dark))
                    if let host = panel.contentView as? NSHostingView<AnyView> { host.rootView = root }
                    else { let host = NSHostingView(rootView: root); host.sizingOptions = []; panel.contentView = host }
                    displayedStates[state.panel] = displayedState
                }
                panel.contentMinSize = .init(width: 280, height: state.collapsed ? workspace.configuration.density.headerHeight : 180)
                if let geometry = state.windowGeometry, appliedGeometry[state.panel] != geometry {
                    let titleHeight = panel.frame.height - panel.contentLayoutRect.height
                    var frame = NSRect(x: geometry.x, y: geometry.y, width: geometry.width, height: (state.collapsed ? workspace.configuration.density.headerHeight : geometry.height) + titleHeight)
                    if geometry.x == 0 && geometry.y == 0 { frame.origin = .init(x: owner.frame.midX - frame.width / 2, y: owner.frame.midY - frame.height / 2) }
                    frame = fittedFrame(frame, owner: owner, minimumHeight: workspace.configuration.density.headerHeight + titleHeight)
                    if abs(frame.minX - panel.frame.minX) > 0.5 || abs(frame.minY - panel.frame.minY) > 0.5 || abs(frame.width - panel.frame.width) > 0.5 || abs(frame.height - panel.frame.height) > 0.5 {
                        panel.setFrame(frame, display: false)
                    }
                    appliedGeometry[state.panel] = geometry
                }
                if collapsed[state.panel] != state.collapsed {
                    if state.collapsed { panel.setContentSize(.init(width: panel.contentLayoutRect.width, height: workspace.configuration.density.headerHeight)) }
                    else if collapsed[state.panel] == true {
                        let geometry = state.windowGeometry
                        let titleHeight = panel.frame.height - panel.contentLayoutRect.height
                        let requested = NSRect(x: panel.frame.minX, y: panel.frame.minY, width: max(280, geometry?.width ?? panel.contentLayoutRect.width), height: max(180, geometry?.height ?? 500) + titleHeight)
                        panel.setFrame(fittedFrame(requested, owner: owner, minimumHeight: 180 + titleHeight), display: false)
                    }
                    collapsed[state.panel] = state.collapsed
                }
                if state.collapsed && abs(panel.contentLayoutRect.height - workspace.configuration.density.headerHeight) > 0.5 {
                    panel.setContentSize(.init(width: panel.contentLayoutRect.width, height: workspace.configuration.density.headerHeight))
                }
                if Self.shouldShow(ownerVisible: owner.isVisible, ownerMiniaturized: owner.isMiniaturized, timelineFocused: workspace.timelineFocused) {
                    if panel.parent !== owner { owner.addChildWindow(panel, ordered: .above) }
                    if !panel.isVisible && !panel.isMiniaturized { panel.orderFront(nil) }
                } else { panel.orderOut(nil) }
            }
        }
        private func synchronizeGroups(store: AppStore, workspace: WorkspaceLayoutStore, owner: NSWindow) {
            let desired = Set(workspace.configuration.windowGroups.filter { !$0.hidden }.map(\.id))
            for id in Array(groups.keys) where !desired.contains(id) { removeGroupWindow(id) }
            for state in workspace.configuration.windowGroups where !state.hidden {
                let window: NSPanel
                if let existing = groups[state.id] { window = existing }
                else {
                    let size = state.windowGeometry.map { NSSize(width: $0.width, height: $0.height) } ?? .init(width: 800, height: 600)
                    window = NSPanel(contentRect: .init(origin: .zero, size: size), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
                    window.isReleasedWhenClosed = false; window.hidesOnDeactivate = false; window.isFloatingPanel = false
                    window.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
                    window.contentMinSize = .init(width: 300, height: 220); window.maxSize = .init(width: 4_000, height: 4_000)
                    window.delegate = self; groups[state.id] = window
                    var frame = window.frame
                    frame.origin = .init(x: owner.frame.midX - frame.width / 2, y: owner.frame.midY - frame.height / 2)
                    window.setFrame(fittedFrame(frame, owner: owner, minimumHeight: 220), display: false)
                    let host = NSHostingView(rootView: AnyView(WorkspaceWindowGroupView(workspace: workspace, groupID: state.id).environmentObject(store).preferredColorScheme(.dark)))
                    host.sizingOptions = []; window.contentView = host
                }
                window.title = state.name
                if groupStates[state.id]?.windowGeometry != state.windowGeometry, let geometry = state.windowGeometry {
                    let titleHeight = window.frame.height - window.contentLayoutRect.height
                    var frame = NSRect(x: geometry.x, y: geometry.y, width: geometry.width, height: geometry.height + titleHeight)
                    if geometry.x == 0 && geometry.y == 0 { frame.origin = .init(x: owner.frame.midX - frame.width / 2, y: owner.frame.midY - frame.height / 2) }
                    window.setFrame(fittedFrame(frame, owner: owner, minimumHeight: 220 + titleHeight), display: false)
                }
                groupStates[state.id] = state
                if Self.shouldShow(ownerVisible: owner.isVisible, ownerMiniaturized: owner.isMiniaturized, timelineFocused: workspace.timelineFocused) {
                    if window.parent !== owner { owner.addChildWindow(window, ordered: .above) }
                    if !window.isVisible && !window.isMiniaturized { window.orderFront(nil) }
                } else { window.orderOut(nil) }
            }
        }
        private func removeGroupWindow(_ id: UUID) {
            groupGeometryWork.removeValue(forKey: id)?.cancel()
            guard let window = groups.removeValue(forKey: id) else { return }
            window.delegate = nil; window.parent?.removeChildWindow(window); window.orderOut(nil); window.close(); groupStates.removeValue(forKey: id)
        }
        static func shouldShow(ownerVisible: Bool, ownerMiniaturized: Bool, timelineFocused: Bool) -> Bool {
            ownerVisible && !ownerMiniaturized && !timelineFocused
        }
        private func makeWindow(for state: WorkspacePanelState, owner: NSWindow) -> NSPanel {
            let size = state.windowGeometry.map { NSSize(width: $0.width, height: $0.height) } ?? .init(width: state.panel == .referenceMedia ? 760 : 440, height: 500)
            let panel = NSPanel(contentRect: .init(origin: .zero, size: size), styleMask: [.titled, .closable, .resizable, .miniaturizable, .utilityWindow], backing: .buffered, defer: false)
            panel.isReleasedWhenClosed = false; panel.hidesOnDeactivate = false
            panel.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
            panel.isFloatingPanel = false
            panel.minSize = .init(width: 280, height: 180)
            panel.maxSize = .init(width: 4_000, height: 4_000)
            panel.backgroundColor = NSColor.windowBackgroundColor
            var frame = panel.frame
            if let geometry = state.windowGeometry, geometry.x != 0 || geometry.y != 0 { frame.origin = .init(x: geometry.x, y: geometry.y) }
            else { frame.origin = .init(x: owner.frame.midX - frame.width / 2 + Double(panels.count * 24), y: owner.frame.midY - frame.height / 2 - Double(panels.count * 24)) }
            frame = fittedFrame(frame, owner: owner, minimumHeight: 180)
            panel.setFrame(frame, display: false); panel.delegate = self
            panels[state.panel] = panel
            return panel
        }
        private func fittedFrame(_ frame: NSRect, owner: NSWindow, minimumHeight: Double) -> NSRect {
            func geometry(_ rect: NSRect) -> WorkspaceWindowGeometry { .init(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height) }
            let fallback = owner.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? owner.frame
            let safe = geometry(frame).fitted(to: NSScreen.screens.map { geometry($0.visibleFrame) }, fallback: geometry(fallback), minimumHeight: minimumHeight)
            return .init(x: safe.x, y: safe.y, width: safe.width, height: safe.height)
        }
        func windowWillClose(_ notification: Notification) {
            if !changingWindows, let window = notification.object as? NSWindow, let id = groups.first(where: { $0.value === window })?.key {
                workspace?.updateGroup(id) { $0.hidden = true }; return
            }
            guard !changingWindows, let window = notification.object as? NSWindow,
                  let key = panels.first(where: { $0.value === window })?.key else { return }
            workspace?.setLocation(key, to: .hidden)
        }
        func windowDidMove(_ notification: Notification) { queueGeometry(notification) }
        func windowDidResize(_ notification: Notification) { queueGeometry(notification) }
        private func queueGeometry(_ notification: Notification) {
            if !changingWindows, let window = notification.object as? NSWindow, let id = groups.first(where: { $0.value === window })?.key {
                groupGeometryWork[id]?.cancel()
                let projectID = store?.project.id
                let work = DispatchWorkItem { [weak self, weak window] in
                    guard let self, self.store?.project.id == projectID, let window, let workspace = self.workspace, workspace.group(id) != nil else { return }
                    let rect = window.contentLayoutRect
                    workspace.updateGroup(id) { $0.windowGeometry = .init(x: window.frame.minX, y: window.frame.minY, width: rect.width, height: rect.height) }
                    self.groupGeometryWork.removeValue(forKey: id)
                }
                groupGeometryWork[id] = work; DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work); return
            }
            guard !changingWindows, let window = notification.object as? NSWindow,
                  let key = panels.first(where: { $0.value === window })?.key else { return }
            geometryWork[key]?.cancel()
            let projectID = store?.project.id
            let work = DispatchWorkItem { [weak self, weak window] in
                guard let self, self.store?.project.id == projectID, let window, let workspace = self.workspace, workspace.state(for: key).location == .floating else { return }
                let previous = workspace.state(for: key).windowGeometry
                let rect = window.contentLayoutRect
                workspace.setWindowGeometry(key, .init(x: window.frame.minX, y: window.frame.minY,
                    width: rect.width, height: workspace.state(for: key).collapsed ? (previous?.height ?? 500) : rect.height))
                self.geometryWork.removeValue(forKey: key)
            }
            geometryWork[key] = work; DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
        }
        private func removeWindow(_ panel: WorkspacePanel) {
            geometryWork.removeValue(forKey: panel)?.cancel()
            guard let window = panels.removeValue(forKey: panel) else { return }
            window.delegate = nil; window.parent?.removeChildWindow(window); window.orderOut(nil); window.close()
            collapsed.removeValue(forKey: panel)
            appliedGeometry.removeValue(forKey: panel)
            displayedStates.removeValue(forKey: panel)
        }
        private func disposeWindows() {
            let wasChanging = changingWindows; changingWindows = true
            for panel in Array(panels.keys) { removeWindow(panel) }
            for id in Array(groups.keys) { removeGroupWindow(id) }
            changingWindows = wasChanging
        }
        private func removeNotifications() { notifications.forEach(NotificationCenter.default.removeObserver); notifications.removeAll() }
        private func flushPendingGeometry() {
            let pending = Array(geometryWork.values) + Array(groupGeometryWork.values)
            for work in pending { work.perform(); work.cancel() }
            geometryWork.removeAll(); groupGeometryWork.removeAll()
        }
        func dispose() { subscription?.cancel(); subscription = nil; workspace?.unregisterGeometryFlusher(geometryFlusherID); disposeWindows(); removeNotifications(); owner = nil }
    }
}

/// Several panels share one native window. Split ratios reuse the panels' saved lengths.
struct WorkspaceWindowGroupView: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject var workspace: WorkspaceLayoutStore
    let groupID: UUID
    @State private var targeted: Bool?
    @State private var resizingIndex: Int?
    @State private var tabWidths: [WorkspacePanel: Double] = [:]
    @State private var resizeDelta: Double = 0
    @State private var resizeStart: [Double] = []
    @State private var nameDraft = ""
    @FocusState private var editingName: Bool
    private var group: WorkspaceWindowGroup? { workspace.group(groupID) }

    var body: some View {
        if let group {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "rectangle.3.group")
                    TextField(store.tr("Group name"), text: $nameDraft).textFieldStyle(.plain).focused($editingName)
                        .onSubmit { commitName() }
                        .onChange(of: editingName) { wasFocused, focused in if wasFocused && !focused { commitName() } }
                    Menu {
                        ForEach(WorkspaceGroupLayout.allCases) { layout in
                            Button(store.tr(layout.titleKey)) { workspace.updateGroup(groupID) { $0.layout = layout } }
                        }
                        Divider()
                        Menu(store.tr("Add panel")) {
                            ForEach(WorkspacePanel.allCases.filter { !group.panels.contains($0) }) { panel in
                                Button(store.tr(panel.rawValue)) { workspace.attach(panel, to: groupID) }
                            }
                        }
                        Button(store.tr("Separate all panels")) { workspace.dissolveGroup(groupID, dock: false) }
                        Button(store.tr("Dock group panels")) { workspace.dissolveGroup(groupID, dock: true) }
                        Button(store.tr("Hide window group")) { workspace.updateGroup(groupID) { $0.hidden = true } }
                    } label: { Image(systemName: "ellipsis") }.menuStyle(.borderlessButton).fixedSize()
                }.padding(10).background(targeted == true ? Theme.accent.opacity(0.3) : Theme.panel)
                    .onDrop(of: [WorkspacePanelDrag.type], delegate: WorkspaceDockDrop(workspace: workspace, location: .floating, before: nil, target: $targeted, groupID: groupID))
                    .help(store.tr("Drop a panel grip here to join this window."))
                Divider().overlay(Theme.border)
                if group.layout == .tabs {
                    ScrollView(.horizontal) {
                        HStack(spacing: 4) {
                            ForEach(group.panels) { panel in
                                Button(store.tr(panel.rawValue)) { workspace.updateGroup(groupID) { $0.selectedPanel = panel } }
                                    .buttonStyle(.plain).padding(.horizontal, 10).padding(.vertical, 8)
                                    .background(group.selectedPanel == panel ? Theme.accent.opacity(0.25) : .clear, in: RoundedRectangle(cornerRadius: 5))
                                    .background {
                                        GeometryReader { geometry in
                                            Color.clear.onAppear { tabWidths[panel] = geometry.size.width }
                                                .onChange(of: geometry.size.width) { _, width in tabWidths[panel] = width }
                                        }.allowsHitTesting(false)
                                    }
                                    .onDrop(of: [WorkspacePanelDrag.type], delegate: WorkspaceDockDrop(workspace: workspace, location: .floating, before: panel,
                                        horizontal: true, length: tabWidths[panel] ?? 80, groupID: groupID))
                            }
                        }.padding(4)
                    }.fixedSize(horizontal: false, vertical: true)
                    if let panel = group.selectedPanel ?? group.panels.first { panelView(panel).id(panel) }
                } else {
                    splitPanels(group)
                }
            }.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity).background(Theme.background)
                .onAppear { nameDraft = group.name }
                .onChange(of: group.name) { _, value in if !editingName { nameDraft = value } }
        }
    }
    private func commitName() {
        let name = WorkspaceLayoutStore.normalizedPresetName(nameDraft)
        if name.isEmpty { nameDraft = group?.name ?? "" }
        else { workspace.updateGroup(groupID) { $0.name = name }; nameDraft = name }
    }
    private func panelView(_ panel: WorkspacePanel) -> some View {
        WorkspacePanelContainer(workspace: workspace, state: workspace.state(for: panel)) {
            WorkspacePanelContentView(panel: panel).environmentObject(store)
        }
    }
    private func splitPanels(_ group: WorkspaceWindowGroup) -> some View {
        GeometryReader { geometry in
            let horizontal = group.layout == .horizontal
            let states = group.panels.map { workspace.state(for: $0) }
            let available = horizontal ? geometry.size.width : geometry.size.height
            let minimum = horizontal ? 180.0 : 90.0
            let sizing = WorkspaceSizing.distribute(states, availableLength: available, autoFit: true, expandedMinimum: minimum,
                collapsedLength: horizontal ? workspace.configuration.collapsedPanelWidth : workspace.configuration.density.headerHeight)
            let lengths = dragLengths(sizing.lengths, states: states, minimum: minimum)
            let total = lengths.reduce(0, +) + Double(max(0, states.count - 1)) * 7
            ScrollView(horizontal ? .horizontal : .vertical) {
                if horizontal {
                    HStack(spacing: 0) {
                        ForEach(Array(states.enumerated()), id: \.element.panel) { index, state in
                            panelView(state.panel).frame(width: lengths[index], height: geometry.size.height)
                            if index + 1 < states.count { divider(index: index, horizontal: true, lengths: sizing.lengths, minimum: minimum, states: states) }
                        }
                    }.frame(width: total, height: geometry.size.height)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(states.enumerated()), id: \.element.panel) { index, state in
                            panelView(state.panel).frame(width: geometry.size.width, height: lengths[index])
                            if index + 1 < states.count { divider(index: index, horizontal: false, lengths: sizing.lengths, minimum: minimum, states: states) }
                        }
                    }.frame(width: geometry.size.width, height: total)
                }
            }
        }
    }
    private func dragLengths(_ current: [Double], states: [WorkspacePanelState], minimum: Double) -> [Double] {
        guard let index = resizingIndex, index + 1 < current.count, resizeStart.count == current.count else { return current }
        var result = resizeStart
        let firstFloor = states[index].collapsed ? result[index] : minimum
        let secondFloor = states[index + 1].collapsed ? result[index + 1] : minimum
        let delta = max(firstFloor - result[index], min(result[index + 1] - secondFloor, resizeDelta))
        result[index] += delta; result[index + 1] -= delta
        return result
    }
    private func divider(index: Int, horizontal: Bool, lengths: [Double], minimum: Double, states: [WorkspacePanelState]) -> some View {
        Rectangle().fill(Theme.border).overlay {
            RoundedRectangle(cornerRadius: 2).fill(Theme.muted).frame(width: horizontal ? 2 : 34, height: horizontal ? 34 : 2)
        }.frame(width: horizontal ? 7 : nil, height: horizontal ? nil : 7).contentShape(Rectangle())
            .onHover { inside in (inside && !workspace.configuration.locked ? (horizontal ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown) : .arrow).set() }
            .gesture(DragGesture(minimumDistance: 1).onChanged { value in
                guard !workspace.configuration.locked, !states[index].collapsed, !states[index + 1].collapsed else { return }
                if resizingIndex == nil { resizingIndex = index; resizeStart = lengths }
                resizeDelta = horizontal ? value.translation.width : value.translation.height
            }.onEnded { _ in
                guard resizingIndex != nil else { return }
                let result = dragLengths(lengths, states: states, minimum: minimum)
                workspace.setPanelLengths(Dictionary(uniqueKeysWithValues: zip(states.map(\.panel), result)))
                resizingIndex = nil; resizeStart = []; resizeDelta = 0
            })
    }
}
