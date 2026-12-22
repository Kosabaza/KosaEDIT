import AppKit
import SwiftUI

/// Capture real production monitor screens from an inert example show. These
/// are documentation images, not screenshots of the user's project or devices.
@main @MainActor enum MonitorDocumentationImages {
    static func main() throws {
        setbuf(stdout, nil)
        NSApplication.shared.setActivationPolicy(.prohibited)
        guard let namespace = Bundle.main.bundleIdentifier, namespace.hasPrefix("pl.kosa.KosaEdit.tests.UserInterface.") else { fatalError("Private namespace required") }
        defer { UserDefaults.standard.removePersistentDomain(forName: namespace) }
        let output = URL(fileURLWithPath: ProcessInfo.processInfo.environment["KOSA_MONITOR_DOC_OUTPUT"] ?? "docs/qa/2026-10-14-v0.9.0/docs-images", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let store = AppStore(); store.language = "en"; store.loadTranslations()
        let sources: [CameraSource] = [.init(id: 1, inputID: 1, name: "Stage wide", operatorName: "Camera operator 1"),
                                       .init(id: 2, inputID: 2, name: "Lead vocal", operatorName: "Camera operator 2"),
                                       .init(id: 3, inputID: 3, name: "Drums", operatorName: "Camera operator 3")]
        let shots: [Shot] = [.init(sourceID: 1, startFrame: 90_000, durationFrames: 250, title: "Opening wide", notes: "Hold the complete stage. Keep the audience in frame."),
                             .init(sourceID: 2, startFrame: 90_250, durationFrames: 125, title: "Lead vocal", notes: "Medium close-up. Follow the singer's entrance."),
                             .init(sourceID: 3, startFrame: 90_375, durationFrames: 125, title: "Drum fill", notes: "Stay on the drummer through the fill."),
                             .init(sourceID: 1, startFrame: 90_500, durationFrames: 250, title: "Chorus wide", notes: "Open to the full band for the chorus."),
                             .init(sourceID: 2, startFrame: 90_000, durationFrames: 250, route: .init(kind: .preview), title: "Prepare lead vocal", notes: "Prepare the medium close-up before the next cut."),
                             .init(sourceID: 3, startFrame: 90_000, durationFrames: 750, route: .init(kind: .aux), title: "Stage screen", notes: "Feed the stage screen from the drum camera.")]
        let song = ShowScene(name: "01 · Opening song", startFrame: 90_000, durationFrames: 1500, shots: shots,
                             markers: [.init(frame: 90_000, title: "Intro"), .init(frame: 90_500, title: "Chorus")])
        store.project = .init(name: "Concert example", sources: sources, scenes: [song]); store.sceneID = song.id
        store.frame = 90_050; store.activeShotIDs = [shots[0].id, shots[4].id, shots[5].id]
        store.snapshot = .init(model: "Virtual switcher", inputs: [], program: [1], preview: [2], aux: [3])
        store.simulation = true; store.automationState = "Disarmed"; store.clockState = "Internal clock"
        store.cueSummary.setNext(shots[1]); UserDefaults.standard.set(1, forKey: "operator.cameraID")
        UserDefaults.standard.set(16.0, forKey: "director.zoom")
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        func capture<V: View>(_ view: V, name: String) throws {
            let host = NSHostingView(rootView: view.environmentObject(store).preferredColorScheme(.dark))
            host.sizingOptions = []; host.appearance = .init(named: .darkAqua)
            host.frame = .init(x: 0, y: 0, width: 1000, height: 800)
            // Windowless production timeline roots compute their own viewport;
            // no visible or focusable desktop window is opened for these images.
            for _ in 0..<8 {
                host.layoutSubtreeIfNeeded()
                descendants(host).compactMap { $0 as? TimelineScrollContainer }.forEach { $0.onLayout?() }
                RunLoop.current.run(until: Date().addingTimeInterval(0.04))
            }
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { fatalError("Could not render " + name) }
            host.cacheDisplay(in: host.bounds, to: bitmap)
            guard let image = bitmap.representation(using: .png, properties: [:]) else { fatalError("Could not encode " + name) }
            try image.write(to: output.appendingPathComponent(name + ".png"))
            print("DOCUMENTATION_IMAGE \(name) 1000x800 actual production view; private inert show; windowless")
        }
        store.monitorConfiguration = .minimalOperator
        try capture(OperatorView(), name: "operator-camera-en")
        store.monitorConfiguration.operatorScope = .allCameras
        store.monitorConfiguration.hiddenOperatorSections.insert(.outputs)
        try capture(OperatorView(), name: "operator-all-cameras-en")
        store.monitorConfiguration = .standard
        try capture(DirectorView(), name: "director-en")
        try capture(MonitorSettingsView(), name: "monitor-settings-en")
        guard !store.remoteEnabled, !store.captureActive, !store.ltcActive, !store.playing, !store.isArmed else { fatalError("Documentation fixture activated a service") }
        print("Documentation monitor screenshots: 4 generated; no windows, hardware, audio, network or user projects used")
    }
}
