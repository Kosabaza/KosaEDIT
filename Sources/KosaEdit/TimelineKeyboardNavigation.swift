import AppKit
import AVKit
import SwiftUI
import KosaCore

@MainActor extension AppStore {
    var canNavigateTimeline: Bool { !ltcActive && !recording }

    /// Uses the normal seek path, including the project's armed seek policy.
    /// Clock playback continues when it was already running internally.
    @discardableResult func navigateTimeline(_ direction: TimelineNavigation.Direction, wholeSetlist: Bool,
                                            from location: TimelineNavigation.Location? = nil,
                                            navigation: TimelineNavigation? = nil) -> TimelineNavigation.Location? {
        guard canNavigateTimeline else { return nil }
        let visibleSources = layout == .cameras ? Set(project.sources.map(\.id)) : nil
        let model = navigation ?? TimelineNavigation(scenes: project.scenes, selectedSceneID: sceneID,
            wholeSetlist: wholeSetlist, sourceIDs: visibleSources, maximumFrame: project.frameRate.framesPerDay - 1)
        let frame = location?.frame ?? playback.sample.displayFrame(at: ProcessInfo.processInfo.systemUptime)
        guard let destination = model.destination(direction, frame: frame, selectedSceneID: location?.sceneID ?? sceneID) else { return nil }
        if destination.sceneID != sceneID { selectScene(destination.sceneID, seekToStart: false) }
        seek(destination.frame)
        return destination
    }
}

/// A dedicated responder gives plain arrows and J/K/L to the timeline only
/// after the operator clicks its tracks. Editable controls keep native keys.
struct TimelineKeyboardNavigation: NSViewRepresentable {
    let store: AppStore
    let wholeSetlist: Bool
    var layout: TimelineLayout? = nil
    var allowsArrows = true
    var acceptsVideoSurface = false
    var onZoom: ((TimelineZoom.Command) -> Void)? = nil
    var onFocusChange: (Bool) -> Void = { _ in }

    func makeNSView(context: Context) -> TimelineKeyboardResponder {
        let view = TimelineKeyboardResponder()
        view.store = store; view.wholeSetlist = wholeSetlist; view.layoutOverride = layout
        view.allowsArrows = allowsArrows; view.acceptsVideoSurface = acceptsVideoSurface
        view.onZoom = onZoom
        view.onFocusChange = onFocusChange
        return view
    }
    func updateNSView(_ view: TimelineKeyboardResponder, context: Context) {
        view.store = store; view.wholeSetlist = wholeSetlist; view.layoutOverride = layout
        view.allowsArrows = allowsArrows; view.acceptsVideoSurface = acceptsVideoSurface
        view.onZoom = onZoom
        view.onFocusChange = onFocusChange
    }
    static func dismantleNSView(_ view: TimelineKeyboardResponder, coordinator: ()) { view.removeMonitor() }
}

@MainActor final class TimelineKeyboardResponder: NSView {
    weak var store: AppStore?
    var editingPasteboard: NSPasteboard = .general
    var wholeSetlist = false
    var layoutOverride: TimelineLayout?
    var allowsArrows = true
    var acceptsVideoSurface = false
    var onZoom: ((TimelineZoom.Command) -> Void)? = nil
    var onFocusChange: (Bool) -> Void = { _ in }
    private var monitor: Any?
    private var focusObservers: [NSObjectProtocol] = []
    private var pendingLocation: TimelineNavigation.Location?
    private var focusGeneration: UInt64 = 0
    private var cachedRevision: UInt64?
    private var cachedSceneID: UUID?
    private var cachedWholeSetlist = false
    private var cachedLayout: TimelineLayout?
    private var cachedNavigation: TimelineNavigation?

    override var acceptsFirstResponder: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { onFocusChange(window?.isKeyWindow == true) }
        return accepted
    }
    override func resignFirstResponder() -> Bool {
        let accepted = super.resignFirstResponder()
        if accepted { resetNavigation(); onFocusChange(false) }
        return accepted
    }

    private func resetNavigation() {
        pendingLocation = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        removeMonitor()
        guard let window else { return }
        focusObservers = [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification].map { name in
            NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self, weak window] _ in
                // This observer explicitly runs on the main operation queue.
                MainActor.assumeIsolated {
                    guard let self, let window else { return }
                    if !window.isKeyWindow { self.resetNavigation() }
                    self.onFocusChange(window.isKeyWindow && window.firstResponder === self)
                }
            }
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .leftMouseDown]) { [weak self] event in
            guard let self else { return event }
            return self.handle(event)
        }
    }
    func removeMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        focusObservers.forEach(NotificationCenter.default.removeObserver)
        focusObservers.removeAll()
        monitor = nil; resetNavigation(); focusGeneration &+= 1
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        // A later mouse-down invalidates a deferred claim even when it is in
        // another window. Otherwise a stale click can steal focus back.
        if event.type == .leftMouseDown { focusGeneration &+= 1 }
        guard let window, event.window === window else { return event }
        // Native shot controls accept the activation click. Claim its editing
        // surface before AppKit finishes making the window key; key commands
        // themselves still require the key window below.
        guard event.type == .leftMouseDown || window.isKeyWindow else { return event }
        guard window.attachedSheet == nil, NSApp.modalWindow == nil else { return event }
        if event.type == .leftMouseDown {
            resetNavigation()
            let inside = bounds.contains(convert(event.locationInWindow, from: nil))
            if !inside {
                if window.firstResponder === self { window.makeFirstResponder(nil) }
                return event
            }
            let contentPoint = window.contentView?.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
            let hit = window.contentView?.hitTest(contentPoint)
            guard Self.isTimelineSurface(hit, acceptsVideo: acceptsVideoSurface) else {
                if window.firstResponder === self { window.makeFirstResponder(nil) }
                return event
            }
            let generation = focusGeneration
            window.makeFirstResponder(self)
            // SwiftUI can move the responder during scene-button/shot handling.
            // Restore only this click's claim, without overriding text editing.
            DispatchQueue.main.async { [weak self, weak window] in
                guard let self, let window, window.isKeyWindow, window.attachedSheet == nil,
                      NSApp.modalWindow == nil, self.window === window,
                      self.focusGeneration == generation else { return }
                if !Self.isEditableInput(window.firstResponder) { window.makeFirstResponder(self) }
            }
            return event
        }
        if event.type == .keyUp { return event }
        guard window.firstResponder === self else { return event }
        guard let store else { return event }
        let preferences = store.preferences.configuration
        if let onZoom, let command = Self.zoomCommand(keyCode: event.keyCode, characters: event.characters, modifiers: event.modifierFlags, preferences: preferences) {
            // Zoom changes only the viewport, so it remains available with ARM,
            // LTC follow and rehearsal recording. Held keys repeat normally.
            onZoom(command)
            return nil
        }
        if allowsArrows, let command = Self.descriptionCommand(keyCode: event.keyCode,
            modifiers: event.modifierFlags, preferences: store.preferences.configuration) {
            resetNavigation()
            if !event.isARepeat { performDescriptionCommand(command) }
            return nil
        }
        if allowsArrows, let command = Self.editingCommand(keyCode: event.keyCode, modifiers: event.modifierFlags, preferences: preferences) {
            resetNavigation()
            if !event.isARepeat { performEditingCommand(command) }
            return nil
        }
        if let command = Self.shuttleCommand(keyCode: event.keyCode, modifiers: event.modifierFlags, preferences: preferences) {
            // A shuttle changes the clock anchor. A held arrow must therefore
            // start from the new sample rather than its previous pending seek.
            resetNavigation()
            guard store.canNavigateTimeline else {
                if !event.isARepeat { NSSound.beep() }
                return nil
            }
            // Holding J or L must not race through the speed ladder at the
            // user's macOS key-repeat rate; every step needs a new key press.
            if !event.isARepeat { store.shuttleTimeline(command) }
            return nil
        }
        guard allowsArrows, let direction = Self.direction(keyCode: event.keyCode, modifiers: event.modifierFlags, preferences: preferences) else { return event }
        guard store.canNavigateTimeline else {
            resetNavigation()
            if !event.isARepeat { NSSound.beep() }
            return nil
        }
        let visibleLayout = layoutOverride ?? store.layout
        if cachedRevision != store.projectRevision || cachedSceneID != store.sceneID ||
            cachedWholeSetlist != wholeSetlist || cachedLayout != visibleLayout {
            let contextChanged = cachedRevision != store.projectRevision || cachedWholeSetlist != wholeSetlist ||
                cachedLayout != visibleLayout || (!wholeSetlist && cachedSceneID != store.sceneID && pendingLocation?.sceneID != store.sceneID)
            cachedNavigation = TimelineNavigation(scenes: store.project.scenes, selectedSceneID: store.sceneID,
                wholeSetlist: wholeSetlist, sourceIDs: visibleLayout == .cameras ? Set(store.project.sources.map(\.id)) : nil,
                maximumFrame: store.project.frameRate.framesPerDay - 1)
            cachedRevision = store.projectRevision; cachedSceneID = store.sceneID
            cachedWholeSetlist = wholeSetlist; cachedLayout = visibleLayout
            if contextChanged { resetNavigation() }
        }
        // Separate rapid presses and direction changes must accumulate just
        // like autorepeat until the show clock acknowledges the latest seek.
        // Key-up only ends the physical key; it does not acknowledge a seek.
        let origin = store.timelineSeekPending ? pendingLocation : nil
        if let destination = store.navigateTimeline(direction, wholeSetlist: wholeSetlist, from: origin, navigation: cachedNavigation) {
            pendingLocation = destination
        } else { pendingLocation = origin }
        return nil
    }

    enum DescriptionCommand: Equatable { case palette, workspace, previousCameraDescription, favorite(Int) }
    static func descriptionModifiers(_ value: DescriptionShortcutModifiers) -> NSEvent.ModifierFlags {
        switch value {
        case .commandShift: return [.command, .shift]
        case .commandOption: return [.command, .option]
        case .commandControl: return [.command, .control]
        case .controlOption: return [.control, .option]
        }
    }
    static func descriptionCommand(keyCode: UInt16, modifiers: NSEvent.ModifierFlags,
                                   preferences: UserPreferences) -> DescriptionCommand? {
        guard preferences.descriptionShortcutsEnabled else { return nil }
        guard let action = action(keyCode: keyCode, modifiers: modifiers, preferences: preferences) else { return nil }
        switch action {
        case .descriptionPalette: return .palette
        case .descriptionWorkspace: return .workspace
        case .previousCameraDescription: return .previousCameraDescription
        default: return action.favoriteSlot.map { .favorite($0) }
        }
    }
    private func performDescriptionCommand(_ command: DescriptionCommand) {
        guard let store else { return }
        switch command {
        case .palette: _ = ShotDescriptionUIActions.quickDescription(store: store, anchor: self)
        case .workspace: store.openDescriptionWorkspace()
        case .previousCameraDescription: _ = store.copyPreviousCameraDescription()
        case .favorite(let slot): _ = store.applyDescriptionFavoriteSlot(slot)
        }
    }

    enum EditingCommand: Equatable { case copy, paste, newShot, quickAdd, duplicate, deleteSelection, ripplePrevious, rippleNext, trimPrevious, trimNext, split, nudgeCut(Int64) }
    static func binding(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> TimelineShortcutBinding {
        var flags = 0
        if modifiers.contains(.shift) { flags |= TimelineShortcutBinding.shift }
        if modifiers.contains(.control) { flags |= TimelineShortcutBinding.control }
        if modifiers.contains(.option) { flags |= TimelineShortcutBinding.option }
        if modifiers.contains(.command) { flags |= TimelineShortcutBinding.command }
        return .init(keyCode,flags)
    }
    static func action(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, preferences: UserPreferences) -> TimelineShortcutAction? {
        let chord = binding(keyCode: keyCode, modifiers: modifiers)
        return TimelineShortcutAction.allCases.first {
            (!$0.isDescription || preferences.descriptionShortcutsEnabled) && preferences.timelineShortcut($0) == chord
        }
    }
    static func editingCommand(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, preferences: UserPreferences = .init()) -> EditingCommand? {
        if preferences.timelineShortcuts[TimelineShortcutAction.deleteSelection.rawValue] == nil,
           [TimelineShortcutBinding(117), .init(51,TimelineShortcutBinding.command)].contains(binding(keyCode: keyCode, modifiers: modifiers)) { return .deleteSelection }
        guard let action = action(keyCode: keyCode, modifiers: modifiers, preferences: preferences) else { return nil }
        switch action {
        case .copy: return .copy
        case .paste: return .paste
        case .newShot: return .newShot
        case .quickAdd: return .quickAdd
        case .duplicate: return .duplicate
        case .deleteSelection: return .deleteSelection
        case .ripplePrevious: return .ripplePrevious
        case .rippleNext: return .rippleNext
        case .trimPrevious: return .trimPrevious
        case .trimNext: return .trimNext
        case .split: return .split
        case .nudgePrevious: return .nudgeCut(-1)
        case .nudgeNext: return .nudgeCut(1)
        case .nudgePreviousFive: return .nudgeCut(-5)
        case .nudgeNextFive: return .nudgeCut(5)
        default: return nil
        }
    }
    private func performEditingCommand(_ command: EditingCommand) {
        guard let store else { return }
        switch command {
        case .copy: _ = store.copyTimelineShot(to: editingPasteboard)
        case .paste: _ = store.pasteTimelineShot(from: editingPasteboard)
        case .newShot: store.newShotEditor(route: store.selectedShot?.route ?? .init())
        case .quickAdd: store.addShot()
        case .duplicate: store.duplicateShot()
        case .deleteSelection: _ = store.deleteTimelineSelection()
        case .ripplePrevious: _ = store.rippleTrimTimeline(.previous)
        case .rippleNext: _ = store.rippleTrimTimeline(.next)
        case .trimPrevious: _ = store.regularTrimTimeline(.previous)
        case .trimNext: _ = store.regularTrimTimeline(.next)
        case .split: _ = store.splitTimelineShotAtPlayhead()
        case .nudgeCut(let frames): _ = store.nudgeTimelineBoundary(frames)
        }
    }
    private func acceptsNativeEditingAction(_ command: EditingCommand) -> Bool {
        guard allowsArrows else { return false }
        // The standard Edit menu remains native in text fields. Its old key
        // equivalent must not reactivate a timeline shortcut after remapping.
        guard let event = NSApp.currentEvent, event.type == .keyDown else { return true }
        let chord = Self.binding(keyCode: event.keyCode, modifiers: event.modifierFlags)
        if command == .copy && chord != TimelineShortcutBinding(8,TimelineShortcutBinding.command) { return true }
        if command == .paste && chord != TimelineShortcutBinding(9,TimelineShortcutBinding.command) { return true }
        return Self.editingCommand(keyCode: event.keyCode, modifiers: event.modifierFlags,
            preferences: store?.preferences.configuration ?? .init()) == command
    }
    @objc func copy(_ sender: Any?) { if acceptsNativeEditingAction(.copy) { performEditingCommand(.copy) } }
    @objc func paste(_ sender: Any?) { if acceptsNativeEditingAction(.paste) { performEditingCommand(.paste) } }
    override func deleteBackward(_ sender: Any?) { if acceptsNativeEditingAction(.deleteSelection) { performEditingCommand(.deleteSelection) } }
    override func deleteForward(_ sender: Any?) { if acceptsNativeEditingAction(.deleteSelection) { performEditingCommand(.deleteSelection) } }

    static func direction(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, preferences: UserPreferences = .init()) -> TimelineNavigation.Direction? {
        switch action(keyCode: keyCode, modifiers: modifiers, preferences: preferences) {
        case .previousFrame: return .previousFrame
        case .nextFrame: return .nextFrame
        case .previousCut: return .previousCut
        case .nextCut: return .nextCut
        default: return nil
        }
    }

    static func zoomCommand(keyCode: UInt16, characters: String?, modifiers: NSEvent.ModifierFlags, preferences: UserPreferences = .init()) -> TimelineZoom.Command? {
        let resolved = action(keyCode: keyCode, modifiers: modifiers, preferences: preferences)
        if resolved == .zoomIn, preferences.timelineShortcuts[TimelineShortcutAction.zoomIn.rawValue] != nil { return .zoomIn }
        if resolved == .zoomOut, preferences.timelineShortcuts[TimelineShortcutAction.zoomOut.rawValue] != nil { return .zoomOut }
        guard modifiers.intersection([.command, .control, .option]).isEmpty else { return nil }
        let command: TimelineZoom.Command?
        // Resolve the resulting character first: Polish and other layouts may
        // put + on a different physical key. Shift belongs only to a real +.
        if modifiers.contains(.shift) { command = characters == "+" ? .zoomIn : nil }
        else {
            switch characters {
            case "+", "=": command = .zoomIn
            case "-": command = .zoomOut
            case .none, "":
                switch keyCode {
                case 24, 69: command = .zoomIn
                case 27, 78: command = .zoomOut
                default: command = nil
                }
            default: command = nil
            }
        }
        guard let command else { return nil }
        let action: TimelineShortcutAction = command == .zoomIn ? .zoomIn : .zoomOut
        return preferences.timelineShortcuts[action.rawValue] == nil ? command : nil
    }

    static func shuttleCommand(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, preferences: UserPreferences = .init()) -> TimelineShuttleCommand? {
        switch action(keyCode: keyCode, modifiers: modifiers, preferences: preferences) {
        case .reverse: return .reverse
        case .pause: return .pause
        case .forward: return .forward
        default: return nil
        }
    }

    /// AppKit field editors and native controls must retain their own arrows.
    static func isEditableResponder(_ responder: NSResponder?) -> Bool {
        responder is NSTextView || responder is NSControl || responder is NSTableView
    }
    /// A song strip is a button but belongs to the timeline. Text fields,
    /// popups, sliders, scrollers and tables must keep their native keyboard.
    private static func isEditableInput(_ responder: NSResponder?) -> Bool {
        if responder is NSButton && !(responder is NSPopUpButton) { return false }
        return isEditableResponder(responder)
    }
    static func isTimelineSurface(_ hit: NSView?, acceptsVideo: Bool = false) -> Bool {
        guard var current = hit else { return false }
        let controlRoles: Set<NSAccessibility.Role> = [.textField, .textArea, .comboBox, .popUpButton,
            .slider, .checkBox, .radioButton, .table, .list]
        while true {
            if isEditableInput(current) || (!acceptsVideo && current is AVPlayerView) { return false }
            if let role = current.accessibilityRole(), controlRoles.contains(role) { return false }
            guard let parent = current.superview else { break }
            current = parent
        }
        return true
    }
}
