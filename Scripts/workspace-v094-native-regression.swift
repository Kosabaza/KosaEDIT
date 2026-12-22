import Foundation
import AppKit
import SwiftUI

// This file is concatenated with the real AppStore and the inert test adapters.
// Set UI states directly: never open a hardware input or send a switcher action.
@MainActor private extension AppStore {
    func setNativeQARecording(active: Bool, pending: Bool = false) {
        requestedRecording = pending ? (UUID(), active) : nil
        latestRecordingCommandID = nil
        recording = pending ? !active : active
        playing = false
    }
}

@MainActor func runWorkspaceV094NativeRegressions(store: AppStore, folder: URL,
                                                  check: (String, Bool) -> Void) {
    func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    // SwiftUI's virtual accessibility tree is unavailable for never-visible
    // windows. Verify actual AppKit scrolling/geometry and painted status
    // colors instead, without activating windows or requesting AX permission.
    struct Paint {
        var red = 0, green = 0
        var greenMinX = Int.max, greenMaxX = -1
    }
    var paints: [String: Paint] = [:]
    func measurePaint(_ bitmap: NSBitmapImageRep) -> Paint {
        var paint = Paint()
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let r = color.redComponent, g = color.greenComponent, b = color.blueComponent
                if r > 0.75 && g < 0.65 && b < 0.7 && r > g * 1.3 { paint.red += 1 }
                if g > 0.65 && r < 0.65 && b < 0.85 && g > r * 1.3 {
                    paint.green += 1; paint.greenMinX = min(paint.greenMinX, x); paint.greenMaxX = max(paint.greenMaxX, x)
                }
            }
        }
        return paint
    }
    func pump(_ host: NSView, _ window: NSWindow) {
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded(); window.displayIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.025))
        }
    }
    func render(_ view: AnyView, language: String, size: CGSize, name: String, export: Bool = false,
                verify: (NSHostingView<AnyView>, NSWindow) -> Void) {
        store.language = language; store.loadTranslations()
        let root = AnyView(view.environmentObject(store).environment(\.locale, Locale(identifier: language)).preferredColorScheme(.dark))
        let host = NSHostingView(rootView: root)
        host.sizingOptions = []; host.frame = .init(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        pump(host, window)
        check("\(name) preserves the requested native extent without showing a window", host.frame.size == size && !window.isVisible)
        verify(host, window)
        if export {
            if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: bitmap)
                if name.hasPrefix("transport-") { paints[name] = measurePaint(bitmap) }
                if let data = bitmap.representation(using: .png, properties: [:]) {
                    do { try data.write(to: folder.appendingPathComponent(name + ".png")); check("\(name) exports the actual native view", true) }
                    catch { check("\(name) exports the actual native view", false) }
                } else { check("\(name) exports the actual native view", false) }
            } else { check("\(name) exports the actual native view", false) }
        }
        check("\(name) keeps media audio capture and networking inert", store.mediaPlayer == nil && store.songAudioPlayback.player == nil && !window.isVisible)
        window.contentView = nil; window.close()
    }

    store.project = .init(name: "Native transport and output status", frameRate: .fps25,
        sources: (1...8).map { .init(id: $0, inputID: UInt64($0), name: "Camera \($0)") },
        scenes: [.init(name: "Rehearsal", startFrame: 90_000, durationFrames: 15_000)])
    store.sceneID = store.project.scenes[0].id
    store.mediaPlayer = nil; store.songAudioPlayback.stop()
    store.projectDocumentActivity = .idle; store.showSettings = false
    store.showSetlistEditor = false; store.showUserPreferences = false
    store.clockState = "Internal"; store.automationState = "Disarmed"
    store.ltcMonitoring = true; store.ltcSignalPresent = true
    store.audioDevices = [.init(id: 1, name: "Inert LTC input", channels: 2)]
    store.audioDeviceID = 1
    store.playback.setFrame(90_250)

    for language in ["en", "pl"] {
        for state in ["off", "rec", "pending", "ltc"] {
            store.setNativeQARecording(active: state == "rec", pending: state == "pending")
            store.ltcActive = state == "ltc"
            // Keep ARM identical, so a new green area can only come from LTC.
            store.automationState = "Disarmed"
            for size in [CGSize(width: 1_100, height: 100), CGSize(width: 480, height: 130)] {
                let narrow = size.width < 600
                let name = "transport-\(state)\(narrow ? "-narrow" : "")-\(language)"
                render(AnyView(EditorTransportView().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(Theme.background)),
                       language: language, size: size, name: name, export: true) { host, window in
                    check("\(name) prepares the intended confirmed or pending engine state", store.switcherRecordingActive == (state == "rec") && store.switcherRecordingPending == (state == "pending") && store.ltcActive == (state == "ltc"))
                    let clock = descendants(host).compactMap { $0 as? ClockDisplay.ClockTextView }.first
                    check("\(name) timecode remains visible within the host", clock.map {
                        let rect = $0.convert($0.bounds, to: host)
                        return rect.width > 0 && rect.minX >= -1 && rect.maxX <= size.width + 1
                    } ?? false)
                    let horizontal = descendants(host).compactMap { $0 as? NSScrollView }.first { $0.hasHorizontalScroller }
                    check("\(name) narrow transport supplies horizontal access to every action", !narrow || horizontal != nil)
                    if narrow, let horizontal, let document = horizontal.documentView {
                        horizontal.contentView.scroll(to: .init(x: max(0, document.frame.width - horizontal.contentView.bounds.width), y: 0))
                        horizontal.reflectScrolledClipView(horizontal.contentView); pump(host, window)
                        check("\(name) native action scrolling reaches the LTC LOCK end", horizontal.documentVisibleRect.maxX >= document.frame.width - 1)
                        horizontal.contentView.scroll(to: .zero); horizontal.reflectScrolledClipView(horizontal.contentView); pump(host, window)
                    }
                }
            }
        }
    }
    for language in ["en", "pl"] {
        if let off = paints["transport-off-\(language)"], let rec = paints["transport-rec-\(language)"],
           let pending = paints["transport-pending-\(language)"], let ltc = paints["transport-ltc-\(language)"] {
            check("\(language) actual confirmed REC paints a prominent red button compared with OFF", rec.red > off.red + 1_000)
            check("\(language) actual pending start retains the confirmed OFF appearance", pending.red <= off.red + 40)
            check("\(language) actual LTC LOCK ON adds a prominent green button with unchanged ARM", ltc.green > off.green + 1_000 && abs(ltc.red - off.red) <= 40)
            check("\(language) LTC LOCK green button appears beside ARM to its right", abs(ltc.greenMinX - off.greenMinX) <= 1 && ltc.greenMaxX > off.greenMaxX + 60)
            print("PAINT \(language): OFF red=\(off.red) green=\(off.green); REC red=\(rec.red); pending red=\(pending.red); LTC green=\(ltc.green), rightmost=\(ltc.greenMaxX)")
        } else {
            for detail in ["confirmed REC red", "pending start OFF", "LTC LOCK green", "LTC LOCK right of ARM"] { check("\(language) actual native paint comparison \(detail)", false) }
        }
    }

    store.ltcActive = false; store.automationState = "Disarmed"
    store.setNativeQARecording(active: true)
    store.simulation = false; store.host = "192.168.10.240"
    store.snapshot = .init(model: "ATEM Constellation 4K", inputs: store.project.sources.map { .init(id: $0.inputID, name: $0.name, shortName: "C\($0.id)") },
        program: [1, 2, 3, 4], preview: [5, 6, 7, 8], aux: [2, 3, 4, 5, 6, 1])
    store.switcherLastUpdated = Date(); store.switcherConnectedSince = Date().addingTimeInterval(-120)
    store.switcherError = nil; store.project.settings.switcherMonitor = .init()
    store.project.settings.rehearsalRoutes = store.monitoredSwitcherRoutes
    for width in [CGFloat(160), 180, 240, 365, 366, 380, 900] {
        let sizing = SwitcherStatusPanelSizing(availableWidth: width)
        if width < 366 {
            check("switcher sizing \(Int(width)) uses a readable compact document within dock width", sizing.isCompact && sizing.contentWidth == width && sizing.controlsWidth == width - 20 && sizing.outputsWidth == sizing.controlsWidth && sizing.outputsWidth >= 108)
        } else {
            check("switcher sizing \(Int(width)) reserves both readable columns within dock width", !sizing.isCompact && sizing.contentWidth == width && sizing.controlsWidth >= 188 && sizing.outputsWidth >= 133 && abs(sizing.contentWidth - sizing.controlsWidth - sizing.outputsWidth - 45) < 0.01)
        }
    }
    for language in ["en", "pl"] {
        for width in [CGFloat(160), 240, 380, 900] {
            for height in [CGFloat(110), 180, 350] {
                let documentName = width == 900 && height == 350 ? "switcher-status-wide-\(language)" : width == 240 && height == 180 ? "switcher-status-narrow-\(language)" : "switcher-status-\(Int(width))-\(Int(height))-\(language)"
                store.switcherLastUpdated = Date()
                render(AnyView(SwitcherStatusPanelView()), language: language, size: .init(width: width, height: height),
                       name: documentName, export: true) { host, window in
                    let scrolls = descendants(host).compactMap { $0 as? NSScrollView }
                    let compact = width < 366
                    let horizontal = scrolls.first { $0.hasHorizontalScroller }
                    let vertical = scrolls.filter { $0 !== horizontal && $0.hasVerticalScroller && !$0.hasHorizontalScroller }
                    // Reserve native scrollbar space as on a Mac configured
                    // to keep scrollbars visible; controls and tiles must wrap.
                    for scroll in vertical { scroll.scrollerStyle = .legacy }
                    pump(host, window)
                    check("\(documentName) supplies the native vertical scrollers for its responsive layout", vertical.count == (compact ? 1 : 2))
                    let columns = vertical.map { $0.convert($0.bounds, to: host) }.sorted { $0.minX < $1.minX }
                    if compact {
                        check("\(documentName) compact controls and tiles share one visible full-width scroll area", columns.count == 1 && columns[0].minX >= host.bounds.minX - 1 && columns[0].maxX <= host.bounds.maxX + 1)
                    } else {
                        check("\(documentName) actual native output column stays beside connection controls", columns.count == 2 && columns[1].minX >= columns[0].maxX - 1 && abs(columns[1].minY - columns[0].minY) <= 1 && abs(columns[1].maxY - columns[0].maxY) <= 1)
                    }
                    var bottomReachable = true, finite = true, visibleBottoms = true, fitsWidth = true
                    for scroll in vertical {
                        guard let document = scroll.documentView else { bottomReachable = false; continue }
                        let clip = scroll.contentView.bounds
                        finite = finite && [clip.width, clip.height, document.frame.width, document.frame.height].allSatisfy { $0.isFinite && $0 >= 0 }
                        fitsWidth = fitsWidth && document.frame.width <= clip.width + 1
                        for _ in 0..<3 {
                            scroll.contentView.scroll(to: .init(x: 0, y: max(0, document.frame.height - scroll.contentView.bounds.height)))
                            scroll.reflectScrolledClipView(scroll.contentView); pump(host, window)
                        }
                        bottomReachable = bottomReachable && scroll.documentVisibleRect.maxY >= document.frame.height - 1
                        let columnRect = scroll.convert(scroll.bounds, to: host)
                        visibleBottoms = visibleBottoms && columnRect.minY >= host.bounds.minY - 1 && columnRect.maxY <= host.bounds.maxY + 1
                        print("COLUMN GEOMETRY \(documentName): inner=\(columnRect), host=\(host.bounds), scrollbar=\(scroll.scrollerStyle.rawValue)")
                        scroll.contentView.scroll(to: .zero); scroll.reflectScrolledClipView(scroll.contentView)
                    }
                    check("\(documentName) all vertical documents have finite native geometry", finite)
                    check("\(documentName) native vertical scrolling reaches every control and output tile", bottomReachable)
                    check("\(documentName) visible scrollbars do not clip document bottoms", visibleBottoms)
                    check("\(documentName) all documents fit native clip widths without horizontal scrolling", horizontal == nil && fitsWidth)
                }
            }
        }
    }
    store.setNativeQARecording(active: false)
    let receipt: [String: Any] = [
        "accessibilityLimitation": "SwiftUI virtual accessibility nodes are unavailable in never-visible test windows. No AX permissions or window activation requested; no AX assertion is claimed.",
        "nativeTransportPaint": paints.mapValues { ["redPixels": $0.red, "greenPixels": $0.green, "greenMinX": $0.greenMinX, "greenMaxX": $0.greenMaxX] },
        "statusDimensions": "160, 240, 380, 900 points × 110, 180, 350 points; PL and EN; responsive compact/column layout, width fit, vertical scrolling, and legacy-scrollbar geometry",
        "safety": "Private bundle preferences, never-visible NSHostingViews, inert Conductor/audio/capture/network adapters"
    ]
    if let data = try? JSONSerialization.data(withJSONObject: receipt, options: [.prettyPrinted, .sortedKeys]) {
        try? data.write(to: folder.deletingLastPathComponent().appendingPathComponent("native-ui-validation.json"))
    }
}
