import AppKit
import SwiftUI

private final class TimelineEditCommandTestWindow: NSWindow { override var isKeyWindow: Bool { true } }
@MainActor private extension TimelineKeyboardResponder {
    func editingDispatchForRegression(_ event: NSEvent) -> NSEvent? { handle(event) }
}

/// Real responder/AppStore commit path with private clipboard, inert adapters
/// and unordered native controls. User pasteboard and projects remain untouched.
@MainActor func runTimelineEditCommandInterfaceRegression(store: AppStore, check: (String, Bool) -> Void) {
    let old = store.project, oldScene = store.sceneID, oldSelected = store.selectedShotID, oldAutomation = store.automationState
    let oldClock = store.playback.sample, oldPlaying = store.playing, oldLTC = store.ltcActive, oldRecording = store.recording, oldSource = store.selectedSourceID
    let clipboard = NSPasteboard(name: .init("pl.kosa.KosaEdit.tests.Clipboard." + UUID().uuidString))
    let previousRippleScope = UserDefaults.standard.object(forKey: "timeline.rippleScope")
    UserDefaults.standard.set(TimelineRippleScope.song.rawValue, forKey: "timeline.rippleScope")
    let route = SwitcherRoute()
    let first = Shot(sourceID: 1, startFrame: 100, durationFrames: 100, title: "First", notes: "Hold")
    let next = Shot(sourceID: 2, startFrame: 200, durationFrames: 100, title: "Next")
    let aux = Shot(sourceID: 1, startFrame: 100, durationFrames: 300, route: .init(kind: .aux))
    let scene = ShowScene(name: "Private edit", startFrame: 100, durationFrames: 500, shots: [first,next,aux])
    let baseline = ShowProject(sources: [.init(id: 1, inputID: 1, name: "One"), .init(id: 2, inputID: 2, name: "Two")], scenes: [scene])
    defer { store.project = old; store.sceneID = oldScene; store.selectedShotID = oldSelected; store.automationState = oldAutomation; store.playback.apply(oldClock); store.playing = oldPlaying; store.ltcActive = oldLTC; store.recording = oldRecording; store.selectedSourceID = oldSource; clipboard.releaseGlobally(); if let previousRippleScope { UserDefaults.standard.set(previousRippleScope, forKey: "timeline.rippleScope") } else { UserDefaults.standard.removeObject(forKey: "timeline.rippleScope") } }
    store.project = baseline; store.sceneID = scene.id; store.automationState = "Disarmed"; store.ltcActive = false; store.recording = false; store.playing = false; store.selectCue(first.id); store.playback.setRunning(false); store.playback.setFrame(400)
    let undo = store.interfaceUndoCount
    check("copy shot writes typed payload to a private clipboard", store.copyTimelineShot(to: clipboard) && clipboard.data(forType: AppStore.timelineShotPasteboardType) != nil)
    check("copy does not mutate or add an Undo step", store.project == baseline && store.interfaceUndoCount == undo)
    check("paste at playhead commits one new cue and one Undo step", store.pasteTimelineShot(from: clipboard) && store.project.scenes[0].shots.count == 4 && store.interfaceUndoCount == undo + 1)
    let pasted = store.project.scenes[0].shots.last!
    check("paste retains title description camera output and duration with a fresh identity", pasted.id != first.id && pasted.startFrame == 400 && pasted.durationFrames == 100 && pasted.title == first.title && pasted.notes == first.notes && pasted.sourceID == 1 && pasted.route == route)
    let afterPaste = store.project
    check("paste refuses overlap without changing the project", !store.pasteTimelineShot(from: clipboard) && store.project == afterPaste)
    store.undo(); check("Undo restores exactly the pre-paste scene", store.project.scenes == baseline.scenes)
    store.project = baseline; store.sceneID = scene.id; store.selectCue(first.id); store.playback.setFrame(150)
    check("regular Q trims just the selected cue start", store.regularTrimTimeline(.previous) && store.project.scenes[0].shots[0].startFrame == 150 && store.project.scenes[0].shots[0].endFrame == 200 && store.project.scenes[0].shots[1] == next && store.project.scenes[0].durationFrames == 500)
    store.project = baseline; store.selectCue(first.id); store.playback.setFrame(150)
    check("regular W trims just the selected cue end", store.regularTrimTimeline(.next) && store.project.scenes[0].shots[0].durationFrames == 50 && store.project.scenes[0].shots[1] == next)
    store.project = baseline; store.selectCue(first.id); store.playback.setFrame(150)
    check("ripple Q closes all output gaps in one song", store.rippleTrimTimeline(.previous, scope: .song) && store.project.scenes[0].durationFrames == 450 && store.project.scenes[0].shots[1].startFrame == 150 && store.project.scenes[0].shots[2].durationFrames == 250)
    store.project = baseline; store.selectCue(first.id); store.playback.setFrame(150)
    check("route-only ripple preserves AUX and the song duration", store.rippleTrimTimeline(.next, scope: .route) && store.project.scenes[0].durationFrames == 500 && store.project.scenes[0].shots[2] == aux && store.project.scenes[0].shots[1].startFrame == 150)
    store.project = baseline; store.sceneID = scene.id; store.selectCue(first.id); store.playback.setFrame(150); store.automationState = "Armed"; store.project.settings.editWhileArmed = false
    let armed = store.project
    check("ARM guard blocks paste regular trim and ripple trim without mutations", !store.pasteTimelineShot(from: clipboard) && !store.regularTrimTimeline(.next) && !store.rippleTrimTimeline(.previous) && store.project == armed)
    store.automationState = "Disarmed"; store.project = baseline; store.sceneID = scene.id; store.selectCue(first.id); store.playback.setFrame(150)
    let responder = TimelineKeyboardResponder(frame: .init(x: 0, y: 0, width: 300, height: 100)); responder.store = store; responder.editingPasteboard = clipboard
    let window = TimelineEditCommandTestWindow(contentRect: responder.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.contentView = responder; _ = window.makeFirstResponder(responder)
    defer { window.close() }
    func key(_ code: UInt16, flags: NSEvent.ModifierFlags = [], repeated: Bool = false) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: repeated, keyCode: code)!
    }
    clipboard.clearContents()
    check("focused Cmd-C invokes typed cue copy through the native responder", responder.editingDispatchForRegression(key(8, flags: .command)) == nil && clipboard.data(forType: AppStore.timelineShotPasteboardType) != nil)
    store.playback.setFrame(400)
    check("focused Cmd-V invokes safe paste through the native responder", responder.editingDispatchForRegression(key(9, flags: .command)) == nil && store.project.scenes[0].shots.count == 4 && store.project.scenes[0].shots.last?.startFrame == 400)
    store.project = baseline; store.sceneID = scene.id; store.selectCue(first.id); store.playback.setFrame(150)
    store.shotEditorRequest = nil
    check("focused Cmd-N opens the shot editor at the playhead", responder.editingDispatchForRegression(key(45, flags: .command)) == nil && store.shotEditorRequest?.original == nil && store.shotEditorRequest?.draft.startFrame == 150 && store.shotEditorRequest?.sceneID == scene.id)
    store.shotEditorRequest = nil
    check("focused Q invokes ripple previous edit through the native responder", responder.editingDispatchForRegression(key(12)) == nil && store.project.scenes[0].durationFrames == 450 && store.project.scenes[0].shots[1].startFrame == 150)
    store.project = baseline; store.sceneID = scene.id; store.selectCue(first.id); store.playback.setFrame(150)
    check("focused W invokes ripple next edit through the native responder", responder.editingDispatchForRegression(key(13)) == nil && store.project.scenes[0].durationFrames == 450 && store.project.scenes[0].shots[1].startFrame == 150)
    store.project = baseline; store.sceneID = scene.id; store.selectCue(first.id); store.playback.setFrame(150)
    let optionW = key(13, flags: .option)
    check("focused timeline routes Option-W through its actual responder", responder.editingDispatchForRegression(optionW) == nil && store.project.scenes[0].shots[0].durationFrames == 50)
    let unchanged = store.project
    check("holding an editing key cannot repeat a destructive trim", responder.editingDispatchForRegression(key(13, flags: .option, repeated: true)) == nil && store.project == unchanged)
    let field = NSTextView(frame: .init(x: 0, y: 0, width: 100, height: 30)); responder.addSubview(field); window.makeFirstResponder(field)
    for (code, flags, label) in [(UInt16(12), NSEvent.ModifierFlags(), "Q"), (UInt16(13), NSEvent.ModifierFlags.option, "Option-W"), (UInt16(8), NSEvent.ModifierFlags.command, "Cmd-C"), (UInt16(9), NSEvent.ModifierFlags.command, "Cmd-V"), (UInt16(45), NSEvent.ModifierFlags.command, "Cmd-N")] {
        let event = key(code, flags: flags)
        check("text editor keeps native " + label + " handling", responder.editingDispatchForRegression(event) === event && store.project == unchanged)
    }
    window.makeFirstResponder(responder); responder.allowsArrows = false
    let videoQ = key(12)
    check("large video preview does not consume timeline editing keys", responder.editingDispatchForRegression(videoQ) === videoQ && store.project == unchanged)
    for flags: NSEvent.ModifierFlags in [.command,.control,.shift,[.option,.shift]] {
        check("modified Q retains native handling \(flags.rawValue)", TimelineKeyboardResponder.editingCommand(keyCode: 12, modifiers: flags) == nil)
    }
    check("Cmd-N is recognized as a new shot with no Cmd-Shift-N collision", TimelineKeyboardResponder.editingCommand(keyCode: 45, modifiers: .command) == .newShot && TimelineKeyboardResponder.editingCommand(keyCode: 45, modifiers: [.command,.shift]) == nil)
}
