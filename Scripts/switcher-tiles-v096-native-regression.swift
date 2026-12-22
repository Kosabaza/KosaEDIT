import AppKit
import SwiftUI

private final class SwitcherTileV096Rect: NSView {
    var route: SwitcherRoute?
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
private struct SwitcherTileV096Probe: NSViewRepresentable {
    let route: SwitcherRoute
    func makeNSView(context: Context) -> SwitcherTileV096Rect {
        let view = SwitcherTileV096Rect(); view.route = route; return view
    }
    func updateNSView(_ view: SwitcherTileV096Rect, context: Context) { view.route = route }
}

/// Actual production tiles with transparent native measurement overlays.
/// Windows are never ordered; no real switcher actions or media sessions.
@MainActor func runSwitcherTilesV096NativeRegressions(store: AppStore, folder: URL,
                                                      check: (String, Bool) -> Void) {
    let previousProject = store.project, previousSnapshot = store.snapshot
    let previousSimulation = store.simulation, previousLanguage = store.language
    let previousRecording = store.recording
    defer {
        store.project = previousProject; store.snapshot = previousSnapshot
        store.simulation = previousSimulation; store.language = previousLanguage
        store.recording = previousRecording; store.loadTranslations()
    }
    store.project = .init(name: "Equal output tiles", sources: (1...8).map {
        .init(id: $0, inputID: UInt64($0), name: $0 == 1 ? "Wide angle camera with a long descriptive operator name" : "Camera \($0)")
    }, scenes: [])
    store.simulation = false; store.recording = true
    store.snapshot = .init(model: "Inert Constellation", inputs: [],
        program: [1, 2, 3, 4], preview: [5, 6, 7, 8], aux: [1, 9, 3, 4, 5, 6],
        meCapabilities: (0..<4).map { .init(index: $0, inputIDs: [], transitions: [], inTransition: $0 % 2 == 0) })
    let routes = store.switcherRoutes
    store.project.settings.rehearsalRoutes = routes.filter { $0.index % 2 == 0 }
    func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for language in ["en", "pl"] {
        store.language = language; store.loadTranslations()
        for width in [CGFloat(240), 600, 900] {
            let height: CGFloat = width == 240 ? 1_400 : width == 900 ? 240 : 330
            let root = AnyView(VStack(alignment: .leading, spacing: 8) {
                Text(store.tr("Outputs")).font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 6)], spacing: 6) {
                    ForEach(routes, id: \.self) { route in
                        SwitcherOutputTile(route: route).background(SwitcherTileV096Probe(route: route))
                    }
                }
            }.padding(10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Theme.panel).environmentObject(store).preferredColorScheme(.dark))
            let host = NSHostingView(rootView: root); host.sizingOptions = []
            host.frame = .init(x: 0, y: 0, width: width, height: height)
            let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            for _ in 0..<5 {
                host.layoutSubtreeIfNeeded(); window.displayIfNeeded()
                RunLoop.current.run(until: Date().addingTimeInterval(0.025))
            }
            let probes = descendants(host).compactMap { $0 as? SwitcherTileV096Rect }
            let rects = probes.map { $0.convert($0.bounds, to: host) }
            let name = "switcher-equal-tiles-\(language)-\(Int(width))"
            check("\(name) measures every actual Program Preview and AUX tile", probes.count == routes.count)
            check("\(name) reserves an identical 84 point height with mixed names REC and transition states", rects.count == routes.count && rects.allSatisfy { abs($0.height - 84) < 0.5 })
            // Adaptive columns round to the native pixel grid; adjacent column
            // widths can differ by one point on a 1x offscreen display.
            check("\(name) uses equal widths in every adaptive column", !rects.isEmpty && rects.allSatisfy { abs($0.width - rects[0].width) <= 1 })
            check("\(name) keeps all output tiles inside the actual grid", rects.allSatisfy { $0.minX >= 9 && $0.maxX <= width - 9 && $0.minY >= 0 && $0.maxY <= height })
            if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: bitmap)
                if let data = bitmap.representation(using: .png, properties: [:]) {
                    do { try data.write(to: folder.appendingPathComponent(name + ".png")); check("\(name) exports actual native paint", true) }
                    catch { check("\(name) exports actual native paint", false) }
                } else { check("\(name) exports actual native paint", false) }
            } else { check("\(name) exports actual native paint", false) }
            check("\(name) never activates a window or opens a media session", !window.isVisible && store.mediaPlayer == nil && store.songAudioPlayback.player == nil)
            window.contentView = nil; window.close()
        }
    }
}
