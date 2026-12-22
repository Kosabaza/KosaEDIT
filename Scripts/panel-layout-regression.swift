import Foundation
import AppKit
import SwiftUI

/// Actual production panels with inert hardware/network adapters, laid out off
/// screen. No user application, project, device, network listener or window opens.
@main @MainActor enum PanelLayoutRegression {
    static func main() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        var failures = 0, checks = 0
        func check(_ name: String, _ value: @autoclosure () -> Bool) {
            checks += 1
            if value() { print("PASS " + name) } else { failures += 1; print("FAIL " + name) }
        }
        let store = AppStore(initialProject: .demo())
        store.language = "pl"; store.loadTranslations()
        check("panel test loads actual Polish labels", store.tr("Network server") != "Network server")
        store.project = .init(name: "Panel layout", sources: [.init(id: 1, inputID: 1, name: "A very long camera name which must remain readable")], scenes: [.init(name: "Song", startFrame: 100, durationFrames: 1000, shots: [.init(sourceID: 1, startFrame: 100, durationFrames: 100, notes: String(repeating: "Long notes ", count: 20))])])
        store.project.sources = (1...40).map { .init(id: $0, inputID: UInt64($0), name: "A very long camera name \($0) which must remain readable", operatorName: "Operator \($0)") }
        store.project.scenes += (1...20).map { .init(name: "Song \($0) with a descriptive title", startFrame: Int64($0 * 2000), durationFrames: 1000) }
        store.audioDevices = [.init(id: 7, name: "A long audio interface device name", channels: 2)]
        store.audioDeviceID = 7
        store.sceneID = store.project.scenes[0].id
        store.selectedShotID = store.project.scenes[0].shots[0].id
        store.project.scenes[0].videoClip = .init(path: "/private/tmp/A long reference movie filename with embedded timecode.mxf", sourceInSeconds: 1, sourceOutSeconds: 3, timelineStartFrame: 100)
        store.mediaMetadata = .init(videoFrameRate: 50, codec: "XAVC-Intra 4:2:2 10bit", container: "mxf", embeddedTimecode: .init(startFrame: 207350, nominalFrameRate: 50, dropFrame: false, source: "MXF timecode track"))
        store.mediaDuration = 20
        store.logs = (0..<30).map { .init(text: "An event \($0) which must wrap within the panel instead of being horizontally clipped.") }
        store.httpReady = true; store.oscReady = true; store.remoteEnabled = true
        store.snapshot = .init(model: "ATEM Constellation 4K with a long model name", inputs: [.init(id: 1, name: "A long input name", shortName: "CAM1")], program: [1,1,1,1], preview: [1,1,1,1], aux: [1,1,1,1])
        store.simulation = false
        store.captureSources = [.init(id: "test", name: "A long video capture device name", backend: .avFoundation)]
        store.captureSourceID = "test"
        store.captureRecordingStatus.message = "An informative recording status which must wrap and remain reachable."
        let panels: [(String, AnyView)] = [
            ("Inspector", AnyView(InspectorView())), ("Event log", AnyView(EventLogPanelView())),
            ("Reference media", AnyView(ReferenceMediaPanelView())), ("Network", AnyView(NetworkStatusPanelView())),
            ("Capture", AnyView(CaptureStatusPanelView())), ("Switcher", AnyView(SwitcherStatusPanelView())),
            ("Setlist", AnyView(SetlistPanelView())), ("Cameras", AnyView(SourcesPanelView())), ("LTC", AnyView(LTCStatusPanelView()))
        ]
        func scrollViews(in view: NSView) -> [NSScrollView] {
            (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap { scrollViews(in: $0) }
        }
        for width in [CGFloat(160), CGFloat(180), CGFloat(240), CGFloat(500)] {
            for (name, panel) in panels {
                let host = NSHostingView(rootView: panel.environmentObject(store).environment(\.locale, Locale(identifier: "pl")).preferredColorScheme(.dark))
                host.sizingOptions = []
                host.frame = .init(x: 0, y: 0, width: width, height: 120)
                let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false; window.contentView = host
                for _ in 0..<3 { host.layoutSubtreeIfNeeded(); window.displayIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.025)) }
                if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) { host.cacheDisplay(in: host.bounds, to: bitmap) }
                host.layoutSubtreeIfNeeded()
                let scrolls = scrollViews(in: host)
                print("LAYOUT \(name) \(Int(width))×120: host \(host.frame.size), scrolls \(scrolls.count) " + scrolls.map { "clip=\($0.contentView.bounds.size) document=\($0.documentView?.frame.size ?? .zero)" }.joined(separator: "; "))
                check("\(name) remains \(Int(width))×120 when its dock is small", host.frame.width == width && host.frame.height == 120)
                check("\(name) has a reachable scrollable dock at \(Int(width)) px", !scrolls.isEmpty)
                if let scroll = scrolls.first, let document = scroll.documentView {
                    check("\(name) content fits dock width \(Int(width)) px", document.frame.width <= scroll.contentView.bounds.width + 1)
                    let bottom = max(0, document.frame.height - scroll.contentView.bounds.height)
                    scroll.contentView.scroll(to: .init(x: 0, y: bottom)); scroll.reflectScrolledClipView(scroll.contentView)
                    check("\(name) scroll reaches bottom at \(Int(width)) px", document.frame.height > 0 && scroll.documentVisibleRect.maxY >= document.frame.height - 1)
                }
                if width == 180 {
                    // Also retain a tall offscreen render for visual inspection.
                    window.setContentSize(.init(width: width, height: 1000)); host.frame.size = .init(width: width, height: 1000)
                    for _ in 0..<2 { host.layoutSubtreeIfNeeded(); window.displayIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.025)) }
                    for scroll in scrolls { scroll.contentView.scroll(to: .zero); scroll.reflectScrolledClipView(scroll.contentView) }
                    if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                        host.cacheDisplay(in: host.bounds, to: bitmap)
                        let folder = URL(fileURLWithPath: "build/panel-layout-tests", isDirectory: true)
                        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                        if let png = bitmap.representation(using: .png, properties: [:]) { try? png.write(to: folder.appendingPathComponent(name.replacingOccurrences(of: " ", with: "-") + "-180-pl.png")) }
                    }
                }
                window.contentView = nil; window.close()
            }
        }
        print("Panel layout regression: \(checks-failures) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }
}
