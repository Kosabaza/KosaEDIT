import AppKit
import SwiftUI

@MainActor private extension TimelineKeyboardResponder {
    func durationDispatchForRegression(_ event: NSEvent) -> NSEvent? { handle(event) }
}
private final class DurationKeyboardWindow: NSWindow {
    override var isKeyWindow: Bool { true }
}
@MainActor private extension AppStore {
    var durationSeekCount: Int { conductor.seekRequests.count }
    var durationShuttleCount: Int { conductor.shuttleRequests.count }
}

/// Real field-editor typing in an unordered window with inert test adapters.
@MainActor func runShotDurationInterfaceRegression(store: AppStore, check: (String, Bool) -> Void, folder: URL, messageVisible: (NSView, String) -> Bool) {
    let original = store.project, language = store.language, selection = store.selectedShotID, sceneID = store.sceneID
    defer {
        store.project = original; store.language = language; store.loadTranslations()
        store.selectedShotID = selection; store.sceneID = sceneID
    }
    let shot = Shot(sourceID: 1, startFrame: 0, durationFrames: 1853)
    let aux = Shot(sourceID: 1, startFrame: 0, durationFrames: 1853, route: .init(kind: .aux))
    let song = ShowScene(name: "Duration input", startFrame: 0, durationFrames: 1853, shots: [shot, aux])
    store.project = .init(sources: [.init(id: 1, inputID: 1, name: "Camera")], scenes: [song])
    store.sceneID = song.id; store.selectedShotID = shot.id; store.projectDocumentActivity = .idle; store.automationState = "Disarmed"
    store.language = "en"; store.loadTranslations()
    store.persistProjectConfiguration(markDirty: false)
    let baseline = store.project, clock = store.playback.sample
    let host = NSHostingView(rootView: ShotDurationField(shot: shot, sceneID: song.id, projectID: store.project.id).environmentObject(store).padding(12))
    let window = DurationKeyboardWindow(contentRect: .init(x: 0, y: 0, width: 304, height: 260), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.appearance = .init(named: .darkAqua); window.contentView = host
    let timeline = TimelineKeyboardResponder(frame: .zero); timeline.store = store
    host.addSubview(timeline)
    defer { timeline.removeMonitor(); window.close() }
    func settle() {
        host.layoutSubtreeIfNeeded(); window.displayIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.06)); host.layoutSubtreeIfNeeded()
    }
    func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    func type(_ value: String, into field: NSTextField) -> Bool {
        _ = window.makeFirstResponder(field); settle()
        guard let editor = field.currentEditor() as? NSTextView else { return false }
        editor.selectAll(nil); editor.insertText(value, replacementRange: editor.selectedRange()); settle()
        return true
    }
    settle()
    guard let field = descendants(host).compactMap({ $0 as? NSTextField }).first(where: { $0.isEditable && $0.placeholderString == store.tr("Frames") }) else {
        check("inspector duration exposes its actual native input", false); return
    }
    check("inspector duration displays 1853 as an ungrouped frame count", field.stringValue == "1853")
    check("inspector duration accepts native keyboard input above 1853", type("10000", into: field))
    check("typing a longer duration retains all digits and leaves the project untouched", field.stringValue == "10000" && store.project == baseline && store.playback.sample == clock)
    _ = window.makeFirstResponder(nil); settle()
    print("DURATION native blur diagnostics: shots " + store.project.scenes[0].shots.map { "\($0.id == shot.id ? "Program" : "AUX")=\($0.durationFrames)" }.joined(separator: ", ") + "; song=\(store.project.scenes[0].durationFrames); field=\(field.stringValue)")
    check("leaving the native duration field commits its exact value and extends the song", store.project.scenes[0].shots[0].durationFrames == 10_000 && store.project.scenes[0].durationFrames == 10_000 && store.project.scenes[0].shots[1] == aux && field.stringValue == "10000")
    check("native duration accepts a second exact keyboard duration", type("12000", into: field))
    if let editor = field.currentEditor() as? NSTextView {
        editor.doCommand(by: #selector(NSTextView.insertNewline(_:))); settle()
        check("Enter commits the exact native duration and extends the song without a blur workaround", store.project.scenes[0].shots[0].durationFrames == 12_000 && store.project.scenes[0].durationFrames == 12_000 && field.stringValue == "12000")
    } else { check("Enter has an active native duration editor", false) }
    let extended = store.project
    check("native frame count accepts invalid draft text for validation", type("1.853", into: field))
    _ = window.makeFirstResponder(nil); settle()
    check("grouped frame input cannot silently become a different duration", store.project == extended && field.stringValue == "1.853")
    check("duration validation shows its in-panel message", messageVisible(host, store.tr("Enter a positive whole number of frames without separators.")))
    check("native duration accepts a pending valid draft before changing selection", type("20000", into: field))
    let seeks = store.durationSeekCount, shuttles = store.durationShuttleCount
    for (key, text, name) in [(UInt16(38), "j", "J"), (40, "k", "K"), (37, "l", "L"), (123, "\u{f702}", "Left"), (124, "\u{f703}", "Right"), (126, "\u{f700}", "Up"), (125, "\u{f701}", "Down")] {
        if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: key) {
            check("timeline passes \(name) through to the actual duration field editor", timeline.durationDispatchForRegression(event) === event && window.firstResponder === field.currentEditor())
        } else { check("native \(name) event is available", false) }
    }
    check("duration editing cannot trigger timeline seeks or JKL shuttle commands", store.durationSeekCount == seeks && store.durationShuttleCount == shuttles)
    store.selectedShotID = aux.id; _ = window.makeFirstResponder(nil); settle()
    check("leaving a replaced shot's duration field cannot commit to the previous or newly selected shot", store.project == extended)
    check("native duration editing leaves the show clock and unordered window unchanged", store.playback.sample == clock && !window.isVisible)
    if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
        host.cacheDisplay(in: host.bounds, to: bitmap)
        if let data = bitmap.representation(using: .png, properties: [:]) { try? data.write(to: folder.appendingPathComponent("shot-duration-input-304-en.png")) }
    }
}
