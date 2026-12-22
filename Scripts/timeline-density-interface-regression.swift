import SwiftUI
import AppKit

/// Counts controls in actual prefetched native/SwiftUI lanes, across setlist
/// segments and camera/output rows, rather than trusting the policy alone.
@MainActor func runTimelineDensityInterfaceRegression(store: AppStore, check: (String, Bool) -> Void) {
    let original = store.project, originalScene = store.sceneID, originalSelected = store.selectedShotID
    defer { store.project = original; store.sceneID = originalScene; store.selectedShotID = originalSelected }
    func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    for zoom in [3.75, 25.0] {
        let sources = (1...20).map { CameraSource(id: $0, inputID: UInt64($0), name: "Dense CAM \($0)") }
        var scenes: [ShowScene] = []
        for song in 0..<3 {
            let start = Int64(song * 10_000)
            var shots: [Shot] = []
            for source in 1...20 {
                for kind in [RouteKind.program, .preview, .aux] {
                    for index in 0..<300 {
                        // Wide imported overlaps stress the number of native
                        // controls; the aggregate quota applies to every row.
                        shots.append(.init(sourceID: source, startFrame: start + Int64(index * 2), durationFrames: 300, route: .init(kind: kind), title: "Dense \(index)"))
                    }
                }
            }
            scenes.append(.init(name: "Dense song \(song)", startFrame: start, durationFrames: 1000, shots: shots))
        }
        store.project = .init(sources: sources, scenes: scenes); store.project.settings.autoScene = false
        store.automationState = "Disarmed"; store.sceneID = scenes[0].id; store.selectedShotID = nil
        let host = NSHostingView(rootView: CameraTimelineView(layout: .cameras, scope: .constant(true), zoom: .constant(zoom), allowsKeyboardNavigation: true).environmentObject(store))
        host.sizingOptions = []
        let window = NSWindow(contentRect: .init(x: 100, y: 100, width: 1000, height: 640), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        func settle() {
            let deadline = Date().addingTimeInterval(0.3)
            repeat {
                host.layoutSubtreeIfNeeded(); window.displayIfNeeded()
                if let event = NSApp.nextEvent(matching: .any, until: min(deadline, Date().addingTimeInterval(0.003)), inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
                RunLoop.current.run(until: min(deadline, Date().addingTimeInterval(0.003)))
            } while Date() < deadline
            host.layoutSubtreeIfNeeded()
        }
        func surfaces() -> [TimelineShotTrimHandleView] { descendants(host).compactMap { $0 as? TimelineShotTrimHandleView } }
        func blockIDs() -> Set<String> { Set(surfaces().compactMap { $0.accessibilityIdentifier() }.map { String($0.prefix("timeline-shot-".count + 36)) }) }
        settle()
        check("54k-shot multi-song camera viewport bounds native blocks at \(zoom) px/s", blockIDs().count <= TimelineInteractiveShotPlan.maximumBlocks)
        check("54k-shot viewport bounds all body and edge NSViews at \(zoom) px/s", surfaces().count <= TimelineInteractiveShotPlan.maximumBlocks * 3)
        let selected = scenes[0].shots[250]
        store.selectedShotID = selected.id; settle()
        check("dense \(zoom) viewport retains the exact selected nonrepresentative shot", surfaces().contains { $0.accessibilityIdentifier() == "timeline-shot-\(selected.id.uuidString)-end" })
        check("dense \(zoom) selected overlay stays inside aggregate quota plus one selection", blockIDs().count <= TimelineInteractiveShotPlan.maximumBlocks + 1)
        let ids = blockIDs(), controls = surfaces().count
        for frame in 0..<100 {
            store.playback.apply(.init(frame: Int64(frame), receivedLTCFrame: nil, sampledAt: ProcessInfo.processInfo.systemUptime, receivedLTCSampledAt: nil, running: false, rate: .fps25))
        }
        settle()
        check("one hundred clock updates leave dense native controls stable at \(zoom) px/s", blockIDs() == ids && surfaces().count == controls)
        window.close()
    }
}
