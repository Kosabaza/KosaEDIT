import Foundation
import AppKit
import SwiftUI
import Darwin

private enum TimelineDeepProbe {
    static var surfaces = 0, bridges = 0, roots = 0, laneKeys = 0, tiles = 0, canvases = 0
    static var snapshot: [String: Int] { ["surfaces": surfaces, "bridges": bridges, "roots": roots, "laneKeys": laneKeys, "tiles": tiles, "canvases": canvases] }
    static func difference(_ from: [String: Int]) -> [String: Int] { snapshot.mapValues { $0 }.reduce(into: [:]) { $0[$1.key] = $1.value - (from[$1.key] ?? 0) } }
}
private final class DeepTimelineWindow: NSWindow {
    override var isVisible: Bool { true }
    override var occlusionState: NSWindow.OcclusionState { [.visible] }
    var actuallyVisible: Bool { super.isVisible }
}

/// Uses actual CameraTimeline/AppKit/Conductor delivery and inert device adapters.
/// No window is ordered, no physical/network/audio services are opened.
@main @MainActor enum DeepTimelinePerformance {
    static func main() {
        setbuf(stdout, nil)
        guard let namespace = Bundle.main.bundleIdentifier, namespace.hasPrefix("pl.kosa.KosaEdit.tests.UserInterface.") else { exit(2) }
        defer { UserDefaults.standard.removePersistentDomain(forName: namespace) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        let mode = ProcessInfo.processInfo.environment["KOSA_TIMELINE_DEEP_MODE"] ?? "unknown", optimized = mode == "after"
        var failures = 0, checks = 0, results: [[String: Any]] = []
        func check(_ label: String, _ value: Bool) { checks += 1; if !value { failures += 1 }; print((value ? "PASS " : "FAIL ") + label) }
        func cpu() -> Double {
            var value = rusage(); getrusage(RUSAGE_SELF, &value)
            return Double(value.ru_utime.tv_sec + value.ru_stime.tv_sec) + Double(value.ru_utime.tv_usec + value.ru_stime.tv_usec) / 1_000_000
        }
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        for count in [20_000, 40_000] {
            UserDefaults.standard.set(true, forKey: "timeline.wholeSetlist")
            UserDefaults.standard.set(false, forKey: "timeline.follow")
            UserDefaults.standard.set(62.0, forKey: "timeline.rowHeight")
            let sources = (1...40).map { CameraSource(id: $0, inputID: UInt64($0), name: "Concert CAM \($0)") }
            let scenes = (0..<(count / 1000)).map { index -> ShowScene in
                let start = Int64(index * 30_000)
                let shots = (0..<1000).map { cue in Shot(sourceID: cue % 40 + 1, startFrame: start + Int64(cue * 25), durationFrames: 25,
                    route: .init(kind: [.program, .preview, .aux][cue % 3]), title: "Shot \(cue)") }
                return .init(name: "Concert song \(index)", startFrame: start, durationFrames: 25_000, shots: shots)
            }
            let project = ShowProject(sources: sources, scenes: scenes)
            let store = AppStore(initialProject: project); store.sceneID = scenes[0].id; store.zoom = 15; store.language = "en"; store.loadTranslations()
            let host = NSHostingView(rootView: CameraTimelineView(allowsKeyboardNavigation: true).environmentObject(store)); host.sizingOptions = []
            let window = DeepTimelineWindow(contentRect: .init(x: 0, y: 0, width: 1100, height: 620), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host; window.appearance = .init(named: .darkAqua)
            func settle(_ duration: Double = 0.008) { host.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(duration)); host.layoutSubtreeIfNeeded() }
            func emit(_ index: Int, armed: Bool = true, running: Bool = true) {
                store.conductor.onUpdate?(.init(frame: Int64(index * 25), state: armed ? "Armed" : "Disarmed", clock: "Internal clock",
                    snapshot: .init(model: "Inert ATEM fixture", inputs: [], program: [UInt64(index % 40 + 1)], preview: [UInt64((index + 1) % 40 + 1)], aux: [UInt64((index + 2) % 40 + 1)]),
                    message: nil, activeShotIDs: [scenes[0].shots[index % 1000].id], ltcActive: false, running: running, recording: false,
                    projectID: project.id, frameRate: project.frameRate, documentSessionID: store.documentSessionID))
            }
            settle(0.2); emit(0); settle(0.08)
            // Keep initial preference/recovery encoding outside the measured
            // cut and viewport phases. Each process has its own private files.
            store.persistProjectConfiguration(markDirty: false); store.flushRecovery(); settle(0.05)
            let handles = descendants(host).compactMap { $0 as? TimelineShotTrimHandleView }
            let originalControls = Set(handles.map(ObjectIdentifier.init))
            check("\(count): production editing surfaces exist and stay inside their budget", !handles.isEmpty && handles.count <= TimelineInteractiveShotPlan.maximumBlocks * 3)
            check("\(count): native benchmark window stays unordered", !window.actuallyVisible)
            let beforeCuts = TimelineDeepProbe.snapshot, cpuCuts = cpu(), wallCuts = ProcessInfo.processInfo.systemUptime
            for index in 1...120 { emit(index); settle(0.002) }
            let cutMetrics = TimelineDeepProbe.difference(beforeCuts), cutCPU = (cpu() - cpuCuts) * 1000, cutWall = (ProcessInfo.processInfo.systemUptime - wallCuts) * 1000
            check("\(count): latest real Conductor delivery reaches the playback clock", store.frame == 3000 && store.activeShotIDs == [scenes[0].shots[120].id])
            check("\(count): active cuts preserve all native shot handle identities", Set(descendants(host).compactMap { $0 as? TimelineShotTrimHandleView }.map(ObjectIdentifier.init)) == originalControls)
            check("\(count): cuts keep the prefetched track root", cutMetrics["roots"] == 0)
            check("\(count): unchanged switcher state does not rebuild the toolbar/bridge", !optimized || (cutMetrics["surfaces"] == 0 && cutMetrics["bridges"] == 0))
            let beforeZoom = TimelineDeepProbe.snapshot, cpuZoom = cpu()
            for index in 0..<24 { store.zoom = index % 2 == 0 ? 15.1 : 15; settle(0.002) }
            let zoomMetrics = TimelineDeepProbe.difference(beforeZoom), zoomCPU = (cpu() - cpuZoom) * 1000
            check("\(count): real zoom changes still rebuild the timeline", (zoomMetrics["surfaces"] ?? 0) >= 20 && (zoomMetrics["roots"] ?? 0) >= 20)
            check("\(count): cached camera-row geometry removes per-shot lane-key generation", !optimized || zoomMetrics["laneKeys"] == 0)
            if count == 20_000 {
                func changes(_ label: String, _ action: () -> Void) {
                    let before = TimelineDeepProbe.surfaces; action(); settle(0.06)
                    check(label, TimelineDeepProbe.surfaces > before)
                }
                changes("LTC lock disables scrubbing even when ARM already disabled edits") { store.ltcActive = true }
                changes("DISARM updates edit controls through the surface boundary") { emit(121, armed: false, running: false) }
                changes("ARM updates edit controls through the surface boundary") { emit(121, running: false) }
                changes("switcher REC disables timeline navigation through the boundary") { store.recording = true }
                changes("ending switcher REC restores timeline navigation") { store.recording = false }
                changes("project lock updates navigation and editing controls") { store.isProjectLocked = true }
                changes("project unlock updates editing controls") { store.isProjectLocked = false; emit(121, armed: false, running: false) }
                changes("Follow remains a live surface setting") { UserDefaults.standard.set(true, forKey: "timeline.follow") }
                changes("focus/restore changes its visible controls") { UserDefaults.standard.set(true, forKey: "workspace.timelineFocus") }
                changes("row-height preference reaches the native viewport") { UserDefaults.standard.set(90.0, forKey: "timeline.rowHeight") }
                changes("selecting a different shot still redraws its editing overlay") { store.selectedShotID = scenes[0].shots[2].id }
                changes("layout changes update the surface and track structure") { store.layout = .sequential }
                changes("ripple scope remains a live toolbar setting") { store.timelineRippleScope = .route }
                changes("beat snapping remains a live timeline setting") { UserDefaults.standard.set(true, forKey: "timeline.beatSnap") }
                changes("same-language translation reload refreshes visible labels") { store.translations["Follow"] = "Following test"; store.objectWillChange.send() }
                changes("language changes update the surface and labels") { store.language = "pl"; store.loadTranslations() }
                changes("switching selected-song scope updates the projection") { UserDefaults.standard.set(false, forKey: "timeline.wholeSetlist") }
                changes("switching song updates the projected scene") { store.sceneID = scenes[1].id }
                check("all control changes keep the fixture window unordered", !window.actuallyVisible)
            }
            results.append(["shots": count, "cutEvents": 120, "cutCPUms": cutCPU, "cutWallms": cutWall, "cutCounts": cutMetrics,
                "zoomEvents": 24, "zoomCPUms": zoomCPU, "zoomCounts": zoomMetrics])
            store.persistProjectConfiguration(markDirty: false); store.flushRecovery()
            window.contentView = nil; window.close(); withExtendedLifetime(window) {}
        }
        let payload: [String: Any] = ["mode": mode, "results": results, "checks": checks, "failed": failures, "actualHardwareOpened": false, "windowsOrdered": false,
            "timingLimitations": "CPU and wall diagnostics are not display FPS. Both variants use one immutable shared fixture snapshot."]
        if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]), let line = String(data: data, encoding: .utf8) { print("TIMELINE_DEEP_RESULT " + line) }
        print("Deep timeline performance: \(checks - failures) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }
}
