import Vision

@MainActor private enum ShortcutFixtureActions {
    static var callbacks: [String: () -> Void] = [:]
    static var saveEnabled = false
}
@MainActor private struct ShortcutFixtureButton: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) {
        self.title = title; self.action = action
        ShortcutFixtureActions.callbacks[title] = action
    }
    var body: some View { Button(title, action: action) }
}
@MainActor private struct ShortcutFixtureDisabled: ViewModifier {
    let disabled: Bool
    func body(content: Content) -> some View {
        ShortcutFixtureActions.saveEnabled = !disabled
        return content.disabled(disabled)
    }
}
private extension View {
    func shortcutFixtureDisabled(_ value: Bool) -> some View { modifier(ShortcutFixtureDisabled(disabled: value)) }
}

private final class ShortcutPreferencesWindow: NSWindow {
    override var occlusionState: NSWindow.OcclusionState { [.visible] }
    override var isVisible: Bool { true }
    var physicallyVisible: Bool { super.isVisible }
}

/// Production editor views and captured production callbacks, private defaults,
/// no sheet presentation, media, hardware, or ordered windows. These are callback
/// integration checks, not claims of physical mouse/keyboard/AX interaction.
@main @MainActor enum TimelineShortcutPreferencesRegressions {
    static func main() throws {
        setbuf(stdout, nil)
        guard let namespace = Bundle.main.bundleIdentifier,
              namespace.hasPrefix("pl.kosa.KosaEdit.tests.ShortcutPreferences."),
              let defaults = UserDefaults(suiteName: namespace + ".isolated") else { exit(1) }
        defer { defaults.removePersistentDomain(forName: namespace + ".isolated") }
        NSApplication.shared.setActivationPolicy(.prohibited)
        let preferences = UserPreferencesStore(defaults: defaults)
        let output = URL(fileURLWithPath: ProcessInfo.processInfo.environment["KOSA_SHORTCUT_TEST_OUTPUT"] ?? NSTemporaryDirectory() + "kosa-shortcut-preferences-qa", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var checks = 0, failures = 0
        func check(_ title: String, _ passed: Bool) {
            checks += 1
            if !passed { failures += 1 }
            print((passed ? "PASS " : "FAIL ") + title)
        }
        check("Later enum action can release its key for an earlier action", preferences.setTimelineShortcut(.init(3), for: .nextFrame) == nil && preferences.setTimelineShortcut(.init(124), for: .previousFrame) == nil && preferences.configuration.timelineShortcut(.previousFrame) == .init(124))
        check("Shortcut reassignment chains survive reload", UserPreferencesStore(defaults: defaults).configuration.timelineShortcut(.previousFrame) == .init(124) && UserPreferencesStore(defaults: defaults).configuration.timelineShortcut(.nextFrame) == .init(3))
        let legacy = try JSONDecoder().decode(UserPreferences.self, from: Data("{\"favoriteShortcutModifiers\":\"commandShift\"}".utf8))
        check("Legacy import preserves available favorite combinations", legacy.timelineShortcut(.favorite1) == .init(18,9))
        check("Legacy import declares no reserved default combinations", TimelineShortcutAction.allCases.allSatisfy { !TimelineShortcutBinding.isReserved(legacy.timelineShortcut($0)) })
        check("Custom validation protects migrated favorite fallbacks", legacy.validateTimelineShortcut(.init(20,10), for: .reverse) == .conflict(.favorite3) && legacy.validateTimelineShortcut(.init(22,9), for: .favorite6) == .reserved)
        func render(_ binding: TimelineShortcutBinding, name: String, inspect: (NSHostingView<AnyView>, ShortcutPreferencesWindow, String) -> Void) throws {
            ShortcutFixtureActions.callbacks = [:]; ShortcutFixtureActions.saveEnabled = false
            let editor = TimelineShortcutEditor(preferences: preferences, action: .reverse, initial: binding, translate: { $0 })
            let host = NSHostingView(rootView: AnyView(editor.background(Color(nsColor: .windowBackgroundColor)).preferredColorScheme(.dark))); host.sizingOptions = []
            host.frame = .init(x: 0, y: 0, width: 480, height: 330)
            let window = ShortcutPreferencesWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.appearance = NSAppearance(named: .darkAqua); window.contentView = host
            defer { window.contentView = nil; window.close() }
            for _ in 0..<5 { host.layoutSubtreeIfNeeded(); window.displayIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.025)) }
            let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name + ".png"))
            let request = VNRecognizeTextRequest(); request.recognitionLevel = .accurate
            try VNImageRequestHandler(cgImage: bitmap.cgImage!, options: [:]).perform([request])
            let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
            inspect(host,window,text)
            check(name + " remains offscreen", !window.physicallyVisible)
        }
        try render(.init(37), name: "shortcut-conflict-en") { host, _, text in
            check("Conflicting editor explains the owning action", text.localizedCaseInsensitiveContains("already used by Forward shuttle"))
            check("Conflicting production editor disables Save", !ShortcutFixtureActions.saveEnabled && ShortcutFixtureActions.callbacks["Save"] != nil)
            ShortcutFixtureActions.callbacks["Save"]?()
            check("Conflicting Save callback cannot replace the assigned key", preferences.configuration.timelineShortcut(.reverse) == .init(38))
        }
        try render(.init(12,8), name: "shortcut-reserved-en") { host, _, text in
            check("Reserved editor explains macOS and application ownership", text.localizedCaseInsensitiveContains("reserved by macOS"))
            check("Reserved production editor disables Save", !ShortcutFixtureActions.saveEnabled && ShortcutFixtureActions.callbacks["Save"] != nil)
            ShortcutFixtureActions.callbacks["Save"]?()
            check("Reserved Save callback cannot replace the assigned key", preferences.configuration.timelineShortcut(.reverse) == .init(38))
        }
        try render(.init(16), name: "shortcut-custom-en") { host, _, text in
            check("Editor displays key and modifier controls", text.contains("Reverse shuttle") && text.contains("Key"))
            check("Valid production editor enables Save", ShortcutFixtureActions.saveEnabled)
            ShortcutFixtureActions.callbacks["Save"]?()
            check("Captured production Save callback updates actual preferences", preferences.configuration.timelineShortcut(.reverse) == .init(16))
        }
        check("Saved editor callback survives preference reload", UserPreferencesStore(defaults: defaults).configuration.timelineShortcut(.reverse) == .init(16))
        let export = output.appendingPathComponent("shortcut-preferences.json")
        try preferences.export(to: export); preferences.resetTimelineShortcuts(); try preferences.importConfiguration(from: export)
        check("Editor callback edit survives portable export and import", preferences.configuration.timelineShortcut(.reverse) == .init(16))
        check("Shortcut reassignment chain survives portable export and import", preferences.configuration.timelineShortcut(.previousFrame) == .init(124) && preferences.configuration.timelineShortcut(.nextFrame) == .init(3))
        try render(.init(16), name: "shortcut-default-en") { host, _, _ in
            check("Production Default callback is captured", ShortcutFixtureActions.callbacks["Default"] != nil)
            ShortcutFixtureActions.callbacks["Default"]?()
            for _ in 0..<3 { host.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.025)) }
            ShortcutFixtureActions.callbacks["Save"]?()
            check("Captured production Default restores the established key", preferences.configuration.timelineShortcut(.reverse) == .init(38) && preferences.configuration.timelineShortcuts["reverse"] == nil)
        }
        print("Shortcut preferences UI: \(checks) checked, \(failures) failed")
        print("Shortcut preferences QA: " + output.path)
        if failures > 0 { exit(1) }
    }
}
