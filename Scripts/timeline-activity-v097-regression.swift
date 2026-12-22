import Foundation
import SwiftUI
import AppKit
import Combine
import Vision

@MainActor func runTimelineActivityV097Regression(check: (String, Bool) -> Void) {
    let state = TimelineActivityState(), first = UUID(), second = UUID(), third = UUID()
    let a = state.flag(for: first), b = state.flag(for: second), c = state.flag(for: third)
    var counts = [0, 0, 0]
    let observers = [a.$active.dropFirst().sink { _ in counts[0] += 1 },
        b.$active.dropFirst().sink { _ in counts[1] += 1 }, c.$active.dropFirst().sink { _ in counts[2] += 1 }]
    withExtendedLifetime(observers) {
        state.update([first]); state.update([second]); state.update([second])
        check("two cuts publish only previous/new shot decorations", counts == [2, 1, 0] && !a.active && b.active && !c.active)
    }
    check("retained shot decoration keeps its identity through viewport refresh", state.flag(for: first) === a)
    state.reset([third])
    check("project replacement updates retained flags without detaching visible highlights", !b.active && c.active && state.flag(for: third) === c)
    let offscreen = UUID(); state.update([offscreen])
    check("newly visible on-air shot immediately receives its current activity", state.flag(for: offscreen).active)
    _ = observers
    let store = AppStore(initialProject: .demo())
    store.language = "en"; store.loadTranslations()
    let originalTranslations = store.translationRevision
    let unchanged = store.translations
    store.translations = unchanged
    check("identical dictionary reload preserves the integer translation cache key", store.translationRevision == originalTranslations)
    store.translations["timeline test translation"] = "changed"
    let afterEdit = store.translationRevision
    check("actual translation edits advance the structural timeline key", afterEdit == originalTranslations + 1)
    let scene = store.project.scenes[0], shot = scene.shots[0]
    var alternative = shot; alternative.alternativeSourceID = store.project.sources.first { $0.id != shot.sourceID }?.id
    alternative.cameraChoiceLeadSeconds = 5
    let request = ShotEditorRequest(projectID: store.project.id, sceneID: scene.id, original: shot, draft: alternative, placement: .exact)
    let prepared = try? TimelineQuickShotDraft(request: request, frameRate: store.project.frameRate).prepared()
    check("quick editor preserves alternative camera and default five-second choice", prepared?.alternativeSourceID == alternative.alternativeSourceID && prepared?.cameraChoiceLeadSeconds == 5)
    let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["KOSA_INTERFACE_OUTPUT_DIRECTORY"] ?? "docs/qa/2026-10-15-v0.9.7/timeline", isDirectory: true)
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    func settle(_ host: NSView) { host.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.08)); host.layoutSubtreeIfNeeded() }
    func shotHeight(stored: Double, override: CGFloat? = nil) -> CGFloat? {
        UserDefaults.standard.set(stored, forKey: "timeline.rowHeight")
        let rowHost = NSHostingView(rootView: CameraTimelineView(rowHeight: override).environmentObject(store)); rowHost.sizingOptions = []
        let rowWindow = TimelinePerformanceWindow(contentRect: .init(x: 0, y: 0, width: 1000, height: 620), styleMask: [.titled], backing: .buffered, defer: false)
        rowWindow.isReleasedWhenClosed = false; rowWindow.contentView = rowHost; settle(rowHost)
        let value = descendants(rowHost).compactMap { $0 as? TimelineShotTrimHandleView }.first?.bounds.height
        rowWindow.close(); return value
    }
    check("main timeline applies the stored camera row height", shotHeight(stored: 90) == 76)
    check("director explicit row height takes precedence over the main preference", shotHeight(stored: 90, override: 48) == 34)
    check("out-of-range stored row height clamps to a usable maximum", shotHeight(stored: 400) == 106)
    UserDefaults.standard.set(62.0, forKey: "timeline.rowHeight")
    func imageText(_ host: NSView, name: String) -> String {
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return "" }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        if let data = bitmap.representation(using: .png, properties: [:]) { try? data.write(to: folder.appendingPathComponent(name + ".png")) }
        guard let image = bitmap.cgImage else { return "" }
        let request = VNRecognizeTextRequest(); request.recognitionLevel = .accurate; request.recognitionLanguages = ["en-US"]
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ").lowercased()
    }
    let host = NSHostingView(rootView: CameraTimelineView().environmentObject(store)); host.sizingOptions = []
    let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 1100, height: 400), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.contentView = host; window.appearance = .init(named: .darkAqua)
    for width in [1100.0, 600, 300, 220] {
        window.setContentSize(.init(width: width, height: 400)); settle(host)
        let text = imageText(host, name: "timeline-toolbar-\(Int(width))")
        check("Follow remains visibly accessible at \(Int(width))-point panel width", text.contains("follow") || descendants(host).contains { $0.accessibilityIdentifier() == "timeline-follow" })
        check("toolbar snapshot stays unordered at \(Int(width))-point width", !window.isVisible)
    }
    window.close()
    let quick = NSHostingView(rootView: TimelineQuickShotEditor(request: request, frameRate: store.project.frameRate, close: {}, advanced: { _ in }).environmentObject(store))
    quick.sizingOptions = []
    let quickWindow = NSWindow(contentRect: .init(x: 0, y: 0, width: 420, height: 550), styleMask: [.titled], backing: .buffered, defer: false)
    quickWindow.isReleasedWhenClosed = false; quickWindow.contentView = quick; quickWindow.appearance = .init(named: .darkAqua)
    settle(quick)
    let text = imageText(quick, name: "quick-editor-alternative-en")
    check("quick editor visibly exposes alternative camera selection", text.contains("alternative camera"))
    check("quick editor visibly exposes the choice lead time and save action", text.contains("seconds") && text.contains("save shot"))
    check("alternative-camera editor remains unordered", !quickWindow.isVisible)
    quickWindow.close()
}
