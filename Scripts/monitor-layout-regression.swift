import Foundation
import AppKit
import SwiftUI

/// The Director controls and native Operator presentation are real production
/// views backed by the actual AppStore, PlaybackState and ClockDisplay. Device,
/// network and conductor adapters are inert. Timeline rendering is a separate
/// test boundary and is replaced here with a clearly identified placeholder.
struct CameraTimelineView: View {
    var layout: TimelineLayout
    @Binding var scope: Bool
    @Binding var zoom: Double
    var rowHeight: Double
    var showsFocusControls: Bool
    var allowsKeyboardNavigation = false
    var body: some View {
        ZStack {
            Theme.background
            Text("TIMELINE PLACEHOLDER - verified by separate timeline tests")
                .font(.system(size: 11)).foregroundStyle(Theme.muted)
        }
    }
}

@main @MainActor enum MonitorLayoutRegression {
    static func main() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        var checks = 0, failures = 0
        func check(_ name: String, _ value: @autoclosure () -> Bool) {
            checks += 1
            if value() { print("PASS " + name) } else { failures += 1; print("FAIL " + name) }
        }
        let store = AppStore(initialProject: .demo())
        let shotNotes = "Follow the soloist across the stage and hold the wider composition until the next cue. "
        let shots = (0..<8).map { index in
            Shot(sourceID: index % 3 + 1, startFrame: Int64(100 + index * 150), durationFrames: 150,
                 route: .init(kind: index % 2 == 0 ? .program : .aux, index: 3),
                 title: "An informative shot title which must remain readable", notes: String(repeating: shotNotes, count: 3))
        }
        store.project = .init(name: "Long production name - responsive monitor layout", sources: (1...3).map {
            .init(id: $0, inputID: UInt64($0), name: "Camera \($0) - a very long Sony FX6 input name for the live production", operatorName: "Camera operator \($0)")
        }, scenes: [.init(name: "A long song title which must fit the small production monitor without running beyond its right edge",
                         startFrame: 100, durationFrames: 2_000, shots: shots, markers: [
                            .init(frame: 100, title: "Current marker - a long rehearsal instruction for all camera operators"),
                            .init(frame: 250, title: "Next marker - soloist moves to the opposite side of the stage"),
                            .init(frame: 800, title: "Additional song marker with enough detail to require several lines on a compact screen")])])
        store.sceneID = store.project.scenes[0].id
        store.frame = 130
        store.receivedLTCFrame = 130
        store.activeShotIDs = [shots[0].id]
        store.cueSummary.setNext(shots[1])
        store.snapshot = .init(model: "ATEM Constellation 4K", inputs: [], program: [1, 2, 3, 1], preview: [2, 3, 1, 2], aux: [1, 2, 3, 1, 2, 3])
        store.simulation = false
        store.ltcSignalPresent = true
        store.clockState = "LTC locked"
        store.automationState = "Resume at next cue"

        func scrollViews(in view: NSView) -> [NSScrollView] {
            let own = (view as? NSScrollView).map { [$0] } ?? []
            return own + view.subviews.flatMap { scrollViews(in: $0) }
        }
        func clocks(in view: NSView) -> [ClockDisplay.ClockTextView] {
            let own = (view as? ClockDisplay.ClockTextView).map { [$0] } ?? []
            return own + view.subviews.flatMap { clocks(in: $0) }
        }
        func ancestorScroll(of view: NSView) -> NSScrollView? {
            var current = view.superview
            while let node = current {
                if let scroll = node as? NSScrollView { return scroll }
                current = node.superview
            }
            return nil
        }
        func layout(_ host: NSView, _ window: NSWindow) {
            for _ in 0..<4 {
                host.layoutSubtreeIfNeeded(); window.displayIfNeeded()
                RunLoop.current.run(until: Date().addingTimeInterval(0.025))
            }
        }
        let folder = URL(fileURLWithPath: "build/monitor-layout-tests", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func render(_ host: NSView, name: String) {
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
            host.cacheDisplay(in: host.bounds, to: bitmap)
            if let png = bitmap.representation(using: .png, properties: [:]) {
                try? png.write(to: folder.appendingPathComponent(name + ".png"))
            }
        }

        for language in ["pl", "en"] {
            store.language = language; store.loadTranslations()
            check("monitor test loads actual \(language) labels", language == "en" || store.tr("Operator") != "Operator" || store.tr("Camera") != "Camera")
            for (kind, width, height, scale) in [("director", 720.0, 500.0, 1.0), ("director", 1280.0, 800.0, 1.0), ("operator", 620.0, 400.0, 1.5), ("operator", 1000.0, 700.0, 1.5)] {
                let suite = "pl.kosa.KosaEdit.tests.MonitorSettings." + UUID().uuidString
                let defaults = UserDefaults(suiteName: suite)!
                defaults.set(scale, forKey: "operator.textScale")
                store.monitorConfiguration.operatorTextScale = scale
                let view = kind == "director" ? AnyView(DirectorView()) : AnyView(OperatorView())
                let host = NSHostingView(rootView: view.environmentObject(store).defaultAppStorage(defaults)
                    .environment(\.locale, Locale(identifier: language)).preferredColorScheme(.dark))
                host.sizingOptions = []
                host.frame = .init(x: 0, y: 0, width: width, height: height)
                let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false; window.contentView = host
                layout(host, window)
                render(host, name: "\(kind)-\(Int(width))x\(Int(height))-\(language)-top")
                let name = "\(kind) \(Int(width))×\(Int(height)) \(language) scale\(scale)"
                check(name + " stays within the assigned window", host.frame.width == width && host.frame.height == height)
                check(name + " never opens a visible window", !window.isVisible)
                let scrolls = scrollViews(in: host)
                let vertical = scrolls.filter { !$0.hasHorizontalScroller }
                check(name + " exposes scrollable overflow", !vertical.isEmpty)
                check(name + " has its original native clock cells", !clocks(in: host).isEmpty)
                for (index, scroll) in vertical.enumerated() {
                    guard let document = scroll.documentView else { check(name + " scroll \(index) has a document", false); continue }
                    print("LAYOUT \(name) scroll\(index): clip=\(scroll.contentView.bounds.size) document=\(document.frame.size)")
                    check(name + " vertical content \(index) fits width", document.frame.width <= scroll.contentView.bounds.width + 1)
                    for _ in 0..<3 {
                        let bottom = max(0, document.frame.height - scroll.contentView.bounds.height)
                        scroll.contentView.scroll(to: .init(x: 0, y: bottom)); scroll.reflectScrolledClipView(scroll.contentView)
                        layout(host, window)
                    }
                    check(name + " scroll \(index) reaches its last controls", document.frame.height > 0 && scroll.documentVisibleRect.maxY >= document.frame.height - 1)
                }
                render(host, name: "\(kind)-\(Int(width))x\(Int(height))-\(language)-bottom")
                let nativeClocks = clocks(in: host)
                for (index, clock) in nativeClocks.enumerated() {
                    check(name + " clock \(index) has finite positive bounds", clock.bounds.width.isFinite && clock.bounds.height.isFinite && clock.bounds.width > 0 && clock.bounds.height > 0)
                    if let scroll = ancestorScroll(of: clock), let document = scroll.documentView, !scroll.hasHorizontalScroller {
                        let rect = clock.convert(clock.bounds, to: document)
                        check(name + " clock \(index) stays within scroll content width", rect.minX >= -1 && rect.maxX <= document.bounds.width + 1)
                    }
                }
                window.contentView = nil; window.close()
                defaults.removePersistentDomain(forName: suite)
            }
        }
        runOperatorViewRegression(store: store, check: { name, result in check(name, result) }, folder: folder)
        print("Monitor layout regression: \(checks-failures) passed, \(failures) failed")
        print("Scope: actual AppStore/Director/Operator/PlaybackState/ClockDisplay; inert device and network adapters; timeline is a placeholder.")
        if failures > 0 { exit(1) }
    }
}
