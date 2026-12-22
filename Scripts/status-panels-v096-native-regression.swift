import Foundation
import AppKit
import SwiftUI

// This substitutes only the occlusion signal required to paint ClockDisplay.
// The native NSWindow stays unordered/isVisible=false and no timer runs.
private final class StatusPanelFixtureWindow: NSWindow {
    override var occlusionState: NSWindow.OcclusionState { .visible }
}

/// Production status panels hosted in never-visible windows. Network/audio
/// adapters are inert; this harness does not activate the user's application,
/// open any device, listen on any port, access the user clipboard or request AX.
@main @MainActor enum StatusPanelV096Regression {
    static func main() {
        setbuf(stdout, nil)
        guard let namespace = Bundle.main.bundleIdentifier, namespace.hasPrefix("pl.kosa.KosaEdit.tests.StatusPanels.") else {
            print("FAIL private preferences namespace required"); exit(1)
        }
        defer { UserDefaults.standard.removePersistentDomain(forName: namespace) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        let store = AppStore()
        store.audioDevices = [.init(id: 7, name: "Focusrite Scarlett 2i2 4th Generation • a descriptive device name", channels: 2)]
        store.audioDeviceID = 7
        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["KOSA_QA_UI_DIR"] ?? "build/status-panel-tests", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var failures = 0, checks = 0
        func check(_ label: String, _ value: Bool) {
            checks += 1
            if value { print("PASS " + label) } else { failures += 1; print("FAIL " + label) }
        }
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        func render(_ panel: AnyView, width: CGFloat, height: CGFloat, label: String, language: String, ltc: Bool) {
            let host = NSHostingView(rootView: panel.environmentObject(store).environment(\.locale, Locale(identifier: language)).preferredColorScheme(.dark))
            host.sizingOptions = []; host.frame = .init(x: 0, y: 0, width: width, height: height)
            let window = StatusPanelFixtureWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            for _ in 0..<4 { host.layoutSubtreeIfNeeded(); window.displayIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.025)) }
            if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: bitmap)
                if let png = bitmap.representation(using: .png, properties: [:]) { try? png.write(to: folder.appendingPathComponent(label + ".png")) }
            }
            host.layoutSubtreeIfNeeded()
            check("\(label) remains never-visible", !window.isVisible)
            check("\(label) retains the requested dock size", host.frame.size == .init(width: width, height: height))
            let scrolls = descendants(host).compactMap { $0 as? NSScrollView }
            check("\(label) retains reachable vertical scrolling", scrolls.count == 1)
            if let scroll = scrolls.first, let document = scroll.documentView {
                let clip = scroll.contentView.bounds
                print("LAYOUT \(label): clip=\(clip.size) document=\(document.frame.size)")
                check("\(label) never creates horizontal overflow", document.frame.width <= clip.width + 1)
                check("\(label) has finite nonzero content", document.frame.width.isFinite && document.frame.height.isFinite && document.frame.width > 0 && document.frame.height > 0)
                if (width >= 430 || (width >= 320 && height <= 180)) && height >= 110 { check("\(label) compact controls fit without vertical overflow", document.frame.height <= clip.height + 1) }
                if width <= 240 && height == 120 { check("\(label) narrow layout preserves its complete vertical content", document.frame.height > clip.height) }
                scroll.contentView.scroll(to: .init(x: 0, y: max(0, document.frame.height - clip.height)))
                scroll.reflectScrolledClipView(scroll.contentView)
                check("\(label) all bottom controls remain reachable", scroll.documentVisibleRect.maxY >= document.frame.height - 1)
                scroll.contentView.scroll(to: .zero); scroll.reflectScrolledClipView(scroll.contentView)
            }
            let controls = descendants(host).compactMap { $0 as? NSControl }
            check("\(label) native selectors stay within panel width", controls.allSatisfy {
                let rect = $0.convert($0.bounds, to: host); return rect.minX >= -1 && rect.maxX <= width + 1
            })
            if ltc {
                let clocks = descendants(host).compactMap { $0 as? ClockDisplay.ClockTextView }
                check("\(label) keeps the isolated received-LTC clock", clocks.count == 1)
                if let clock = clocks.first {
                    let clockRect = clock.convert(clock.bounds, to: host)
                    check("\(label) timecode remains fully inside its panel", clockRect.minX >= -1 && clockRect.maxX <= width + 1 && clockRect.height >= 27)
                    if width >= 430 || (width >= 320 && height <= 180) {
                        let selectors = controls.compactMap { $0 as? NSPopUpButton }
                        check("\(label) selectors are beside the clock, not underneath", selectors.count == 2 && selectors.allSatisfy { $0.convert($0.bounds, to: host).minX >= clockRect.maxX + 4 })
                    }
                }
            }
            check("\(label) leaves reference playback inactive", store.mediaPlayer == nil && store.songAudioPlayback.player == nil)
            window.contentView = nil; window.close()
        }
        for language in ["en", "pl"] {
            store.language = language; store.loadTranslations()
            check("\(language) loads actual localized network labels", language == "en" ? store.tr("Network server") == "Network server" : store.tr("Network server") != "Network server")
            for active in [false, true] {
                store.ltcMonitoring = active; store.ltcActive = active; store.ltcSignalPresent = active
                store.clockState = active ? "LTC locked" : "Internal clock"
                store.playback.setReceivedFrame(active ? 90_025 : nil)
                store.remoteEnabled = active; store.httpReady = active; store.oscReady = active; store.remoteStatus = active ? "Running" : "Stopped"
                for size in [NSSize(width: 160, height: 120), NSSize(width: 240, height: 120), NSSize(width: 240, height: 320), NSSize(width: 330, height: 110), NSSize(width: 360, height: 110), NSSize(width: 360, height: 320), NSSize(width: 420, height: 120), NSSize(width: 430, height: 110), NSSize(width: 430, height: 120), NSSize(width: 500, height: 120), NSSize(width: 680, height: 120)] {
                    let suffix = "\(language)-\(active ? "active" : "idle")-\(Int(size.width))x\(Int(size.height))"
                    render(AnyView(LTCStatusPanelView()), width: size.width, height: size.height, label: "ltc-" + suffix, language: language, ltc: true)
                    render(AnyView(NetworkStatusPanelView()), width: size.width, height: size.height, label: "network-" + suffix, language: language, ltc: false)
                }
            }
        }
        runSwitcherTilesV096NativeRegressions(store: store, folder: folder, check: check)
        runCaptureV096NativeRegressions(store: store, folder: folder, check: check)
        print("Compact status panels and tiles regression: \(checks - failures) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }
}
