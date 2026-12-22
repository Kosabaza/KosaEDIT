import SwiftUI
import AppKit
import Foundation
import QuartzCore

@MainActor final class AppStore: ObservableObject {
    @Published var project: ShowProject
    @Published var monitorConfiguration: MonitorViewConfiguration
    @Published var activeShotIDs: Set<UUID> = []
    @Published var snapshot: ATEMSnapshot?
    let playback = PlaybackState()
    @Published var language = "en"
    var simulation = true
    var clockState = "Internal clock", automationState = "Disarmed", ltcStatusText = "No signal"
    var frame: Int64 = 0
    var tcCalls = 0, sourceCalls = 0, upcomingCalls = 0
    private var cache: ProjectPresentationCache
    init(cues: Int, markers: Int, showMarkers: Bool) {
        let sources = (1...10).map { CameraSource(id: $0, inputID: UInt64($0), name: "Camera \($0)") }
        let shots = (0..<max(1, cues)).map { i in Shot(sourceID: i % 10 + 1, startFrame: Int64(i * 100), durationFrames: 100,
            title: "SHOT \(i)", notes: "Operator instruction for camera \(i % 10 + 1): stable wide shot and move on cue.") }
        let scene = ShowScene(name: "Module benchmark", startFrame: 0, durationFrames: Int64(max(cues, markers) * 100 + 100), shots: shots,
            markers: (0..<markers).map { .init(frame: Int64($0 * 100), title: "Marker \($0) · verse chorus and stage cue") })
        let initial = ShowProject(name: "Private module performance fixture", sources: sources, scenes: [scene])
        project = initial; cache = ProjectPresentationCache(initial)
        var config = MonitorViewConfiguration(); config.operatorScope = .allCameras; config.cueLimit = min(100, max(1, cues))
        config.hiddenOperatorSections = Set(OperatorMonitorSection.allCases.filter { $0 != (showMarkers ? .markers : .cues) })
        monitorConfiguration = config
        playback.setFrame(0)
    }
    var scene: ShowScene? { project.scenes.first }
    var sortedMarkers: [TimelineMarker] { cache.markers(in: project.scenes[0].id) }
    var currentMarker: TimelineMarker? { cache.currentMarker(sceneID: project.scenes[0].id, at: frame) }
    var nextMarker: TimelineMarker? { cache.nextMarker(sceneID: project.scenes[0].id, after: frame) }
    func source(_ id: Int) -> CameraSource? { sourceCalls += 1; return cache.sources[id] }
    func tc(_ frame: Int64) -> String { tcCalls += 1; return Timecode.format(frame, rate: project.frameRate) }
    func tr(_ text: String) -> String { text == "NOW" && language == "pl" ? "TERAZ" : text }
    func replaceProject(_ next: ShowProject) { project = next; cache = ProjectPresentationCache(next); playback.setRate(next.frameRate) }
    func cameraRoutesUsed(_ sourceID: Int) -> [String] { [] }
    func openSettings(_ section: ModuleSettingsSection) {}
    func updateMonitorConfiguration(_ configuration: MonitorViewConfiguration) { monitorConfiguration = configuration }
    func upcomingShots(sourceID: Int?, limit: Int) -> [Shot] {
        upcomingCalls += 1
        return cache.upcomingShots(sceneID: project.scenes[0].id, sourceID: sourceID, after: frame, activeIDs: activeShotIDs, limit: limit)
    }
    func cut(_ index: Int) {
        frame = Int64(index * 100); playback.setFrame(frame)
        activeShotIDs = [project.scenes[0].shots[index % project.scenes[0].shots.count].id]
    }
}
enum ModuleSettingsSection { case monitors }
@MainActor enum ModulePerformanceProbe {
    static var formattingCount = 0
    static var recordFrames = false
    static var formattedFrames: Set<Int64> = []
    static func format(_ frame: Int64, rate: FrameRate) -> String {
        formattingCount += 1
        if recordFrames { formattedFrames.insert(frame) }
        return Timecode.format(frame, rate: rate)
    }
}
private final class UnorderedModuleWindow: NSWindow {
    override var isVisible: Bool { true }
    override var occlusionState: NSWindow.OcclusionState { [.visible] }
    var physicallyVisible: Bool { super.isVisible }
}
@main struct OperatorModulePerformance {
    @MainActor static func main() throws {
        guard let preferencesDomain = Bundle.main.bundleIdentifier,
              preferencesDomain.hasPrefix("pl.kosa.KosaEdit.tests.ModulesPerformance.") else {
            fatalError("Module fixture requires its private preference domain")
        }
        defer { UserDefaults.standard.removePersistentDomain(forName: preferencesDomain) }
        _ = NSApplication.shared
        NSApplication.shared.setActivationPolicy(.prohibited)
        var reports: [[String: Any]] = [], checks: [[String: Any]] = []
        func check(_ label: String, _ passed: Bool) { checks.append(["label": label, "passed": passed]) }
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        func settle(_ host: NSView) {
            for _ in 0..<3 { host.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01)) }
            host.layoutSubtreeIfNeeded()
        }
        for (cueCount, markerCount, markers) in [(25, 0, false), (100, 0, false), (25, 25, true), (25, 1000, true)] {
            let store = AppStore(cues: cueCount, markers: markerCount, showMarkers: markers)
            let host = NSHostingView(rootView: OperatorView().environmentObject(store).preferredColorScheme(.dark))
            host.sizingOptions = []; host.frame = .init(x: 0, y: 0, width: 1000, height: 700)
            let window = UnorderedModuleWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            let coldStart = ProcessInfo.processInfo.systemUptime
            host.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01)); host.layoutSubtreeIfNeeded()
            let cold = ProcessInfo.processInfo.systemUptime - coldStart
            for index in 0..<5 { store.cut(index); RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.001)); host.layoutSubtreeIfNeeded() }
            store.tcCalls = 0; store.sourceCalls = 0; store.upcomingCalls = 0; ModulePerformanceProbe.formattingCount = 0
            var durations: [Double] = []
            for index in 5..<25 {
                let start = ProcessInfo.processInfo.systemUptime
                store.cut(index); RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.001)); host.layoutSubtreeIfNeeded()
                durations.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
            }
            let sorted = durations.sorted()
            precondition(!window.physicallyVisible, "Fixture ordered a real window")
            reports.append(["section": markers ? "markers" : "cues", "cues": cueCount, "markers": markerCount,
                "cuts": durations.count, "coldLayoutMs": cold * 1000, "medianCutMs": sorted[sorted.count / 2], "p95CutMs": sorted[Int(Double(sorted.count - 1) * 0.95)],
                "timecodeFormattingCalls": store.tcCalls + ModulePerformanceProbe.formattingCount, "sourceLookupCalls": store.sourceCalls, "upcomingQueries": store.upcomingCalls,
                "physicallyVisible": window.physicallyVisible])
            if ProcessInfo.processInfo.environment["KOSA_MODULE_SOURCE_DIRECTORY"] == nil {
                store.cut(0); settle(host)
                if !markers {
                    let clocks = descendants(host).compactMap { $0 as? ClockDisplay.ClockTextView }
                    check("\(cueCount) cue list renders its active native countdown", clocks.contains { $0.accessibilityValue() as? String == "NOW" })
                    let progress = descendants(host).compactMap { $0 as? CueProgressView.ProgressStrip }
                    check("\(cueCount) cue list preserves active native progress", progress.contains { $0.fraction == 1 })
                    if cueCount == 100 { check("long cue list materializes bounded native countdowns", clocks.count <= 12) }
                    ModulePerformanceProbe.formattingCount = 0
                    for index in 0..<5 {
                        store.snapshot = .init(model: "Inert tally", inputs: [], program: [UInt64(index + 1)], preview: [1], aux: [])
                        settle(host)
                    }
                    check("\(cueCount) cue list does not reformat unchanged instructions for unrelated tallies", ModulePerformanceProbe.formattingCount == 0)
                    store.language = "pl"; settle(host)
                    check("\(cueCount) cue list refreshes translated active countdown", descendants(host).compactMap { $0 as? ClockDisplay.ClockTextView }.contains { $0.accessibilityValue() as? String == "TERAZ" })
                    var edited = store.project; edited.scenes[0].shots[0].title = "Updated live instructions"
                    ModulePerformanceProbe.formattingCount = 0; store.replaceProject(edited); settle(host)
                    check("\(cueCount) cue list redraws edited instruction metadata", ModulePerformanceProbe.formattingCount > 0)
                    if cueCount == 100, let scroll = descendants(host).compactMap({ $0 as? NSScrollView }).last, let document = scroll.documentView {
                        scroll.contentView.scroll(to: .init(x: 0, y: max(0, document.frame.height - scroll.contentView.bounds.height)))
                        scroll.reflectScrolledClipView(scroll.contentView); settle(host)
                        check("lazy cue list can reach its final instruction", descendants(host).compactMap { $0 as? ClockDisplay.ClockTextView }.contains { $0.accessibilityValue() as? String == "396.0 s" })
                    }
                } else if markerCount == 1000, let scroll = descendants(host).compactMap({ $0 as? NSScrollView }).last, let document = scroll.documentView {
                    ModulePerformanceProbe.recordFrames = true; ModulePerformanceProbe.formattedFrames = []
                    scroll.contentView.scroll(to: .init(x: 0, y: max(0, document.frame.height - scroll.contentView.bounds.height)))
                    scroll.reflectScrolledClipView(scroll.contentView); settle(host)
                    check("lazy marker list can render its final marker", ModulePerformanceProbe.formattedFrames.contains(99_900))
                    ModulePerformanceProbe.recordFrames = false
                }
                check("\(markers ? "markers" : "cues") fixture never orders its window", !window.physicallyVisible)
            }
            window.contentView = nil; window.close()
        }
        let failures = checks.filter { $0["passed"] as? Bool != true }.count
        print(String(data: try JSONSerialization.data(withJSONObject: ["reports": reports, "checks": checks, "passed": checks.count - failures, "failed": failures], options: [.prettyPrinted, .sortedKeys]), encoding: .utf8)!)
        if failures > 0 { exit(1) }
    }
}
