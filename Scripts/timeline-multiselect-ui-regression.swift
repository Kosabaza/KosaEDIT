import AppKit
import SwiftUI

@MainActor private extension TimelineKeyboardResponder {
    func dispatchMultiselectTest(_ event: NSEvent) -> NSEvent? { handle(event) }
}
@MainActor private extension AppStore { var multiselectTestConductor: Conductor { conductor } }

/// Report visibility to the production offscreen-render suppression while
/// blocking every actual ordering route. No application activation is used.
private final class MultiselectTestWindow: NSWindow {
    var orderAttempts = 0
    override var isVisible: Bool { true }
    var physicallyVisible: Bool { super.isVisible }
    override var isKeyWindow: Bool { true }
    override var occlusionState: NSWindow.OcclusionState { [.visible] }
    override func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) { orderAttempts += 1 }
    override func orderFront(_ sender: Any?) { orderAttempts += 1 }
    override func makeKeyAndOrderFront(_ sender: Any?) { orderAttempts += 1 }
    override func beginSheet(_ sheetWindow: NSWindow, completionHandler handler: ((NSApplication.ModalResponse) -> Void)? = nil) { orderAttempts += 1 }
}
private final class TimelineDecorationRootCounter { var builds = 0 }
private struct TimelineDecorationRootProbe: View {
    let counter: TimelineDecorationRootCounter
    let activity: TimelineActivityState
    let selectedIDs: Set<UUID>
    let intervals: [UUID: TimelineOverviewDrawingCache.Interval]
    var body: some View {
        counter.builds += 1
        return TimelineOverviewActivity(activity: activity, selectedIDs: selectedIDs, intervals: intervals,
            sourceStart: 0, pixelsPerFrame: 1, pixelOrigin: 0)
    }
}

@main @MainActor private enum TimelineMultiselectUIRegression {
    static func main() {
        setbuf(stdout, nil)
        guard let namespace = Bundle.main.bundleIdentifier, namespace.hasPrefix("pl.kosa.KosaEdit.tests.TimelineMultiselect.") else { exit(2) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        defer { UserDefaults.standard.removePersistentDomain(forName: namespace) }
        UserDefaults.standard.set(false, forKey: "timeline.follow")
        var checks = 0, failures = 0
        func check(_ name: String, _ condition: @autoclosure () -> Bool) {
            checks += 1
            if condition() { print("PASS " + name) } else { failures += 1; print("FAIL " + name) }
        }
        let a = Shot(sourceID: 1, startFrame: 125, durationFrames: 75, title: "A")
        let b = Shot(sourceID: 2, startFrame: 225, durationFrames: 75, title: "B")
        let c = Shot(sourceID: 1, startFrame: 150, durationFrames: 75, route: .init(kind: .aux), title: "C")
        let d = Shot(sourceID: 2, startFrame: 10_025, durationFrames: 75, title: "D")
        let first = ShowScene(name: "First", startFrame: 100, durationFrames: 300, shots: [a, b, c])
        let second = ShowScene(name: "Second", startFrame: 10_000, durationFrames: 300, shots: [d])
        let baseline = ShowProject(name: "Private multi-select", sources: [.init(id: 1, inputID: 1, name: "One"), .init(id: 2, inputID: 2, name: "Two")], scenes: [first, second])
        let store = AppStore(initialProject: baseline)
        store.project = baseline; store.sceneID = first.id
        store.isProjectLocked = false; store.automationState = "Disarmed"
        let window = MultiselectTestWindow(contentRect: .init(x: 0, y: 0, width: 1000, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil; window.close() }
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        var host: NSHostingView<AnyView>!
        func pump() { for _ in 0..<4 { host.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(0.015)) } }
        func mount(layout: TimelineLayout, zoom: Double) -> TimelineMarqueeSelectionView? {
            window.contentView = nil
            host = NSHostingView(rootView: AnyView(CameraTimelineView(layout: layout, scope: .constant(true), zoom: .constant(zoom), allowsKeyboardNavigation: true).environmentObject(store)))
            host.sizingOptions = []; host.frame = .init(x: 0, y: 0, width: 1000, height: 700)
            window.contentView = host; pump()
            return descendants(host).compactMap { $0 as? TimelineMarqueeSelectionView }.first
        }
        func mouse(_ type: NSEvent.EventType, at point: CGPoint, in view: NSView, flags: NSEvent.ModifierFlags = [], clicks: Int = 1) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: view.convert(point, to: nil), modifierFlags: flags,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                eventNumber: 0, clickCount: clicks, pressure: type == .leftMouseUp ? 0 : 1)!
        }
        func drag(_ surface: TimelineMarqueeSelectionView, _ from: CGPoint, _ to: CGPoint, flags: NSEvent.ModifierFlags = []) {
            let initialSelection = store.selectedShotIDs
            surface.mouseDown(with: mouse(.leftMouseDown, at: from, in: surface, flags: flags))
            surface.mouseDragged(with: mouse(.leftMouseDragged, at: to, in: surface, flags: flags))
            check("marquee draws locally without publishing selection while pointer moves", surface.selectionRectangle != nil && store.selectedShotIDs == initialSelection)
            surface.mouseUp(with: mouse(.leftMouseUp, at: to, in: surface, flags: flags)); pump()
        }
        func handle(_ id: UUID, _ part: String) -> TimelineShotTrimHandleView? {
            descendants(host).compactMap { $0 as? TimelineShotTrimHandleView }.first { $0.accessibilityIdentifier() == "timeline-shot-\(id.uuidString)-\(part)" }
        }
        guard let camera = mount(layout: .cameras, zoom: 25) else { print("FAIL actual camera timeline did not mount marquee"); exit(1) }
        check("actual camera timeline geometry includes all visible original shots", Set(camera.plan.items.map(\.id)) == [a.id, b.id, c.id, d.id])
        guard let ar = camera.plan.items.first(where: { $0.id == a.id })?.rect,
              let br = camera.plan.items.first(where: { $0.id == b.id })?.rect,
              let cr = camera.plan.items.first(where: { $0.id == c.id })?.rect,
              let dr = camera.plan.items.first(where: { $0.id == d.id })?.rect else { exit(1) }
        let shotPoint = camera.convert(.init(x: ar.midX, y: ar.midY), to: camera.superview)
        check("marquee hit testing passes shot body through to its native handle", camera.hitTest(shotPoint) == nil)
        let rulerPoint = camera.convert(.init(x: 20, y: 20), to: camera.superview)
        check("marquee never intercepts ruler video waveform or marker headers", camera.hitTest(rulerPoint) == nil)
        if let native = handle(a.id, "body") {
            let point = native.convert(.init(x: native.bounds.midX, y: native.bounds.midY), to: host.superview)
            let hit = host.hitTest(point)
            check("complete mounted AppKit hierarchy delivers shot clicks to native controls under marquee", hit is TimelineShotTrimHandleView)
            let originalDoubleClick = native.onDoubleClickAnchored
            var opened = false
            native.onDoubleClickAnchored = { anchor, _ in opened = anchor === native }
            native.mouseDown(with: mouse(.leftMouseDown, at: .init(x: native.bounds.midX, y: native.bounds.midY), in: native, clicks: 2))
            check("native shot double-click retains its anchored quick-editor callback", opened)
            native.onDoubleClickAnchored = originalDoubleClick
        }
        let begin = CGPoint(x: min(ar.minX, cr.minX) - 3, y: min(ar.minY, cr.minY) - 3)
        camera.mouseDown(with: mouse(.leftMouseDown, at: begin, in: camera))
        camera.mouseDragged(with: mouse(.leftMouseDragged, at: .init(x: ar.maxX, y: ar.maxY), in: camera))
        let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 53)!
        check("Escape cancels a native marquee without selecting or changing shots", camera.handleCancelKey(escape) == nil && camera.selectionRectangle == nil && store.selectedShotIDs.isEmpty && store.project == baseline)
        camera.mouseUp(with: mouse(.leftMouseUp, at: .init(x: ar.maxX, y: ar.maxY), in: camera))
        check("mouse release after Escape cannot commit the cancelled rectangle", store.selectedShotIDs.isEmpty)
        drag(camera, begin, .init(x: max(ar.maxX, cr.maxX) + 1, y: max(ar.maxY, cr.maxY) + 1))
        check("camera-layout marquee selects original shots on multiple route rows", store.selectedShotIDs == [a.id, c.id])
        drag(camera, .init(x: max(ar.maxX, cr.maxX) + 1, y: max(ar.maxY, cr.maxY) + 1), begin)
        check("reverse-direction marquee produces the same complete selection", store.selectedShotIDs == [a.id, c.id])
        camera.mouseDown(with: mouse(.leftMouseDown, at: begin, in: camera, flags: .shift))
        camera.mouseUp(with: mouse(.leftMouseUp, at: begin, in: camera, flags: .shift)); pump()
        check("Shift-click on empty space preserves existing selection", store.selectedShotIDs == [a.id, c.id])
        camera.mouseDown(with: mouse(.leftMouseDown, at: begin, in: camera))
        camera.mouseUp(with: mouse(.leftMouseUp, at: begin, in: camera)); pump()
        check("plain click on empty space clears the complete selection", store.selectedShotIDs.isEmpty)
        let oldSession = store.documentSessionID
        let staleCommit = camera.onCommit, staleDoubleClick = camera.onDoubleClick
        store.documentSessionID = UUID(); store.shotEditorRequest = nil
        staleCommit?([a.id, b.id], a.id); staleDoubleClick?(begin)
        check("callbacks from a prior same-project document session cannot select shots or open an editor", store.selectedShotIDs.isEmpty && store.shotEditorRequest == nil)
        store.documentSessionID = oldSession; pump()
        store.setTimelineShotSelection([a.id, c.id]); pump()
        if let body = handle(b.id, "body") {
            body.mouseDown(with: mouse(.leftMouseDown, at: .init(x: body.bounds.midX, y: body.bounds.midY), in: body, flags: .shift))
            body.mouseUp(with: mouse(.leftMouseUp, at: .init(x: body.bounds.midX, y: body.bounds.midY), in: body, flags: .shift)); pump()
            check("actual native body Shift-click adds a shot without modifying timing", store.selectedShotIDs == [a.id, b.id, c.id] && store.project == baseline)
            if let fresh = handle(b.id, "body") {
                fresh.mouseDown(with: mouse(.leftMouseDown, at: .init(x: fresh.bounds.midX, y: fresh.bounds.midY), in: fresh, flags: .shift)); pump()
                check("a second Shift-click removes only that shot", store.selectedShotIDs == [a.id, c.id])
            }
        } else { check("actual native body is available", false) }
        store.clearTimelineShotSelection(); pump()
        if let body = handle(a.id, "body") {
            let start = CGPoint(x: body.bounds.midX, y: body.bounds.midY)
            body.mouseDown(with: mouse(.leftMouseDown, at: start, in: body))
            body.mouseDragged(with: mouse(.leftMouseDragged, at: .init(x: start.x + 25, y: start.y), in: body))
            body.mouseUp(with: mouse(.leftMouseUp, at: .init(x: start.x + 25, y: start.y), in: body)); pump()
            check("normal native body drag still moves the selected shot exactly one second", store.project.scenes[0].shots.first(where: { $0.id == a.id })?.startFrame == 150)
            store.undo(); pump()
        } else { check("native body available for move regression", false) }
        if let edge = handle(a.id, "end") {
            let start = CGPoint(x: edge.bounds.midX, y: edge.bounds.midY)
            edge.mouseDown(with: mouse(.leftMouseDown, at: start, in: edge))
            edge.mouseDragged(with: mouse(.leftMouseDragged, at: .init(x: start.x + 25, y: start.y), in: edge))
            edge.mouseUp(with: mouse(.leftMouseUp, at: .init(x: start.x + 25, y: start.y), in: edge)); pump()
            check("native right-edge drag still lengthens shot after multi-selection change", store.project.scenes[0].shots.first(where: { $0.id == a.id })?.durationFrames == 100)
            store.undo(); pump()
        } else { check("native right edge available for trim regression", false) }
        store.setTimelineShotSelection([a.id], primaryID: a.id); pump()
        drag(camera, .init(x: dr.minX - 3, y: dr.minY - 3), .init(x: dr.maxX + 1, y: dr.maxY + 1), flags: .shift)
        check("Shift-marquee adds a shot from a later song with different source timecode", store.selectedShotIDs == [a.id, d.id])
        let responder = TimelineKeyboardResponder(frame: .init(x: 0, y: 0, width: 10, height: 10)); responder.store = store
        host.addSubview(responder); window.makeFirstResponder(responder)
        let deletion = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 51)!
        let commandDeletion = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 51)!
        let optionDeletion = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .option, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 51)!
        let forwardDeletion = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 117)!
        let seeks = store.multiselectTestConductor.seekRequests.count
        check("timeline-focused Backspace consumes the event and deletes the complete cross-song selection", responder.dispatchMultiselectTest(deletion) == nil && !store.project.scenes.flatMap(\.shots).contains(where: { [a.id, d.id].contains($0.id) }))
        store.undo(); pump()
        check("one Undo restores both deleted shots and leaves the live clock untouched", store.project == baseline && store.multiselectTestConductor.seekRequests.count == seeks)
        check("Forward Delete shares the same selection command", TimelineKeyboardResponder.editingCommand(keyCode: 117, modifiers: []) == .deleteSelection)
        check("Cmd+Delete retains the documented default selection command", TimelineKeyboardResponder.editingCommand(keyCode: 51, modifiers: .command) == .deleteSelection)
        check("unassigned Option+Delete passes through without changing shots", TimelineKeyboardResponder.editingCommand(keyCode: 51, modifiers: .option) == nil && responder.dispatchMultiselectTest(optionDeletion) === optionDeletion && store.project == baseline)
        let field = NSTextView(frame: .init(x: 0, y: 0, width: 100, height: 30)); field.string = "Native text"
        host.addSubview(field); window.makeFirstResponder(field)
        store.setTimelineShotSelection([a.id, b.id])
        let beforeTextDelete = store.project
        check("Delete while a native text view owns focus stays with text editing and leaves shots intact", responder.dispatchMultiselectTest(deletion) === deletion && store.project == beforeTextDelete && window.firstResponder === field)
        check("Cmd+Delete while a native text view owns focus stays with text editing and leaves shots intact", responder.dispatchMultiselectTest(commandDeletion) === commandDeletion && store.project == beforeTextDelete && window.firstResponder === field)
        window.makeFirstResponder(responder)
        let remappedDelete = store.preferences.setTimelineShortcut(.init(3), for: .deleteSelection)
        check("remapping Delete releases Cmd+Delete and Forward Delete without changing shots", remappedDelete == nil && TimelineKeyboardResponder.editingCommand(keyCode: 3, modifiers: [], preferences: store.preferences.configuration) == .deleteSelection && TimelineKeyboardResponder.editingCommand(keyCode: 51, modifiers: .command, preferences: store.preferences.configuration) == nil && TimelineKeyboardResponder.editingCommand(keyCode: 117, modifiers: [], preferences: store.preferences.configuration) == nil && responder.dispatchMultiselectTest(commandDeletion) === commandDeletion && responder.dispatchMultiselectTest(forwardDeletion) === forwardDeletion && store.project == beforeTextDelete)
        store.preferences.resetTimelineShortcuts()
        store.isProjectLocked = true
        check("project lock blocks the timeline Delete command", responder.dispatchMultiselectTest(deletion) == nil && store.project == beforeTextDelete)
        store.isProjectLocked = false; store.automationState = "Armed"
        check("ARM blocks the timeline Delete command", responder.dispatchMultiselectTest(deletion) == nil && store.project == beforeTextDelete)
        if let body = handle(b.id, "body") {
            body.mouseDown(with: mouse(.leftMouseDown, at: .init(x: body.bounds.midX, y: body.bounds.midY), in: body, flags: .shift)); pump()
            check("Shift selection remains available while ARM locks editing", store.selectedShotIDs == [a.id] && store.project == beforeTextDelete)
        }
        store.automationState = "Disarmed"
        store.clearTimelineShotSelection()
        if let sequential = mount(layout: .sequential, zoom: 25) {
            let rectangles = sequential.plan.items.filter { [a.id, b.id].contains($0.id) }.map(\.rect)
            if let firstRect = rectangles.first {
                let union = rectangles.dropFirst().reduce(firstRect) { $0.union($1) }
                drag(sequential, .init(x: union.minX - 3, y: union.minY - 3), .init(x: union.maxX + 1, y: union.maxY + 1))
                check("sequential-layout marquee selects multiple cameras on the Program row", store.selectedShotIDs == [a.id, b.id])
            }
        } else { check("sequential timeline mounts marquee", false) }
        // Real native pointer routing for whole-group movement. The captured
        // preview stays local until release, then one Undo restores the group.
        store.project = baseline; store.sceneID = first.id
        store.setTimelineShotSelection([a.id, b.id], primaryID: a.id)
        _ = mount(layout: .cameras, zoom: 25)
        if let body = handle(a.id, "body") {
            let start = CGPoint(x: body.bounds.midX, y: body.bounds.midY)
            let before = store.project
            body.mouseDown(with: mouse(.leftMouseDown, at: start, in: body))
            let release = mouse(.leftMouseUp, at: .init(x: start.x + 25, y: start.y + 62), in: body)
            body.mouseDragged(with: mouse(.leftMouseDragged, at: .init(x: start.x + 25, y: start.y + 62), in: body)); pump()
            check("native group drag keeps captured multi-selection and project unchanged during preview", store.selectedShotIDs == [a.id, b.id] && store.project == before)
            body.mouseUp(with: release); pump()
            let after = store.project.scenes[0].shots
            check("native diagonal group drag shifts both shots equally and preserves cameras and routes", after.first(where: { $0.id == a.id })?.startFrame == 150 && after.first(where: { $0.id == b.id })?.startFrame == 250 && after.first(where: { $0.id == a.id })?.sourceID == a.sourceID && after.first(where: { $0.id == b.id })?.sourceID == b.sourceID && after.first(where: { $0.id == c.id }) == c)
            store.undo(); pump()
            check("one native group-drag Undo restores the complete project", store.project == before)
        } else { check("native body available for group movement", false) }
        // Modifier travels through the actual mouse event, including hidden
        // test windows; no NSApp.currentEvent shortcut is used by production.
        var rollProject = baseline
        rollProject.scenes[0].shots[1].startFrame = a.endFrame
        store.project = rollProject; store.sceneID = first.id; store.setTimelineShotSelection([a.id], primaryID: a.id)
        _ = mount(layout: .cameras, zoom: 25)
        if let edge = handle(a.id, "end") {
            let start = CGPoint(x: edge.bounds.midX, y: edge.bounds.midY), before = store.project
            edge.mouseDown(with: mouse(.leftMouseDown, at: start, in: edge, flags: .option))
            let release = mouse(.leftMouseUp, at: .init(x: start.x + 10, y: start.y), in: edge, flags: .option)
            edge.mouseDragged(with: mouse(.leftMouseDragged, at: .init(x: start.x + 10, y: start.y), in: edge, flags: .option)); pump()
            check("Option-drag rolling preview leaves the live project unchanged", store.project == before)
            edge.mouseUp(with: release); pump()
            let shots = store.project.scenes[0].shots
            check("actual Option-drag right edge rolls both adjacent shots without shifting their total span", shots[0].endFrame == 210 && shots[1].startFrame == 210 && shots[1].endFrame == 275 && shots[0].startFrame == 125 && shots[2] == c)
            store.undo(); pump()
            check("one rolling-drag Undo restores both neighbouring shots", store.project == before)
        } else { check("native edge available for rolling cut", false) }
        store.project = rollProject; store.sceneID = first.id
        store.setTimelineLaneLocked(true, sourceID: 1, route: a.route)
        if let locked = mount(layout: .cameras, zoom: 25) {
            check("locked lane stays visible and selectable but omits trim handles", locked.plan.items.contains(where: { $0.id == a.id }) && handle(a.id, "end") == nil && handle(a.id, "body") != nil)
            let before = store.project
            store.setTimelineShotSelection([a.id, b.id], primaryID: b.id)
            if let body = handle(b.id, "body") {
                let start = CGPoint(x: body.bounds.midX, y: body.bounds.midY)
                body.mouseDown(with: mouse(.leftMouseDown, at: start, in: body))
                body.mouseDragged(with: mouse(.leftMouseDragged, at: .init(x: start.x + 20, y: start.y), in: body))
                body.mouseUp(with: mouse(.leftMouseUp, at: .init(x: start.x + 20, y: start.y), in: body)); pump()
                check("a group containing a locked lane rejects movement without partial edits", store.project == before)
            }
        } else { check("locked-lane camera timeline mounts", false) }
        store.setTimelineLaneHidden(true, sourceID: 1, route: a.route)
        if let filtered = mount(layout: .cameras, zoom: 25) {
            check("hidden camera-output lane removes only that lane from visible geometry", !filtered.plan.items.contains(where: { $0.id == a.id }) && filtered.plan.items.contains(where: { $0.id == b.id }) && filtered.plan.items.contains(where: { $0.id == c.id }))
            check("hiding a lane preserves all automation shots and their enabled flags", store.project.scenes[0].shots == rollProject.scenes[0].shots)
        } else { check("filtered camera timeline mounts", false) }
        // Dense overview: exact original geometry must not inflate a 0.1px
        // interval to an eight-pixel representative and select its neighbours.
        let dense = (0..<1000).map { Shot(sourceID: 1, startFrame: Int64($0 * 10), durationFrames: 5, title: "Dense \($0)") }
        let denseSong = ShowScene(name: "Dense", startFrame: 0, durationFrames: 10_000, shots: dense)
        store.project = .init(name: "Dense selection", sources: baseline.sources, scenes: [denseSong]); store.sceneID = denseSong.id
        if let overview = mount(layout: .cameras, zoom: 0.5), let rectangle = overview.plan.items.first(where: { $0.id == dense[500].id })?.rect {
            check("dense marquee retains every original shot ID", overview.plan.items.count == 1000)
            check("dense selection uses true subpixel duration rather than minimum native handle width", abs(rectangle.width - 0.1) < 0.0001)
            let selection = CGRect(x: rectangle.minX + 0.001, y: rectangle.minY, width: rectangle.width - 0.002, height: rectangle.height)
            check("dense exact rectangle intersects its original shot without adjacent density-bin shots", overview.plan.intersecting(selection) == [dense[500].id])
            let surface = descendants(host).compactMap { $0 as? TimelineOverviewHitSurfaceView }.first
            if let surface {
                let data = TimelineRenderData(project: store.project, sceneID: denseSong.id, wholeSetlist: true, cameras: true)
                let lane = data.lanes.first!
                TimelineOverviewInteraction.tap(100.01, doubleClick: false, store: store, lane: lane, scene: denseSong, xRange: 0..<200, pixelsPerSecond: 0.5, data: data)
                TimelineOverviewInteraction.tap(100.21, doubleClick: false, store: store, lane: lane, scene: denseSong, xRange: 0..<200, pixelsPerSecond: 0.5, data: data, extending: true)
                check("dense overview Shift selection resolves original indexed shots", store.selectedShotIDs == [dense[500].id, dense[501].id])
                check("actual overview native surface has a modifier-aware callback", surface.onTapWithModifiers != nil)
            } else { check("dense overview exposes its native hit surface", false) }
        } else { check("dense timeline mounts original geometry", false) }
        let decorationIDs = (0..<20).map { _ in UUID() }
        let decorationIntervals = Dictionary(uniqueKeysWithValues: decorationIDs.enumerated().map {
            ($0.element, TimelineOverviewDrawingCache.Interval(start: Int64($0.offset * 10), end: Int64($0.offset * 10 + 8)))
        })
        var globalSelection = Set((0..<64_000).map { _ in UUID() }); globalSelection.insert(decorationIDs[0])
        let localPlan = TimelineOverviewSelectionPlan(selectedIDs: globalSelection, intervals: decorationIntervals)
        check("overview decoration projects 64,000 off-lane selected IDs to one local interval", localPlan.selectedIDs == [decorationIDs[0]] && localPlan.selectedIntervals.count == 1)
        check("dynamic activity omits red outline over a selected white outline", localPlan.activeIntervals([decorationIDs[0], decorationIDs[1]]).count == 1)
        let perfStart = ProcessInfo.processInfo.systemUptime
        var rendered = 0
        for _ in 0..<10_000 { rendered += localPlan.activeIntervals([decorationIDs[0], decorationIDs[1]]).count }
        let elapsed = ProcessInfo.processInfo.systemUptime - perfStart
        check("10,000 activity projections remain bounded by active IDs despite 64,000 off-lane selections", rendered == 10_000 && elapsed < 1)
        print(String(format: "METRIC local overview activity 10000 updates / 64000 off-lane selected IDs: %.3f ms", elapsed * 1000))
        let counter = TimelineDecorationRootCounter(), decorationActivity = TimelineActivityState()
        let decorationHost = NSHostingView(rootView: TimelineDecorationRootProbe(counter: counter, activity: decorationActivity,
            selectedIDs: globalSelection, intervals: decorationIntervals))
        decorationHost.frame = .init(x: 0, y: 0, width: 300, height: 62); decorationHost.sizingOptions = []
        window.contentView = decorationHost; decorationHost.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        let initialRoots = counter.builds
        for cut in 0..<100 {
            decorationActivity.update([decorationIDs[cut % decorationIDs.count]])
            decorationHost.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(0.001))
        }
        check("100 actual native overview activity cuts do not rebuild hosted content with 64,000 off-lane selections", initialRoots > 0 && counter.builds == initialRoots)
        check("isolated UI never ordered a window or attempted a sheet", !window.physicallyVisible && window.orderAttempts == 0)
        print("\(checks) timeline multi-selection UI checks; \(failures) failures")
        exit(failures == 0 ? 0 : 1)
    }
}
