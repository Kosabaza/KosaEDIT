import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Darwin

@MainActor enum InterfaceProbe { static var cameraBodies = 0 }

/// Inert model: only the real production panel and camera-name views are
/// mounted. No audio, capture, network, preferences or application sessions.
@MainActor final class AppStore: ObservableObject {
    @Published var project: ShowProject { didSet { projectRevision &+= 1 } }
    private(set) var projectRevision: UInt64 = 1
    @Published var documentSessionID = UUID()
    @Published var sceneID: UUID?
    @Published var canEdit = true
    @Published var recording = false
    @Published var isProjectLocked = false
    @Published var language = "en"
    @Published var livePublication = 0
    var translationRevision: UInt64 = 0
    var showSetlistEditor = false
    var setlistEditingSceneID: UUID?
    var tcCalls = 0, sourceCalls = 0
    init(songs: Int) {
        let scenes = (0..<songs).map { ShowScene(name: "Song \($0)", startFrame: Int64($0 * 1000), durationFrames: 1000) }
        project = .init(sources: (1...40).map { .init(id: $0, inputID: UInt64($0), name: "CAM \($0)") }, scenes: scenes)
        sceneID = scenes.first?.id
    }
    func tr(_ text: String) -> String { text }
    func tc(_ frame: Int64) -> String { tcCalls += 1; return Timecode.format(frame, rate: project.frameRate) }
    func source(_ id: Int) -> CameraSource? { sourceCalls += 1; return project.sources.first { $0.id == id } }
    func renameSource(_ id: Int, to name: String) -> Bool {
        guard !isProjectLocked, let i = project.sources.firstIndex(where: { $0.id == id }) else { return false }
        project.sources[i].name = name; return true
    }
    func selectScene(_ id: UUID) { sceneID = id }
    func openWAVSongImport() {}
    func addSetlistSong() -> UUID? { nil }
    func duplicateSetlistSong(_ id: UUID) -> UUID? { nil }
    func navigateToSetlistSong(_ id: UUID) -> Bool { sceneID = id; return true }
    func moveSetlistSong(_ id: UUID, before: UUID?) {}
}

private struct CameraLabelsFixture: View {
    var body: some View { VStack { ForEach(1...40, id: \.self) { SourceNameLabel(sourceID: $0) } }.padding(8) }
}
private final class UnorderedInterfaceWindow: NSWindow {
    override var isVisible: Bool { true }
    override var occlusionState: NSWindow.OcclusionState { [.visible] }
    var physicallyVisible: Bool { super.isVisible }
}

@main @MainActor enum InterfaceIsolationPerformance {
    static func main() throws {
        _ = NSApplication.shared
        NSApplication.shared.setActivationPolicy(.prohibited)
        var reports: [[String: Any]] = []
        var checks = 0
        func cpuMilliseconds() -> Double {
            var usage = rusage()
            getrusage(RUSAGE_SELF, &usage)
            return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) * 1000 +
                Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1000
        }
        func check(_ name: String, _ value: Bool) { checks += 1; precondition(value, name); print("PASS " + name) }
        for (name, songCount) in [("setlist-25", 25), ("setlist-200", 200), ("camera-labels-40", 0)] {
            let store = AppStore(songs: songCount)
            let root = songCount == 0 ? AnyView(CameraLabelsFixture()) : AnyView(SetlistPanelView())
            let host = NSHostingView(rootView: root.environmentObject(store).preferredColorScheme(.dark))
            host.sizingOptions = []; host.frame = .init(x: 0, y: 0, width: 300, height: 900)
            let window = UnorderedInterfaceWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            func settle() { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.001)); host.layoutSubtreeIfNeeded() }
            for _ in 0..<5 { settle() }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1)); host.layoutSubtreeIfNeeded()
            store.tcCalls = 0; store.sourceCalls = 0; InterfaceProbe.cameraBodies = 0
            var times: [Double] = []
            let cpuStart = cpuMilliseconds()
            for _ in 0..<40 {
                let start = ProcessInfo.processInfo.systemUptime
                store.livePublication += 1; settle()
                times.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
            }
            let cpu = cpuMilliseconds() - cpuStart, sorted = times.sorted()
            reports.append(["section": name, "publications": 40, "timecodeFormattingCalls": store.tcCalls,
                "cameraEditorBodies": InterfaceProbe.cameraBodies, "sourceLookupCalls": store.sourceCalls,
                "processCPUms": cpu,
                "medianUpdateMs": sorted[sorted.count/2], "p95UpdateMs": sorted[Int(Double(sorted.count-1)*0.95)]])
            check(name + " never orders a physical window", !window.physicallyVisible)
            if songCount > 0 {
                // These changes must cross the boundary, including reopening
                // the same project with a new document session for D&D guards.
                for (label, change) in [
                    ("scene", { store.sceneID = store.project.scenes.last?.id }),
                    ("permissions", { store.canEdit.toggle() }),
                    ("recording", { store.recording.toggle() }),
                    ("language", { store.language = "pl" }),
                    ("translations", { store.translationRevision += 1; store.livePublication += 1 }),
                    ("document session", { store.documentSessionID = UUID() }),
                    ("project metadata", { store.project.scenes[0].name = "Changed song" })
                ] as [(String, () -> Void)] {
                    store.tcCalls = 0; change(); settle()
                    check(name + " refreshes " + label, store.tcCalls > 0)
                }
            } else {
                for (label, change) in [
                    ("name", { store.project.sources[0].name = "New camera" }),
                    ("lock", { store.isProjectLocked.toggle() }),
                    ("language", { store.language = "pl" }),
                    ("translations", { store.translationRevision += 1; store.livePublication += 1 }),
                    ("document session", { store.documentSessionID = UUID() }),
                    ("project", { store.project.id = UUID() })
                ] as [(String, () -> Void)] {
                    InterfaceProbe.cameraBodies = 0; change(); settle()
                    check(name + " refreshes " + label, InterfaceProbe.cameraBodies > 0)
                }
            }
            window.contentView = nil; window.close()
        }
        print(String(data: try JSONSerialization.data(withJSONObject: ["reports": reports, "checks": checks], options: [.prettyPrinted, .sortedKeys]), encoding: .utf8)!)
    }
}
