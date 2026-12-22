import AppKit
import SwiftUI

/// A dispatch receipt after super.sendEvent also acknowledges keys consumed by
/// production local monitors, while preserving the native application's path.
final class TimelineDispatchReceiptApplication: NSApplication {
    var onEventDispatched: ((NSEvent) -> Void)?
    override func sendEvent(_ event: NSEvent) {
        super.sendEvent(event)
        onEventDispatched?(event)
    }
}
private extension TimelineShotTrimHandleView {
    var hasPointerCaptureForRegression: Bool { origin != nil }
}

/// The outer sheet host observes the store too: an environment-object update
/// inside CameraTimeline alone cannot invalidate an unobserved sheet modifier.
private struct TimelineMouseRoutingHost: View {
    @ObservedObject var store: AppStore
    let layout: TimelineLayout
    let whole: Bool
    let zoom: Double
    let live: Bool
    var body: some View {
        CameraTimelineView(layout: layout, scope: .constant(whole), zoom: .constant(zoom), allowsKeyboardNavigation: true)
            .environmentObject(store)
            .sheet(item: Binding(get: { live ? store.shotEditorRequest : nil }, set: { if live { store.shotEditorRequest = $0 } })) { request in
                ShotEditorView(request: request).environmentObject(store)
            }
    }
}

private final class TimelineMouseRoutingWindow: NSWindow {
    var forceInactiveActivationClick = false
    override var isKeyWindow: Bool { forceInactiveActivationClick ? false : super.isKeyWindow }
    override func sendEvent(_ event: NSEvent) {
        if ProcessInfo.processInfo.environment["KOSA_TIMELINE_MOUSE_TRACE"] == "1", [.leftMouseDown, .leftMouseDragged, .leftMouseUp].contains(event.type) {
            print("MOUSE_TRACE window \(event.type) key=\(isKeyWindow) point=\(event.locationInWindow) hit=\(String(describing: contentView?.hitTest(contentView?.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow)))")
        }
        super.sendEvent(event)
    }
}

/// Real event dispatch through the complete CameraTimeline/SmoothTimeline host.
/// Each visible fixture is private and uses inert hardware/network adapters.
@MainActor func runTimelineMouseRoutingRegression(store: AppStore, check: (String, Bool) -> Void, folder: URL) {
    let original = store.project, originalScene = store.sceneID, originalSelection = store.selectedShotID, originalAutomation = store.automationState
    defer { store.project = original; store.sceneID = originalScene; store.selectedShotID = originalSelection; store.automationState = originalAutomation }
    UserDefaults.standard.set(false, forKey: "timeline.follow")
    UserDefaults.standard.set(false, forKey: "timeline.beatSnap")
    UserDefaults.standard.set(false, forKey: "timeline.magnet")
    UserDefaults.standard.set(false, forKey: "timeline.playheadSnap")
    var expectedEvent: NSEvent?
    var expectedEventDelivered = false
    guard let receiptApplication = NSApp as? TimelineDispatchReceiptApplication else { check("native dispatch receipt application is installed", false); return }
    receiptApplication.onEventDispatched = { event in
        if let expectedEvent, event.type == expectedEvent.type, event.windowNumber == expectedEvent.windowNumber,
           abs(event.timestamp - expectedEvent.timestamp) < 0.000_001 { expectedEventDelivered = true }
    }
    defer { receiptApplication.onEventDispatched = nil }
    func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    let cases: [(String, Double, TimelineLayout, Bool)] = [
        ("normal camera lanes", 25, .cameras, false), ("normal Edit track", 25, .sequential, false),
        ("low-zoom camera lanes", 3.75, .cameras, false), ("low-zoom Edit track", 3.75, .sequential, false),
        ("low-zoom Director whole setlist", 3.75, .sequential, true),
        ("full-song 0.1 camera lanes", 0.1, .cameras, false), ("full-song 0.1 Edit track", 0.1, .sequential, false),
        ("full-song 0.1 whole setlist", 0.1, .sequential, true)
    ]
    let liveCase = ProcessInfo.processInfo.environment["KOSA_TIMELINE_MOUSE_LIVE_CASE"]
    for (name, zoom, layout, whole) in cases where liveCase == nil || liveCase == name {
        let start: Int64 = zoom >= 4 ? 100 : zoom >= 1 ? 250 : 2500
        let duration: Int64 = zoom >= 4 ? 200 : zoom >= 1 ? 2500 : 40_000
        let nextStart: Int64 = zoom >= 4 ? 400 : zoom >= 1 ? 3200 : 50_000
        let previousEnd: Int64 = zoom >= 4 ? 70 : zoom >= 1 ? 150 : 1500
        let sceneDuration: Int64 = zoom >= 4 ? 1000 : zoom >= 1 ? 12_000 : 200_000
        let base: Int64 = whole ? 90_000 : 0
        let shot = Shot(sourceID: 1, startFrame: base + start, durationFrames: duration, title: "Routing shot")
        let previous = Shot(sourceID: 2, startFrame: base, durationFrames: previousEnd)
        let next = Shot(sourceID: 2, startFrame: base + nextStart, durationFrames: 100)
        let preview = Shot(sourceID: 1, startFrame: base, durationFrames: sceneDuration, route: .init(kind: .preview))
        let aux = Shot(sourceID: 1, startFrame: base, durationFrames: sceneDuration, route: .init(kind: .aux))
        let song = ShowScene(name: "Real mouse path", startFrame: base, durationFrames: sceneDuration, shots: [previous, shot, next, preview, aux])
        let preceding = ShowScene(name: "Before this song", startFrame: 0, durationFrames: 250)
        let owner = whole ? 1 : 0
        store.project = .init(sources: [.init(id: 1, inputID: 1, name: "CAM 1"), .init(id: 2, inputID: 2, name: "CAM 2")], scenes: whole ? [preceding, song] : [song])
        store.project.settings.autoScene = false; store.project.settings.editWhileArmed = false
        store.resetInterfaceUndoHistory()
        store.automationState = "Disarmed"; store.sceneID = whole ? preceding.id : song.id; store.selectedShotID = nil
        store.playing = false; store.ltcActive = false; store.recording = false
        store.playback.apply(.init(frame: whole ? 0 : start, receivedLTCFrame: nil, sampledAt: ProcessInfo.processInfo.systemUptime, receivedLTCSampledAt: nil, running: false, rate: .fps25))
        store.persistProjectConfiguration(markDirty: false)
        let live = ProcessInfo.processInfo.environment["KOSA_TIMELINE_MOUSE_LIVE"] == "1"
        let host = NSHostingView(rootView: TimelineMouseRoutingHost(store: store, layout: layout, whole: whole, zoom: zoom, live: live))
        host.sizingOptions = []
        let window = TimelineMouseRoutingWindow(contentRect: .init(x: 100, y: 100, width: 1000, height: 640), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.title = "KosaEdit QA — isolated mouse routing — " + name; window.contentView = host
        window.makeKeyAndOrderFront(nil); window.orderFrontRegardless(); NSApp.activate(ignoringOtherApps: true)
        func settle(_ time: Double = 0.12) {
            let deadline = Date().addingTimeInterval(time)
            repeat {
                host.layoutSubtreeIfNeeded(); window.displayIfNeeded()
                if let queued = NSApp.nextEvent(matching: .any, until: min(deadline, Date().addingTimeInterval(0.002)), inMode: .default, dequeue: true) { NSApp.sendEvent(queued) }
                RunLoop.current.run(until: min(deadline, Date().addingTimeInterval(0.002)))
            } while Date() < deadline
            host.layoutSubtreeIfNeeded()
        }
        func views() -> [TimelineShotTrimHandleView] { descendants(host).compactMap { $0 as? TimelineShotTrimHandleView } }
        func grips() -> [TimelineShotTrimHandleView] { views().filter(\.resizing) }
        func pointer(_ view: NSView) -> CGPoint { view.convert(.init(x: view.bounds.midX, y: view.bounds.midY), to: nil) }
        func target(_ end: Bool) -> TimelineShotTrimHandleView? {
            grips().first { $0.accessibilityIdentifier() == "timeline-shot-\(shot.id.uuidString)-\(end ? "end" : "start")" }
        }
        var allPostedEventsDelivered = true
        func dispatchPosted(_ event: NSEvent, semanticReceipt: (() -> Bool)? = nil) {
            expectedEvent = event; expectedEventDelivered = false
            NSApp.postEvent(event, atStart: false)
            let deadline = Date().addingTimeInterval(1)
            repeat {
                if let queued = NSApp.nextEvent(matching: .any, until: min(deadline, Date().addingTimeInterval(0.01)), inMode: .default, dequeue: true) { NSApp.sendEvent(queued) }
                RunLoop.current.run(until: min(deadline, Date().addingTimeInterval(0.001)))
            } while !expectedEventDelivered && semanticReceipt?() != true && Date() < deadline
            let delivered = expectedEventDelivered || semanticReceipt?() == true
            allPostedEventsDelivered = allPostedEventsDelivered && delivered
            if !delivered { print("EVENT_TIMEOUT \(name) type=\(event.type) timestamp=\(event.timestamp)") }
            expectedEvent = nil
        }
        func send(_ type: NSEvent.EventType, _ location: CGPoint, clicks: Int = 1) {
            let event = NSEvent.mouseEvent(with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: clicks, pressure: type == .leftMouseUp ? 0 : 1)!
            dispatchPosted(event)
        }
        func key(_ code: UInt16, text: String = "") {
            window.makeKey(); NSApp.activate(ignoringOtherApps: true)
            let activationDeadline = Date().addingTimeInterval(0.5)
            repeat { settle(0.01) } while (!window.isKeyWindow || !NSApp.isActive) && Date() < activationDeadline
            print("KEY_TRACE \(name) code=\(code) key=\(window.isKeyWindow) active=\(NSApp.isActive) responder=\(String(describing: window.firstResponder.map { String(describing: type(of: $0)) }))")
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!
            let shuttles = store.interfaceTestConductor.shuttleRequests.count, pauses = store.interfaceTestConductor.pauseRequests.count, seeks = store.interfaceTestConductor.seekRequests.count
            let captures = views().filter(\.hasPointerCaptureForRegression)
            // NSApplication can consume keyDown in a local monitor before
            // sendEvent returns a queue item. Observe its actual inert adapter
            // receipt without reposting; final assertions still require +1.
            let receipt: (() -> Bool)?
            switch code {
            case 37, 38: receipt = { store.interfaceTestConductor.shuttleRequests.count > shuttles }
            case 40: receipt = { store.interfaceTestConductor.pauseRequests.count > pauses }
            case 123, 124, 125, 126: receipt = { store.interfaceTestConductor.seekRequests.count > seeks }
            case 53: receipt = captures.isEmpty ? nil : { captures.allSatisfy { !$0.hasPointerCaptureForRegression } }
            default: receipt = nil
            }
            dispatchPosted(event, semanticReceipt: receipt)
            print("KEY_RESULT \(name) code=\(code) shuttleDelta=\(store.interfaceTestConductor.shuttleRequests.count - shuttles) pauseDelta=\(store.interfaceTestConductor.pauseRequests.count - pauses) seekDelta=\(store.interfaceTestConductor.seekRequests.count - seeks) key=\(window.isKeyWindow) responder=\(String(describing: window.firstResponder)) navigate=\(store.canNavigateTimeline)")
            let release = NSEvent.keyEvent(with: .keyUp, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!
            dispatchPosted(release)
        }
        func drag(_ view: NSView, delta: Double, vertical: Double = 0) {
            // A prior gesture can rebuild its native surface. A real pointer
            // hits the current view, rather than a retained detached test view.
            let identifier = view.accessibilityIdentifier()
            let current = views().first(where: { $0.accessibilityIdentifier() == identifier }) ?? view
            let down = pointer(current); send(.leftMouseDown, down); settle()
            send(.leftMouseDragged, .init(x: down.x + delta, y: down.y - vertical)); settle()
            send(.leftMouseUp, .init(x: down.x + delta, y: down.y - vertical)); settle()
        }
        settle(0.4); store.persistProjectConfiguration(markDirty: false)
        let baseline = store.project, clock = store.playback.sample, seeks = store.interfaceTestConductor.seekRequests.count
        check(name + " exposes actual shot trim grips without a zoom cutoff", grips().count >= 2)
        guard let right = target(true) else { window.close(); continue }
        let down = pointer(right), count = store.interfaceUndoCount
        let hit = host.hitTest(host.superview?.convert(down, from: nil) ?? down)
        check(name + " full native hierarchy hits end grip", hit === right)
        if ProcessInfo.processInfo.environment["KOSA_TIMELINE_MOUSE_LIVE"] == "1" {
            let clipboard = NSPasteboard(name: .init("pl.kosa.KosaEdit.tests.LiveClipboard." + UUID().uuidString))
            for responder in descendants(host).compactMap({ $0 as? TimelineKeyboardResponder }) { responder.editingPasteboard = clipboard }
            let oldMenu = NSApp.mainMenu, menu = NSMenu()
            let appItem = menu.addItem(withTitle: "KosaEdit Mouse QA", action: nil, keyEquivalent: ""); appItem.submenu = NSMenu(title: "KosaEdit Mouse QA")
            let quit = appItem.submenu!.addItem(withTitle: "Quit QA", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"); quit.target = NSApp
            let editItem = menu.addItem(withTitle: "Edit", action: nil, keyEquivalent: ""); editItem.submenu = NSMenu(title: "Edit")
            editItem.submenu!.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
            editItem.submenu!.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
            NSApp.mainMenu = menu
            defer { NSApp.mainMenu = oldMenu; clipboard.releaseGlobally() }
            print("MOUSE_LIVE_READY bundle=\(Bundle.main.bundlePath) key=\(window.isKeyWindow) active=\(NSApp.isActive) fixture=\(name) windowGlobalFrame=\(window.frame) screen=\(String(describing: window.screen?.frame)) shotEndGlobal=\(window.convertPoint(toScreen: down))")
            var previousState = ""
            while !FileManager.default.fileExists(atPath: "/tmp/kosa-timeline-mouse-stop") {
                if let queued = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.05), inMode: .default, dequeue: true) { NSApp.sendEvent(queued) }
                RunLoop.current.run(until: Date().addingTimeInterval(0.005))
                let value = store.project.scenes[owner].shots[1]
                let state = "MOUSE_LIVE_STATE duration=\(value.durationFrames) start=\(value.startFrame) undo=\(store.interfaceUndoCount) key=\(window.isKeyWindow) active=\(NSApp.isActive) source=\(value.sourceID) route=\(value.route.label) shots=\(store.project.scenes[owner].shots.count) copied=\(clipboard.data(forType: AppStore.timelineShotPasteboardType) != nil) editor=\(store.shotEditorRequest != nil) frame=\(store.playback.sample.displayFrame(at: ProcessInfo.processInfo.systemUptime))"
                if state != previousState { print(state); previousState = state }
            }
            window.close(); return
        }
        window.forceInactiveActivationClick = true
        send(.leftMouseDown, down)
        window.forceInactiveActivationClick = false; settle()
        check(name + " first activation click claims timeline keyboard focus", window.firstResponder is TimelineKeyboardResponder)
        check(name + " selects previously unselected shot at mouse down", store.selectedShotID == shot.id)
        let originalLeft = target(false)?.convert(target(false)!.bounds, to: host).minX ?? -1000
        send(.leftMouseDragged, .init(x: down.x + 20, y: down.y)); settle()
        check(name + " previews without project mutation", store.project == baseline)
        check(name + " end preview keeps its left edge fixed", abs((target(false)?.convert(target(false)!.bounds, to: host).minX ?? -1000) - originalLeft) < 0.5)
        send(.leftMouseDragged, .init(x: down.x + 40, y: down.y)); settle()
        send(.leftMouseUp, .init(x: down.x + 40, y: down.y)); settle()
        let delta = Int64((40 / zoom * 25).rounded())
        let resized = store.project.scenes[owner].shots[1]
        print("DRAG_TRACE \(name) scenes=\(store.project.scenes.count) shots=\(store.project.scenes.map { $0.shots.count }) undo=\(store.interfaceUndoCount) duration=\(resized.durationFrames) error=\(store.errorMessage ?? "none")")
        check(name + " routed right drag commits the exact frame length", resized.startFrame == shot.startFrame && resized.endFrame == min(base + nextStart, shot.endFrame + delta))
        check(name + " creates exactly one Undo entry", store.interfaceUndoCount == count + 1)
        check(name + " keeps Preview AUX previous song and clock unchanged", store.project.scenes[owner].shots[3] == preview && store.project.scenes[owner].shots[4] == aux && (!whole || store.project.scenes[0] == preceding) && store.sceneID == (whole ? preceding.id : song.id) && store.playback.sample == clock && store.interfaceTestConductor.seekRequests.count == seeks)
        store.undo(); settle(); check(name + " one Undo restores complete drag", store.project == baseline)
        store.redo(); settle(); check(name + " one Redo restores final length", store.project.scenes[owner].shots[1] == resized)
        store.undo(); settle()
        if let left = target(false) {
            drag(left, delta: -40)
            check(name + " routed left drag preserves end and prevents previous-shot overlap", store.project.scenes[owner].shots[1].startFrame == max(base + previousEnd, shot.startFrame - delta) && store.project.scenes[owner].shots[1].endFrame == shot.endFrame)
            store.undo(); settle()
        }
        if let edge = target(true) {
            drag(edge, delta: 1000)
            check(name + " mouse resize clamps at next same-output shot", store.project.scenes[owner].shots[1].endFrame == base + nextStart)
            store.undo(); settle()
        }
        let currentBody = views().first { $0.accessibilityIdentifier() == "timeline-shot-\(shot.id.uuidString)-body" }
        let bodyPoint = currentBody.map(pointer) ?? CGPoint(x: -1000, y: -1000)
        let bodyHit = host.hitTest(host.superview?.convert(bodyPoint, from: nil) ?? bodyPoint) as? TimelineShotTrimHandleView
        check(name + " body uses a native move target instead of competing parent gestures", bodyHit === currentBody && bodyHit?.resizing == false)
        if let bodyHit {
            drag(bodyHit, delta: 1)
            check(name + " body click jitter does not accidentally move the shot", store.project == baseline)
            drag(bodyHit, delta: 10)
            let bodyDelta = Int64((10 / zoom * 25).rounded())
            print("MOVE_RESULT \(name) actual=\(store.project.scenes[owner].shots[1].startFrame) expected=\(shot.startFrame + bodyDelta) duration=\(store.project.scenes[owner].shots[1].durationFrames) viewAttached=\(bodyHit.window === window) error=\(store.errorMessage ?? "none")")
            check(name + " body drag moves shot without changing duration", store.project.scenes[owner].shots[1].startFrame == shot.startFrame + bodyDelta && store.project.scenes[owner].shots[1].durationFrames == duration)
            store.undo(); settle()
            if let moving = views().first(where: { $0.accessibilityIdentifier() == "timeline-shot-\(shot.id.uuidString)-body" }) {
                let countBefore = store.interfaceUndoCount
                drag(moving, delta: 0, vertical: 62)
                if layout == .cameras {
                    check(name + " routed vertical body drag changes camera while preserving output and time", store.project.scenes[owner].shots[1].sourceID == 2 && store.selectedSourceID == 2 && store.project.scenes[owner].shots[1].route == shot.route && store.project.scenes[owner].shots[1].startFrame == shot.startFrame && store.project.scenes[owner].shots[1].durationFrames == shot.durationFrames)
                    check(name + " changing camera creates exactly one Undo step", store.interfaceUndoCount == countBefore + 1)
                    store.undo(); settle()
                    check(name + " Undo restores the complete vertical camera assignment", store.project == baseline)
                } else { check(name + " output-oriented Edit track does not change cameras by vertical dragging", store.project == baseline) }
            }
        }
        UserDefaults.standard.set(true, forKey: "timeline.playheadSnap"); settle(0.5)
        let cursorTarget = shot.endFrame + max(1, (base + nextStart - shot.endFrame) / 2)
        store.playback.setFrame(cursorTarget); settle()
        if let edge = target(true) {
            drag(edge, delta: Double(cursorTarget - shot.endFrame) / 25 * zoom - 3)
            print("SNAP_RESULT \(name) actual=\(store.project.scenes[owner].shots[1].endFrame) expected=\(cursorTarget) sourceFrame=\(store.playback.sample.frame) flag=\(UserDefaults.standard.bool(forKey: "timeline.playheadSnap")) error=\(store.errorMessage ?? "none")")
            check(name + " right edge snaps exactly to the playhead even with neighbour magnet disabled", store.project.scenes[owner].shots[1].endFrame == cursorTarget)
            store.undo(); settle()
        }
        UserDefaults.standard.set(false, forKey: "timeline.playheadSnap"); settle(0.3)
        if let edge = target(true) {
            let preCancelProject = store.project, preCancelUndo = store.interfaceUndoCount
            if preCancelProject != baseline {
                let oldSettings = baseline.applicationSettings ?? [:], currentSettings = preCancelProject.applicationSettings ?? [:]
                let keys = Set(oldSettings.keys).union(currentSettings.keys).filter { oldSettings[$0] != currentSettings[$0] }.sorted()
                print("ESCAPE_PHASE_DIFF \(name) scenesUnchanged=\(preCancelProject.scenes == baseline.scenes) sourcesUnchanged=\(preCancelProject.sources == baseline.sources) automationUnchanged=\(preCancelProject.settings == baseline.settings) settingsKeys=\(keys)")
            }
            let cancel = pointer(edge); send(.leftMouseDown, cancel); send(.leftMouseDragged, .init(x: cancel.x + 15, y: cancel.y)); settle()
            key(53); send(.leftMouseUp, .init(x: cancel.x + 15, y: cancel.y)); settle()
            check(name + " event-routed Escape cancels native preview", store.project == preCancelProject && store.interfaceUndoCount == preCancelUndo)
            let shuttle = store.interfaceTestConductor.shuttleRequests.count
            key(37, text: "l")
            check(name + " L remains available after resizing and Escape", store.interfaceTestConductor.shuttleRequests.count == shuttle + 1)
            let pauses = store.interfaceTestConductor.pauseRequests.count; key(40, text: "k")
            check(name + " K remains available after mouse input", store.interfaceTestConductor.pauseRequests.count == pauses + 1)
            let navigation = store.interfaceTestConductor.seekRequests.count; key(124)
            check(name + " Right arrow remains available after mouse input", store.interfaceTestConductor.seekRequests.count == navigation + 1)
            let editPoint = pointer(edge); send(.leftMouseDown, editPoint, clicks: 2); send(.leftMouseUp, editPoint, clicks: 2); settle()
            check(name + " double-click edge opens correct anchored quick editor", TimelineQuickShotEditorPresenter.shared.activeRequest?.original?.id == shot.id && TimelineQuickShotEditorPresenter.shared.activeRequest?.sceneID == song.id && TimelineQuickShotEditorPresenter.shared.popover?.isShown == true && store.shotEditorRequest == nil)
            TimelineQuickShotEditorPresenter.shared.close(); settle()
        }
        store.automationState = "Armed"; settle()
        check(name + " ARM lock removes native resize targets", grips().isEmpty)
        store.project.settings.editWhileArmed = true; settle(0.4); store.persistProjectConfiguration(markDirty: false)
        if let edge = target(true) {
            drag(edge, delta: 10)
            check(name + " explicit edit-while-armed permits real mouse resize", store.project.scenes[owner].shots[1].durationFrames > duration && store.isArmed)
            store.undo(); settle()
        } else { check(name + " explicit edit-while-armed restores resize targets", false) }
        store.automationState = "Disarmed"; settle()
        UserDefaults.standard.set(true, forKey: "timeline.magnet"); settle(0.4); store.persistProjectConfiguration(markDirty: false)
        if let edge = target(true) {
            drag(edge, delta: Double(nextStart - start - duration) / 25 * zoom - 4)
            check(name + " native end drag magnet snaps across camera neighbours", store.project.scenes[owner].shots[1].endFrame == base + nextStart)
            store.undo(); settle()
        }
        UserDefaults.standard.set(false, forKey: "timeline.magnet")
        check(name + " every posted event is dispatched before its result assertion", allPostedEventsDelivered)
        if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("timeline-mouse-" + name.replacingOccurrences(of: " ", with: "-") + ".png"))
        }
        window.contentView = nil; window.close()
    }
    if liveCase == nil || liveCase == "Program Preview zoom alignment" {
        runTimelineZoomAlignmentRegression(store: store, check: check, folder: folder)
    }
}

/// Compare actual AppKit trim surfaces with the document's time coordinates.
/// Unlike a mathematical projection check, this catches SwiftUI centering an
/// oversized, long-duration shot differently in each Program/Preview/AUX row.
@MainActor private func runTimelineZoomAlignmentRegression(store: AppStore, check: (String, Bool) -> Void, folder: URL) {
    func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    let base: Int64 = 90_000
    let routes: [SwitcherRoute] = [.init(), .init(kind: .preview), .init(kind: .aux)]
    let durations: [Int64] = [2_500, 5_000, 3_750]
    let starts: [Int64] = [250, 6_000]
    let shots = starts.flatMap { start in
        routes.enumerated().map { index, route in
            Shot(sourceID: 1, startFrame: base + start, durationFrames: durations[index], route: route,
                 title: "Aligned \(route.label) at \(start)")
        }
    }
    let song = ShowScene(name: "Long Program Preview AUX shots", startFrame: base, durationFrames: 12_000, shots: shots)
    let preceding = ShowScene(name: "Previous song with a timecode gap", startFrame: 1_000, durationFrames: 500)
    store.project = .init(sources: [.init(id: 1, inputID: 1, name: "Alignment camera")], scenes: [preceding, song])
    store.project.settings.autoScene = false
    store.sceneID = song.id; store.selectedShotID = nil; store.automationState = "Disarmed"
    store.playing = false; store.ltcActive = false; store.recording = false
    store.playback.apply(.init(frame: base, receivedLTCFrame: nil, sampledAt: ProcessInfo.processInfo.systemUptime,
                               receivedLTCSampledAt: nil, running: false, rate: .fps25))
    store.persistProjectConfiguration(markDirty: false)
    let baseline = store.project, clock = store.playback.sample
    let initialSeeks = store.interfaceTestConductor.seekRequests.count
    let host = NSHostingView(rootView: TimelineMouseRoutingHost(store: store, layout: .sequential, whole: false, zoom: 5, live: false))
    host.sizingOptions = []
    let window = TimelineMouseRoutingWindow(contentRect: .init(x: 100, y: 100, width: 1000, height: 640),
                                           styleMask: [.titled, .closable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.title = "KosaEdit QA — Program Preview zoom alignment"; window.contentView = host
    window.makeKeyAndOrderFront(nil); window.orderFrontRegardless(); NSApp.activate(ignoringOtherApps: true)
    defer { window.contentView = nil; window.close() }
    func settle(_ time: Double = 0.12) {
        let deadline = Date().addingTimeInterval(time)
        repeat {
            host.layoutSubtreeIfNeeded(); window.displayIfNeeded()
            RunLoop.current.run(until: min(deadline, Date().addingTimeInterval(0.002)))
        } while Date() < deadline
        host.layoutSubtreeIfNeeded()
    }
    settle(0.4)
    guard let scroll = descendants(host).compactMap({ $0 as? NSScrollView }).first(where: { $0.hasHorizontalScroller }),
          let document = scroll.documentView else { check("zoom alignment mounts the actual native timeline document", false); return }
    let phases: [(Double, Int64)] = [(5, 250), (25, 250), (70, 250), (TimelineZoom.maximum, 250), (70, 6_000), (25, 6_000), (5, 6_000), (25, 250)]
    let additionalPhases: [(Double, Int64)] = [(25, 250), (70, 6_000)]
    let configurations: [(TimelineLayout, Bool, [(Double, Int64)])] = [
        (.sequential, false, phases), (.cameras, false, additionalPhases),
        (.sequential, true, additionalPhases), (.cameras, true, additionalPhases)
    ]
    for (layout, whole, currentPhases) in configurations {
      for (phase, item) in currentPhases.enumerated() {
        let (zoom, start) = item
        host.rootView = TimelineMouseRoutingHost(store: store, layout: layout, whole: whole, zoom: zoom, live: false)
        settle(0.2)
        let visualOffset = whole ? preceding.durationFrames : 0
        let expectedStart = Double(visualOffset + start) / 25 * zoom
        let target = max(0, expectedStart - 120)
        scroll.contentView.scroll(to: .init(x: target, y: 0)); scroll.reflectScrolledClipView(scroll.contentView)
        settle(0.2)
        let surfaces = descendants(host).compactMap { $0 as? TimelineShotTrimHandleView }
        let scopeName = whole ? "Whole setlist" : "Selected song"
        let phaseName = "Program Preview zoom \(layout.rawValue) \(scopeName) phase \(phase + 1) (\(zoom) px/s, \(start) frames)"
        let matching = shots.filter { $0.startFrame == base + start }
        var startPositions: [Double] = []
        for shot in matching {
            let prefix = "timeline-shot-\(shot.id.uuidString)-"
            guard let left = surfaces.first(where: { $0.accessibilityIdentifier() == prefix + "start" }),
                  let right = surfaces.first(where: { $0.accessibilityIdentifier() == prefix + "end" }),
                  let body = surfaces.first(where: { $0.accessibilityIdentifier() == prefix + "body" }) else {
                check(phaseName + " exposes native \(shot.route.label) body and trim surfaces", false); continue
            }
            let leftRect = left.convert(left.bounds, to: document), rightRect = right.convert(right.bounds, to: document)
            let bodyRect = body.convert(body.bounds, to: document)
            let expectedEnd = Double(visualOffset + shot.endFrame - base) / 25 * zoom
            print("ZOOM_ALIGNMENT layout=\(layout.rawValue) wholeSetlist=\(whole) phase=\(phase + 1) route=\(shot.route.label) zoom=\(zoom) clipX=\(scroll.contentView.bounds.minX) actualStart=\(leftRect.minX) expectedStart=\(expectedStart) actualEnd=\(rightRect.maxX) expectedEnd=\(expectedEnd)")
            check(phaseName + " \(shot.route.label) left grip matches ruler time", abs(leftRect.minX - expectedStart) < 0.5)
            check(phaseName + " \(shot.route.label) right grip matches duration", abs(rightRect.maxX - expectedEnd) < 0.5)
            check(phaseName + " \(shot.route.label) body stays between its exact trim grips", abs(bodyRect.minX - leftRect.maxX) < 0.5 && abs(bodyRect.maxX - rightRect.minX) < 0.5)
            startPositions.append(leftRect.minX)
        }
        check(phaseName + " Program Preview AUX share one cut position", startPositions.count == routes.count && (startPositions.max() ?? 0) - (startPositions.min() ?? 0) < 0.5)
        let pointInWindow = document.convert(.init(x: expectedStart + 2, y: 188 + 31), to: nil)
        check(phaseName + " expected cut remains visible after viewport scrolling", scroll.contentView.bounds.contains(document.convert(pointInWindow, from: nil)))
      }
    }
    check("Program Preview zoom changes preserve project, playback and mixer seek count", store.project == baseline && store.playback.sample == clock && store.interfaceTestConductor.seekRequests.count == initialSeeks)
    if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("timeline-program-preview-zoom-alignment.png"))
    }
}
