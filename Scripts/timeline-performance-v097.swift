import Foundation
import AppKit
import SwiftUI

@MainActor private enum TimelinePerformanceProbe { static var trackRoots = 0 }
@MainActor private final class TimelinePerformanceWindow: NSWindow {
    override var isVisible: Bool { true }
    override var occlusionState: NSWindow.OcclusionState { [.visible] }
    var actuallyVisible: Bool { super.isVisible }
}
private final class TimelineHTTPTrace: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [Double] = []
    private var errors = 0
    private var ages: [Double] = []
    private var lastPublished: Double?
    private var publicationGap = 0.0
    private var finished = false
    var shouldFinish: Bool { lock.lock(); defer { lock.unlock() }; return finished && samples.count >= 240 }
    func finish() { lock.lock(); finished = true; lock.unlock() }
    func append(_ elapsed: Double, valid: Bool, publishedAt: Double?) {
        lock.lock(); defer { lock.unlock() }
        samples.append(elapsed); if !valid { errors += 1 }
        if let publishedAt {
            ages.append(max(0, Date().timeIntervalSince1970 - publishedAt))
            if let lastPublished, publishedAt > lastPublished { publicationGap = max(publicationGap, publishedAt - lastPublished) }
            lastPublished = max(lastPublished ?? 0, publishedAt)
        }
    }
    var value: (count: Int, maximum: Double, p95: Double, errors: Int, ageMaximum: Double, ageP95: Double, publicationGap: Double) {
        lock.lock(); defer { lock.unlock() }
        let sorted = samples.sorted()
        let ageSorted = ages.sorted()
        return (sorted.count, sorted.last ?? 0, sorted.isEmpty ? 0 : sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.95))], errors,
            ageSorted.last ?? 0, ageSorted.isEmpty ? 0 : ageSorted[min(ageSorted.count - 1, Int(Double(ageSorted.count) * 0.95))], publicationGap)
    }
}
private final class TimelineRemoteBridge: @unchecked Sendable {
    static let shared = TimelineRemoteBridge()
    private let lock = NSLock()
    private var callback: ((Data) -> Void)?
    func install(_ value: ((Data) -> Void)?) { lock.lock(); callback = value; lock.unlock() }
    func deliver(_ data: Data) { lock.lock(); let value = callback; lock.unlock(); value?(data) }
}

/// Actual production SwiftUI/AppKit timeline; its window is never ordered.
/// HTTP runs on a disposable localhost port, with no user service or hardware.
@main @MainActor enum TimelinePerformanceV097 {
    static func main() {
        setbuf(stdout, nil)
        guard let namespace = Bundle.main.bundleIdentifier, namespace.hasPrefix("pl.kosa.KosaEdit.tests.UserInterface.") else { exit(2) }
        defer { UserDefaults.standard.removePersistentDomain(forName: namespace) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        var checks = 0, failures = 0
        let baseline = ProcessInfo.processInfo.environment["KOSA_TIMELINE_BASELINE_DIRECTORY"] != nil
        func check(_ name: String, _ value: Bool) { checks += 1; if !value { failures += 1 }; print((value ? "PASS " : "FAIL ") + name) }
        runTimelineActivityV097Regression(check: check)
        let sources = (1...40).map { CameraSource(id: $0, inputID: UInt64($0), name: "Concert camera \($0)") }
        let scenes = (0..<20).map { song -> ShowScene in
            let start = Int64(song * 30_000)
            let shots = (0..<1000).map { index in Shot(sourceID: index % 40 + 1, startFrame: start + Int64(index * 25), durationFrames: 25,
                route: .init(kind: [.program, .preview, .aux][index % 3]), title: "Cue \(index)") }
            return .init(name: "Concert song \(song)", startFrame: start, durationFrames: 25_000, shots: shots)
        }
        let store = AppStore(initialProject: .init(sources: sources, scenes: scenes))
        store.sceneID = scenes[0].id; store.language = "en"; store.loadTranslations()
        let host = NSHostingView(rootView: CameraTimelineView(scope: .constant(true), zoom: .constant(15), allowsKeyboardNavigation: true).environmentObject(store))
        let window = TimelinePerformanceWindow(contentRect: .init(x: 0, y: 0, width: 1100, height: 620), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.appearance = .init(named: .darkAqua)
        func settle(_ seconds: Double = 0.02) {
            host.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(seconds)); host.layoutSubtreeIfNeeded()
        }
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        settle(0.2)
        check("dense benchmark uses 20,000 shots and 40 cameras", scenes.reduce(0, { $0 + $1.shots.count }) == 20_000 && store.project.sources.count == 40)
        check("native performance fixture stays unordered and never activates the user app", !window.actuallyVisible)
        let blocks = descendants(host).compactMap { $0 as? TimelineShotTrimHandleView }
        check("production timeline creates real bounded mouse editing surfaces", !blocks.isEmpty && blocks.count <= TimelineInteractiveShotPlan.maximumBlocks * 3)
        let server = TimelineHTTPProbeServer(), trace = TimelineHTTPTrace()
        let ready = DispatchSemaphore(value: 0), completed = DispatchSemaphore(value: 0)
        server.onReady = { ready.signal() }
        let privatePort = UInt16(55_000 + getpid() % 9_000)
        do { try server.start(port: privatePort, token: "kosa-disposable-timeline-qa") }
        catch { print("FAIL private HTTP start: \(error)"); exit(1) }
        defer { server.stop() }
        check("private localhost HTTP server becomes ready", ready.wait(timeout: .now() + 3) == .success)
        server.updateState(Data("{\"frame\":0,\"automation\":\"Armed\",\"publishedAt\":\(Date().timeIntervalSince1970)}".utf8))
        TimelineRemoteBridge.shared.install { [weak server] data in server?.updateState(data) }
        store.remotePort = privatePort; store.oscPort = privatePort + 1; store.remoteToken = "kosa-disposable-timeline-qa"; store.toggleRemote()
        let publisher = Timer(timeInterval: 0.2, repeats: true) { _ in MainActor.assumeIsolated { store.publishRemote() } }
        RunLoop.main.add(publisher, forMode: .common)
        defer { publisher.invalidate(); store.toggleRemote(); TimelineRemoteBridge.shared.install(nil) }
        DispatchQueue.global(qos: .userInitiated).async {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 2; configuration.timeoutIntervalForResource = 2
            let session = URLSession(configuration: configuration)
            defer { session.invalidateAndCancel(); completed.signal() }
            for _ in 0..<2000 {
                if trace.shouldFinish { break }
                let response = DispatchSemaphore(value: 0), start = ProcessInfo.processInfo.systemUptime
                let url = URL(string: "http://127.0.0.1:\(privatePort)/api/state?token=kosa-disposable-timeline-qa")!
                session.dataTask(with: url) { data, result, error in
                    let object = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
                    let publishedAt = object?["publishedAt"] as? Double
                    trace.append(ProcessInfo.processInfo.systemUptime - start, valid: error == nil && (result as? HTTPURLResponse)?.statusCode == 200 && object?["frame"] != nil && publishedAt != nil, publishedAt: publishedAt)
                    response.signal()
                }.resume()
                if response.wait(timeout: .now() + 3) != .success { trace.append(3, valid: false, publishedAt: nil) }
                Thread.sleep(forTimeInterval: 0.005)
            }
        }
        let beforeCuts = TimelinePerformanceProbe.trackRoots, cutStarted = ProcessInfo.processInfo.systemUptime
        for index in 0..<80 {
            store.activeShotIDs = [scenes[0].shots[index].id]
            store.snapshot = .init(model: "Inert concert ATEM", inputs: [], program: [UInt64(index % 40 + 1)], preview: [UInt64((index + 1) % 40 + 1)], aux: [UInt64((index + 2) % 40 + 1)])
            settle(0.003)
        }
        let cutElapsed = ProcessInfo.processInfo.systemUptime - cutStarted
        let cutBuilds = TimelinePerformanceProbe.trackRoots - beforeCuts
        check("eighty cuts update activity without rebuilding the hosted timeline", baseline || cutBuilds == 0)
        let beforeResize = TimelinePerformanceProbe.trackRoots, resizeStarted = ProcessInfo.processInfo.systemUptime
        for index in 0..<160 {
            let width = 500.0 + Double((index * 13) % 700)
            window.setContentSize(.init(width: width, height: 520 + Double(index % 80)))
            settle(0.002)
        }
        let resizeElapsed = ProcessInfo.processInfo.systemUptime - resizeStarted
        let resizeBuilds = TimelinePerformanceProbe.trackRoots - beforeResize
        trace.finish()
        let end = Date().addingTimeInterval(8)
        while completed.wait(timeout: .now()) != .success && Date() < end { settle(0.01) }
        let http = trace.value
        check("HTTP serves at least 240 state requests throughout cuts and resizing", http.count >= 240 && http.errors == 0)
        check("HTTP requests remain below their two-second timeout under resize", http.maximum < 2)
        check("real AppStore snapshots remain fresh during timeline resize", http.ageMaximum < 2 && http.publicationGap > 0 && http.publicationGap < 2)
        check("resizing does not grow the native shot-control budget", descendants(host).compactMap { $0 as? TimelineShotTrimHandleView }.count <= TimelineInteractiveShotPlan.maximumBlocks * 3)
        check("resizing keeps the benchmark window unordered", !window.actuallyVisible)
        print(String(format: "TIMELINE BENCHMARK mode=%@ shots=20000 cuts=80 cutRoots=%d cutWallMs=%.3f resizeSteps=160 resizeRoots=%d resizeWallMs=%.3f httpCount=%d httpP95Ms=%.3f httpMaxMs=%.3f httpErrors=%d stateAgeP95Ms=%.3f stateAgeMaxMs=%.3f publicationGapMaxMs=%.3f",
            baseline ? "baseline" : "final", cutBuilds, cutElapsed * 1000, resizeBuilds, resizeElapsed * 1000, http.count, http.p95 * 1000, http.maximum * 1000, http.errors,
            http.ageP95 * 1000, http.ageMaximum * 1000, http.publicationGap * 1000))
        window.close()
        print("Timeline performance regressions: \(checks - failures) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }
}
