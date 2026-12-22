import AppKit
import SwiftUI

@main struct HyperDeckInterfaceRegression {
    @MainActor static func main() async throws {
        _ = NSApplication.shared
        var checks = 0
        func check(_ value: Bool, _ name: String) {
            checks += 1
            if !value { print("FAIL \(name)"); exit(1) }
        }
        func wait(_ predicate: @escaping () -> Bool) async -> Bool {
            let deadline = ProcessInfo.processInfo.systemUptime + 3
            while ProcessInfo.processInfo.systemUptime < deadline {
                if predicate() { return true }; try? await Task.sleep(nanoseconds: 10_000_000)
            }
            return predicate()
        }
        let controller = HyperDeckStore()
        var configurationWrites = 0
        controller.onConfigurationChanged = { configurationWrites += 1 }
        check(controller.state.phase == .disconnected, "new controller disconnected")
        let session = UUID()
        let config = HyperDeckConfiguration(host: "127.0.0.1", port: 9993)
        controller.reset(configuration: config, documentSessionID: session)
        check(configurationWrites == 0, "restoring project is not an edit")
        check(controller.documentSessionID == session, "restored document epoch")
        check(controller.configuration == config, "restored settings exact")
        check(!controller.state.chaseEnabled, "restoring never enables follow")
        check(!controller.isRecording, "restoring never records")
        var offlineOptions = config
        offlineOptions.pollInterval = 1.25; offlineOptions.playbackSpeed = 400; offlineOptions.loop = true
        controller.setConfiguration(offlineOptions)
        check(controller.configuration.pollInterval == 1.25 && controller.configuration.playbackSpeed == 400 && controller.configuration.loop && configurationWrites == 1,
              "offline poll and playback preferences can be configured before connecting")
        check(!controller.connected && !controller.connecting && !controller.isRecording && !controller.state.chaseEnabled,
              "offline preference edits never send transport or connect")
        controller.reset(configuration: config, documentSessionID: session); configurationWrites = 0
        for width in [480.0, 680.0, 960.0] {
            let host = NSHostingView(rootView: HyperDeckSettingsView(controller: controller, translate: { $0 }).padding(16).frame(width: width).environment(\.colorScheme, .dark))
            let window = NSWindow(contentRect: .init(x: 0, y: 0, width: width, height: 900), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            host.layoutSubtreeIfNeeded()
            check(host.fittingSize.width <= width + 1, "disconnected preference width \(width)")
            check(host.fittingSize.height > 500 && host.fittingSize.height < 2000, "offline transport and follow preferences remain present at \(width)")
            check(!window.isVisible, "native fixture remains invisible \(width)")
            window.close()
        }
        let deck = try LoopbackHyperDeck(); defer { deck.stop() }
        var projectConfig = config; projectConfig.port = deck.port; controller.setConfiguration(projectConfig)
        check(configurationWrites == 1, "configuration change has one persistence callback")
        controller.connect()
        check(await wait { controller.connected && controller.state.snapshot.clips.count == 2 }, "native controller connects to private fake deck")
        check(!controller.canControl, "remote disabled is reflected")
        controller.execute(.remoteOverride(true))
        check(await wait { controller.canControl }, "explicit remote override confirms")
        controller.selectedClipID = 2
        controller.selectClip()
        check(await wait { deck.seen().contains("goto: clip id: 2") }, "cue selected clip routes by immutable ID")
        for width in [480.0, 680.0, 960.0] {
            let host = NSHostingView(rootView: HyperDeckSettingsView(controller: controller, translate: { $0 }).padding(16).frame(width: width).environment(\.colorScheme, .dark))
            let window = NSWindow(contentRect: .init(x: 0, y: 0, width: width, height: 1400), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            host.layoutSubtreeIfNeeded()
            check(host.fittingSize.width <= width + 1, "connected preference width \(width)")
            check(host.fittingSize.height > 500 && host.fittingSize.height < 2000, "connected preference scroll content \(width)")
            check(!window.isVisible, "connected fixture remains invisible \(width)")
            window.close()
        }
        let stale = controller.documentSessionID
        controller.setChaseEnabled(true)
        check(await wait { controller.state.chaseEnabled }, "explicit native follow enable confirms")
        controller.reset(configuration: .init(host: "different.invalid"), documentSessionID: UUID())
        check(controller.state.phase == .disconnected && controller.state.snapshot.clips.isEmpty, "project replacement clears status and clips")
        check(!controller.state.chaseEnabled && controller.selectedClipID == nil, "project replacement clears runtime follow and selected clip")
        controller.updateTimeline(.init(frame: 42, rate: .fps25, running: true, speed: 1, sampledAt: ProcessInfo.processInfo.systemUptime, documentSessionID: stale))
        try? await Task.sleep(nanoseconds: 100_000_000)
        check(!controller.connected && controller.configuration.host == "different.invalid", "stale callbacks and clock cannot restore prior connection")
        check(!deck.seen().contains(where: { $0.hasPrefix("record") }), "configuration and follow never record")
        print("HyperDeck interface/controller: \(checks) checks passed, 0 failures")
    }
}
