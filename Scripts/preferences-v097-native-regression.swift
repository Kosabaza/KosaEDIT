import AppKit
import SwiftUI

private final class PreferencesV097Window: NSWindow {
    override var occlusionState: NSWindow.OcclusionState { [.visible] }
    var physicallyVisible: Bool { super.isVisible }
}

@MainActor func runPreferencesV097NativeRegressions(store: AppStore, folder: URL, check: (String, Bool) -> Void) {
    let language = store.language, section = store.settingsSection
    defer { store.language = language; store.loadTranslations(); store.settingsSection = section }
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    func pump(_ host: NSView, _ window: NSWindow) {
        for _ in 0..<5 { host.layoutSubtreeIfNeeded(); window.displayIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.025)) }
    }
    func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    func snapshot(_ host: NSView, name: String) {
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { check(name + " exports native paint", false); return }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else { check(name + " exports native paint", false); return }
        do { try data.write(to: folder.appendingPathComponent(name + ".png")); check(name + " exports native paint", true) }
        catch { check(name + " exports native paint", false) }
    }
    check("preferences search locates Focusrite input by multiple terms", SettingsSection.ltc.matches("focusrite channel", translate: store.tr))
    check("preferences search locates alternative camera configuration in Polish", SettingsSection.inspector.matches("kamera alternatywna", translate: store.tr))
    check("preferences search locates Stream Deck in network settings", SettingsSection.network.matches("Stream Deck", translate: store.tr))
    check("preferences search rejects an unrelated device section", !SettingsSection.capture.matches("hyperdeck", translate: store.tr))
    check("all workspace panels keep a matching preferences destination", WorkspacePanel.allCases.allSatisfy { SettingsSection.allCases.contains(SettingsSection.section(for: $0)) })
    store.project = .init(name: "Concert preparation", frameRate: .fps25,
        sources: (1...3).map { .init(id: $0, inputID: UInt64($0), name: "Camera \($0)") },
        scenes: [.init(name: "Naturalny High", startFrame: 0, durationFrames: 6_000, shots: [
            .init(sourceID: 1, startFrame: 0, durationFrames: 250, title: "Wide stage", notes: "Prepare the complete stage"),
            .init(sourceID: 2, startFrame: 250, durationFrames: 250, title: "Lead vocal", notes: "Prepare the singer"),
            .init(sourceID: 3, startFrame: 500, durationFrames: 250, title: "Audience", notes: "Prepare the audience")])])
    store.sceneID = store.project.scenes[0].id; store.frame = 125; store.recording = false; store.playing = false; store.ltcActive = false
    store.activeShotIDs = [store.project.scenes[0].shots[0].id]
    let playback = PlaybackState(); playback.setRate(.fps25); playback.setFrame(1_250)
    let progress = CueProgressView(playback: playback, targetFrame: 1_500, active: false, windowSeconds: 20, label: "Time until cue")
    let host = NSHostingView(rootView: AnyView(progress)); host.sizingOptions = []; host.frame = .init(x: 0, y: 0, width: 200, height: 12)
    let window = PreferencesV097Window(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.contentView = host; pump(host, window)
    let strip = descendants(host).compactMap { $0 as? CueProgressView.ProgressStrip }.first
    check("actual operator progress paints half of a twenty-second preparation window", strip.map { abs($0.fraction - 0.5) < 0.001 } ?? false)
    playback.setFrame(1_375); pump(host, window)
    check("actual progress follows a forward seek without rebuilding a cue card", strip.map { abs($0.fraction - 0.75) < 0.001 } ?? false)
    playback.setFrame(1_125); pump(host, window)
    check("actual progress retreats when the timeline moves backwards", strip.map { abs($0.fraction - 0.25) < 0.001 } ?? false)
    check("operator progress stays finite while paused", strip.map { $0.fraction.isFinite && $0.fraction == 0.25 } ?? false)
    check("progress rendering never orders its private window", !window.physicallyVisible)
    snapshot(host, name: "operator-progress-strip")
    window.contentView = nil; window.close()
    for locale in ["en", "pl"] {
        store.language = locale; store.loadTranslations()
        for selected in [SettingsSection.timeline, .workspace, .shortcuts, .hyperDeck, .audioMatch, .monitors, .referenceMedia] {
            store.settingsSection = selected
            let content = AnyView(SettingsView().environmentObject(store).environment(\.locale, Locale(identifier: locale)).preferredColorScheme(.dark))
            let host = NSHostingView(rootView: content); host.sizingOptions = []; host.frame = .init(x: 0, y: 0, width: 800, height: 650)
            let window = PreferencesV097Window(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.appearance = NSAppearance(named: .darkAqua); window.contentView = host; pump(host, window)
            let name = "preferences-\(selected.rawValue)-\(locale)"
            check(name + " keeps the complete settings extent", host.frame.size == .init(width: 800, height: 650))
            check(name + " provides reachable native scrolling", descendants(host).contains { $0 is NSScrollView })
            check(name + " never connects equipment or opens a media player", !window.physicallyVisible && !store.hyperDeck.connected && !store.audioReferenceMatch.busy && store.audioReferenceMatch.previewPlayer == nil)
            snapshot(host, name: name)
            window.contentView = nil; window.close()
        }
        var config = store.monitorConfiguration
        config.hiddenOperatorSections = Set(OperatorMonitorSection.allCases.filter { $0 != .cues })
        config.operatorScope = .allCameras; config.cueLimit = 3; config.showCueProgress = true
        let old = store.monitorConfiguration; store.monitorConfiguration = config
        let content = AnyView(OperatorView().environmentObject(store).preferredColorScheme(.dark))
        let host = NSHostingView(rootView: content); host.sizingOptions = []; host.frame = .init(x: 0, y: 0, width: 900, height: 620)
        let window = PreferencesV097Window(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.appearance = NSAppearance(named: .darkAqua); window.contentView = host; pump(host, window)
        check("\(locale) all-camera operator keeps native progress strips", !descendants(host).compactMap { $0 as? CueProgressView.ProgressStrip }.isEmpty)
        snapshot(host, name: "operator-cue-progress-\(locale)")
        window.contentView = nil; window.close(); store.monitorConfiguration = old
    }
}
