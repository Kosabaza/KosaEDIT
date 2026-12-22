import Foundation
import AppKit
import SwiftUI

private final class WorkspaceCenterProbeView: NSView {}
private struct WorkspaceCenterProbe: NSViewRepresentable {
    func makeNSView(context: Context) -> WorkspaceCenterProbeView { WorkspaceCenterProbeView() }
    func updateNSView(_ view: WorkspaceCenterProbeView, context: Context) {}
}

/// Production workspace and settings, rendered in an unordered private window.
/// Adapters are inert and preferences use the unique test bundle identifier.
@main @MainActor enum WorkspaceHostRegression {
    static func main() {
        setbuf(stdout, nil)
        guard let namespace = Bundle.main.bundleIdentifier, namespace.hasPrefix("pl.kosa.KosaEdit.tests.WorkspaceHost.") else {
            print("FAIL test requires its private preferences namespace"); exit(1)
        }
        defer { UserDefaults.standard.removePersistentDomain(forName: namespace) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        var failures = 0, checks = 0
        func check(_ name: String, _ value: @autoclosure () -> Bool) {
            checks += 1
            if value() { print("PASS " + name) } else { failures += 1; print("FAIL " + name) }
        }
        let store = AppStore(initialProject: .demo())
        if ProcessInfo.processInfo.environment["KOSA_TEST_PREFERENCES_ONLY"] == "1" {
            runPreferencesV097NativeRegressions(store: store, folder: URL(fileURLWithPath: ProcessInfo.processInfo.environment["KOSA_QA_UI_DIR"] ?? "build/preferences-native")) { check($0, $1) }
            store.shutdown()
            print("Preferences native regression: \(checks - failures) passed, \(failures) failed")
            exit(failures == 0 ? 0 : 1)
        }
        let routingWindow = NSWindow(contentRect: .init(x: 0, y: 0, width: 120, height: 80), styleMask: .borderless, backing: .buffered, defer: false)
        routingWindow.isReleasedWhenClosed = false
        let routingRoot = NSView(frame: .init(x: 0, y: 0, width: 120, height: 80))
        let routingTarget = WorkspaceCenterProbeView(frame: routingRoot.bounds)
        let windowObserver = MainWindowAccess.ResolverView(frame: routingRoot.bounds)
        let panelObserver = FloatingWorkspacePanelsHost.OwnerView(frame: routingRoot.bounds)
        var resolvedWindow: NSWindow?
        windowObserver.onResolve = { resolvedWindow = $0 }
        routingRoot.addSubview(routingTarget)
        routingRoot.addSubview(windowObserver)
        routingRoot.addSubview(panelObserver)
        routingWindow.contentView = routingRoot
        check("full-window observation bridges pass pointer hit testing to the editable center", routingRoot.hitTest(.init(x: 60, y: 40)) === routingTarget)
        check("pointer-transparent window observer still resolves its owner", resolvedWindow === routingWindow)
        routingWindow.contentView = nil; routingWindow.close()
        store.language = "pl"; store.loadTranslations()
        let workspace = store.workspace
        store.project = .init(name: "Workspace layout", sources: (1...12).map { .init(id: $0, inputID: UInt64($0), name: "Camera \($0) with a long descriptive name") }, scenes: (0..<12).map { .init(name: "Long descriptive song name \($0)", startFrame: Int64($0 * 1000), durationFrames: 1000, shots: [.init(sourceID: 1, startFrame: Int64($0 * 1000), durationFrames: 100, notes: String(repeating: "Long operator note ", count: 10))]) })
        store.sceneID = store.project.scenes[0].id
        store.selectedShotID = store.project.scenes[0].shots[0].id
        store.logs = (0..<30).map { .init(text: "A detailed event \($0) which wraps inside its assigned dock and remains reachable by scrolling.") }
        store.project.scenes[0].videoClip = .init(path: "/private/tmp/Long reference filename containing embedded MXF timecode.mxf", sourceInSeconds: 1, sourceOutSeconds: 3, timelineStartFrame: 100)
        store.mediaDuration = 20
        store.audioDevices = [.init(id: 1, name: "An audio device name longer than the default left dock width", channels: 2)]
        store.audioDeviceID = 1
        store.httpReady = true; store.oscReady = true; store.remoteEnabled = true
        store.snapshot = .init(model: "ATEM Constellation 4K with a detailed model name", inputs: [.init(id: 1, name: "Camera with a detailed input name", shortName: "CAM1")], program: [1,1,1,1], preview: [1,1,1,1], aux: [1,1,1,1])
        store.simulation = false
        store.captureSources = [.init(id: "test", name: "A camera capture device with a detailed name", backend: .avFoundation)]
        store.captureSourceID = "test"
        let folder = URL(fileURLWithPath: "build/workspace-host-tests", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { descendants($0) } }
        func render(_ content: AnyView, width: CGFloat, height: CGFloat, name: String, workspaceMode: Bool, controlsMode: Bool = false, groupMode: Bool = false, settingsMode: Bool = false) {
            let host = NSHostingView(rootView: content.environmentObject(store).environment(\.locale, Locale(identifier: "pl")).preferredColorScheme(.dark))
            host.sizingOptions = []
            host.frame = .init(x: 0, y: 0, width: width, height: height)
            let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            for _ in 0..<4 { host.layoutSubtreeIfNeeded(); window.displayIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.025)) }
            if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: bitmap)
                if let png = bitmap.representation(using: .png, properties: [:]) { try? png.write(to: folder.appendingPathComponent(name + ".png")) }
            }
            host.layoutSubtreeIfNeeded()
            check("\(name) keeps the requested host extent", host.frame.size == .init(width: width, height: height))
            check("\(name) stays an unordered private window", !window.isVisible)
            let scrolls = descendants(host).compactMap { $0 as? NSScrollView }
            check("\(name) supplies native reachable scrolling", !scrolls.isEmpty)
            var finite = true, verticalWidths = true, bottomReachable = true, rightReachable = true
            for scroll in scrolls {
                guard let document = scroll.documentView else { continue }
                let clip = scroll.contentView.bounds
                finite = finite && [clip.width, clip.height, document.frame.width, document.frame.height].allSatisfy { $0.isFinite && $0 >= 0 }
                let isTransportRow = controlsMode && abs(scroll.frame.height - 32) < 1
                if !scroll.hasHorizontalScroller && !isTransportRow { verticalWidths = verticalWidths && document.frame.width <= clip.width + 1 }
                let point = NSPoint(x: max(0, document.frame.width - clip.width), y: max(0, document.frame.height - clip.height))
                scroll.contentView.scroll(to: point); scroll.reflectScrolledClipView(scroll.contentView)
                bottomReachable = bottomReachable && scroll.documentVisibleRect.maxY >= document.frame.height - 1
                rightReachable = rightReachable && scroll.documentVisibleRect.maxX >= document.frame.width - 1
                scroll.contentView.scroll(to: .zero); scroll.reflectScrolledClipView(scroll.contentView)
            }
            check("\(name) has finite dock geometry", finite)
            check("\(name) vertical panel content stays within dock width", verticalWidths)
            check("\(name) scroll reaches every panel bottom", bottomReachable)
            check("\(name) scroll reaches every horizontal panel end", rightReachable)
            if workspaceMode {
                let center = descendants(host).compactMap { $0 as? WorkspaceCenterProbeView }.first
                check("\(name) keeps a visible timeline center", center != nil && center!.frame.width > 0 && center!.frame.height > 0)
                if let center {
                    let rect = center.convert(center.bounds, to: host)
                    check("\(name) timeline fits inside the workspace", rect.minX >= -0.5 && rect.minY >= -0.5 && rect.maxX <= width + 0.5 && rect.maxY <= height + 0.5)
                    print("CENTER \(name): \(rect)")
                    if name.hasPrefix("all-top-collapsed") {
                        check("\(name) reserves horizontal scroll bar below collapsed headers", abs(center.frame.height - (height - 51)) < 1)
                    }
                }
            } else if controlsMode {
                let clocks = descendants(host).compactMap { $0 as? ClockDisplay.ClockTextView }
                check("\(name) renders the actual isolated timecode cell", clocks.count == 1)
                check("\(name) keeps its timecode cell within the narrow center", clocks.allSatisfy {
                    let rect = $0.convert($0.bounds, to: host)
                    return rect.width > 0 && rect.minX >= -1 && rect.maxX <= width + 1
                })
                let controls = descendants(host).compactMap { $0 as? NSControl }
                for button in controls.compactMap({ $0 as? NSButton }) {
                    print("BUTTON \(name): title=\(button.title.debugDescription) AX=\((button.accessibilityLabel() ?? "").debugDescription) image=\(button.image != nil)")
                }
                let fixedControlsFit = controls.filter { control in
                    var ancestor = control.superview
                    while let view = ancestor {
                        if let scroll = view as? NSScrollView, scroll.hasHorizontalScroller || abs(scroll.frame.height - 32) < 1 { return false }
                        ancestor = view.superview
                    }
                    return !control.isHidden
                }.allSatisfy { control in
                    let rect = control.convert(control.bounds, to: host)
                    return rect.minX >= -1 && rect.maxX <= width + 1
                }
                check("\(name) fixed transport and toolbar controls fit center width", fixedControlsFit)
            } else if groupMode {
                let fields = descendants(host).compactMap { $0 as? NSTextField }
                check("\(name) renders an editable window group name", !fields.isEmpty)
            } else {
                let nativeControls = descendants(host).compactMap { $0 as? NSControl }
                var controlWidthsFit = true
                for control in nativeControls where !control.isHidden {
                    let rect = control.convert(control.bounds, to: host)
                    controlWidthsFit = controlWidthsFit && rect.minX >= -1 && rect.maxX <= width + 1
                }
                check("\(name) native control widths remain within the sheet", controlWidthsFit)
                if settingsMode { check("\(name) renders native settings controls or a readable shortcut guide", !nativeControls.isEmpty || name.contains("shortcuts")) }
                else { check("\(name) renders actual numeric settings controls", nativeControls.contains { $0 is NSSlider } && nativeControls.contains { $0 is NSTextField }) }
                for scroll in scrolls {
                    guard let document = scroll.documentView else { continue }
                    scroll.contentView.scroll(to: .init(x: 0, y: max(0, document.frame.height - scroll.contentView.bounds.height)))
                    scroll.reflectScrolledClipView(scroll.contentView)
                }
                host.layoutSubtreeIfNeeded(); window.displayIfNeeded()
                if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    if let png = bitmap.representation(using: .png, properties: [:]) { try? png.write(to: folder.appendingPathComponent(name + "-bottom.png")) }
                }
            }
            print("LAYOUT \(name): \(Int(width))×\(Int(height)), \(scrolls.count) native scroll views")
            window.contentView = nil; window.close()
        }
        func workspaceView() -> AnyView {
            AnyView(WorkspaceView(workspace: workspace) {
                WorkspaceCenterProbe().background(Theme.background).overlay(alignment: .topLeading) { Text("Timeline / 00:01:20:10").font(.system(size: 16, design: .monospaced)).padding() }
            })
        }
        for size in [CGSize(width: 1000, height: 500), CGSize(width: 1600, height: 800)] {
            for preset in WorkspaceBuiltinPreset.allCases {
                workspace.applyBuiltin(preset)
                render(workspaceView(), width: size.width, height: size.height, name: "\(preset.rawValue)-\(Int(size.width))-pl", workspaceMode: true)
            }
        }
        workspace.resetLayout(); workspace.setFitPanels(false)
        for panel in WorkspacePanel.allCases { workspace.setLocation(panel, to: .left); workspace.setLength(panel, 220) }
        render(workspaceView(), width: 1000, height: 500, name: "all-left-scroll-1000-pl", workspaceMode: true)
        workspace.resetLayout()
        for panel in WorkspacePanel.allCases { workspace.setLocation(panel, to: .top); workspace.setCollapsed(panel, true) }
        render(workspaceView(), width: 1000, height: 500, name: "all-top-collapsed-1000-pl", workspaceMode: true)
        workspace.resetLayout()
        for (index, panel) in WorkspacePanel.allCases.enumerated() { workspace.setLocation(panel, to: index % 2 == 0 ? .top : .bottom); workspace.setCollapsed(panel, true) }
        render(workspaceView(), width: 1000, height: 500, name: "top-bottom-collapsed-1000-pl", workspaceMode: true)
        workspace.setDensity(.comfortable)
        render(workspaceView(), width: 1000, height: 500, name: "comfortable-collapsed-1000-pl", workspaceMode: true)
        workspace.resetLayout(); workspace.beginDragging(.setlist)
        render(workspaceView(), width: 1000, height: 500, name: "drag-targets-1000-pl", workspaceMode: true)
        workspace.endDragging()
        workspace.resetLayout(); workspace.savePreset(name: "Concert layout with a long recognizable name")
        for size in [CGSize(width: 680, height: 520), CGSize(width: 800, height: 650)] {
            render(AnyView(WorkspaceSettingsView(workspace: workspace)), width: size.width, height: size.height, name: "settings-\(Int(size.width))-pl", workspaceMode: false)
        }
        store.clockState = "Relock pending"
        for width in [CGFloat(360), CGFloat(600)] {
            let controls = AnyView(VStack(spacing: 0) {
                EditorTransportView()
                EditorLiveCuesView()
                EditorTimelineToolbar()
                Text("Timeline").frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity).background(Theme.background)
            }.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity).background(Theme.background).tint(Theme.accent))
            render(controls, width: width, height: 340, name: "editor-controls-\(Int(width))-pl", workspaceMode: false, controlsMode: true)
        }
        workspace.resetLayout()
        let owner = NSWindow(contentRect: .init(x: 100, y: 100, width: 1000, height: 700), styleMask: [.titled, .resizable, .miniaturizable], backing: .buffered, defer: false)
        owner.isReleasedWhenClosed = false
        let floating = FloatingWorkspacePanelsHost.Coordinator(store: store, workspace: workspace)
        for panel in WorkspacePanel.allCases { workspace.setLocation(panel, to: .floating) }
        workspace.setWindowGeometry(.referenceMedia, .init(x: 90_000, y: -90_000, width: 760, height: 550))
        floating.attach(to: owner)
        for _ in 0..<4 { RunLoop.current.run(until: Date().addingTimeInterval(0.025)) }
        check("floating workspace creates all nine independent native panels", floating.panels.count == 9)
        check("floating test never orders the owner or any native panel", !owner.isVisible && floating.panels.values.allSatisfy { !$0.isVisible })
        check("floating panels support native resize and minimize", floating.panels.values.allSatisfy { $0.styleMask.contains(.resizable) && $0.styleMask.contains(.miniaturizable) })
        check("floating panels accompany the editor in native fullscreen", floating.panels.values.allSatisfy { $0.collectionBehavior.contains(.fullScreenAuxiliary) })
        let reference = floating.panels[.referenceMedia]!
        let visibleScreen = owner.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? owner.frame
        check("disconnected-screen geometry restores a reachable floating window", reference.frame.minX >= visibleScreen.minX - 1 && reference.frame.maxX <= visibleScreen.maxX + 1 && reference.frame.minY >= visibleScreen.minY - 1 && reference.frame.maxY <= visibleScreen.maxY + 1)
        let originalHost = reference.contentView
        workspace.setDensity(.comfortable); floating.synchronize()
        check("floating customization preserves its hosting view and scrolling state", reference.contentView === originalHost)
        workspace.setCollapsed(.referenceMedia, true); floating.synchronize()
        check("floating panel minimization reduces content to a complete header", abs(reference.contentLayoutRect.height - WorkspaceDensity.comfortable.headerHeight) < 1)
        workspace.setCollapsed(.referenceMedia, false); floating.synchronize()
        check("floating expansion restores saved usable content height", abs(reference.contentLayoutRect.height - 550) < 1)
        reference.setFrameOrigin(.init(x: visibleScreen.minX + 40, y: visibleScreen.minY + 50))
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        check("native panel dragging persists its independent position", workspace.state(for: .referenceMedia).windowGeometry?.x == visibleScreen.minX + 40 && workspace.state(for: .referenceMedia).windowGeometry?.y == visibleScreen.minY + 50)
        workspace.setWindowGeometry(.referenceMedia, .init(x: 0, y: 0, width: 500, height: 300)); floating.synchronize()
        check("reset floating position applies restored content dimensions", abs(reference.contentLayoutRect.width - 500) < 1 && abs(reference.contentLayoutRect.height - 300) < 1)
        workspace.setLocation(.referenceMedia, to: .right); floating.synchronize()
        check("redocking removes only its detached window", floating.panels[.referenceMedia] == nil && floating.panels.count == 8 && workspace.state(for: .referenceMedia).location == .right)
        floating.panels[.ltc]?.performClose(nil)
        for _ in 0..<4 { RunLoop.current.run(until: Date().addingTimeInterval(0.025)) }
        check("native floating close hides its panel persistently", workspace.state(for: .ltc).location == .hidden && floating.panels[.ltc] == nil)
        check("owner minimization and timeline focus suspend floating panels", !FloatingWorkspacePanelsHost.Coordinator.shouldShow(ownerVisible: true, ownerMiniaturized: true, timelineFocused: false) && !FloatingWorkspacePanelsHost.Coordinator.shouldShow(ownerVisible: true, ownerMiniaturized: false, timelineFocused: true))
        check("owner restore permits panels to return", FloatingWorkspacePanelsHost.Coordinator.shouldShow(ownerVisible: true, ownerMiniaturized: false, timelineFocused: false))
        floating.dispose()
        check("disposing owner releases all detached panels without changing saved layout", floating.panels.isEmpty && workspace.panels(in: .floating).count == 7)
        workspace.resetLayout()
        let groupA = workspace.createGroup(name: "Production monitors", panels: [.mixer, .network])!
        let groupB = workspace.createGroup(name: "Reference and capture", panels: [.referenceMedia, .capture])!
        workspace.updateGroup(groupA) { $0.windowGeometry = .init(x: 90_000, y: -90_000, width: 820, height: 610) }
        let groupedHost = FloatingWorkspacePanelsHost.Coordinator(store: store, workspace: workspace)
        groupedHost.attach(to: owner)
        for _ in 0..<4 { RunLoop.current.run(until: Date().addingTimeInterval(0.025)) }
        check("groups host their members in two native windows without duplicate solo panels", groupedHost.groups.count == 2 && groupedHost.panels.isEmpty)
        check("group native tests never expose a window", groupedHost.groups.values.allSatisfy { !$0.isVisible } && !owner.isVisible)
        check("group windows support native resizing minimize and editor fullscreen", groupedHost.groups.values.allSatisfy { $0.styleMask.contains(.resizable) && $0.styleMask.contains(.miniaturizable) && $0.collectionBehavior.contains(.fullScreenAuxiliary) })
        let groupWindow = groupedHost.groups[groupA]!
        check("group geometry is clamped to a connected screen", groupWindow.frame.minX >= visibleScreen.minX - 1 && groupWindow.frame.maxX <= visibleScreen.maxX + 1 && groupWindow.frame.minY >= visibleScreen.minY - 1 && groupWindow.frame.maxY <= visibleScreen.maxY + 1)
        let groupHostView = groupWindow.contentView
        workspace.updateGroup(groupA) { $0.layout = .vertical; $0.selectedPanel = .network }
        groupedHost.synchronize()
        check("switching group layout preserves its native host", groupWindow.contentView === groupHostView)
        groupWindow.setFrameOrigin(.init(x: visibleScreen.minX + 55, y: visibleScreen.minY + 70))
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        check("group native dragging persists its shared geometry", workspace.group(groupA)?.windowGeometry?.x == visibleScreen.minX + 55 && workspace.group(groupA)?.windowGeometry?.y == visibleScreen.minY + 70)
        groupWindow.setFrameOrigin(.init(x: visibleScreen.minX + 75, y: visibleScreen.minY + 90))
        workspace.flushWindowGeometry()
        check("save flush captures group geometry before the debounce deadline", workspace.group(groupA)?.windowGeometry?.x == visibleScreen.minX + 75 && workspace.group(groupA)?.windowGeometry?.y == visibleScreen.minY + 90)
        for layout in WorkspaceGroupLayout.allCases {
            workspace.updateGroup(groupB) { $0.layout = layout }
            for width in [CGFloat(340), CGFloat(800)] {
                render(AnyView(WorkspaceWindowGroupView(workspace: workspace, groupID: groupB)), width: width, height: 430, name: "group-\(layout.rawValue)-\(Int(width))-pl", workspaceMode: false, groupMode: true)
            }
        }
        workspace.attach(.ltc, to: groupA)
        groupedHost.synchronize()
        check("attaching a docked panel updates one existing group window", groupedHost.groups.count == 2 && workspace.state(for: .ltc).location == .floating && groupedHost.panels[.ltc] == nil)
        workspace.setLocation(.network, to: .floating)
        groupedHost.synchronize()
        check("separating a member creates exactly one native solo panel", groupedHost.groups.count == 2 && groupedHost.panels.count == 1 && groupedHost.panels[.network] != nil)
        groupWindow.performClose(nil)
        for _ in 0..<4 { RunLoop.current.run(until: Date().addingTimeInterval(0.025)) }
        check("closing a group hides its window while retaining all members", workspace.group(groupA)?.hidden == true && workspace.group(groupA)?.panels == [.mixer, .ltc] && groupedHost.groups[groupA] == nil)
        workspace.updateGroup(groupA) { $0.hidden = false }
        groupedHost.synchronize()
        check("hidden group can reopen with its saved members", groupedHost.groups[groupA] != nil && groupedHost.groups.count == 2)
        let beforeProjectGeometry = workspace.group(groupA)?.windowGeometry
        let oldProjectWindow = groupedHost.groups[groupA]!
        oldProjectWindow.setFrameOrigin(.init(x: visibleScreen.minX + 105, y: visibleScreen.minY + 120))
        store.project.id = UUID()
        workspace.flushWindowGeometry()
        groupedHost.synchronize()
        check("project replacement cancels another project's pending window geometry", workspace.group(groupA)?.windowGeometry == beforeProjectGeometry && groupedHost.groups[groupA] !== oldProjectWindow)
        store.openSettings(for: .network)
        check("network panel settings opens the matching tab", store.showSettings && store.settingsSection == .network)
        store.openSettings(for: .mixer)
        check("settings navigation updates an already open sheet", store.showSettings && store.settingsSection == .switcher)
        for (panel, section) in [(WorkspacePanel.ltc, SettingsSection.ltc), (.capture, .capture), (.referenceMedia, .referenceMedia), (.cameras, .cameras), (.setlist, .project), (.inspector, .inspector), (.eventLog, .eventLog)] {
            store.openSettings(for: panel)
            check("\(panel.rawValue) opens its dedicated settings section", store.settingsSection == section)
        }
        for section in SettingsSection.allCases {
            store.settingsSection = section
            render(AnyView(SettingsView()), width: 800, height: 650, name: "settings-tab-\(section.rawValue)-pl", workspaceMode: false, settingsMode: true)
        }
        store.showSettings = false
        workspace.dissolveGroup(groupB, dock: true); groupedHost.synchronize()
        check("docking a group removes its window and restores all member docks", groupedHost.groups[groupB] == nil && workspace.state(for: .referenceMedia).location == .right && workspace.state(for: .capture).location == .right)
        groupedHost.dispose()
        check("group coordinator disposal releases native groups and solo windows", groupedHost.groups.isEmpty && groupedHost.panels.isEmpty)
        owner.close()

        // Render the actual import/attachment views in never-visible native
        // hosts. These are local drafts with synthetic scanner results: no
        // file picker, audio asset, device, network or user app is activated.
        let mediaQA = URL(fileURLWithPath: ProcessInfo.processInfo.environment["KOSA_QA_UI_DIR"] ?? "build/workspace-host-tests/media", isDirectory: true)
        try? FileManager.default.createDirectory(at: mediaQA, withIntermediateDirectories: true)
        func pump(_ host: NSView, _ window: NSWindow) {
            for _ in 0..<4 { host.layoutSubtreeIfNeeded(); window.displayIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.025)) }
        }
        func renderMedia(_ content: AnyView, language: String, size: CGSize, name: String,
                         verify: (NSHostingView<AnyView>, NSWindow) -> Void = { _, _ in }) {
            store.language = language; store.loadTranslations()
            let root = AnyView(content.environmentObject(store).environment(\.locale, Locale(identifier: language)).preferredColorScheme(.dark))
            let host = NSHostingView(rootView: root)
            host.sizingOptions = []; host.frame = .init(origin: .zero, size: size)
            let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            pump(host, window)
            check("\(name) stays in a never-visible private native host", !window.isVisible && host.frame.size == size)
            let controls = descendants(host).compactMap { $0 as? NSControl }.filter { !$0.isHidden }
            check("\(name) keeps every native control within host width", controls.allSatisfy { control in
                let rect = control.convert(control.bounds, to: host)
                return rect.width.isFinite && rect.minX >= -1 && rect.maxX <= size.width + 1
            })
            let scrolls = descendants(host).compactMap { $0 as? NSScrollView }
            check("\(name) provides reachable native content scrolling", !scrolls.isEmpty)
            check("\(name) scroll content fits its viewport width", scrolls.allSatisfy {
                guard let document = $0.documentView else { return true }
                return document.frame.width.isFinite && document.frame.width <= $0.contentView.bounds.width + 1
            })
            if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: bitmap)
                if let data = bitmap.representation(using: .png, properties: [:]) {
                    do { try data.write(to: mediaQA.appendingPathComponent(name + ".png")); check("\(name) exports the actual native rendered view", true) }
                    catch { check("\(name) exports the actual native rendered view", false) }
                } else { check("\(name) exports the actual native rendered view", false) }
            } else { check("\(name) exports the actual native rendered view", false) }
            verify(host, window)
            check("\(name) never activates a window during checks", !window.isVisible)
            window.contentView = nil; window.close()
            RunLoop.current.run(until: Date().addingTimeInterval(0.025))
        }
        func fakeInspection(_ name: String, start: Int64) -> WAVLTCInspection {
            let reference = WAVLTCReference(path: "/nonexistent/KosaEdit-fixtures/\(name).wav", channel: 0,
                frameRate: .fps25, sampleRate: 48_000, sampleCount: 960_047,
                firstDecodedFrame: start, firstSampleIndex: 23, detectedStartFrame: start)
            return .init(reference: reference, suggestedName: name, channelCount: 1, durationSeconds: 20.000979,
                durationFrames: 500, decodedFrameCount: 500, lastDecodedFrame: start + 499, lastSampleIndex: 958_103)
        }
        let existingSong = ShowScene(name: "Existing setlist song", startFrame: 5_000, durationFrames: 500)
        store.project = .init(name: "LTC WAV and independent audio", frameRate: .fps25,
            sources: [.init(id: 1, inputID: 1, name: "Camera 1")], scenes: [existingSong])
        store.sceneID = existingSong.id; store.recording = false; store.projectDocumentActivity = .idle
        for language in ["en", "pl"] {
            store.language = language; store.loadTranslations()
            // Language and workspace preferences are captured after 250 ms;
            // flush them before taking the immutable media-edit baseline.
            store.persistProjectConfiguration(markDirty: false)
            let orderedSession = WAVSongImportSession(project: store.project)
            let late = fakeInspection("Selected late first", start: 97_000)
            let earlyA = fakeInspection("Selected early A", start: 90_000)
            let middle = fakeInspection("Selected middle", start: 94_000)
            let earlyB = fakeInspection("Selected early B", start: 90_000)
            let scanResults: [WAVLTCInspection?] = [late, nil, earlyA, middle, earlyB]
            orderedSession.rows = scanResults.enumerated().map { offset, result in
                .init(url: URL(fileURLWithPath: result?.reference.path ?? "/nonexistent/Failed LTC.wav"),
                      name: result?.suggestedName ?? "Failed LTC", selectionOrder: offset,
                      startTC: result.map { Timecode.format($0.detectedStartFrame, rate: .fps25) } ?? "",
                      durationText: result.map { String($0.durationFrames) } ?? "",
                      message: result == nil ? "Synthetic scan failure" : "")
            }
            let selectionIDs = orderedSession.rows.map(\.id)
            for offset in [4, 0, 3, 2] {
                if let index = orderedSession.rows.firstIndex(where: { $0.id == selectionIDs[offset] }) {
                    orderedSession.rows[index].inspection = scanResults[offset]
                }
                orderedSession.sortDecodedRows()
            }
            check("\(language) actual WAV session sorts decoded LTC independently of scan completion",
                  orderedSession.rows.map(\.id) == [selectionIDs[2], selectionIDs[1], selectionIDs[4], selectionIDs[3], selectionIDs[0]])
            check("\(language) decoded-LTC ties retain file selection order and failed rows remain visible",
                  orderedSession.rows[1].message == "Synthetic scan failure" && orderedSession.rows.count == selectionIDs.count)
            let sortedIDs = orderedSession.rows.map(\.id)
            orderedSession.rows[4].name = "Edited later song"; orderedSession.rows[4].startTC = "01:01:00:00"; orderedSession.rows[4].durationText = "450"
            orderedSession.sortDecodedRows()
            check("\(language) repeated decoded ordering preserves native draft identities names timecodes durations and provenance",
                  orderedSession.rows.map(\.id) == sortedIDs && orderedSession.rows[4].name == "Edited later song" && orderedSession.rows[4].startTC == "01:01:00:00" && orderedSession.rows[4].durationText == "450" && orderedSession.rows[4].inspection == late)
            let beforeRejectedDraft = store.project
            check("\(language) failed LTC row prevents silent partial acceptance by the actual session", !orderedSession.accept(store: store) && store.project == beforeRejectedDraft)
            orderedSession.rows.removeAll { $0.id == selectionIDs[1] }
            do {
                let requests = try orderedSession.requests()
                check("\(language) final draft requests preserve original selection order for edited-TC ties",
                      requests.map(\.name) == ["Edited later song", "Selected early A", "Selected middle", "Selected early B"] && requests[0].startFrame == 91_500)
                check("\(language) preview sorting keeps imports draft-only and never opens LTC media", store.project == beforeRejectedDraft && store.mediaPlayer == nil && store.songAudioPlayback.player == nil)
            } catch {
                check("\(language) final draft requests preserve original selection order for edited-TC ties", false)
                check("\(language) preview sorting keeps imports draft-only and never opens LTC media", false)
            }
            let session = WAVSongImportSession(project: store.project)
            let opening = fakeInspection("01 Opening_LTC", start: 90_000)
            let finale = fakeInspection("02 Finale_LTC", start: 92_000)
            session.rows = [opening, finale].map { result in
                .init(url: URL(fileURLWithPath: result.reference.path), name: result.suggestedName,
                      startTC: Timecode.format(result.detectedStartFrame, rate: .fps25),
                      durationText: String(result.durationFrames), inspection: result)
            }
            let original = store.project
            session.rows[0].name = "Opening — edited song name"
            session.rows[0].startTC = "01:00:02:00"
            session.rows[0].durationText = "450"
            check("\(language) editing WAV import drafts leaves the project unchanged", store.project == original)
            do {
                let requests = try session.requests()
                check("\(language) preview parses editable names timecodes and plain frame durations",
                      requests.count == 2 && requests[0].name == "Opening — edited song name" && requests[0].startFrame == 90_050 && requests[0].durationFrames == 450)
                check("\(language) edited preview retains original LTC sample provenance", requests[0].inspection == opening)
            } catch { check("\(language) preview parses editable names timecodes and plain frame durations", false) }
            renderMedia(AnyView(WAVSongImportView(session: session, close: {})), language: language,
                        size: .init(width: 1_000, height: 650), name: "wav-import-\(language)") { host, window in
                let fields = descendants(host).compactMap { $0 as? NSTextField }
                check("\(language) actual WAV importer renders all six editable native fields", fields.count >= 6)
                check("\(language) actual native fields show the current local draft",
                      fields.contains { $0.stringValue == "Opening — edited song name" } &&
                      fields.contains { $0.stringValue == "01:00:02:00" } && fields.contains { $0.stringValue == "450" })
                check("\(language) rendering does not attach or play any LTC audio", store.project == original && store.mediaPlayer == nil && store.songAudioPlayback.player == nil)
                session.analyzing = true
                store.project.frameRate = .fps24
                pump(host, window)
                check("\(language) project frame-rate change cancels analysis through the actual view hook", !session.analyzing && !session.contextValid(store))
                let changed = store.project
                check("\(language) stale frame-rate preview cannot import", !session.accept(store: store) && store.project == changed)
                store.project = original; pump(host, window)
                session.analyzing = true; store.recording = true; pump(host, window)
                check("\(language) starting rehearsal REC cancels analysis through the actual view hook", !session.analyzing && !session.contextValid(store))
                check("\(language) REC prevents draft acceptance atomically", !session.accept(store: store) && store.project == original)
                store.recording = false; pump(host, window)
                session.analyzing = true; store.projectDocumentActivity = .opening; pump(host, window)
                check("\(language) project opening cancels analysis through the actual view hook", !session.analyzing && !session.contextValid(store))
                store.projectDocumentActivity = .idle; pump(host, window)
                session.analyzing = true; store.project.id = UUID(); pump(host, window)
                check("\(language) replacing the project cancels its local analysis", !session.analyzing && !session.contextValid(store))
                let replacement = store.project
                check("\(language) another project's draft cannot import", !session.accept(store: store) && store.project == replacement)
                store.project = original; pump(host, window)
                session.analyzing = true
            }
            check("\(language) removing actual import view cancels its remaining local analysis", !session.analyzing)
            check("\(language) valid local batch is accepted by the actual session", session.accept(store: store))
            let imported = store.project
            check("\(language) native-session acceptance creates both songs in one batch", imported.scenes.count == 3 && imported.scenes[1].name == "Opening — edited song name" && imported.scenes[1].startFrame == 90_050 && imported.scenes[1].durationFrames == 450)
            check("\(language) accepted LTC files remain provenance without listening paths or players", imported.scenes.suffix(2).allSatisfy { $0.ltcReference != nil && $0.audioPath == nil && $0.videoPath == nil } && store.mediaPlayer == nil && store.songAudioPlayback.player == nil)
            store.undo()
            check("\(language) one Undo removes the entire native-session WAV import batch", store.project.scenes == original.scenes)
            store.project = original; store.sceneID = existingSong.id
            store.project.scenes[0].name = "Opening"
            store.project.scenes[0].audioPath = "/nonexistent/KosaEdit-fixtures/Concert rehearsal — stereo recording.wav"
            store.project.scenes[0].audioPlaybackSource = .songAudio
            let audioProject = store.project
            let attachment = AnyView(ScrollView { SongAudioAttachmentView(sceneID: existingSong.id).padding(20) }.background(Theme.background))
            renderMedia(attachment, language: language, size: .init(width: 520, height: 330), name: "song-audio-\(language)") { _, _ in
                check("\(language) rendering music attachment leaves paths preferences and song timing unchanged", store.project == audioProject)
                check("\(language) missing fixture music renders without opening an audio player", store.mediaPlayer == nil && store.songAudioPlayback.player == nil)
            }
            store.project = original
        }
        let audioDevicesBefore = store.audioDevices
        for language in ["en", "pl"] {
            store.audioDevices = [.init(id: 95, name: "Scarlett 2i2 4th Gen · fixture", channels: 2, uid: "private-audio-fixture")]
            store.audioRecording.configuration = .init(deviceUID: "private-audio-fixture", deviceName: "Scarlett 2i2 4th Gen · fixture", channel: 0, channelCount: 2)
            let path = URL(fileURLWithPath: "/offline/KosaEdit-fixture-recording.wav")
            let request = store.audioRecording.prepareAudioRequest(url: path)
            var status = PCMRecordingStatus(); status.sessionID = request; status.url = path; status.phase = .recording
            status.sampleRate = 48_000; status.channels = 2; status.sampleFrames = 3_120_000; status.bytesWritten = 18_720_000
            status.firstSampleTimecode = "01:00:00:00"; status.clock = "Internal clock"
            store.audioRecording.acceptAudio(status, requestID: request)
            for size in [CGSize(width: 240, height: 220), CGSize(width: 680, height: 520)] {
                renderMedia(AnyView(ScrollView { AudioRecordingPanelView().padding(10) }.background(Theme.panel)), language: language,
                            size: size, name: "audio-recording-\(language)-\(Int(size.width))")
            }
            check("\(language) rendering independent audio status does not start LTC or cue REC", !store.recording && store.conductor.ltcStarts.isEmpty)
            store.audioRecording.resetDocumentContext()
        }
        store.audioDevices = audioDevicesBefore
        runWorkspaceV094NativeRegressions(store: store, folder: mediaQA) { check($0, $1) }
        runWorkspaceV095NativeRegressions(store: store, folder: mediaQA) { check($0, $1) }
        runPreferencesV097NativeRegressions(store: store, folder: URL(fileURLWithPath: ProcessInfo.processInfo.environment["KOSA_QA_UI_DIR"] ?? "build/preferences-native")) { check($0, $1) }
        print("Workspace host regression: \(checks - failures) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }
}
