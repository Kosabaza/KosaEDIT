import Foundation
import AppKit

@MainActor private extension AppStore {
    var fakeKeyboardConductor: Conductor { conductor }
    func applyKeyboardUpdate(_ update: ConductorUpdate) { receive(update) }
}
@MainActor private extension TimelineKeyboardResponder {
    func dispatchForRegression(_ event: NSEvent) -> NSEvent? { handle(event) }
}
/// Never ordered on screen. Only keyboard eligibility is overridden; actual
/// AppKit responder transitions and NSEvent window identities are exercised.
private final class KeyboardTestWindow: NSWindow {
    var pretendKey = true
    var pretendSheet: NSWindow?
    override var isKeyWindow: Bool { pretendKey }
    override var attachedSheet: NSWindow? { pretendSheet }
}

@main @MainActor enum TimelineKeyboardRegressions {
    static func main() async {
        setbuf(stdout, nil)
        guard let namespace = Bundle.main.bundleIdentifier,
              namespace.hasPrefix("pl.kosa.KosaEdit.tests.TimelineKeyboard.") else { exit(1) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        defer { UserDefaults.standard.removePersistentDomain(forName: namespace) }
        var failures = 0, checks = 0
        func check(_ name: String, _ value: @autoclosure () -> Bool) {
            checks += 1
            if value() { print("PASS " + name) } else { failures += 1; print("FAIL " + name) }
        }
        let store = AppStore(initialProject: .demo())
        let first = ShowScene(name: "First", startFrame: 100, durationFrames: 100, shots: [
            .init(sourceID: 1, startFrame: 100, durationFrames: 20),
            .init(sourceID: 2, startFrame: 120, durationFrames: 20),
            .init(sourceID: 1, startFrame: 160, durationFrames: 20)])
        let second = ShowScene(name: "Second", startFrame: 0, durationFrames: 100,
                               shots: [.init(sourceID: 2, startFrame: 20, durationFrames: 20)])
        store.project = .init(name: "Keyboard regression", sources: [
            .init(id: 1, inputID: 1, name: "CAM 1"), .init(id: 2, inputID: 2, name: "CAM 2")], scenes: [first, second])
        func clock(_ frame: Int64, commandID: UUID?, running: Bool = false, speed: Double = 1, position: Double? = nil) {
            store.applyKeyboardUpdate(.init(frame: frame, state: "Disarmed", clock: "Internal clock", snapshot: nil,
                message: nil, activeShotIDs: [], ltcActive: false, running: running, recording: false,
                projectID: store.project.id, playbackSpeed: speed, basePlaybackSpeed: speed,
                transportCommandID: commandID, visualPosition: position ?? Double(frame)))
        }
        func acknowledge(_ frame: Int64? = nil, running: Bool = false, speed: Double = 1) {
            guard let request = store.fakeKeyboardConductor.seekCommandRequests.last else { return }
            clock(frame ?? request.0, commandID: request.2, running: running, speed: speed)
        }
        func place(_ frame: Int64, in scene: ShowScene? = nil, running: Bool = false, speed: Double = 1) {
            store.sceneID = (scene ?? first).id; store.seek(frame); acknowledge(running: running, speed: speed)
        }
        place(120)
        let original = store.project
        check("Left seeks exactly one frame", store.navigateTimeline(.previousFrame, wholeSetlist: false)?.frame == 119)
        check("Seeking updates the displayed cursor immediately and tracks an exact pending command", store.frame == 119 && store.timelineSeekPending && store.fakeKeyboardConductor.seekCommandRequests.last?.1 == store.project.id && store.fakeKeyboardConductor.seekCommandRequests.last?.2 != nil)
        acknowledge(); place(120)
        check("Right seeks exactly one frame", store.navigateTimeline(.nextFrame, wholeSetlist: false)?.frame == 121)
        acknowledge(); place(120)
        check("Up seeks previous cut strictly", store.navigateTimeline(.previousCut, wholeSetlist: false)?.frame == 100)
        acknowledge(); place(120)
        check("Down seeks next cut strictly", store.navigateTimeline(.nextCut, wholeSetlist: false)?.frame == 160)
        acknowledge(); place(120)
        check("Navigation leaves project and dirty state unchanged", store.project == original && !store.dirty)
        store.ltcActive = true
        let beforeBlocked = store.fakeKeyboardConductor.seekRequests.count
        check("LTC follow blocks keyboard seeks", store.navigateTimeline(.nextFrame, wholeSetlist: false) == nil)
        store.ltcActive = false; store.recording = true
        check("Rehearsal REC blocks keyboard seeks", store.navigateTimeline(.previousCut, wholeSetlist: false) == nil)
        check("Blocked seeks never reach conductor", store.fakeKeyboardConductor.seekRequests.count == beforeBlocked)
        store.recording = false; store.ltcMonitoring = true
        check("Monitor-only LTC allows internal timeline navigation", store.navigateTimeline(.nextFrame, wholeSetlist: false)?.frame == 121)
        acknowledge(); place(199)
        let beforeCrossing = store.fakeKeyboardConductor.seekRequests.count
        check("Whole setlist crosses to adjacent song source timecode", store.navigateTimeline(.nextFrame, wholeSetlist: true)?.frame == 0 && store.sceneID == second.id)
        check("Cross-song navigation dispatches one destination seek", store.fakeKeyboardConductor.seekRequests.count == beforeCrossing + 1)
        acknowledge(); place(20, in: second, running: true)
        check("Internal playback stays running during seeks", store.navigateTimeline(.nextFrame, wholeSetlist: false)?.frame == 21 && store.playing)
        acknowledge(); place(120)
        let beforeSelection = store.fakeKeyboardConductor.seekRequests.count
        store.selectTimelineShot(second.shots[0], sceneID: second.id)
        check("Selecting another song's shot keeps the show clock and sends no seek", store.frame == 120 && store.fakeKeyboardConductor.seekRequests.count == beforeSelection)
        check("Timeline selection updates camera and Inspector context", store.selectedShotID == second.shots[0].id && store.selectedShot == second.shots[0] && store.selectedSourceID == 2)
        clock(120, commandID: store.fakeKeyboardConductor.seekCommandRequests.last?.2, running: true)
        check("Automatic song following preserves the clicked future shot selection", store.sceneID == first.id && store.selectedShotID == second.shots[0].id && store.selectedShot == second.shots[0])
        store.selectedShotID = nil; place(120)

        let window = KeyboardTestWindow(contentRect: .init(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
        let other = KeyboardTestWindow(contentRect: .init(x: 0, y: 0, width: 300, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
        defer { window.close(); other.close() }
        let responder = TimelineKeyboardResponder(frame: .init(x: 0, y: 0, width: 600, height: 400))
        responder.store = store; window.contentView?.addSubview(responder)
        func event(_ key: UInt16 = 124, flags: NSEvent.ModifierFlags = [], repeated: Bool = false,
                   in target: NSWindow? = nil, type: NSEvent.EventType = .keyDown, characters: String = "", ignoringModifiers: String? = nil) -> NSEvent {
            NSEvent.keyEvent(with: type, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: (target ?? window).windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: ignoringModifiers ?? characters,
                isARepeat: repeated, keyCode: key)!
        }
        window.makeFirstResponder(responder)
        let firstKey = event()
        check("Actual AppKit key event resolves its unordered test window", firstKey.window === window)
        check("Timeline-focused Right is consumed", responder.dispatchForRegression(firstKey) == nil)
        check("Timeline-focused Right reached real AppStore seek path", store.fakeKeyboardConductor.seekRequests.last == 121)
        let olderSeek = store.fakeKeyboardConductor.seekCommandRequests.last!.2
        check("First repeated key is consumed", responder.dispatchForRegression(event(repeated: true)) == nil)
        check("Repeat uses pending seek rather than stale clock sample", store.fakeKeyboardConductor.seekRequests.last == 122)
        _ = responder.dispatchForRegression(event(repeated: true))
        check("Further repeats advance without coalescing steps", store.fakeKeyboardConductor.seekRequests.last == 123)
        clock(121, commandID: olderSeek)
        check("An older exact seek acknowledgment cannot replace the latest displayed frame", store.frame == 123 && store.timelineSeekPending)
        _ = responder.dispatchForRegression(event(type: .keyUp))
        _ = responder.dispatchForRegression(event(123))
        check("A delayed older seek acknowledgment and direction change retain the latest pending destination", store.fakeKeyboardConductor.seekRequests.last == 122)
        _ = responder.dispatchForRegression(event(123, type: .keyUp))
        _ = responder.dispatchForRegression(event(123))
        check("Separate rapid arrow presses accumulate before the clock acknowledges", store.fakeKeyboardConductor.seekRequests.last == 121)
        _ = responder.dispatchForRegression(event(124))
        check("Rapid opposite arrows step from the latest requested frame", store.fakeKeyboardConductor.seekRequests.last == 122)
        acknowledge(); place(150)
        _ = responder.dispatchForRegression(event(124))
        check("A newer clock sample replaces the pending arrow origin", store.fakeKeyboardConductor.seekRequests.last == 151)
        acknowledge(); responder.wholeSetlist = true; place(199)
        let previousSongAck = store.fakeKeyboardConductor.seekCommandRequests.last!.2
        _ = responder.dispatchForRegression(event(124))
        _ = responder.dispatchForRegression(event(124, type: .keyUp))
        _ = responder.dispatchForRegression(event(124))
        check("Separate arrows cross adjacent songs with descending source timecodes without losing frames", store.sceneID == second.id && store.fakeKeyboardConductor.seekRequests.suffix(2) == [0, 1])
        clock(199, commandID: previousSongAck)
        _ = responder.dispatchForRegression(event(124))
        check("A stale previous-song sample does not reset pending navigation across the setlist boundary", store.sceneID == second.id && store.fakeKeyboardConductor.seekRequests.last == 2)
        acknowledge()
        _ = responder.dispatchForRegression(event(124))
        check("An acknowledged adjacent-song destination resumes normal one-frame stepping", store.fakeKeyboardConductor.seekRequests.last == 3)
        acknowledge(); responder.wholeSetlist = false; place(120)
        _ = responder.dispatchForRegression(event(124))
        _ = responder.dispatchForRegression(event(124))
        _ = responder.dispatchForRegression(event(124))
        let latestForwardSeek = store.fakeKeyboardConductor.seekCommandRequests.last!.2
        acknowledge(running: true, speed: -1)
        clock(121, commandID: latestForwardSeek, running: true, speed: -1, position: 121.75)
        check("Natural reverse playback after the latest seek acknowledgment follows its real clock sample", store.frame == 121 && !store.timelineSeekPending)
        _ = responder.dispatchForRegression(event(123))
        check("A reverse clock sample matching an old seek destination does not reuse that obsolete destination", store.fakeKeyboardConductor.seekRequests.last == 120)
        acknowledge(); place(120)
        store.automationState = "Armed"
        let firstShuttle = store.fakeKeyboardConductor.shuttleRequests.count
        check("Timeline-focused L is consumed", responder.dispatchForRegression(event(37)) == nil)
        check("L starts forward at normal speed with the current project identity", store.fakeKeyboardConductor.shuttleRequests.count == firstShuttle + 1 && store.fakeKeyboardConductor.shuttleRequests.last?.0 == 1 && store.fakeKeyboardConductor.shuttleRequests.last?.1 == store.project.id)
        check("Held L is consumed without accelerating again", responder.dispatchForRegression(event(37, repeated: true)) == nil && store.fakeKeyboardConductor.shuttleRequests.count == firstShuttle + 1)
        _ = responder.dispatchForRegression(event(37))
        check("A new L press dispatches exactly one acceleration step", store.fakeKeyboardConductor.shuttleRequests.count == firstShuttle + 2 && store.fakeKeyboardConductor.shuttleRequests.last?.0 == 1.25)
        for _ in 0..<7 { _ = responder.dispatchForRegression(event(37)) }
        check("Rapid L presses reach and retain the accepted 8x limit", store.fakeKeyboardConductor.shuttleRequests.suffix(9).map { $0.0 } == [1, 1.25, 1.5, 2, 3, 4, 6, 8, 8])
        _ = responder.dispatchForRegression(event(38))
        check("J brakes accelerated forward playback by one step instead of reversing", store.fakeKeyboardConductor.shuttleRequests.last?.0 == 6)
        let firstPause = store.fakeKeyboardConductor.pauseRequests.count
        check("Timeline-focused K is consumed", responder.dispatchForRegression(event(40)) == nil)
        check("K dispatches pause with the current project identity", store.fakeKeyboardConductor.pauseRequests.count == firstPause + 1 && store.fakeKeyboardConductor.pauseRequests.last?.0 == store.project.id)
        check("Held K is consumed without repeating pause", responder.dispatchForRegression(event(40, repeated: true)) == nil && store.fakeKeyboardConductor.pauseRequests.count == firstPause + 1)
        let firstReverse = store.fakeKeyboardConductor.shuttleRequests.count
        check("Timeline-focused J is consumed", responder.dispatchForRegression(event(38)) == nil)
        check("J starts reverse at normal speed", store.fakeKeyboardConductor.shuttleRequests.count == firstReverse + 1 && store.fakeKeyboardConductor.shuttleRequests.last?.0 == -1)
        check("Held J is consumed without accelerating again", responder.dispatchForRegression(event(38, repeated: true)) == nil && store.fakeKeyboardConductor.shuttleRequests.count == firstReverse + 1)
        _ = responder.dispatchForRegression(event(38))
        check("A new J press dispatches exactly one reverse acceleration step", store.fakeKeyboardConductor.shuttleRequests.count == firstReverse + 2 && store.fakeKeyboardConductor.shuttleRequests.last?.0 == -1.25)
        for _ in 0..<7 { _ = responder.dispatchForRegression(event(38)) }
        check("Rapid J presses reach and retain the accepted reverse 8x limit", store.fakeKeyboardConductor.shuttleRequests.suffix(9).map { $0.0 } == [-1, -1.25, -1.5, -2, -3, -4, -6, -8, -8])
        _ = responder.dispatchForRegression(event(37))
        check("L brakes accelerated reverse playback by one step instead of reversing", store.fakeKeyboardConductor.shuttleRequests.last?.0 == -6)
        let releasedShuttle = event(38, type: .keyUp)
        check("Shuttle key release retains native handling", responder.dispatchForRegression(releasedShuttle) === releasedShuttle)
        check("Native J K L retain ARM through forward acceleration pause and reverse acceleration", store.isArmed)
        store.automationState = "Disarmed"

        store.playing = false; store.frame = 120
        _ = responder.dispatchForRegression(event())
        _ = responder.dispatchForRegression(event(repeated: true))
        _ = responder.dispatchForRegression(event(37))
        store.playing = false; store.frame = 160
        _ = responder.dispatchForRegression(event(repeated: true))
        check("Shuttle clears pending arrow seeks before the next repeat", store.fakeKeyboardConductor.seekRequests.last == 161)
        store.frame = 120

        let guardedShuttles = store.fakeKeyboardConductor.shuttleRequests.count
        let guardedPauses = store.fakeKeyboardConductor.pauseRequests.count
        store.ltcActive = true
        check("LTC follow consumes and blocks J K L", [UInt16(38), 40, 37].allSatisfy { responder.dispatchForRegression(event($0)) == nil })
        store.ltcActive = false; store.recording = true
        check("Rehearsal REC consumes and blocks J K L", [UInt16(38), 40, 37].allSatisfy { responder.dispatchForRegression(event($0)) == nil })
        check("Guarded J K L never reach Conductor", store.fakeKeyboardConductor.shuttleRequests.count == guardedShuttles && store.fakeKeyboardConductor.pauseRequests.count == guardedPauses)
        store.recording = false; store.ltcMonitoring = true
        _ = responder.dispatchForRegression(event(37))
        check("LTC input monitoring permits local shuttle playback", store.fakeKeyboardConductor.shuttleRequests.count == guardedShuttles + 1)
        store.playing = false
        let modified = event(flags: [.command])
        check("Modified arrows retain native handling", responder.dispatchForRegression(modified) === modified)
        let modifiedShuttle = event(37, flags: [.shift, .command])
        check("Modified shuttle keys retain native handling", responder.dispatchForRegression(modifiedShuttle) === modifiedShuttle)
        let unrelated = event(49)
        check("Non-arrow keys retain native handling", responder.dispatchForRegression(unrelated) === unrelated)
        let external = event(in: other)
        check("Operator or other windows retain their arrows", responder.dispatchForRegression(external) === external)
        let externalShuttle = event(38, in: other)
        check("Operator or other windows retain their J K L", responder.dispatchForRegression(externalShuttle) === externalShuttle)
        window.pretendKey = false
        let inactive = event()
        check("Inactive main window retains native handling", responder.dispatchForRegression(inactive) === inactive)
        let inactiveShuttle = event(40)
        check("Inactive main window retains J K L", responder.dispatchForRegression(inactiveShuttle) === inactiveShuttle)
        window.pretendKey = true; window.pretendSheet = other
        let sheet = event()
        check("Attached dialogs retain arrows", responder.dispatchForRegression(sheet) === sheet)
        let sheetShuttle = event(37)
        check("Attached dialogs retain J K L", responder.dispatchForRegression(sheetShuttle) === sheetShuttle)
        window.pretendSheet = nil
        let field = NSTextField(frame: .init(x: 0, y: 0, width: 100, height: 30))
        window.contentView?.addSubview(field); window.makeFirstResponder(field)
        let text = event(123)
        check("Text field editing retains arrows", responder.dispatchForRegression(text) === text)
        let textShuttle = event(38)
        check("Text field editing retains J K L", responder.dispatchForRegression(textShuttle) === textShuttle)
        let cueTable = NSTableView(frame: .init(x: 0, y: 40, width: 100, height: 60))
        window.contentView?.addSubview(cueTable); window.makeFirstResponder(cueTable)
        let cueShuttle = event(40)
        check("Native cue or list selection retains J K L", responder.dispatchForRegression(cueShuttle) === cueShuttle)
        let nativeButton = NSButton(frame: .init(x: 0, y: 120, width: 100, height: 25))
        window.contentView?.addSubview(nativeButton); window.makeFirstResponder(nativeButton)
        let controlShuttle = event(37)
        check("Native controls retain J K L", responder.dispatchForRegression(controlShuttle) === controlShuttle)
        check("Native text field surface never claims timeline focus", !TimelineKeyboardResponder.isTimelineSurface(field))
        check("Text editor surface never claims timeline focus", !TimelineKeyboardResponder.isTimelineSurface(NSTextView(frame: .zero)))
        check("Popup surface never claims timeline focus", !TimelineKeyboardResponder.isTimelineSurface(NSPopUpButton(frame: .zero)))
        check("Slider surface never claims timeline focus", !TimelineKeyboardResponder.isTimelineSurface(NSSlider(frame: .zero)))
        check("Native table selection retains arrows", !TimelineKeyboardResponder.isTimelineSurface(NSTableView(frame: .zero)))
        check("A scene-strip button can claim timeline keyboard focus", TimelineKeyboardResponder.isTimelineSurface(NSButton(frame: .zero)))
        check("Timeline surface can claim keyboard focus", TimelineKeyboardResponder.isTimelineSurface(NSView(frame: .zero)))
        check("All four hardware arrow codes map correctly", TimelineKeyboardResponder.direction(keyCode: 123, modifiers: []) == .previousFrame && TimelineKeyboardResponder.direction(keyCode: 124, modifiers: []) == .nextFrame && TimelineKeyboardResponder.direction(keyCode: 126, modifiers: []) == .previousCut && TimelineKeyboardResponder.direction(keyCode: 125, modifiers: []) == .nextCut)
        check("Physical J K L map to reverse pause forward", TimelineKeyboardResponder.shuttleCommand(keyCode: 38, modifiers: []) == .reverse && TimelineKeyboardResponder.shuttleCommand(keyCode: 40, modifiers: []) == .pause && TimelineKeyboardResponder.shuttleCommand(keyCode: 37, modifiers: []) == .forward)
        check("Unrelated keys do not map to shuttle commands", TimelineKeyboardResponder.shuttleCommand(keyCode: 49, modifiers: []) == nil)
        for flag: NSEvent.ModifierFlags in [.shift, .control, .option, .command] {
            check("Modified arrow \(flag.rawValue) is excluded", TimelineKeyboardResponder.direction(keyCode: 124, modifiers: flag) == nil)
            check("Modified J K L \(flag.rawValue) are excluded", [UInt16(38), 40, 37].allSatisfy { TimelineKeyboardResponder.shuttleCommand(keyCode: $0, modifiers: flag) == nil })
        }
        check("Function and numeric-pad flags still allow native arrows", TimelineKeyboardResponder.direction(keyCode: 124, modifiers: [.function, .numericPad]) == .nextFrame)
        window.makeFirstResponder(nil)
        var focusChanges: [Bool] = []
        responder.onFocusChange = { focusChanges.append($0) }
        let insideMouse = NSEvent.mouseEvent(with: .leftMouseDown, location: .init(x: 400, y: 200), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
            eventNumber: 1, clickCount: 1, pressure: 1)!
        check("Timeline mouse click reaches normal selection and scrub handling", responder.dispatchForRegression(insideMouse) === insideMouse)
        check("Timeline mouse click claims keyboard ownership immediately", window.firstResponder === responder)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        check("Timeline mouse click gives dedicated responder keyboard ownership", window.firstResponder === responder)
        check("Keyboard focus publishes a visible active state", focusChanges.last == true)
        let outsideMouse = NSEvent.mouseEvent(with: .leftMouseDown, location: .init(x: 700, y: 200), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
            eventNumber: 2, clickCount: 1, pressure: 1)!
        check("Click outside timeline retains native mouse event", responder.dispatchForRegression(outsideMouse) === outsideMouse)
        check("Click outside timeline relinquishes arrow ownership", window.firstResponder !== responder)
        check("Relinquishing timeline keyboard ownership clears the active state", focusChanges.last == false)
        _ = responder.dispatchForRegression(insideMouse)
        _ = responder.dispatchForRegression(outsideMouse)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        check("A deferred inside click never steals focus after a newer outside click", window.firstResponder !== responder)
        _ = responder.dispatchForRegression(insideMouse)
        window.makeFirstResponder(field)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        check("A deferred timeline click preserves editing opened by that mouse event", window.firstResponder !== responder && TimelineKeyboardResponder.isEditableResponder(window.firstResponder))
        window.makeFirstResponder(responder)
        let buttonMouse = NSEvent.mouseEvent(with: .leftMouseDown, location: .init(x: 50, y: 132), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
            eventNumber: 3, clickCount: 1, pressure: 1)!
        _ = responder.dispatchForRegression(buttonMouse)
        window.makeFirstResponder(nativeButton)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        check("A timeline scene button restores the dedicated responder after native mouse handling", window.firstResponder === responder)
        let previewResponder = TimelineKeyboardResponder(frame: .init(x: 0, y: 0, width: 300, height: 200))
        previewResponder.store = store; previewResponder.allowsArrows = false; previewResponder.acceptsVideoSurface = true
        other.contentView?.addSubview(previewResponder)
        let video = AVPlayerView(frame: .init(x: 0, y: 0, width: 300, height: 160)); video.controlsStyle = .none
        other.contentView?.addSubview(video)
        let videoMouse = NSEvent.mouseEvent(with: .leftMouseDown, location: .init(x: 150, y: 100), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: other.windowNumber, context: nil,
            eventNumber: 4, clickCount: 1, pressure: 1)!
        check("Video surfaces retain default timeline exclusion", !TimelineKeyboardResponder.isTimelineSurface(video))
        check("Preview responder explicitly permits a video surface", TimelineKeyboardResponder.isTimelineSurface(video, acceptsVideo: true))
        check("A video click retains the original native event", previewResponder.dispatchForRegression(videoMouse) === videoMouse)
        check("Clicking video immediately selects its J K L responder", other.firstResponder === previewResponder)
        store.shuttleTimeline(.pause)
        let previewL = event(37, in: other)
        check("Preview-focused L starts forward transport", previewResponder.dispatchForRegression(previewL) == nil && store.fakeKeyboardConductor.shuttleRequests.last?.0 == 1)
        let previewShuttleCount = store.fakeKeyboardConductor.shuttleRequests.count
        check("The main timeline does not consume another window's preview keys", responder.dispatchForRegression(previewL) === previewL && store.fakeKeyboardConductor.shuttleRequests.count == previewShuttleCount)
        check("Preview-focused held L does not repeat acceleration", previewResponder.dispatchForRegression(event(37, repeated: true, in: other)) == nil && store.fakeKeyboardConductor.shuttleRequests.count == previewShuttleCount)
        _ = previewResponder.dispatchForRegression(event(37, in: other)); _ = previewResponder.dispatchForRegression(event(38, in: other))
        check("Preview J brakes 1.25x forward back to 1x", store.fakeKeyboardConductor.shuttleRequests.last?.0 == 1)
        _ = previewResponder.dispatchForRegression(event(38, in: other))
        check("A further preview J at 1x starts reverse", store.fakeKeyboardConductor.shuttleRequests.last?.0 == -1)
        check("Preview-focused K pauses the shared show clock", previewResponder.dispatchForRegression(event(40, in: other)) == nil && !store.playing)
        let previewArrow = event(124, in: other), previewSeekCount = store.fakeKeyboardConductor.seekRequests.count
        check("Preview keeps native arrows without seeking timeline", previewResponder.dispatchForRegression(previewArrow) === previewArrow && store.fakeKeyboardConductor.seekRequests.count == previewSeekCount)
        let videoField = NSTextField(frame: .init(x: 0, y: 165, width: 100, height: 25))
        other.contentView?.addSubview(videoField); other.makeFirstResponder(videoField)
        let textJKL = event(38, in: other)
        check("Preview text entry retains plain J K L", previewResponder.dispatchForRegression(textJKL) === textJKL)
        check("Video-enabled mode still excludes editable surfaces", !TimelineKeyboardResponder.isTimelineSurface(videoField, acceptsVideo: true))
        other.makeFirstResponder(previewResponder); other.pretendSheet = NSWindow()
        check("Preview modal sheets retain J K L", previewResponder.dispatchForRegression(textJKL) === textJKL)
        other.pretendSheet = nil
        // Zoom changes only the focused timeline's viewport; transport guards
        // and physical J/K/L mappings stay independent of these callbacks.
        window.makeFirstResponder(responder)
        var zooms: [TimelineZoom.Command] = []
        responder.onZoom = { zooms.append($0) }
        let zoomIn = event(24, flags: .shift, characters: "+", ignoringModifiers: "=")
        check("Shift plus zooms the focused timeline", responder.dispatchForRegression(zoomIn) == nil && zooms.last == .zoomIn)
        let beforeRepeatedZoom = zooms.count
        check("Held plus repeats zoom normally", responder.dispatchForRegression(event(24, flags: .shift, repeated: true, characters: "+", ignoringModifiers: "=")) == nil && zooms.count == beforeRepeatedZoom + 1)
        check("Unshifted equals conveniently zooms in", responder.dispatchForRegression(event(24, characters: "=")) == nil && zooms.last == .zoomIn)
        check("Unshifted minus zooms out", responder.dispatchForRegression(event(27, characters: "-")) == nil && zooms.last == .zoomOut)
        let beforeRepeatedMinus = zooms.count
        check("Held minus repeats zoom normally", responder.dispatchForRegression(event(27, repeated: true, characters: "-")) == nil && zooms.count == beforeRepeatedMinus + 1)
        check("Keypad plus retains numeric-pad flags and zooms in", responder.dispatchForRegression(event(69, flags: .numericPad, characters: "+")) == nil && zooms.last == .zoomIn)
        check("Keypad minus retains numeric-pad flags and zooms out", responder.dispatchForRegression(event(78, flags: .numericPad, characters: "-")) == nil && zooms.last == .zoomOut)
        check("Polish-layout plus uses the resulting character rather than ANSI key position", responder.dispatchForRegression(event(44, characters: "+")) == nil && zooms.last == .zoomIn)
        check("Polish-layout shifted plus uses the resulting character", responder.dispatchForRegression(event(44, flags: .shift, characters: "+", ignoringModifiers: ";")) == nil && zooms.last == .zoomIn)
        let unrelatedEquals = event(24, characters: "ę")
        check("An unrelated Polish character on the equals key retains native typing", responder.dispatchForRegression(unrelatedEquals) === unrelatedEquals)
        let underscore = event(27, flags: .shift, characters: "_", ignoringModifiers: "-")
        check("Shift minus underscores retain native handling", responder.dispatchForRegression(underscore) === underscore)
        let shiftedEquals = event(24, flags: .shift, characters: "=", ignoringModifiers: "=")
        check("Shift is accepted only for an actual plus character", responder.dispatchForRegression(shiftedEquals) === shiftedEquals)
        for flag: NSEvent.ModifierFlags in [.command, .control, .option] {
            let modifiedPlus = event(24, flags: [flag, .shift], characters: "+", ignoringModifiers: "=")
            let modifiedMinus = event(27, flags: flag, characters: "-")
            check("Modified plus \(flag.rawValue) stays native", responder.dispatchForRegression(modifiedPlus) === modifiedPlus)
            check("Modified minus \(flag.rawValue) stays native", responder.dispatchForRegression(modifiedMinus) === modifiedMinus)
        }
        let plusKeyUp = event(24, flags: .shift, type: .keyUp, characters: "+", ignoringModifiers: "=")
        let beforeRelease = zooms.count
        check("Zoom key release retains native handling without another command", responder.dispatchForRegression(plusKeyUp) === plusKeyUp && zooms.count == beforeRelease)
        let protectedSeeks = store.fakeKeyboardConductor.seekRequests.count
        let protectedShuttles = store.fakeKeyboardConductor.shuttleRequests.count
        let protectedPauses = store.fakeKeyboardConductor.pauseRequests.count
        let protectedFrame = store.frame, protectedSong = store.sceneID
        store.automationState = "Armed"
        check("Timeline zoom remains available while armed", responder.dispatchForRegression(zoomIn) == nil && store.isArmed)
        store.ltcActive = true
        check("Timeline zoom remains available while following LTC", responder.dispatchForRegression(event(27, characters: "-")) == nil && store.ltcActive)
        store.recording = true
        check("Timeline zoom remains available during switch recording", responder.dispatchForRegression(zoomIn) == nil && store.recording)
        check("Zoom never dispatches transport changes or changes the live song clock", store.fakeKeyboardConductor.seekRequests.count == protectedSeeks && store.fakeKeyboardConductor.shuttleRequests.count == protectedShuttles && store.fakeKeyboardConductor.pauseRequests.count == protectedPauses && store.frame == protectedFrame && store.sceneID == protectedSong)
        store.recording = false; store.ltcActive = false; store.automationState = "Disarmed"
        window.makeFirstResponder(field)
        let textPlus = event(24, flags: .shift, characters: "+", ignoringModifiers: "=")
        check("Text field retains plus without zooming", responder.dispatchForRegression(textPlus) === textPlus)
        window.makeFirstResponder(cueTable)
        let tableMinus = event(27, characters: "-")
        check("Native cue tables retain minus without zooming", responder.dispatchForRegression(tableMinus) === tableMinus)
        window.makeFirstResponder(nativeButton)
        check("Native controls retain plus without zooming", responder.dispatchForRegression(textPlus) === textPlus)
        window.makeFirstResponder(responder)
        window.pretendSheet = other
        check("Attached sheets retain plus and minus", responder.dispatchForRegression(textPlus) === textPlus && responder.dispatchForRegression(tableMinus) === tableMinus)
        window.pretendSheet = nil; window.pretendKey = false
        check("Inactive timeline windows retain zoom keys", responder.dispatchForRegression(textPlus) === textPlus)
        window.pretendKey = true
        let otherPlus = event(24, flags: .shift, in: other, characters: "+", ignoringModifiers: "=")
        check("Another window never dispatches timeline zoom", responder.dispatchForRegression(otherPlus) === otherPlus)
        other.makeFirstResponder(previewResponder)
        let previewZoomCount = zooms.count
        check("Preview without a zoom callback retains plus", previewResponder.dispatchForRegression(otherPlus) === otherPlus)
        // Writing aids are timeline commands, never global typing hooks.
        var descriptionPreferences = UserPreferences()
        check("Default description palette chord", TimelineKeyboardResponder.descriptionCommand(keyCode: 2, modifiers: [.command, .shift], preferences: descriptionPreferences) == .palette)
        check("Split is a focused timeline Cmd-B command", TimelineKeyboardResponder.editingCommand(keyCode: 11, modifiers: .command) == .split)
        check("Option arrows nudge shared cut by exactly one frame", TimelineKeyboardResponder.editingCommand(keyCode: 123, modifiers: .option) == .nudgeCut(-1) && TimelineKeyboardResponder.editingCommand(keyCode: 124, modifiers: .option) == .nudgeCut(1))
        check("Option-Shift arrows nudge shared cut by exactly five frames", TimelineKeyboardResponder.editingCommand(keyCode: 123, modifiers: [.option, .shift]) == .nudgeCut(-5) && TimelineKeyboardResponder.editingCommand(keyCode: 124, modifiers: [.option, .shift]) == .nudgeCut(5))
        check("Split and cut nudges release other modifier chords", TimelineKeyboardResponder.editingCommand(keyCode: 11, modifiers: [.command, .shift]) == nil && TimelineKeyboardResponder.editingCommand(keyCode: 124, modifiers: [.command, .option]) == nil)
        check("Default description workspace chord", TimelineKeyboardResponder.descriptionCommand(keyCode: 14, modifiers: [.command, .shift], preferences: descriptionPreferences) == .workspace)
        check("Default previous-camera description chord", TimelineKeyboardResponder.descriptionCommand(keyCode: 35, modifiers: [.command, .shift], preferences: descriptionPreferences) == .previousCameraDescription)
        for (index, key) in [UInt16(18),19,20,21,23,22,26,28,25].enumerated() {
            check("Favorite physical number key \(index + 1)", TimelineKeyboardResponder.descriptionCommand(keyCode: key, modifiers: [.command, .control], preferences: descriptionPreferences) == .favorite(index + 1))
        }
        for key: UInt16 in [38,40,37,12,13,123,124,125,126,8,9,45] {
            check("Description chords preserve existing plain key \(key)", TimelineKeyboardResponder.descriptionCommand(keyCode: key, modifiers: [], preferences: descriptionPreferences) == nil)
        }
        descriptionPreferences.descriptionShortcutModifiers = .controlOption
        check("Custom palette modifier is used", TimelineKeyboardResponder.descriptionCommand(keyCode: 2, modifiers: [.control, .option], preferences: descriptionPreferences) == .palette)
        check("Old palette chord is released", TimelineKeyboardResponder.descriptionCommand(keyCode: 2, modifiers: [.command, .shift], preferences: descriptionPreferences) == nil)
        descriptionPreferences.descriptionShortcutsEnabled = false
        check("Writing shortcuts can be disabled", TimelineKeyboardResponder.descriptionCommand(keyCode: 18, modifiers: [.command, .control], preferences: descriptionPreferences) == nil)
        let legacyFavoritePreferences = try! JSONDecoder().decode(UserPreferences.self, from: Data("{\"favoriteShortcutModifiers\":\"commandShift\"}".utf8))
        check("Legacy favorite slot one retains its available combination", TimelineKeyboardResponder.descriptionCommand(keyCode: 18, modifiers: [.command, .shift], preferences: legacyFavoritePreferences) == .favorite(1))
        for (slot,key) in [(3,UInt16(20)),(4,21),(5,23),(6,22)] {
            check("Legacy favorite \(slot) dispatch uses its reserved-key fallback consistently", TimelineKeyboardResponder.descriptionCommand(keyCode: key, modifiers: [.command, .control], preferences: legacyFavoritePreferences) == .favorite(slot) && TimelineKeyboardResponder.descriptionCommand(keyCode: key, modifiers: [.command, .shift], preferences: legacyFavoritePreferences) == nil)
        }
        store.preferences.update { $0.descriptionShortcutsEnabled = true; $0.descriptionShortcutModifiers = .commandShift }
        window.makeFirstResponder(responder)
        store.showShotDescriptionWorkspace = false
        check("Workspace chord dispatches only on focused timeline", responder.dispatchForRegression(event(14, flags: [.command, .shift])) == nil && store.showShotDescriptionWorkspace)
        store.showShotDescriptionWorkspace = false
        check("Held workspace chord does not repeat presentation", responder.dispatchForRegression(event(14, flags: [.command, .shift], repeated: true)) == nil && !store.showShotDescriptionWorkspace)
        window.makeFirstResponder(field)
        let descriptionTextEvent = event(14, flags: [.command, .shift])
        check("Writing fields retain description chords", responder.dispatchForRegression(descriptionTextEvent) === descriptionTextEvent && !store.showShotDescriptionWorkspace)
        window.makeFirstResponder(responder); window.pretendSheet = other
        check("Attached sheets retain description chords", responder.dispatchForRegression(descriptionTextEvent) === descriptionTextEvent && !store.showShotDescriptionWorkspace)
        window.pretendSheet = nil
        let previewMinus = event(78, flags: .numericPad, in: other, characters: "-")
        check("Preview without a zoom callback retains keypad minus", previewResponder.dispatchForRegression(previewMinus) === previewMinus && zooms.count == previewZoomCount)
        responder.onZoom = nil
        check("Timeline without a zoom callback retains plus", responder.dispatchForRegression(zoomIn) === zoomIn)
        check("ANSI and keypad fallback work when native events omit their text", TimelineKeyboardResponder.zoomCommand(keyCode: 24, characters: nil, modifiers: []) == .zoomIn && TimelineKeyboardResponder.zoomCommand(keyCode: 27, characters: "", modifiers: []) == .zoomOut && TimelineKeyboardResponder.zoomCommand(keyCode: 69, characters: "", modifiers: .numericPad) == .zoomIn && TimelineKeyboardResponder.zoomCommand(keyCode: 78, characters: nil, modifiers: .numericPad) == .zoomOut)
        check("Missing characters never infer shifted plus by key position", TimelineKeyboardResponder.zoomCommand(keyCode: 24, characters: nil, modifiers: .shift) == nil)

        // Configured bindings use the same focus, sheet and repeat guards as
        // defaults. This exercises the real local monitor dispatch path.
        check("Editing shortcut model rejects another action's key", store.preferences.setTimelineShortcut(.init(37), for: .reverse) == .conflict(.forward))
        check("Editing shortcut model rejects macOS quit and app transport keys", store.preferences.setTimelineShortcut(.init(12,8), for: .reverse) == .reserved && store.preferences.setTimelineShortcut(.init(49), for: .reverse) == .reserved)
        check("A custom reverse shortcut is accepted", store.preferences.setTimelineShortcut(.init(16), for: .reverse) == nil)
        check("Custom shuttle key routes and old J is released", TimelineKeyboardResponder.shuttleCommand(keyCode: 16, modifiers: [], preferences: store.preferences.configuration) == .reverse && TimelineKeyboardResponder.shuttleCommand(keyCode: 38, modifiers: [], preferences: store.preferences.configuration) == nil)
        other.makeFirstResponder(previewResponder)
        let previewCustom = event(16, in: other)
        let previewShuttleBefore = store.fakeKeyboardConductor.shuttleRequests.count
        check("Large preview uses the custom shuttle key", previewResponder.dispatchForRegression(previewCustom) == nil && store.fakeKeyboardConductor.shuttleRequests.count == previewShuttleBefore + 1)
        window.makeFirstResponder(field)
        let customTextEvent = event(16)
        let customSeekBefore = store.fakeKeyboardConductor.seekRequests.count
        check("Text fields retain custom timeline keys", responder.dispatchForRegression(customTextEvent) === customTextEvent && store.fakeKeyboardConductor.seekRequests.count == customSeekBefore)
        check("Custom frame shortcut accepts modifiers", store.preferences.setTimelineShortcut(.init(5,5), for: .nextFrame) == nil)
        check("Custom navigation releases the old arrow", TimelineKeyboardResponder.direction(keyCode: 5, modifiers: [.shift,.option], preferences: store.preferences.configuration) == .nextFrame && TimelineKeyboardResponder.direction(keyCode: 124, modifiers: [], preferences: store.preferences.configuration) == nil)
        check("Custom copy accepts a new modifier chord", store.preferences.setTimelineShortcut(.init(8,10), for: .copy) == nil)
        window.makeFirstResponder(field)
        let customCopyEvent = event(8, flags: [.command,.control])
        check("Text editor retains configured copy chord", responder.dispatchForRegression(customCopyEvent) === customCopyEvent)
        check("Custom zoom accepts a new physical key", store.preferences.setTimelineShortcut(.init(5), for: .zoomIn) == nil)
        check("Custom zoom releases plus and uses the assigned key", TimelineKeyboardResponder.zoomCommand(keyCode: 5, characters: "f", modifiers: [], preferences: store.preferences.configuration) == .zoomIn && TimelineKeyboardResponder.zoomCommand(keyCode: 24, characters: "+", modifiers: [], preferences: store.preferences.configuration) == nil)
        store.preferences.resetTimelineShortcuts()
        check("Reset restores editing and shuttle defaults", store.preferences.configuration.timelineShortcuts.isEmpty && TimelineKeyboardResponder.shuttleCommand(keyCode: 38, modifiers: [], preferences: store.preferences.configuration) == .reverse)

        let selectionA = Shot(sourceID: 1, startFrame: 100, durationFrames: 20)
        let selectionHidden = Shot(sourceID: 2, startFrame: 130, durationFrames: 20)
        let selectionOutside = Shot(sourceID: 1, startFrame: 400, durationFrames: 20)
        let selectionOther = Shot(sourceID: 1, startFrame: 100, durationFrames: 20)
        let selectionFirst = ShowScene(name: "Selection first", startFrame: 100, durationFrames: 100, shots: [selectionA, selectionHidden, selectionOutside])
        let selectionSecond = ShowScene(name: "Selection second", startFrame: 100, durationFrames: 100, shots: [selectionOther])
        store.project.scenes = [selectionFirst, selectionSecond]; store.sceneID = selectionFirst.id
        store.project.timelineLanes.hiddenLaneIDs = [TimelineLaneConfiguration.key(sourceID: 2, route: selectionHidden.route)]
        let selectionIDs = Set([selectionA.id,selectionHidden.id,selectionOutside.id,selectionOther.id])
        store.setTimelineShotSelection(selectionIDs, primaryID: selectionOther.id)
        let selectionOriginal = store.project, selectionFrame = store.frame
        let selectionSceneID = store.sceneID
        let selectionSeekCount = store.fakeKeyboardConductor.seekRequests.count
        let selectionShuttleCount = store.fakeKeyboardConductor.shuttleRequests.count
        let selectionUpdateCount = store.fakeKeyboardConductor.updates
        let summary = store.timelineSelectionVisibility(wholeSetlist: false, cameras: true)
        check("Selection summary counts hidden lanes other songs and outside-segment shots", summary.selected.count == 4 && summary.hiddenIDs == Set([selectionHidden.id,selectionOutside.id,selectionOther.id]) && summary.songCount == 2)
        check("An off-song selection requests a wider view rather than another live song", summary.requiresWholeSetlist && store.sceneID == selectionSceneID)
        let allSummary = store.timelineSelectionVisibility(wholeSetlist: true, cameras: true)
        check("Whole-setlist summary disambiguates repeated source timecodes", allSummary.hiddenIDs == Set([selectionHidden.id,selectionOutside.id]) && allSummary.visibleIDs.contains(selectionOther.id))
        let outputSummary = store.timelineSelectionVisibility(wholeSetlist: false, cameras: false)
        check("Camera visibility does not hide an output-layout selection", outputSummary.visibleIDs == Set([selectionA.id,selectionHidden.id]))
        store.removeHiddenTimelineSelection(wholeSetlist: false, cameras: true)
        check("Remove hidden changes only selection and preserves shots", store.selectedShotIDs == Set([selectionA.id]) && store.project == selectionOriginal && store.frame == selectionFrame && store.fakeKeyboardConductor.seekRequests.count == selectionSeekCount && store.fakeKeyboardConductor.shuttleRequests.count == selectionShuttleCount && store.fakeKeyboardConductor.updates == selectionUpdateCount)
        store.setTimelineShotSelection(selectionIDs, primaryID: selectionOther.id)
        store.revealSelectedTimelineLanes(cameras: true)
        check("Show selection reveals lanes and preserves the global group and live song", store.selectedShotIDs == selectionIDs && store.selectedShotID == selectionOther.id && store.sceneID == selectionSceneID && store.project.timelineLanes.hiddenLaneIDs.isEmpty && store.fakeKeyboardConductor.seekRequests.count == selectionSeekCount && store.fakeKeyboardConductor.shuttleRequests.count == selectionShuttleCount && store.fakeKeyboardConductor.updates == selectionUpdateCount)
        previewResponder.removeMonitor()
        responder.removeMonitor()
        print("Timeline keyboard regressions: \(checks) checked, \(failures) failed")
        if failures > 0 { exit(1) }
    }
}
