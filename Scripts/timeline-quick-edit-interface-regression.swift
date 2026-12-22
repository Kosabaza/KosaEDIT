import AppKit
import SwiftUI

/// Production quick-editor drafts, native text fields and actual posted events
/// in an isolated application with inert hardware and private preferences.
@MainActor func runTimelineQuickEditInterfaceRegression(store: AppStore, check: (String, Bool) -> Void, folder: URL) {
    let oldProject = store.project, oldScene = store.sceneID, oldSelection = store.selectedShotID
    let oldAutomation = store.automationState, oldLanguage = store.language
    let presenter = TimelineQuickShotEditorPresenter.shared
    defer {
        presenter.close(); store.project = oldProject; store.sceneID = oldScene
        store.selectedShotID = oldSelection; store.automationState = oldAutomation
        store.language = oldLanguage; store.loadTranslations()
    }
    let shot = Shot(sourceID: 1, startFrame: 10_050, durationFrames: 150, transition: .mix, transitionFrames: 17,
                    title: "Guitar close-up", notes: "Hold through solo", macroIndex: 3, alternativeSourceID: 2)
    let preview = Shot(sourceID: 1, startFrame: 10_000, durationFrames: 400, route: .init(kind: .preview), title: "Preview")
    let song = ShowScene(name: "Next song", startFrame: 10_000, durationFrames: 400, shots: [shot, preview],
                        markers: [.init(frame: 10_100, title: "Solo")], videoClip: .init(path: "/private/reference.mov", sourceInSeconds: 2, sourceOutSeconds: 18, timelineStartFrame: 10_000))
    let live = ShowScene(name: "Live song", startFrame: 0, durationFrames: 500)
    var baseline = ShowProject(sources: [.init(id: 1, inputID: 1, name: "Close-up"), .init(id: 2, inputID: 2, name: "Wide")], scenes: [live, song])
    baseline.settings.autoScene = false
    baseline.shotNameLists = [.init(name: "Guitar", titles: ["Hands", "Portrait"], cameraIDs: [1])]
    func reset() {
        presenter.close(); store.project = baseline; store.sceneID = live.id; store.selectedShotID = nil; store.selectedSourceID = 1
        store.automationState = "Disarmed"; store.isProjectLocked = false; store.shotEditorRequest = nil
        store.playing = false; store.ltcActive = false; store.recording = false
        store.language = "en"; store.loadTranslations()
        store.playback.apply(.init(frame: 25, receivedLTCFrame: nil, sampledAt: ProcessInfo.processInfo.systemUptime,
                                  receivedLTCSampledAt: nil, running: false, rate: .fps25))
        store.persistProjectConfiguration(markDirty: false); store.resetInterfaceUndoHistory()
    }
    func newDraft() -> TimelineQuickShotDraft {
        .init(request: .init(projectID: store.project.id, sceneID: song.id, original: shot, draft: shot, placement: .exact), frameRate: .fps25)
    }
    func savedShot() -> Shot? { store.project.scenes.first(where: { $0.id == song.id })?.shots.first(where: { $0.id == shot.id }) }
    func rejects(_ title: String, _ draft: TimelineQuickShotDraft) {
        let before = store.project, undo = store.interfaceUndoCount
        do { _ = try draft.save(to: store); check(title, false) }
        catch { check(title, store.project == before && store.interfaceUndoCount == undo) }
    }
    reset()
    let media = store.project.scenes[1].effectiveVideoClip, marker = store.project.scenes[1].markers
    let liveClock = store.playback.sample, seekCount = store.interfaceTestConductor.seekRequests.count
    let before = store.project
    var draft = newDraft(); draft.shot.title = "Łódź · solo"; draft.shot.notes = "J K L\nSecond line"
    draft.shot.sourceID = 2; draft.shot.route = .init(kind: .aux, index: 3); draft.startText = "00:06:42:10"; draft.durationText = "5000"
    do {
        let saved = try draft.save(to: store)
        check("quick draft atomically saves title notes camera output time and an exact duration above 1853 frames", saved.title == "Łódź · solo" && saved.notes == "J K L\nSecond line" && saved.sourceID == 2 && saved.route == .init(kind: .aux, index: 3) && saved.startFrame == 10_060 && saved.durationFrames == 5000)
        check("quick draft retains advanced metadata and applies output rules", saved.macroIndex == 3 && saved.transitionFrames == 17 && saved.transition == .cut && saved.alternativeSourceID == nil)
        check("quick draft extends only its actual song and leaves linked video markers and other outputs unchanged", store.project.scenes[1].durationFrames == 5060 && store.project.scenes[1].effectiveVideoClip == media && store.project.scenes[1].markers == marker && store.project.scenes[1].shots.contains(preview) && store.project.scenes[0] == live)
        check("quick draft never changes live song or seeks its clock", store.sceneID == live.id && store.playback.sample == liveClock && store.interfaceTestConductor.seekRequests.count == seekCount)
        check("all quick draft fields form one Undo entry", store.interfaceUndoCount == 1)
        store.undo(); check("one Undo restores the complete quick draft including song extension", store.project == before)
        store.redo(); check("one Redo reapplies every quick draft field", savedShot() == saved)
    } catch { check("valid quick draft saves", false) }
    for value in ["0", "-1", "1.853", "1,853", "9223372036854775808"] {
        reset(); var invalid = newDraft(); invalid.durationText = value
        rejects("quick draft rejects invalid exact duration \(value) without partial metadata save", invalid)
    }
    reset(); var invalidTC = newDraft(); invalidTC.startText = "00:06:42:99"
    rejects("quick draft rejects invalid frame component without saving", invalidTC)
    reset(); let staleShotDraft = newDraft(); store.project.scenes[1].shots[0].notes = "Remote edit"
    rejects("quick draft rejects a concurrently changed original shot", staleShotDraft)
    reset(); let staleProjectDraft = newDraft(); store.project.id = UUID()
    rejects("quick draft rejects another project with reused shot IDs", staleProjectDraft)
    reset(); let missingCameraDraft = newDraft(); store.project.sources.removeAll(where: { $0.id == 1 })
    rejects("quick draft rejects a removed camera", missingCameraDraft)
    reset(); let missingSongDraft = newDraft(); store.project.scenes.removeLast()
    rejects("quick draft rejects a removed owning song", missingSongDraft)
    reset(); let armedDraft = newDraft(); store.automationState = "Armed"
    rejects("quick draft respects ARM editing lock", armedDraft)
    reset(); let protectedDraft = newDraft(); store.isProjectLocked = true
    rejects("quick draft respects project password lock", protectedDraft)
    reset(); let frameRateDraft = newDraft(); store.project.frameRate = .fps30
    rejects("quick draft rejects a changed frame rate", frameRateDraft)
    reset(); var colliding = newDraft(); colliding.shot.route = preview.route
    rejects("quick draft rejects occupied output rather than replacing another shot", colliding)
    reset(); store.project.settings.autoScene = true
    store.project.scenes.append(.init(name: "Following song", startFrame: 10_450, durationFrames: 500))
    var nextSong = newDraft(); nextSong.durationText = "500"
    rejects("quick draft does not move a later song to satisfy an exact duration", nextSong)

    // Real posted body double-click opens a transient editor at the future shot.
    reset(); UserDefaults.standard.set(false, forKey: "timeline.follow")
    let host = NSHostingView(rootView: CameraTimelineView(layout: .cameras, scope: .constant(true), zoom: .constant(25), allowsKeyboardNavigation: true).environmentObject(store))
    host.sizingOptions = []
    let window = NSWindow(contentRect: .init(x: 120, y: 100, width: 1000, height: 720), styleMask: [.titled, .closable], backing: .buffered, defer: false)
    window.title = "KosaEdit QA — isolated quick timeline editor"; window.isReleasedWhenClosed = false
    window.appearance = .init(named: .darkAqua); window.contentView = host
    window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
    defer { presenter.close(); window.contentView = nil; window.close() }
    func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    var expectedEvent: NSEvent?, expectedDelivered = false, allPostedEventsDelivered = true
    let receiptApplication = NSApp as? TimelineDispatchReceiptApplication
    receiptApplication?.onEventDispatched = { event in
        if let expectedEvent, event.type == expectedEvent.type, event.windowNumber == expectedEvent.windowNumber,
           abs(event.timestamp - expectedEvent.timestamp) < 0.000_001 { expectedDelivered = true }
    }
    defer { receiptApplication?.onEventDispatched = nil }
    func settle(_ time: Double = 0.08) {
        let until = Date().addingTimeInterval(time)
        repeat {
            host.layoutSubtreeIfNeeded(); window.displayIfNeeded()
            if let event = NSApp.nextEvent(matching: .any, until: min(until, Date().addingTimeInterval(0.003)), inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
            RunLoop.current.run(until: min(until, Date().addingTimeInterval(0.003)))
        } while Date() < until
    }
    func dispatch(_ event: NSEvent) {
        expectedEvent = event; expectedDelivered = false
        NSApp.postEvent(event, atStart: false)
        let deadline = Date().addingTimeInterval(1)
        repeat { settle(0.005) } while !expectedDelivered && Date() < deadline
        allPostedEventsDelivered = allPostedEventsDelivered && expectedDelivered
        if !expectedDelivered { print("QUICK_EVENT_TIMEOUT type=\(event.type) code=\(event.keyCode) window=\(event.windowNumber) appActive=\(NSApp.isActive)") }
        expectedEvent = nil; settle(0.025)
    }
    func mouse(_ type: NSEvent.EventType, view: NSView, count: Int) {
        let point = view.convert(.init(x: view.bounds.midX, y: view.bounds.midY), to: nil)
        let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: count, pressure: type == .leftMouseUp ? 0 : 1)!
        dispatch(event)
    }
    func body() -> TimelineShotTrimHandleView? {
        descendants(host).compactMap { $0 as? TimelineShotTrimHandleView }.first(where: { $0.accessibilityIdentifier() == "timeline-shot-\(shot.id.uuidString)-body" })
    }
    func open() -> Bool {
        window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        let activationDeadline = Date().addingTimeInterval(0.5)
        repeat { settle(0.01) } while (!window.isKeyWindow || !NSApp.isActive) && Date() < activationDeadline
        guard let first = body() else {
            print("QUICK_DIAGNOSTIC missing body \(shot.id) surfaces=\(descendants(host).compactMap { $0 as? TimelineShotTrimHandleView }.map { $0.accessibilityIdentifier() }) scene=\(String(describing: store.sceneID)) viewport=\(host.bounds)")
            return false
        }
        mouse(.leftMouseDown, view: first, count: 1); mouse(.leftMouseUp, view: first, count: 1)
        guard let second = body() else { return false }
        mouse(.leftMouseDown, view: second, count: 2); mouse(.leftMouseUp, view: second, count: 2); settle(0.15)
        return presenter.popover?.isShown == true
    }
    func field(_ identifier: String) -> NSTextField? {
        guard let view = presenter.popover?.contentViewController?.view else { return nil }
        return descendants(view).compactMap { $0 as? NSTextField }.first(where: { $0.accessibilityIdentifier() == identifier })
    }
    func key(_ code: UInt16, text: String = "", modifiers: NSEvent.ModifierFlags = []) {
        guard let popupWindow = presenter.popover?.contentViewController?.view.window else { return }
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime,
                                    windowNumber: popupWindow.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!
        dispatch(event)
        let release = NSEvent.keyEvent(with: .keyUp, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                      windowNumber: popupWindow.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!
        dispatch(release)
    }
    settle(0.4); store.persistProjectConfiguration(markDirty: false); store.resetInterfaceUndoHistory()
    let nativeBefore = store.project, nativeClock = store.playback.sample, nativeSeeks = store.interfaceTestConductor.seekRequests.count
    if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("timeline-quick-host-en.png"))
    }
    check("posted body double-click opens an anchored popover for the future setlist shot", open() && presenter.activeRequest?.sceneID == song.id && presenter.activeRequest?.original?.id == shot.id && store.shotEditorRequest == nil)
    check("opening quick editor selects the actual shot without seeking or selecting another live song", store.selectedShotID == shot.id && store.sceneID == live.id && store.playback.sample == nativeClock && store.interfaceTestConductor.seekRequests.count == nativeSeeks)
    guard let title = field("timeline-quick-title"), let popupWindow = title.window else { check("quick popover has native title input", false); return }
    check("quick title is immediately focused selected and receives keyboard input", NSApp.isActive && popupWindow.isKeyWindow && popupWindow.firstResponder is NSTextView && title.currentEditor() != nil)
    if let content = presenter.popover?.contentViewController?.view,
       let bitmap = content.bitmapImageRepForCachingDisplay(in: content.bounds) {
        content.cacheDisplay(in: content.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("timeline-quick-edit-en.png"))
    }
    let shuttle = store.interfaceTestConductor.shuttleRequests.count, pauses = store.interfaceTestConductor.pauseRequests.count
    key(38, text: "j"); key(40, text: "k"); key(37, text: "l")
    let oldFields = nativeBefore.applicationSettings ?? [:], currentFields = store.project.applicationSettings ?? [:]
    let changedKeys = Set(oldFields.keys).union(currentFields.keys).filter { oldFields[$0] != currentFields[$0] }.sorted()
    print("QUICK_INPUT_STATE title=\(title.stringValue.debugDescription) editor=\(String(describing: title.currentEditor()?.string)) appActive=\(NSApp.isActive) popupKey=\(popupWindow.isKeyWindow) popupNumber=\(popupWindow.windowNumber) keyNumber=\(String(describing: NSApp.keyWindow?.windowNumber)) responder=\(String(describing: popupWindow.firstResponder)) scenesEqual=\(store.project.scenes == nativeBefore.scenes) sourcesEqual=\(store.project.sources == nativeBefore.sources) appSettingsDiff=\(changedKeys) shuttle=\(store.interfaceTestConductor.shuttleRequests.count - shuttle) pause=\(store.interfaceTestConductor.pauseRequests.count - pauses) projectEqual=\(store.project == nativeBefore) undo=\(store.interfaceUndoCount)")
    check("J K L type in quick title instead of changing playback", title.stringValue == "jkl" && store.interfaceTestConductor.shuttleRequests.count == shuttle && store.interfaceTestConductor.pauseRequests.count == pauses && store.project == nativeBefore)
    if let delegate = title.delegate as? TimelineQuickShotTextField.Coordinator {
        // This is the same draft binding assigned by the camera palette menu.
        delegate.parent.text = "Hands"; settle()
        check("choosing a palette value replaces an already focused native title without saving", title.currentEditor()?.string == "Hands" && title.stringValue == "Hands" && store.project == nativeBefore)
        delegate.parent.text = "jkl"; settle()
    } else { check("palette title binding uses the production native coordinator", false) }
    guard let notes = field("timeline-quick-notes"), let duration = field("timeline-quick-duration") else { check("quick popover exposes notes and exact duration native inputs", false); return }
    popupWindow.makeFirstResponder(duration); duration.currentEditor()?.selectAll(nil)
    (duration.currentEditor() as? NSTextView)?.insertText("175", replacementRange: NSRange(location: NSNotFound, length: 0)); settle()
    popupWindow.makeFirstResponder(notes); notes.currentEditor()?.selectAll(nil)
    (notes.currentEditor() as? NSTextView)?.insertText("Operator note", replacementRange: NSRange(location: NSNotFound, length: 0)); settle()
    check("moving focus between quick fields updates only a local draft", store.project == nativeBefore && store.interfaceUndoCount == 0)
    key(36, text: "\r", modifiers: .shift)
    check("Shift Enter creates a notes line without saving", presenter.popover?.isShown == true && notes.stringValue.contains("\n") && store.project == nativeBefore)
    key(36, text: "\r")
    print("QUICK_SAVE_STATE shown=\(presenter.popover?.isShown == true) title=\(String(describing: savedShot()?.title)) duration=\(String(describing: savedShot()?.durationFrames)) notes=\(String(describing: savedShot()?.notes)) undo=\(store.interfaceUndoCount) equal=\(store.project == nativeBefore)")
    check("posted Enter saves the entire native quick draft and closes the editor", presenter.popover == nil && savedShot()?.title == "jkl" && savedShot()?.durationFrames == 175 && savedShot()?.notes.hasPrefix("Operator note") == true && store.interfaceUndoCount == 1)
    store.undo(); check("one Undo restores all native quick fields", store.project == nativeBefore)
    check("body double-click still works after quick-save Undo", open())
    if let field = field("timeline-quick-title"), let editor = field.currentEditor() as? NSTextView {
        editor.insertText("Discard this", replacementRange: NSRange(location: NSNotFound, length: 0)); settle()
    }
    let closedPopover = presenter.popover
    let closedRequestID = presenter.activeRequest?.id
    key(53)
    check("posted Escape discards quick changes without another Undo entry", presenter.popover == nil && store.project == nativeBefore && store.interfaceUndoCount == 0)
    check("quick editor can be reopened before an ARM state change", open())
    if let closedPopover { presenter.popoverDidClose(.init(name: NSPopover.didCloseNotification, object: closedPopover)) }
    check("a late old-popover close notification cannot clear the new editor", presenter.popover?.isShown == true && presenter.activeRequest?.original?.id == shot.id)
    if let closedRequestID { presenter.close(requestID: closedRequestID) }
    check("a retained closed editor callback cannot close a newer shot editor", presenter.popover?.isShown == true && presenter.activeRequest?.original?.id == shot.id)
    store.automationState = "Armed"; settle()
    check("arming closes an open quick editor and discards its draft", presenter.popover == nil && store.project == nativeBefore)
    store.automationState = "Disarmed"; settle(); check("quick editor can be reopened before password locking", open())
    store.isProjectLocked = true; settle()
    check("password locking closes the transient editor", presenter.popover == nil && store.project == nativeBefore)
    store.isProjectLocked = false; settle(); check("quick editor can be reopened before a remote shot edit", open())
    store.project.scenes[1].shots[0].title = "Latest external title"; settle()
    check("a remote edit closes a stale quick editor and keeps newer shot contents", presenter.popover == nil && savedShot()?.title == "Latest external title")
    store.project = nativeBefore; settle(); check("quick editor can be reopened before another project loads", open())
    store.project.id = UUID(); settle()
    check("loading another project closes the old shot draft", presenter.popover == nil)

    store.project = nativeBefore; store.automationState = "Disarmed"; settle()
    check("quick editor opens again for a full-editor handoff", open())
    if let title = field("timeline-quick-title"), let editor = title.currentEditor() as? NSTextView {
        editor.selectAll(nil); editor.insertText("Advanced draft", replacementRange: NSRange(location: NSNotFound, length: 0)); settle()
    }
    if let content = presenter.popover?.contentViewController?.view, let popupWindow = content.window {
        let point = content.convert(.init(x: 65, y: content.isFlipped ? content.bounds.height - 29 : 29), to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: popupWindow.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!
            dispatch(event)
        }
    }
    check("posted Full editor click transfers an unsaved draft and its original guard without creating Undo", presenter.popover == nil && store.shotEditorRequest?.draft.title == "Advanced draft" && store.shotEditorRequest?.original == shot && store.shotEditorRequest?.sceneID == song.id && store.project == nativeBefore && store.interfaceUndoCount == 0)
    store.shotEditorRequest = nil
    check("quick editor opens before a click outside it", open())
    let outside = CGPoint(x: 960, y: 20)
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        let event = NSEvent.mouseEvent(with: type, location: outside, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!
        dispatch(event)
    }
    check("a posted click outside cancels the quick editor without saving", presenter.popover == nil && store.project == nativeBefore && store.interfaceUndoCount == 0)

    check("quick editor opens before another control receives focus", open())
    let otherText = NSTextField(string: "Another panel's text")
    otherText.frame = .init(x: 880, y: 15, width: 115, height: 25); host.addSubview(otherText)
    window.makeFirstResponder(otherText); window.makeKeyAndOrderFront(nil); presenter.close(); settle()
    check("closing a quick popover preserves focus acquired by another text control", window.firstResponder is NSTextView && otherText.currentEditor() != nil)
    window.makeFirstResponder(nil); otherText.removeFromSuperview()

    store.automationState = "Armed"; store.project.settings.editWhileArmed = true; settle()
    check("explicit editing while ARM permits opening the quick editor", open())
    if let title = field("timeline-quick-title"), let editor = title.currentEditor() as? NSTextView {
        editor.selectAll(nil); editor.insertText("Live edit", replacementRange: NSRange(location: NSNotFound, length: 0)); settle()
    }
    key(36, text: "\r")
    check("quick Enter saves while ARM only with the explicit live-edit setting", presenter.popover == nil && savedShot()?.title == "Live edit" && store.isArmed)
    store.project = nativeBefore; store.automationState = "Disarmed"; settle(); store.resetInterfaceUndoHistory()

    // A long shot's body can extend far beyond the current viewport. The
    // popover must anchor at the visible mouse position, not that body's center.
    var longShot = shot; longShot.durationFrames = 2000
    var longSong = song; longSong.durationFrames = 3000; longSong.shots = [longShot]
    store.project = .init(sources: baseline.sources, scenes: [live, longSong]); store.project.settings.autoScene = false
    store.sceneID = live.id; store.selectedShotID = nil; window.makeKeyAndOrderFront(nil); settle(0.2)
    if let longBody = body() {
        let origin = longBody.convert(CGPoint.zero, to: nil)
        let point = CGPoint(x: min(850, max(origin.x + 25, 750)), y: longBody.convert(.init(x: 0, y: longBody.bounds.midY), to: nil).y)
        for count in [1, 2] {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: count, pressure: type == .leftMouseUp ? 0 : 1)!
                dispatch(event)
            }
        }
        let editorRect = presenter.popover?.contentViewController?.view.window?.frame
        let clickScreen = window.convertPoint(toScreen: point)
        check("partially clipped long-shot body opens a visible quick editor near the double-click", presenter.popover?.isShown == true && presenter.activeRequest?.original == longShot && editorRect.map({ $0.insetBy(dx: -220, dy: -220).contains(clickScreen) }) == true)
        presenter.close(); settle()
    } else { check("partially clipped long-shot body keeps an editable native target", false) }

    // Dense overview clicks resolve original indexed shots at every zoom. The
    // first click may materialize the selected native block before click two.
    let denseShots = (0..<5000).map { Shot(sourceID: 1, startFrame: Int64($0 * 2), durationFrames: 2, title: "Dense shot \($0)") }
    let denseSong = ShowScene(name: "Dense overview", startFrame: 0, durationFrames: 10_000, shots: denseShots)
    store.project = .init(sources: baseline.sources, scenes: [denseSong]); store.project.settings.autoScene = false
    store.sceneID = denseSong.id; store.selectedShotID = nil; store.resetInterfaceUndoHistory()
    host.rootView = CameraTimelineView(layout: .cameras, scope: .constant(false), zoom: .constant(0.1), allowsKeyboardNavigation: true).environmentObject(store)
    window.makeKeyAndOrderFront(nil); settle(0.2)
    guard let overview = descendants(host).compactMap({ $0 as? TimelineOverviewHitSurfaceView }).first else {
        check("dense timeline exposes its actual native overview hit surface", false); return
    }
    // Avoid the separately draggable 12-point playhead target at frame 25.
    let local = CGPoint(x: 20.004, y: overview.bounds.midY)
    let expectedFrame = Int64(floor(local.x / 0.1 * 25))
    let expectedDense = denseShots.last(where: { $0.startFrame <= expectedFrame && $0.endFrame > expectedFrame })
    let densePoint = overview.convert(local, to: nil)
    for count in [1, 2] {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(with: type, location: densePoint, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: count, pressure: type == .leftMouseUp ? 0 : 1)!
            dispatch(event)
        }
    }
    check("dense overview posted double-click opens the exact original nonrepresentative shot", presenter.popover?.isShown == true && presenter.activeRequest?.original?.id == expectedDense?.id && presenter.activeRequest?.sceneID == denseSong.id)
    check("dense quick selection retains a bounded number of native body and edge views", descendants(host).compactMap({ $0 as? TimelineShotTrimHandleView }).count <= (TimelineInteractiveShotPlan.maximumBlocks + 1) * 3)
    presenter.close(); settle()
    check("every quick-editor posted input is dispatched before its resulting assertion", allPostedEventsDelivered)
}
