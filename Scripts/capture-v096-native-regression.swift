import SwiftUI
import AppKit

/// SwiftUI's custom panel buttons have no native AX node in a never-visible
/// window. This diagnostic style forwards the actual inherited isEnabled
/// environment into an inert native control. No button action is performed.
private struct CaptureRecordingEnabledProbe: NSViewRepresentable {
    func makeNSView(context: Context) -> NSControl { NSControl(frame: .zero) }
    func updateNSView(_ view: NSControl, context: Context) { view.isEnabled = context.environment.isEnabled }
}
private struct CaptureRecordingProbeStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(CaptureRecordingEnabledProbe().frame(width: 1, height: 1))
    }
}
@MainActor func runCaptureV096NativeRegressions(store: AppStore, folder: URL, check: (String, Bool) -> Void) {
    func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    let oldSources = store.captureSources, oldSource = store.captureSourceID, oldAudio = store.captureAudioDeviceID
    let oldActive = store.captureActive, oldBusy = store.captureBusy, oldRecordingBusy = store.captureRecordingBusy
    let oldStatus = store.captureRecordingStatus, oldOptions = store.project.settings.captureRecording, oldLanguage = store.language
    defer {
        store.captureSources = oldSources; store.captureSourceID = oldSource; store.captureAudioDeviceID = oldAudio
        store.captureActive = oldActive; store.captureBusy = oldBusy; store.captureRecordingBusy = oldRecordingBusy
        store.captureRecordingStatus = oldStatus; store.project.settings.captureRecording = oldOptions
        store.language = oldLanguage; store.loadTranslations()
    }
    store.captureSources = [.init(id: "avfoundation:offline-capture-native", name: "Offline camera", backend: .avFoundation)]
    store.captureSourceID = "avfoundation:offline-capture-native"
    for language in ["en", "pl"] {
        store.language = language; store.loadTranslations()
        for scenario in ["video-only-ready", "chosen-audio-ready", "explicit-video-only", "capture-stopped", "capture-busy", "recording-busy", "finishing", "video-only-stop", "audio-waiting-stop", "audio-recording-stop"] {
            store.captureActive = true; store.captureBusy = false; store.captureRecordingBusy = false
            store.captureAudioDeviceID = ""; store.project.settings.captureRecording.audioChannels = .source
            store.captureRecordingStatus = .init()
            var expectedEnabled = true
            switch scenario {
            case "chosen-audio-ready": store.captureAudioDeviceID = "offline-audio"
            case "explicit-video-only": store.captureAudioDeviceID = "offline-audio"; store.project.settings.captureRecording.audioChannels = .none
            case "capture-stopped": store.captureActive = false; expectedEnabled = false
            case "capture-busy": store.captureBusy = true; expectedEnabled = false
            case "recording-busy": store.captureRecordingBusy = true; expectedEnabled = false
            case "finishing": store.captureRecordingStatus.phase = .finishing; expectedEnabled = false
            case "video-only-stop": store.captureRecordingStatus.phase = .recording; store.captureRecordingStatus.recordsAudio = false
            case "audio-waiting-stop": store.captureAudioDeviceID = "offline-audio"; store.captureRecordingStatus.phase = .waitingForSamples
            case "audio-recording-stop": store.captureAudioDeviceID = "offline-audio"; store.captureRecordingStatus.phase = .recording
            default: break
            }
            let label = "capture-\(language)-\(scenario)"
            let host = NSHostingView(rootView: CaptureRecordingControls().buttonStyle(CaptureRecordingProbeStyle()).padding(10).environmentObject(store).environment(\.locale, Locale(identifier: language)).preferredColorScheme(.dark))
            host.sizingOptions = []; host.frame = .init(x: 0, y: 0, width: 330, height: 180)
            let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            for _ in 0..<4 { host.layoutSubtreeIfNeeded(); window.displayIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
            let controls = descendants(host).compactMap { $0 as? NSControl }
            check(label + " remains never-visible", !window.isVisible)
            check(label + " exposes exactly one inert enabled-environment probe", controls.count == 1)
            check(label + " production recording button enablement is correct", controls.count == 1 && controls[0].isEnabled == expectedEnabled)
            check(label + " does not launch recording from layout", store.captureRecordingStatus.url == nil && !store.captureRecordingNeedsFinish)
            window.contentView = nil; window.close()

            // Capture the unmodified production button style for visual checks.
            if ["video-only-ready", "audio-waiting-stop", "audio-recording-stop"].contains(scenario) {
                let actualHost = NSHostingView(rootView: CaptureRecordingControls().padding(10).background(Theme.panel).environmentObject(store).environment(\.locale, Locale(identifier: language)).preferredColorScheme(.dark))
                actualHost.sizingOptions = []; actualHost.frame = .init(x: 0, y: 0, width: 330, height: 180)
                let actualWindow = NSWindow(contentRect: actualHost.frame, styleMask: .borderless, backing: .buffered, defer: false)
                actualWindow.isReleasedWhenClosed = false; actualWindow.contentView = actualHost
                for _ in 0..<4 { actualHost.layoutSubtreeIfNeeded(); actualWindow.displayIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
                let image = actualHost.bitmapImageRepForCachingDisplay(in: actualHost.bounds)
                if let image { actualHost.cacheDisplay(in: actualHost.bounds, to: image); if let png = image.representation(using: .png, properties: [:]) { try? png.write(to: folder.appendingPathComponent(label + ".png")) } }
                check(label + " unmodified production controls render without activating a window", image != nil && !actualWindow.isVisible)
                actualWindow.contentView = nil; actualWindow.close()
            }
        }
    }
}
