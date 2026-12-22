import AppKit
import Foundation
import Darwin

@main @MainActor enum TimelineMouseRoutingRegressionMain {
    static func main() {
        setbuf(stdout, nil)
        let namespace = Bundle.main.bundleIdentifier!
        guard namespace.hasPrefix("pl.kosa.KosaEdit.tests.UserInterface.") else { exit(2) }
        TimelineDispatchReceiptApplication.shared.setActivationPolicy(.regular)
        // A RunLoop timer allows nested UI settling to service main-queue work,
        // including the production deferred focus claim after mouse-down.
        // Running the complete suite inside one DispatchQueue.main block would
        // prevent those callbacks from executing until every test had ended.
        let timer = Timer(timeInterval: 0.1, repeats: false) { _ in
          MainActor.assumeIsolated {
            var checks = 0, failures = 0
            func check(_ title: String, _ result: Bool) {
                checks += 1; if !result { failures += 1 }
                print((result ? "PASS " : "FAIL ") + title)
            }
            let store = AppStore()
            let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["KOSA_INTERFACE_OUTPUT_DIRECTORY"] ?? "docs/qa/2026-10-14-v0.9.0/timeline/interface-images", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if ProcessInfo.processInfo.environment["KOSA_TIMELINE_QUICK_ONLY"] != "1" { runTimelineMouseRoutingRegression(store: store, check: check, folder: folder) }
            if ProcessInfo.processInfo.environment["KOSA_TIMELINE_MOUSE_LIVE"] != "1" {
                if ProcessInfo.processInfo.environment["KOSA_TIMELINE_QUICK_ONLY"] != "1" {
                    runTimelineDensityInterfaceRegression(store: store, check: check)
                }
                runTimelineQuickEditInterfaceRegression(store: store, check: check, folder: folder)
                if ProcessInfo.processInfo.environment["KOSA_TIMELINE_QUICK_ONLY"] != "1" {
                    // This unordered fixture deliberately reports itself as
                    // key; run it after actual AppKit key-window interactions.
                    runTimelineEditCommandInterfaceRegression(store: store, check: check)
                }
            }
            print("Timeline mouse routing regressions: \(checks) checked, \(failures) failed")
            UserDefaults.standard.removePersistentDomain(forName: namespace)
            exit(failures > 0 ? 1 : 0)
          }
        }
        RunLoop.main.add(timer, forMode: .common)
        NSApplication.shared.run()
    }
}
