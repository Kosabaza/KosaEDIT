import AppKit
import SwiftUI

private final class TimelineTrimTestWindow: NSWindow {
    override var isKeyWindow: Bool { true }
}
@MainActor private extension TimelineKeyboardResponder {
    func trimDispatchForRegression(_ event: NSEvent) -> NSEvent? { handle(event) }
}

/// The actual AppKit grips and AppStore commit path, in an unordered test window.
/// No live application, switcher, sound device or capture session is opened.
@MainActor func runTimelineTrimInterfaceRegression(store: AppStore, check: (String, Bool) -> Void, folder: URL) {
    let original = store.project, language = store.language, selection = store.selectedShotID, selectedScene = store.sceneID
    let originalAutomation = store.automationState
    defer {
        store.project = original; store.language = language; store.loadTranslations()
        store.selectedShotID = selection; store.sceneID = selectedScene; store.automationState = originalAutomation
    }
    let shot = Shot(sourceID: 1, startFrame: 100, durationFrames: 200, title: "Trim this shot")
    let previous = Shot(sourceID: 2, startFrame: 0, durationFrames: 70)
    let next = Shot(sourceID: 2, startFrame: 350, durationFrames: 50)
    let preview = Shot(sourceID: 1, startFrame: 0, durationFrames: 500, route: .init(kind: .preview))
    let aux = Shot(sourceID: 1, startFrame: 0, durationFrames: 500, route: .init(kind: .aux))
    let song = ShowScene(name: "Native trim", startFrame: 0, durationFrames: 500, shots: [previous, shot, next, preview, aux])
    let repeated = ShowScene(name: "Repeated timecode", startFrame: 0, durationFrames: 500, shots: [.init(sourceID: 1, startFrame: 100, durationFrames: 200)])
    store.project = .init(sources: [.init(id: 1, inputID: 1, name: "CAM 1"), .init(id: 2, inputID: 2, name: "CAM 2")], scenes: [song, repeated])
    store.project.settings.autoScene = false; store.project.settings.editWhileArmed = false
    store.sceneID = repeated.id; store.selectedShotID = shot.id; store.automationState = "Disarmed"
    store.language = "en"; store.loadTranslations(); store.persistProjectConfiguration(markDirty: false)
    let baseline = store.project, clock = store.playback.sample, seeks = store.interfaceTestConductor.seekRequests.count
    func session(_ kind: TimelineShotDragKind, original: Shot = shot) -> TimelineShotDragSession {
        TimelineShotDragSession(projectID: baseline.id, sceneID: song.id, kind: kind,
            plan: .init(shot: original, bounds: 0..<500, neighbours: baseline.scenes[0].shots),
            pixelsPerSecond: 25, rate: .fps25, bpm: 120, snapToBeat: false, snapFrames: 0)
    }
    func root(_ value: Shot) -> AnyView {
        AnyView(ShotBlock(store: store, shot: value, scene: song, pixelsPerSecond: 25, snapToBeat: false, magnet: false,
            rate: .fps25, source: store.project.sources[0], neighbours: store.project.scenes[0].shots, selected: true, active: false, height: 48, allowsEditing: store.canEdit)
            .frame(width: CGFloat(value.durationFrames), height: 48, alignment: .leading).padding(16).frame(width: 550, height: 88, alignment: .leading))
    }
    let host = NSHostingView(rootView: root(shot)); host.sizingOptions = []
    let window = TimelineTrimTestWindow(contentRect: .init(x: 0, y: 0, width: 550, height: 88), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.appearance = .init(named: .darkAqua); window.contentView = host
    defer { window.close() }
    func settle() {
        host.layoutSubtreeIfNeeded(); window.displayIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.05)); host.layoutSubtreeIfNeeded()
    }
    func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    func grips() -> [TimelineShotTrimHandleView] { descendants(host).compactMap { $0 as? TimelineShotTrimHandleView }.filter(\.resizing).sorted { $0.convert($0.bounds, to: host).minX < $1.convert($1.bounds, to: host).minX } }
    func event(_ type: NSEvent.EventType, location: CGPoint, clicks: Int = 1) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: clicks, pressure: type == .leftMouseUp ? 0 : 1)!
    }
    func pointer(_ view: NSView) -> CGPoint { view.convert(.init(x: view.bounds.midX, y: view.bounds.midY), to: nil) }
    settle()
    check("native shot exposes two real start/end pointer grips", grips().count == 2)
    guard grips().count == 2 else { return }
    check("normal shot edge targets are at least 18 points wide", grips().allSatisfy { $0.bounds.width >= 18 })
    check("native edge grips expose localized accessibility instructions", grips().first?.accessibilityLabel() == store.tr("Drag left edge to change shot start") && grips().last?.accessibilityLabel() == store.tr("Drag right edge to change shot length"))
    let right = grips().last!, down = pointer(right), originalLeft = grips().first!.convert(grips().first!.bounds, to: host).minX
    check("right-edge native hit test reaches the resize grip", host.hitTest(host.convert(down, from: nil)) === right)
    right.mouseDown(with: event(.leftMouseDown, location: down))
    right.mouseDragged(with: event(.leftMouseDragged, location: .init(x: down.x + 30, y: down.y))); settle()
    check("native right drag previews without mutating project or seeking clock", store.project == baseline && store.playback.sample == clock && store.interfaceTestConductor.seekRequests.count == seeks)
    check("right-edge resize preview keeps the visual left edge fixed", abs((grips().first?.convert(grips().first!.bounds, to: host).minX ?? -1000) - originalLeft) < 0.5)
    let right30 = right.convert(right.bounds, to: host).maxX
    right.mouseDragged(with: event(.leftMouseDragged, location: .init(x: down.x + 45, y: down.y))); settle()
    check("moving resized grip uses the original screen pointer rather than compounding layout deltas", abs(right.convert(right.bounds, to: host).maxX - right30 - 15) < 0.5)
    if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("timeline-native-right-trim-en.png"))
    }
    right.mouseUp(with: event(.leftMouseUp, location: .init(x: down.x + 100, y: down.y))); settle()
    let trimmed = store.project.scenes[0].shots[1]
    check("native right release commits its length and clamps to next same-output camera", trimmed.startFrame == 100 && trimmed.endFrame == 350)
    check("native right trim preserves Preview AUX and the repeated-timecode song", store.project.scenes[0].shots[3] == preview && store.project.scenes[0].shots[4] == aux && store.project.scenes[1] == repeated && store.sceneID == repeated.id)
    store.undo()
    check("one Undo restores the complete native drag without intermediate preview entries", store.project == baseline)
    store.redo()
    check("one Redo reapplies the final length", store.project.scenes[0].shots[1] == trimmed)
    host.rootView = root(trimmed); settle()
    let left = grips().first!, leftDown = pointer(left), fixedRight = grips().last!.convert(grips().last!.bounds, to: host).maxX
    left.mouseDown(with: event(.leftMouseDown, location: leftDown))
    left.mouseDragged(with: event(.leftMouseDragged, location: .init(x: leftDown.x - 25, y: leftDown.y))); settle()
    check("left-edge preview keeps the visual right edge fixed", abs(grips().last!.convert(grips().last!.bounds, to: host).maxX - fixedRight) < 0.5)
    left.mouseUp(with: event(.leftMouseUp, location: .init(x: leftDown.x - 80, y: leftDown.y))); settle()
    check("native left release extends start up to the previous same-output camera and keeps end fixed", store.project.scenes[0].shots[1].startFrame == 70 && store.project.scenes[0].shots[1].endFrame == 350)
    store.undo(); store.undo()
    check("independent native edge gestures each occupy one Undo entry", store.project == baseline)
    host.rootView = root(shot); settle()
    let tinyLeft = grips().first!, tinyDown = pointer(tinyLeft), tinyRight = grips().last!.convert(grips().last!.bounds, to: host).maxX
    tinyLeft.mouseDown(with: event(.leftMouseDown, location: tinyDown))
    tinyLeft.mouseDragged(with: event(.leftMouseDragged, location: .init(x: tinyDown.x + 250, y: tinyDown.y))); settle()
    check("left trim retains pointer capture below the short-shot threshold with fixed end", grips().contains { $0 === tinyLeft } && abs(grips().last!.convert(grips().last!.bounds, to: host).maxX - tinyRight) < 0.5)
    tinyLeft.mouseUp(with: event(.leftMouseUp, location: .init(x: tinyDown.x + 250, y: tinyDown.y))); settle()
    check("native left trim can shrink the shot to one frame", store.project.scenes[0].shots[1].startFrame == 299 && store.project.scenes[0].shots[1].durationFrames == 1)
    store.undo(); host.rootView = root(shot); settle()
    let cancellationGrip = grips().last!, cancelDown = pointer(cancellationGrip)
    cancellationGrip.mouseDown(with: event(.leftMouseDown, location: cancelDown))
    cancellationGrip.mouseDragged(with: event(.leftMouseDragged, location: .init(x: cancelDown.x + 20, y: cancelDown.y)))
    cancellationGrip.cancelTracking(); cancellationGrip.mouseUp(with: event(.leftMouseUp, location: .init(x: cancelDown.x + 20, y: cancelDown.y))); settle()
    check("cancelling native pointer capture discards preview without a commit", store.project == baseline)
    let productionDoubleClick = cancellationGrip.onDoubleClickAnchored
    var doubleClickAnchor: NSView?
    var doubleClickPoint: CGPoint?
    cancellationGrip.onDoubleClickAnchored = { doubleClickAnchor = $0; doubleClickPoint = $1 }
    cancellationGrip.mouseDown(with: event(.leftMouseDown, location: cancelDown, clicks: 2)); settle()
    check("native edge double-click provides its exact quick-editor anchor and pointer without starting a drag", productionDoubleClick != nil && doubleClickAnchor === cancellationGrip && doubleClickPoint == .init(x: cancellationGrip.bounds.midX, y: cancellationGrip.bounds.midY) && store.project == baseline)
    cancellationGrip.onDoubleClickAnchored = productionDoubleClick

    // The same session and release function used by the mouse, with mutations
    // injected between mouse-down and release to simulate external edits.
    store.project = baseline
    check("a body drag preserves duration and respects available space", store.commitTimelineDrag(session(.move), delta: 20) && store.project.scenes[0].shots[1].startFrame == 120 && store.project.scenes[0].shots[1].durationFrames == 200)
    store.undo()
    let noOpUpdates = store.interfaceTestConductor.updates
    check("an unchanged pointer delta produces no edit or conductor update", store.commitTimelineDrag(session(.end), delta: 0) && store.project == baseline && store.interfaceTestConductor.updates == noOpUpdates)
    store.project.scenes[0].shots[1].title = "External edit"
    let renamed = store.project
    check("release rejects a shot changed during the gesture", !store.commitTimelineDrag(session(.end), delta: 20) && store.project == renamed)
    store.project = baseline; store.project.scenes[0].durationFrames = 450; let changedSong = store.project
    check("release rejects a song boundary changed during the gesture", !store.commitTimelineDrag(session(.end), delta: 20) && store.project == changedSong)
    store.project = baseline; store.project.id = UUID(); let differentProject = store.project
    check("release cannot apply a stale drag to another project with reused shot IDs", !store.commitTimelineDrag(session(.end), delta: 20) && store.project == differentProject)
    store.project = baseline; store.project.scenes[0].shots.append(.init(sourceID: 2, startFrame: 300, durationFrames: 30)); let collision = store.project
    check("release revalidates newly inserted same-output neighbours", !store.commitTimelineDrag(session(.end), delta: 30) && store.project == collision)
    store.project = baseline; store.automationState = "Armed"
    check("arming during a gesture rejects its final edit", !store.commitTimelineDrag(session(.end), delta: 20) && store.project == baseline)
    host.rootView = root(shot); settle()
    check("locked timeline omits actionable trim grips", grips().isEmpty)
    store.project.settings.editWhileArmed = true; let liveBaseline = store.project
    check("explicit live-edit preference permits mouse trim while armed", store.commitTimelineDrag(session(.start), delta: 20) && store.project.scenes[0].shots[1].startFrame == 120 && store.project.scenes[0].shots[1].endFrame == 300)
    check("mouse trimming preserves ARM and never sends a transport seek", store.isArmed && store.interfaceTestConductor.seekRequests.count == seeks && store.playback.sample == clock)
    store.project = liveBaseline; store.automationState = "Disarmed"
    var short = shot; short.durationFrames = 8
    host.rootView = root(short); settle()
    check("short shot keeps one end grip spanning at least eight points", grips().count == 1 && grips()[0].bounds.width >= 8)
    check("native regression window remains hidden throughout", !window.isVisible)

    host.rootView = root(shot); settle()
    let responder = TimelineKeyboardResponder(frame: host.bounds); responder.store = store
    host.addSubview(responder); window.makeFirstResponder(responder)
    defer { responder.removeMonitor() }
    let focusedGrip = grips().last!, focusedDown = pointer(focusedGrip)
    check("native resize grip belongs to the timeline keyboard surface", TimelineKeyboardResponder.isTimelineSurface(focusedGrip))
    _ = responder.trimDispatchForRegression(event(.leftMouseDown, location: focusedDown))
    focusedGrip.mouseDown(with: event(.leftMouseDown, location: focusedDown))
    focusedGrip.mouseDragged(with: event(.leftMouseDragged, location: .init(x: focusedDown.x + 10, y: focusedDown.y)))
    focusedGrip.mouseUp(with: event(.leftMouseUp, location: .init(x: focusedDown.x + 10, y: focusedDown.y))); settle()
    check("mouse resize retains the timeline keyboard responder", window.firstResponder === responder)
    func key(_ code: UInt16, text: String = "", in target: NSWindow? = nil) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: (target ?? window).windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!
    }
    focusedGrip.mouseDown(with: event(.leftMouseDown, location: focusedDown))
    let otherWindow = NSWindow(contentRect: .init(x: 0, y: 0, width: 30, height: 30), styleMask: [], backing: .buffered, defer: false)
    otherWindow.isReleasedWhenClosed = false
    check("Escape in another window leaves the active trim untouched", focusedGrip.handleCancelKey(key(53, in: otherWindow)) != nil)
    otherWindow.close()
    check("Escape in the trim window cancels pointer capture", focusedGrip.handleCancelKey(key(53)) == nil)
    check("Escape cancellation retains timeline keyboard focus", window.firstResponder === responder)
    let shuttleCount = store.interfaceTestConductor.shuttleRequests.count
    check("L works immediately after mouse resize and Escape", responder.trimDispatchForRegression(key(37, text: "l")) == nil && store.interfaceTestConductor.shuttleRequests.count == shuttleCount + 1)
    let pauseCount = store.interfaceTestConductor.pauseRequests.count
    check("K works immediately after mouse resize", responder.trimDispatchForRegression(key(40, text: "k")) == nil && store.interfaceTestConductor.pauseRequests.count == pauseCount + 1)
    let arrowSeeks = store.interfaceTestConductor.seekRequests.count
    check("Right arrow works immediately after mouse resize", responder.trimDispatchForRegression(key(124)) == nil && store.interfaceTestConductor.seekRequests.count == arrowSeeks + 1)
}
