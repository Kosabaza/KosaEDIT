import AppKit
import SwiftUI
import Darwin

/// Documentation images use real production views and a disposable show. All
/// hardware/network adapters are inert; no windows are ordered on screen.
@main @MainActor enum DocumentationSnapshots {
    static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        NSApplication.shared.appearance = .init(named: .darkAqua)
        guard let namespace = Bundle.main.bundleIdentifier, namespace.hasPrefix("pl.kosa.KosaEdit.tests.Documentation.") else { exit(2) }
        defer { UserDefaults.standard.removePersistentDomain(forName: namespace) }
        let folder = URL(fileURLWithPath: "docs/qa/2026-10-14-v0.9.0/docs-images", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = AppStore()
        store.project = .demo(); store.project.name = "Summer Live Show"
        store.sceneID = store.project.scenes[0].id; store.selectedSourceID = 1
        store.selectedShotID = store.project.scenes[0].shots[0].id
        store.language = "en"; store.loadTranslations(); store.zoom = 14
        store.frame = 90_110; store.activeShotIDs = [store.project.scenes[0].shots[0].id]
        store.project.settings.virtualSwitcher = .init(meCount: 2, auxCount: 4)
        store.snapshot = store.project.settings.virtualSwitcher.snapshot(sources: store.project.sources)
        store.snapshot?.program = [1, 5]; store.snapshot?.preview = [2, 7]; store.snapshot?.aux = [1, 2, 9, 10]
        store.cueSummary.setNext(store.project.scenes[0].shots[1])
        UserDefaults.standard.set(false, forKey: "timeline.follow")
        UserDefaults.standard.set(false, forKey: "timeline.wholeSetlist")
        UserDefaults.standard.set(1, forKey: "operator.cameraID")
        func render<V: View>(_ view: V, name: String, width: Double, height: Double) throws {
            let host = NSHostingView(rootView: view.frame(width: width, height: height).background(Theme.background).environmentObject(store).preferredColorScheme(.dark).tint(Theme.accent).environment(\.locale, Locale(identifier: "en")))
            host.appearance = .init(named: .darkAqua)
            host.sizingOptions = []; host.frame = .init(x: 0, y: 0, width: width, height: height)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.appearance = .init(named: .darkAqua); window.contentView = host
            for _ in 0..<5 { host.layoutSubtreeIfNeeded(); window.displayIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.04)) }
            guard !window.isVisible, let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { exit(3) }
            host.effectiveAppearance.performAsCurrentDrawingAppearance { host.cacheDisplay(in: host.bounds, to: bitmap) }
            guard let data = bitmap.representation(using: .png, properties: [:]) else { exit(4) }
            try data.write(to: folder.appendingPathComponent(name + ".png"))
            window.contentView = nil; window.close()
            print("SNAPSHOT " + name)
        }
        try render(MainView(workspace: store.workspace), name: "main-timeline", width: 1500, height: 950)
        try render(CameraTimelineView(layout: .cameras, scope: .constant(false), zoom: .constant(7.5), rowHeight: 44), name: "timeline-cameras", width: 1200, height: 770)
        try render(InspectorView(), name: "shot-inspector", width: 430, height: 960)
        if let shot = store.selectedShot {
            let request = ShotEditorRequest(projectID: store.project.id, sceneID: store.sceneID!, original: shot, draft: shot, placement: .exact)
            try render(ShotEditorView(request: request), name: "shot-editor", width: 720, height: 680)
        }
        try render(SwitcherStatusPanelView(), name: "switcher-status", width: 560, height: 750)
        store.captureSources = [.init(id: "private-doc-camera", name: "Camera / capture input", backend: .avFoundation)]
        store.captureSourceID = "private-doc-camera"; store.captureAudioDeviceID = "private-doc-audio"
        store.captureAudioDevices = [.init(id: "private-doc-audio", name: "Selected audio input")]
        store.captureActive = true
        var status = CaptureRecordingStatus(); status.phase = .recording; status.elapsedSeconds = 132.4
        status.videoFrames = 3310; status.audioFrames = 6_355_200; status.videoWidth = 1920; status.videoHeight = 1080
        status.audioChannels = 4; status.audioSampleRate = 48000; status.bytesWritten = 62_000_000; status.freeDiskBytes = 125_000_000_000
        status.url = URL(fileURLWithPath: "/private/tmp/SummerLive-Take01.mov")
        store.captureRecordingStatus = status
        try render(CaptureStatusPanelView(), name: "capture-recording", width: 560, height: 850)
        store.captureActive = false; store.captureRecordingStatus = .init()
        try render(Form { CaptureRecordingSettingsSection(); VirtualSwitcherSettingsSection(); SwitcherMonitoringSettingsSection() }.formStyle(.grouped), name: "capture-and-output-settings", width: 800, height: 1150)
        store.monitorConfiguration = .allCameras
        try render(OperatorView(), name: "operator-all-cameras", width: 900, height: 1050)
        store.monitorConfiguration = .standard
        try render(OperatorView(), name: "operator-camera", width: 900, height: 950)
        try render(DirectorView(), name: "director-view", width: 1200, height: 850)
        try render(MonitorSettingsView(), name: "monitor-settings", width: 900, height: 1050)
        store.project.editProtection = try .make(password: "private-documentation-fixture")
        store.isProjectLocked = true
        try render(ProjectProtectionSettingsView().padding(20), name: "project-protection", width: 650, height: 480)
        store.isProjectLocked = false
        print("Documentation snapshots finished with inert adapters and invisible windows")
    }
}
