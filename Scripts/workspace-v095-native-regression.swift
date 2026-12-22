import Foundation
import AppKit
import SwiftUI

private final class WorkspaceDragV095CenterView: NSView {}
private struct WorkspaceDragV095Center: NSViewRepresentable {
    func makeNSView(context: Context) -> WorkspaceDragV095CenterView { .init() }
    func updateNSView(_ view: WorkspaceDragV095CenterView, context: Context) {}
}
private final class WorkspaceDragV095Probe: WorkspacePanelDragHandle.HandleView {
    var capturedItems: [NSDraggingItem] = []
    override func startDraggingSession(item: NSDraggingItem, event: NSEvent) { capturedItems.append(item) }
}

/// Uses real native hit routing, mouse handlers and button targets. All windows
/// remain unordered; the drag probe intercepts the OS session before launch.
@MainActor func runWorkspaceV095NativeRegressions(store: AppStore, folder: URL,
                                                  check: (String, Bool) -> Void) {
    let workspace = store.workspace
    let original = workspace.configuration
    let previousLanguage = store.language
    defer { workspace.restoreProjectConfiguration(original); store.language = previousLanguage; store.loadTranslations() }
    func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    func pump(_ host: NSView, _ window: NSWindow) {
        for _ in 0..<5 {
            host.layoutSubtreeIfNeeded(); window.displayIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.025))
        }
    }
    // NSView.hitTest takes a point in its *superview's* coordinates. The
    // NSHostingView is flipped while the native window frame is not.
    func hit(_ host: NSView, _ point: NSPoint) -> NSView? { host.hitTest(host.convert(point, to: host.superview)) }
    func event(_ type: NSEvent.EventType, point: NSPoint, window: NSWindow) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    }
    // The source mouse handler must prepare exactly one in-process panel item,
    // wait for the drag threshold and retain cancellation/session ownership.
    workspace.resetLayout()
    let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 220, height: 80), styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let probe = WorkspaceDragV095Probe(frame: .init(x: 0, y: 0, width: 180, height: 30))
    probe.workspace = workspace; probe.panel = .cameras; probe.label = "Cameras"
    window.contentView = probe
    probe.mouseDown(with: event(.leftMouseDown, point: .init(x: 150, y: 15), window: window))
    probe.mouseDragged(with: event(.leftMouseDragged, point: .init(x: 151, y: 15), window: window))
    check("panel native title click waits for actual drag threshold", probe.capturedItems.isEmpty && workspace.draggedPanel == nil)
    probe.mouseDragged(with: event(.leftMouseDragged, point: .init(x: 156, y: 15), window: window))
    let firstSession = workspace.dragSessionID
    let payload = (probe.capturedItems.first?.item as? NSPasteboardItem)?.data(forType: .init(WorkspacePanelDrag.type.identifier))
    check("panel native title drag creates exactly one local move payload", probe.capturedItems.count == 1 && payload == Data(WorkspacePanel.cameras.rawValue.utf8) && workspace.draggedPanel == .cameras && firstSession != nil)
    probe.mouseDragged(with: event(.leftMouseDragged, point: .init(x: 170, y: 15), window: window))
    check("one native mouse drag never starts duplicate panel sessions", probe.capturedItems.count == 1 && workspace.dragSessionID == firstSession)
    if let firstSession {
        check("native local drop commits before source drag-end callback", workspace.completeDragging(sessionID: firstSession, location: .left, target: .setlist, insertBefore: true) && workspace.panels(in: .left).map(\.panel) == [.cameras, .setlist, .ltc] && workspace.draggedPanel == nil)
        let newer = workspace.beginDragging(.ltc)
        workspace.endDragging(sessionID: firstSession)
        check("old native drag-end cannot cancel a newer session", newer != nil && workspace.dragSessionID == newer && workspace.draggedPanel == .ltc)
        check("old asynchronous panel drop cannot reorder a newer session", !workspace.completeDragging(sessionID: firstSession, location: .right, target: .inspector, insertBefore: true) && workspace.draggedPanel == .ltc)
    }
    workspace.endDragging()
    workspace.setLocked(true)
    probe.mouseDown(with: event(.leftMouseDown, point: .init(x: 150, y: 15), window: window))
    probe.mouseDragged(with: event(.leftMouseDragged, point: .init(x: 160, y: 15), window: window))
    check("locked workspace ignores native title dragging", probe.capturedItems.count == 1 && workspace.draggedPanel == nil)
    workspace.setLocked(false)
    let replacedSession = workspace.beginDragging(.cameras)
    workspace.restoreProjectConfiguration(workspace.configuration)
    check("project layout restoration cancels even a same-layout native drag", replacedSession != nil && workspace.dragSessionID == nil && workspace.draggedPanel == nil)
    if let replacedSession {
        check("restored project cannot accept previous project's panel drop", !workspace.completeDragging(sessionID: replacedSession, location: .right, target: .inspector, insertBefore: true))
    }
    window.contentView = nil; window.close()

    for language in ["en", "pl"] {
        store.language = language; store.loadTranslations()
        for density in WorkspaceDensity.allCases {
            for collapsed in [false, true] {
                workspace.resetLayout(); workspace.setDensity(density)
                workspace.setCollapsed(.setlist, collapsed)
                let root = AnyView(WorkspacePanelContainer(workspace: workspace, state: workspace.state(for: .setlist)) {
                    Color.clear
                }.environmentObject(store).preferredColorScheme(.dark))
                let host = NSHostingView(rootView: root); host.sizingOptions = []
                host.frame = .init(x: 0, y: 0, width: 180, height: collapsed ? density.headerHeight : 180)
                let panelWindow = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
                panelWindow.isReleasedWhenClosed = false; panelWindow.contentView = host
                pump(host, panelWindow)
                let label = "\(language) \(density.rawValue) \(collapsed ? "collapsed" : "expanded") panel header"
                let handles = descendants(host).compactMap { $0 as? WorkspacePanelDragHandle.HandleView }
                let button = descendants(host).compactMap { $0 as? NSButton }.first { $0.identifier?.rawValue == "workspace-minimize-setlist" }
                check("\(label) uses a native 30 by 28 collapse target", button.map { $0.bounds.width >= 29.5 && $0.bounds.height >= 27.5 } ?? false)
                check("\(label) presents a readable 16 point native symbol", button?.image?.size == .init(width: 16, height: 16))
                check("\(label) exposes its localized expand or minimize action", button?.accessibilityLabel()?.contains(store.tr(collapsed ? "Expand panel" : "Minimize panel")) == true)
                if let handle = handles.first {
                    let titlePoint = handle.convert(.init(x: max(23, handle.bounds.maxX - 4), y: handle.bounds.midY), to: host)
                    check("\(label) gives the title a complete native drag region", handle.bounds.width >= 28 && handle.bounds.height >= 28 && hit(host, titlePoint) === handle)
                    if let button {
                        let buttonPoint = button.convert(.init(x: button.bounds.maxX - 2, y: 2), to: host)
                        check("\(label) collapse target cannot initiate title dragging", hit(host, buttonPoint) === button && !handle.convert(buttonPoint, from: host).isInside(handle.bounds))
                    } else { check("\(label) collapse target cannot initiate title dragging", false) }
                } else {
                    check("\(label) gives the title a complete native drag region", false)
                    check("\(label) collapse target cannot initiate title dragging", false)
                }
                button?.performClick(nil)
                check("\(label) native collapse target performs the intended reversible state edit", workspace.state(for: .setlist).collapsed == !collapsed)
                button?.performClick(nil)
                check("\(label) rapid second click restores the state before another view render", workspace.state(for: .setlist).collapsed == collapsed)
                check("\(label) stays unordered and never opens a media player", !panelWindow.isVisible && store.mediaPlayer == nil && store.songAudioPlayback.player == nil)
                panelWindow.contentView = nil; panelWindow.close()
            }
        }
        workspace.resetLayout()
        let workspaceRoot = AnyView(WorkspaceView(workspace: workspace) { WorkspaceDragV095Center() }.environmentObject(store).preferredColorScheme(.dark))
        let host = NSHostingView(rootView: workspaceRoot); host.sizingOptions = []
        host.frame = .init(x: 0, y: 0, width: 1_000, height: 700)
        let shell = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        shell.isReleasedWhenClosed = false; shell.contentView = host
        pump(host, shell)
        let session = workspace.beginDragging(.setlist)
        pump(host, shell)
        let camera = descendants(host).compactMap { $0 as? WorkspacePanelDragHandle.HandleView }.first { $0.panel == .cameras }
        check("\(language) active drag preserves occupied dock title hit routing", camera.map {
            hit(host, $0.convert(.init(x: $0.bounds.midX, y: $0.bounds.midY), to: host)) === $0
        } ?? false)
        if let session {
            check("\(language) drop after a sibling uses exact insertion rather than dock append", workspace.completeDragging(sessionID: session, location: .left, target: .cameras, insertBefore: false) && workspace.panels(in: .left).map(\.panel) == [.cameras, .setlist, .ltc])
        }
        check("\(language) dock repair does not activate the private test window", !shell.isVisible)
        shell.contentView = nil; shell.close()
    }

    workspace.resetLayout()
    let groupA = workspace.createGroup(name: "A", panels: [.setlist, .cameras])!
    let groupB = workspace.createGroup(name: "B", panels: [.mixer, .network])!
    let groupedSession = workspace.beginDragging(.cameras)!
    check("panel native drop moves between window groups at exact target", workspace.completeDragging(sessionID: groupedSession, location: .floating, target: .network, insertBefore: true, groupID: groupB) && workspace.group(groupA)?.panels == [.setlist] && workspace.group(groupB)?.panels == [.mixer, .cameras, .network])
    let dockSession = workspace.beginDragging(.cameras)!
    check("panel native group member can redock with stable identity", workspace.completeDragging(sessionID: dockSession, location: .top, target: nil, insertBefore: true) && workspace.group(groupB)?.panels == [.mixer, .network] && workspace.panels(in: .top).map(\.panel) == [.cameras])
    let invalid = workspace.beginDragging(.setlist)!
    check("panel drop refuses a removed window group without partial mutation", !workspace.completeDragging(sessionID: invalid, location: .floating, target: nil, insertBefore: true, groupID: UUID()) && workspace.group(groupA)?.panels == [.setlist])
    workspace.endDragging()
}

private extension NSPoint {
    func isInside(_ rect: NSRect) -> Bool { rect.contains(self) }
}
