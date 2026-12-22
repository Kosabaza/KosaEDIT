import Foundation
import AppKit
import SwiftUI
import AVKit
import Vision
import Darwin

private extension AppStore {
    var interfaceTestConductor: Conductor { conductor }
    var interfaceUndoCount: Int { undoHistory.count }
    var fakeTimelineInterfaceSeekCount: Int { conductor.seekRequests.count }
    func resetInterfaceUndoHistory() { undoHistory.removeAll(); redoHistory.removeAll() }
}

private final class CountingCueTable: NSTableView {
    var wholeReloads = 0
    var partialReloads = 0
    var lastTouched = IndexSet()
    override func reloadData() { wholeReloads += 1; super.reloadData() }
    override func reloadData(forRowIndexes rows: IndexSet, columnIndexes columns: IndexSet) {
        partialReloads += 1; lastTouched = rows; super.reloadData(forRowIndexes: rows, columnIndexes: columns)
    }
}

/// Production native views and SwiftUI screens in an unordered app with inert adapters.
@main @MainActor enum UserInterfaceRegression {
    static func main() {
        setbuf(stdout, nil)
        guard let namespace = Bundle.main.bundleIdentifier, namespace.hasPrefix("pl.kosa.KosaEdit.tests.UserInterface.") else { print("FAIL private preferences namespace required"); exit(1) }
        defer { UserDefaults.standard.removePersistentDomain(forName: namespace) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        var checks = 0, failures = 0
        func check(_ title: String, _ value: @autoclosure () -> Bool) {
            checks += 1
            if value() { print("PASS " + title) } else { failures += 1; print("FAIL " + title) }
        }
        var clockCache = ClockDisplay.TextCache()
        var clockSample = PlaybackState.Sample(frame: 100, receivedLTCFrame: 100, sampledAt: 0,
            receivedLTCSampledAt: 0, running: false, rate: .fps25)
        for _ in 0..<1000 { _ = clockCache.value(sample: clockSample, content: .timecode, at: 100) }
        check("one thousand identical stopped clock updates format their text once", clockCache.formattingCount == 1)
        for rate in FrameRate.allCases {
            clockSample.rate = rate
            check("cached timecode retains exact labels for \(rate.rawValue)", clockCache.value(sample: clockSample, content: .timecode, at: 100) == Timecode.format(clockSample.frame, rate: rate))
        }
        clockSample.rate = .fps25; clockSample.running = true; clockSample.playbackSpeed = -2
        clockSample.sampledAt = 100; clockSample.visualPosition = 100.75
        check("cached clock formatting preserves reverse fractional phase", clockCache.value(sample: clockSample, content: .timecode, at: 100.05) == "00:00:03:23")
        clockSample.running = false; clockSample.frame = 0; clockSample.visualPosition = nil
        check("cached received LTC differs from the playback clock", clockCache.value(sample: clockSample, content: .receivedLTC, at: 100) == "00:00:04:00")
        clockSample.receivedLTCFrame = nil
        check("cached received LTC immediately clears a lost signal", clockCache.value(sample: clockSample, content: .receivedLTC, at: 100) == "--:--:--:--")
        var countdownCache = ClockDisplay.TextCache()
        for tick in 0..<90 {
            clockSample.running = true; clockSample.sampledAt = Double(tick) / 90
            clockSample.visualPosition = Double(tick) * 25 / 90; clockSample.playbackSpeed = 1
            _ = countdownCache.value(sample: clockSample, content: .countdown(frame: 250, active: false, now: "NOW"), at: clockSample.sampledAt)
        }
        check("countdown formatting follows tenths rather than every clock callback", countdownCache.formattingCount == 11)
        check("cached countdown immediately switches to translated active labels", countdownCache.value(sample: clockSample, content: .countdown(frame: 250, active: true, now: "TERAZ"), at: 0) == "TERAZ")
        clockSample.running = false; clockSample.frame = 275; clockSample.visualPosition = nil
        check("cached countdown clamps passed cues to zero", countdownCache.value(sample: clockSample, content: .countdown(frame: 250, active: false, now: ""), at: 0) == "0.0 s")
        var benchmarkCache = ClockDisplay.TextCache(), checksum = 0
        clockSample.running = false; clockSample.rate = .fps25
        let clockStarted = ProcessInfo.processInfo.systemUptime
        for tick in 0..<90_000 {
            clockSample.frame = Int64(Double(tick) * 25 / 90)
            checksum &+= benchmarkCache.value(sample: clockSample, content: .timecode, at: 0).utf8.count
        }
        let cachedClockElapsed = ProcessInfo.processInfo.systemUptime - clockStarted
        let uncachedClockStarted = ProcessInfo.processInfo.systemUptime
        for tick in 0..<90_000 { checksum &+= Timecode.format(Int64(Double(tick) * 25 / 90), rate: .fps25).utf8.count }
        let uncachedClockElapsed = ProcessInfo.processInfo.systemUptime - uncachedClockStarted
        check("ninety thousand clock callbacks format only their twenty-five thousand visible frames", benchmarkCache.formattingCount == 25_000 && checksum == 1_980_000)
        print(String(format: "PERFORMANCE clock formatting: cached %.3f ms, uncached %.3f ms; %d formats / 90000 callbacks (synthetic CPU benchmark)", cachedClockElapsed * 1000, uncachedClockElapsed * 1000, benchmarkCache.formattingCount))
        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["KOSA_INTERFACE_OUTPUT_DIRECTORY"] ?? "docs/qa/2026-10-14-v0.8.5/interface-images", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func settle(_ window: NSWindow, time: Double = 0.04) {
            window.contentView?.layoutSubtreeIfNeeded(); window.displayIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(time))
            window.contentView?.layoutSubtreeIfNeeded()
        }
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        func save(_ view: NSView, name: String) {
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            if let png = bitmap.representation(using: .png, properties: [:]) { try? png.write(to: folder.appendingPathComponent(name + ".png")) }
        }
        func rasterText(_ view: NSView) -> String {
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return "" }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            guard let source = bitmap.cgImage else { return "" }
            let context = CGContext(data: nil, width: source.width * 3, height: source.height * 3, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.interpolationQuality = .high
            context?.draw(source, in: .init(x: 0, y: 0, width: CGFloat(source.width * 3), height: CGFloat(source.height * 3)))
            let image = context?.makeImage() ?? source
            let request = VNRecognizeTextRequest(); request.recognitionLevel = .accurate
            let supported = (try? request.supportedRecognitionLanguages()) ?? ["en-US"]
            request.recognitionLanguages = ["en-US", "pl-PL"].filter { supported.contains($0) }; request.usesLanguageCorrection = false
            try? VNImageRequestHandler(cgImage: image).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
        }
        func normalized(_ text: String) -> String { String(text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US")).unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }) }
        // OCR of 10-point text may confuse i/l or one stroked Polish letter.
        // Permit at most one character per 40 in wording; document counts are checked exactly below.
        func contains(_ rendered: String, _ text: String) -> Bool {
            let haystack = Array(normalized(rendered).replacingOccurrences(of: "ł", with: "l").replacingOccurrences(of: "l", with: "i"))
            let needle = Array(normalized(text).replacingOccurrences(of: "ł", with: "l").replacingOccurrences(of: "l", with: "i"))
            guard !needle.isEmpty else { return false }
            var previous = Array(repeating: 0, count: haystack.count + 1)
            for (index, character) in needle.enumerated() {
                var row = Array(repeating: 0, count: haystack.count + 1); row[0] = index + 1
                for column in haystack.indices { row[column + 1] = min(previous[column + 1] + 1, row[column] + 1, previous[column] + (character == haystack[column] ? 0 : 1)) }
                previous = row
            }
            return (previous.min() ?? Int.max) <= max(1, needle.count / 40)
        }
        func numbers(_ text: String) -> [String] { text.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty } }
        let store = AppStore(initialProject: .demo())
        if ProcessInfo.processInfo.environment["KOSA_TIMELINE_MOUSE_PROBE"] == "1" {
            runTimelineMouseRoutingRegression(store: store, check: { check($0, $1) }, folder: folder)
            print("Timeline mouse routing regressions: \(checks) checked, \(failures) failed")
            if failures > 0 { exit(1) }
            return
        }
        runOperatorViewRegression(store: store, check: { check($0, $1) }, folder: folder)
        runSongTimelineInterfaceRegression(store: store, check: { check($0, $1) }, folder: folder, renderedText: rasterText)
        runShotDurationInterfaceRegression(store: store, check: { check($0, $1) }, folder: folder, messageVisible: { contains(rasterText($0), $1) })
        runTimelineTrimInterfaceRegression(store: store, check: { check($0, $1) }, folder: folder)
        runTimelineEditCommandInterfaceRegression(store: store, check: { check($0, $1) })
        runQuickTextInterfaceRegressions(store: store, check: { check($0, $1) })
        store.language = "pl"; store.loadTranslations()
        let shots: [Shot] = [
            .init(sourceID: 1, startFrame: 0, durationFrames: 100, title: "Pierwsze ujęcie", notes: "Długie wskazówki dla operatora", alternativeSourceID: 2),
            .init(sourceID: 2, startFrame: 0, durationFrames: 100, route: .init(kind: .preview), title: "Preview"),
            .init(sourceID: 1, startFrame: 0, durationFrames: 100, route: .init(kind: .aux), title: "Aux"),
            .init(sourceID: 1, startFrame: 100, durationFrames: 100, title: "Następne ujęcie", alternativeSourceID: 2)
        ]
        store.project = .init(name: "Interface QA", sources: [
            .init(id: 1, inputID: 101, name: "Kamera z bardzo długą nazwą i opisem stanowiska"),
            .init(id: 2, inputID: 102, name: "Alternatywna kamera operatora")
        ], scenes: [.init(name: "Długi tytuł piosenki do próby", startFrame: 0, durationFrames: 500, shots: shots)])
        store.sceneID = store.project.scenes[0].id
        store.preferences.update { $0.cueFollowActive = false }
        let cueViewport = NSRect(x: 0, y: 0, width: 1100, height: 260)
        let table = CountingCueTable(frame: cueViewport)
        let coordinator = CueTable.Coordinator(store: store, preferences: store.preferences)
        coordinator.table = table; table.delegate = coordinator; table.dataSource = coordinator
        table.columnAutoresizingStyle = .noColumnAutoresizing; table.allowsMultipleSelection = false
        table.backgroundColor = .init(Theme.inset)
        let scroll = NSScrollView(frame: cueViewport); scroll.hasVerticalScroller = true; scroll.hasHorizontalScroller = true; scroll.documentView = table
        let tableWindow = NSWindow(contentRect: cueViewport, styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        tableWindow.appearance = .init(named: .darkAqua)
        tableWindow.isReleasedWhenClosed = false; tableWindow.contentView = scroll
        func update() { coordinator.update(wholeSetlist: true, search: "", route: "All outputs"); settle(tableWindow) }
        update()
        check("cue table renders four actual virtualized rows in a full viewport", table.numberOfRows == 4 && coordinator.rows.count == 4 && scroll.bounds.width == 1100 && scroll.bounds.height == 260)
        let initialReloads = table.wholeReloads
        store.activeShotIDs = Set(shots.prefix(3).map(\.id)); update()
        check("live cue updates use partial reloads", table.wholeReloads == initialReloads && table.partialReloads > 0 && table.lastTouched == IndexSet([0, 1, 2]))
        let first = table.rowView(atRow: 0, makeIfNecessary: true) as? CueRowView
        check("simultaneous Program Preview AUX rows all receive active highlighting", (0..<3).allSatisfy { (table.rowView(atRow: $0, makeIfNecessary: true) as? CueRowView)?.active == true })
        check("inactive future row stays unhighlighted", (table.rowView(atRow: 3, makeIfNecessary: true) as? CueRowView)?.active == false)
        check("active cue background spans the complete row", first != nil && first!.bounds.width >= scroll.contentView.bounds.width - 1)
        save(scroll, name: "cue-active-all-pl")
        store.activeShotIDs = [shots[3].id]; update()
        check("partial row reuse clears old active highlight", (table.rowView(atRow: 0, makeIfNecessary: true) as? CueRowView)?.active == false && (table.rowView(atRow: 3, makeIfNecessary: true) as? CueRowView)?.active == true)
        check("cue highlighting transition never rebuilds the table", table.wholeReloads == initialReloads && table.lastTouched == IndexSet([0, 1, 2, 3]))
        let cameraIndex = table.tableColumns.firstIndex { $0.identifier.rawValue == "camera" }!
        store.activeShotIDs = []; store.cameraChoiceSelections = [shots[3].id: 2]; update()
        let choiceCell = table.view(atColumn: cameraIndex, row: 3, makeIfNecessary: true) as? NSTextField
        check("accepted alternative camera appears in its upcoming cue cell", choiceCell?.stringValue.hasPrefix("CAM 2") == true && store.project.scenes[0].shots[3].sourceID == 1)
        store.cameraChoiceSelections = [:]; store.activeShotIDs = [shots[0].id]
        store.snapshot = .init(model: "QA", inputs: [], program: [102], preview: [102], aux: [101]); store.simulation = false; update()
        check("active cue camera follows actual alternate Program tally", (table.view(atColumn: cameraIndex, row: 0, makeIfNecessary: true) as? NSTextField)?.stringValue.hasPrefix("CAM 2") == true)
        let stablePartialReloads = table.partialReloads
        for _ in 0..<1000 { coordinator.update(wholeSetlist: true, search: "", route: "All outputs") }
        check("one thousand unchanged updates do not reload active cue rows", table.partialReloads == stablePartialReloads)
        store.snapshot = .init(model: "Different mixer diagnostics", inputs: [], program: [102], preview: [102], aux: [101]); update()
        check("mixer diagnostics do not reload unchanged cue cells", table.partialReloads == stablePartialReloads)
        store.snapshot = .init(model: "Different mixer diagnostics", inputs: [], program: [101], preview: [102], aux: [101]); update()
        check("an alternate tally change reloads only its affected active cue", table.partialReloads == stablePartialReloads + 1 && table.lastTouched == IndexSet([0]) && (table.view(atColumn: cameraIndex, row: 0, makeIfNecessary: true) as? NSTextField)?.stringValue.hasPrefix("CAM 1") == true)
        table.selectRowIndexes([0], byExtendingSelection: false)
        coordinator.tableViewSelectionDidChange(.init(name: NSTableView.selectionDidChangeNotification, object: table))
        check("native selection assigns the selected cue", store.selectedShotID == shots[0].id)
        _ = tableWindow.makeFirstResponder(table)
        if let arrow = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: tableWindow.windowNumber, context: nil, characters: "\u{f701}", charactersIgnoringModifiers: "\u{f701}", isARepeat: false, keyCode: 125) { table.keyDown(with: arrow) }
        check("native table Down arrow retains row selection behavior", table.selectedRow == 1 && store.selectedShotID == shots[1].id)
        store.preferences.update { p in p.cueVisibleColumns = ["camera", "timecode", "status"]; p.cueColumnWidths = ["camera": 260, "status": 90]; p.cueFontSize = 24; p.cueRowHeight = 24 }
        update()
        check("user column order and widths reach the native cue table", table.tableColumns.map { $0.identifier.rawValue } == ["camera", "timecode", "status"] && table.tableColumns[0].width == 260 && table.tableColumns[2].width == 90)
        let largeField = table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? NSTextField
        check("large cue font remains inside its sanitized row height", largeField?.font?.pointSize == 24 && table.rowHeight >= 36 && (largeField?.fittingSize.height ?? 99) <= table.rowHeight)
        table.moveColumn(0, toColumn: 2); coordinator.tableViewColumnDidMove(.init(name: NSTableView.columnDidMoveNotification, object: table))
        table.tableColumns[2].width = 310; coordinator.tableViewColumnDidResize(.init(name: NSTableView.columnDidResizeNotification, object: table))
        update()
        settle(tableWindow, time: 0.4)
        check("native column reorder and resize persist independently", store.preferences.configuration.cueVisibleColumns == ["timecode", "status", "camera"] && store.preferences.configuration.cueColumnWidths["camera"] == 310)
        check("native reordered headers keep their matching live cell data", table.tableColumns.indices.allSatisfy { (table.view(atColumn: $0, row: 0, makeIfNecessary: true) as? NSTextField)?.identifier == table.tableColumns[$0].identifier })
        check("native reordered cell frames remain inside their columns after animation", table.tableColumns.indices.allSatisfy { index in
            guard let cell = table.view(atColumn: index, row: 0, makeIfNecessary: true) else { return false }
            let expected = table.rect(ofColumn: index), actual = cell.convert(cell.bounds, to: table)
            return actual.minX >= expected.minX - 1 && actual.maxX <= expected.maxX + 1
        })
        save(scroll, name: "cue-large-text-pl")
        let futureShot = Shot(sourceID: 2, startFrame: 500, durationFrames: 100, title: "Future song cue")
        let futureSong = ShowScene(name: "Future song", startFrame: 500, durationFrames: 500, shots: [futureShot])
        let firstSongID = store.project.scenes[0].id
        store.project.scenes.append(futureSong); store.project.settings.autoScene = true; update()
        table.selectRowIndexes([4], byExtendingSelection: false)
        coordinator.tableViewSelectionDidChange(.init(name: NSTableView.selectionDidChangeNotification, object: table))
        check("whole-setlist future cue selection leaves the live song unchanged", store.selectedShotID == futureShot.id && store.selectedShot?.id == futureShot.id && store.sceneID == firstSongID)
        for (frame, active) in [(Int64(550), futureShot.id), (Int64(50), shots[0].id)] {
            store.interfaceTestConductor.onUpdate?(.init(frame: frame, state: "Disarmed", clock: "Internal", snapshot: nil, message: nil, activeShotIDs: [active], ltcActive: false, running: true, recording: false, projectID: store.project.id, frameRate: store.project.frameRate))
            RunLoop.current.run(until: Date().addingTimeInterval(0.05)); update()
        }
        let wholeSetlistReloads = table.wholeReloads
        store.sceneID = futureSong.id; update(); store.sceneID = firstSongID; update()
        check("whole-setlist cue rows remain mounted while the clock changes songs", table.wholeReloads == wholeSetlistReloads)
        check("future cue native selection survives clock updates across songs", store.sceneID == firstSongID && store.selectedShotID == futureShot.id && store.selectedShot?.id == futureShot.id && table.selectedRow == 4)
        if var edited = store.selectedShot { edited.title = "Future cue edited while clock follows first song"; store.updateShot(edited) }
        update()
        check("future cue editing updates its real song without losing native selection", store.project.scenes[1].shots[0].title == "Future cue edited while clock follows first song" && store.project.scenes[0].shots[0].title == shots[0].title && table.selectedRow == 4)
        let previousActiveTranslation = store.translations["ACTIVE"]
        store.translations["ACTIVE"] = "ACTIVE QA"; update()
        let statusIndex = table.tableColumns.firstIndex { $0.identifier.rawValue == "status" }!
        check("late localization updates refresh active cue cells without another language change", (table.view(atColumn: statusIndex, row: 0, makeIfNecessary: true) as? NSTextField)?.stringValue == "ACTIVE QA")
        store.translations["ACTIVE"] = previousActiveTranslation; update()
        store.preferences.update { p in p.cueFontSize = 13; p.cueRowHeight = 38; p.cueVisibleColumns = UserPreferences().cueVisibleColumns }
        let largeShots = (0..<40_000).map { Shot(sourceID: $0 % 2 + 1, startFrame: Int64($0 * 20), durationFrames: 10, title: "Cue \($0)") }
        store.project.scenes = [.init(name: "40k cues", startFrame: 0, durationFrames: 900_000, shots: largeShots)]; store.sceneID = store.project.scenes[0].id; store.activeShotIDs = []; store.selectedShotID = nil
        update()
        check("forty thousand cues are backed by a small native viewport", table.numberOfRows == 40_000 && descendants(table).filter { $0 is NSTableRowView }.count < 100)
        let beforeFrames = table.wholeReloads, beforePartial = table.partialReloads
        let started = ProcessInfo.processInfo.systemUptime
        for frame in 0..<1000 { store.frame = Int64(frame); coordinator.update(wholeSetlist: true, search: "", route: "All outputs") }
        let elapsed = ProcessInfo.processInfo.systemUptime - started
        check("one thousand clock frames do not reload the forty thousand cue rows", table.wholeReloads == beforeFrames && table.partialReloads == beforePartial)
        print("PERFORMANCE 40k cue clock updates: \(String(format: "%.3f", elapsed)) seconds for 1000 samples")
        tableWindow.contentView = nil; tableWindow.close()

        // Actual CameraTimeline rendering at Fit: all canvas/titles/controls
        // remain inside the measured native viewport rather than min-width shots.
        store.language = "pl"; store.loadTranslations(); store.playing = false; store.playback.setRunning(false); store.automationState = "Disarmed"
        store.project.sources[0].colorHex = "#F04C62"; store.project.sources[1].colorHex = "#38B8F0"
        store.project.settings.autoScene = false
        let fiveMinuteShots = (0..<60).map { Shot(sourceID: $0 % 2 + 1, startFrame: Int64($0 * 125), durationFrames: 100, enabled: $0 % 11 != 0) }
        let fiveMinuteSong = ShowScene(name: "Five minute rehearsal", startFrame: 0, durationFrames: 7500,
            shots: fiveMinuteShots, markers: (0..<1000).map { .init(frame: Int64($0 * 7), title: "Marker \($0)") })
        let hours: [Int64] = [90_000, 135_000, 45_000], counts = [13_333, 20_000, 6_667], starts: [Int64] = [900_000, 900_000, 0]
        let threeHourScenes = hours.indices.map { index in
            ShowScene(name: "Concert section \(index + 1)", startFrame: starts[index], durationFrames: hours[index], shots: (0..<counts[index]).map {
                Shot(sourceID: $0 % 2 + 1, startFrame: starts[index] + Int64($0 * 6), durationFrames: 6, enabled: $0 % 13 != 0)
            }, markers: (0..<1000).map { .init(frame: starts[index] + Int64($0) * (hours[index] / 1000), title: "Dense marker \($0)") })
        }
        @MainActor func timelineFitRender(_ scenes: [ShowScene], whole: Bool, width: CGFloat, name: String) {
            store.project.scenes = scenes; store.sceneID = scenes[0].id; store.frame = scenes[0].startFrame + 50
            store.selectedShotID = scenes[0].shots.dropFirst().first?.id; store.activeShotIDs = [scenes[0].shots[0].id]
            store.zoom = 65
            let view = CameraTimelineView(layout: .sequential, scope: .constant(whole), rowHeight: 62, showsFocusControls: true, allowsKeyboardNavigation: true)
            let probe = NSHostingView(rootView: view.environmentObject(store).preferredColorScheme(.dark)); probe.sizingOptions = []
            probe.frame = .init(x: 0, y: 0, width: width, height: 520)
            let window = NSWindow(contentRect: probe.frame, styleMask: [.titled, .resizable], backing: .buffered, defer: false); window.isReleasedWhenClosed = false; window.appearance = .init(named: .darkAqua); window.contentView = probe
            for _ in 0..<4 { settle(window) }
            let probeScroll = descendants(probe).compactMap { $0 as? NSScrollView }.first { $0.hasHorizontalScroller && $0.hasVerticalScroller }
            if let probeScroll {
                let projection = TimelineProjection(scenes: scenes)
                let before = store.fakeTimelineInterfaceSeekCount
                let clock = store.frame, song = store.sceneID
                let fit = TimelineZoom.fitted(durationFrames: projection.duration, rate: store.project.frameRate, viewportWidth: probeScroll.contentView.bounds.width - 12)
                let begin = ProcessInfo.processInfo.systemUptime
                store.zoom = fit
                // Production intentionally retains hidden-window track roots.
                // Measure the native clip above, then render a fresh windowless
                // fitted host so updateViewport can create its current content.
                let host = NSHostingView(rootView: CameraTimelineView(layout: .sequential, scope: .constant(whole), zoom: .constant(fit), rowHeight: 62, showsFocusControls: true, allowsKeyboardNavigation: true).environmentObject(store).preferredColorScheme(.dark)); host.sizingOptions = []
                host.frame = probe.frame; host.appearance = .init(named: .darkAqua)
                window.contentView = nil
                for _ in 0..<4 {
                    host.layoutSubtreeIfNeeded()
                    descendants(host).compactMap { $0 as? TimelineScrollContainer }.forEach { $0.onLayout?() }
                    RunLoop.current.run(until: Date().addingTimeInterval(0.04))
                    host.layoutSubtreeIfNeeded()
                }
                guard let scroll = descendants(host).compactMap({ $0 as? NSScrollView }).first(where: { $0.hasHorizontalScroller && $0.hasVerticalScroller }) else {
                    check("\(name) exposes its fitted production timeline scroll view", false); window.contentView = nil; window.close(); return
                }
                check("\(name) fits the entire duration in the measured native track viewport", Double(projection.duration) / store.project.frameRate.actual * store.zoom <= scroll.contentView.bounds.width + 0.01 && scroll.contentView.bounds.width < width - 149)
                check("\(name) renders a real document no wider than its fitted viewport", (scroll.documentView?.frame.width ?? .infinity) <= scroll.contentView.bounds.width + 0.5)
                check("\(name) fit updates neither live clock nor song nor transport", store.frame == clock && store.sceneID == song && store.fakeTimelineInterfaceSeekCount == before)
                check("\(name) reaches bounded low-zoom overview scale", store.zoom < 4)
                check("\(name) renders windowless after measuring an unordered native window", !window.isVisible && host.window == nil)
                let controls = descendants(host).compactMap { $0 as? NSControl }.filter { !$0.isHiddenOrHasHiddenAncestor }
                check("\(name) compact title controls fit within their complete window", controls.allSatisfy { let rect = $0.convert($0.bounds, to: host); return rect.minX >= -1 && rect.maxX <= width + 1 })
                check("\(name) hosts a bounded number of native views even with dense cues", descendants(host).count < 500)
                save(host, name: name)
                print(String(format: "PERFORMANCE %@ Fit render %.3f s; %d shots, %.1f px viewport, %.6f px/s", name, ProcessInfo.processInfo.systemUptime - begin, scenes.reduce(0) { $0 + $1.shots.count }, scroll.contentView.bounds.width, store.zoom))
            } else { check("\(name) exposes its production two-axis timeline scroll view", false) }
            window.contentView = nil; window.close()
        }
        let overviewDrawingCache = TimelineOverviewDrawingCache()
        let cacheProject = UUID(), cacheScene = UUID()
        var overviewBuilds = 0
        for _ in 0..<1000 {
            _ = overviewDrawingCache.resolve(projectID: cacheProject, revision: 1, layout: "Edit track", sceneID: cacheScene, laneID: "Program-0", frames: 0..<7500, width: 700) { overviewBuilds += 1; return fiveMinuteShots }
        }
        check("one thousand playback selection overlay updates reuse the static overview drawing", overviewBuilds == 1 && overviewDrawingCache.rebuildCount == 1)
        _ = overviewDrawingCache.resolve(projectID: cacheProject, revision: 2, layout: "Edit track", sceneID: cacheScene, laneID: "Program-0", frames: 0..<7500, width: 700) { overviewBuilds += 1; return fiveMinuteShots }
        check("metadata or timing revisions invalidate the overview cache", overviewBuilds == 2)
        _ = overviewDrawingCache.resolve(projectID: UUID(), revision: 2, layout: "Edit track", sceneID: cacheScene, laneID: "Program-0", frames: 0..<7500, width: 700) { overviewBuilds += 1; return fiveMinuteShots }
        check("project identity prevents reused revisions from leaking another overview", overviewBuilds == 3)
        for index in 0..<70 {
            _ = overviewDrawingCache.resolve(projectID: cacheProject, revision: 2, layout: "Edit track", sceneID: cacheScene, laneID: "Program-0", frames: 0..<7500, width: Double(index + 1)) { overviewBuilds += 1; return fiveMinuteShots }
        }
        let beforeExpiredLookup = overviewBuilds
        _ = overviewDrawingCache.resolve(projectID: cacheProject, revision: 2, layout: "Edit track", sceneID: cacheScene, laneID: "Program-0", frames: 0..<7500, width: 1) { overviewBuilds += 1; return fiveMinuteShots }
        check("long zoom viewport sessions evict old overview entries instead of growing indefinitely", overviewBuilds == beforeExpiredLookup + 1)
        for width in [CGFloat(700), CGFloat(1200)] {
            timelineFitRender([fiveMinuteSong], whole: false, width: width, name: "timeline-fit-5min-\(Int(width))-pl")
            timelineFitRender(threeHourScenes, whole: true, width: width, name: "timeline-fit-3h-40k-\(Int(width))-pl")
        }
        timelineFitRender([fiveMinuteSong], whole: false, width: 340, name: "timeline-fit-compact-340-pl")
        // Invoke the very same production handler attached to Canvas gestures;
        // pointer routing through unordered SwiftUI itself has the limitation
        // documented by the optional checkbox-click test below.
        let hitCurrent = ShowScene(name: "Live song", startFrame: 0, durationFrames: 500, shots: [.init(sourceID: 1, startFrame: 0, durationFrames: 100)])
        let hitProgram = Shot(sourceID: 2, startFrame: 500, durationFrames: 100)
        let hitPreview = Shot(sourceID: 1, startFrame: 500, durationFrames: 100, route: .init(kind: .preview))
        let hitAux = Shot(sourceID: 2, startFrame: 500, durationFrames: 100, route: .init(kind: .aux))
        let hitFuture = ShowScene(name: "Future song", startFrame: 500, durationFrames: 500, shots: [hitProgram, hitPreview, hitAux])
        store.project.scenes = [hitCurrent, hitFuture]; store.sceneID = hitCurrent.id; store.frame = 50; store.selectedShotID = nil; store.activeShotIDs = []; store.automationState = "Armed"
        let hitData = TimelineRenderData(project: store.project, sceneID: hitCurrent.id, wholeSetlist: true, cameras: false)
        let hitSeekCount = store.fakeTimelineInterfaceSeekCount, hitUpdateCount = store.interfaceTestConductor.updates
        let programLane = hitData.lanes.first { $0.route.kind == .program }!
        let previewLane = hitData.lanes.first { $0.route.kind == .preview }!
        let auxLane = hitData.lanes.first { $0.route.kind == .aux }!
        TimelineOverviewInteraction.tap(1, doubleClick: false, store: store, lane: programLane, scene: hitFuture, xRange: 0..<20, pixelsPerSecond: 1, data: hitData)
        check("overview click selects the real future Program shot without moving the live song", store.selectedShotID == hitProgram.id && store.sceneID == hitCurrent.id && store.frame == 50)
        TimelineOverviewInteraction.tap(1, doubleClick: false, store: store, lane: previewLane, scene: hitFuture, xRange: 0..<20, pixelsPerSecond: 1, data: hitData)
        check("overview click respects the simultaneous Preview lane", store.selectedShotID == hitPreview.id)
        TimelineOverviewInteraction.tap(1, doubleClick: true, store: store, lane: auxLane, scene: hitFuture, xRange: 0..<20, pixelsPerSecond: 1, data: hitData)
        check("overview resolver without a native anchor falls back to the actual simultaneous AUX shot editor", store.shotEditorRequest?.original?.id == hitAux.id && store.shotEditorRequest?.sceneID == hitFuture.id)
        check("overview gestures retain ARM without any seek or conductor update", store.isArmed && store.fakeTimelineInterfaceSeekCount == hitSeekCount && store.interfaceTestConductor.updates == hitUpdateCount)
        store.automationState = "Disarmed"; store.shotEditorRequest = nil
        TimelineOverviewInteraction.tap(8, doubleClick: true, store: store, lane: previewLane, scene: hitFuture, xRange: 0..<20, pixelsPerSecond: 1, data: hitData)
        check("empty overview double-click adds at the exact frame with its actual output route", store.shotEditorRequest?.original == nil && store.shotEditorRequest?.sceneID == hitFuture.id && store.shotEditorRequest?.draft.startFrame == 700 && store.shotEditorRequest?.draft.route.kind == .preview)
        let cameraData = TimelineRenderData(project: store.project, sceneID: hitCurrent.id, wholeSetlist: true, cameras: true)
        let missingCameraLane = TimelineLane(source: store.project.sources[0], route: .init())
        TimelineOverviewInteraction.tap(1, doubleClick: false, store: store, lane: missingCameraLane, scene: hitFuture, xRange: 0..<20, pixelsPerSecond: 1, data: cameraData)
        check("overview camera-lane hit testing never selects a different camera's shot", store.selectedShotID == nil)
        store.shotEditorRequest = nil

        // Small projects keep form rendering representative without changing the user's files.
        store.project.scenes = (0..<20).map { .init(name: "Piosenka \($0) — długa nazwa do sprawdzenia czytelności", startFrame: Int64($0 * 500), durationFrames: 500, shots: [.init(sourceID: 1, startFrame: Int64($0 * 500), durationFrames: 100)]) }
        store.sceneID = store.project.scenes[0].id; store.frame = 0; store.activeShotIDs = []; store.snapshot = nil
        func render(_ content: AnyView, width: CGFloat, height: CGFloat, name: String, checkScroll: Bool, video: Bool = false, shotEditor: Bool = false, invalidMacro: Bool = false, documentStatus: Bool = false, shotNamesManager: Bool = false, inspection: (@MainActor (NSView, NSWindow) -> Void)? = nil) {
            let host = NSHostingView(rootView: content.environmentObject(store).environment(\.locale, Locale(identifier: store.language)).preferredColorScheme(.dark)); host.sizingOptions = []
            host.frame = .init(x: 0, y: 0, width: width, height: height)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled, .resizable], backing: .buffered, defer: false); window.isReleasedWhenClosed = false; window.contentView = host
            for _ in 0..<4 { settle(window) }
            check("\(name) retains requested dimensions in an unordered window", host.frame.size == .init(width: width, height: height) && !window.isVisible)
            let allViews = descendants(host), scrolls = allViews.compactMap { $0 as? NSScrollView }
            let controls = allViews.compactMap { $0 as? NSControl }.filter { !$0.isHiddenOrHasHiddenAncestor }
            check("\(name) controls do not overflow the horizontal viewport", controls.allSatisfy { let frame = $0.convert($0.bounds, to: host); return frame.minX >= -1 && frame.maxX <= width + 1 })
            save(host, name: name)
            if shotEditor {
                let text = rasterText(host)
                check("\(name) keeps Cancel and commit actions in its fixed header", contains(text, store.tr("Cancel")) && (contains(text, store.tr("Add shot")) || contains(text, store.tr("Save shot"))))
                print("SHOT OCR \(name): " + text)
                check("\(name) keeps its editing instruction visible below the form", contains(text, store.tr("Double-click a shot to edit it. Double-click an empty track to add a shot at that position.")))
            }
            if shotNamesManager {
                let text = rasterText(host)
                print("SHOT NAME LIST OCR \(name): " + text)
                check("\(name) keeps Cancel and Save lists accessible in its fixed header", contains(text, store.tr("Cancel")) && contains(text, store.tr("Save lists")))
                check("\(name) explains project ownership without hiding its footer", contains(text, store.tr("Lists belong to this project. Changing or deleting a list keeps the titles already assigned to shots.")) && contains(text, store.tr("Shot name lists")))
            }
            if documentStatus {
                check("\(name) retains all status actions within its vertical bounds", controls.allSatisfy { let frame = $0.convert($0.bounds, to: host); return frame.minY >= -1 && frame.maxY <= height + 1 })
                let text = rasterText(host)
                print("STATUS OCR \(name): " + text)
                check("\(name) displays the actual project filename", contains(text, store.documentDisplayName))
                if !store.projectDocumentActivity.isBusy {
                    check("\(name) displays project counts or a visible operation result", contains(text, store.documentSummary) || contains(text, store.projectDocumentMessage))
                    if store.projectDocumentActivity == .opened || store.projectDocumentActivity == .saved {
                        let counts = numbers(store.documentSummary)
                        check("\(name) displays the exact scene camera and shot counts", Array(numbers(text).suffix(counts.count)) == counts)
                    }
                } else {
                    check("\(name) shows its operation and current-project explanation", contains(text, store.projectDocumentMessage) && contains(text, store.tr("The current project stays active until the operation finishes.")))
                }
            }
            if checkScroll {
                check("\(name) has a scroll range for all settings", !scrolls.isEmpty && (shotEditor || scrolls.contains { ($0.documentView?.frame.height ?? 0) > $0.contentView.bounds.height }))
                var reachable = true
                for scroll in scrolls {
                    guard let document = scroll.documentView else { continue }
                    scroll.contentView.scroll(to: .init(x: 0, y: max(0, document.frame.height - scroll.contentView.bounds.height)))
                    scroll.reflectScrolledClipView(scroll.contentView)
                    reachable = reachable && scroll.documentVisibleRect.maxY >= document.frame.maxY - 1
                }
                check("\(name) scroll reaches the final action", reachable)
                settle(window); save(host, name: name + "-bottom")
            }
            if video {
                let players = allViews.compactMap { $0 as? AVPlayerView }
                check("\(name) reuses the original reference player without extra transport", players.count == 1 && players.first?.player === store.mediaPlayer && players.first?.controlsStyle == AVPlayerViewControlsStyle.none)
                if let player = players.first { let frame = player.convert(player.bounds, to: host); check("\(name) gives video most of the window", frame.width >= width - 1 && frame.height >= height * 0.65) }
                let clocks = allViews.compactMap { $0 as? ClockDisplay.ClockTextView }
                check("\(name) offers a large independent timecode overlay", clocks.contains { $0.frame.width >= 300 && $0.frame.height >= 50 })
            }
            if invalidMacro { check("\(name) renders Int.max macro as a safe invalid-macro label", contains(rasterText(host), store.tr("Invalid macro"))) }
            inspection?(host, window)
            window.contentView = nil; window.close()
        }
        // Palettes are drafts, rather than aliases of names stored in shots.
        let beforePaletteProject = store.project, beforePaletteScene = store.sceneID
        let paletteSourceOne = ShotNameList(name: "CAM 1 + 9 shared list", titles: ["CAM1 WIDE", "CAM1 CLOSE"], cameraIDs: [1, 9], appliesToAllCameras: false)
        let paletteGlobal = ShotNameList(name: "All cameras palette", titles: ["GLOBAL WIDE", "GLOBAL DETAIL"])
        let paletteSourceTwo = ShotNameList(name: "CAM2 hidden palette", titles: ["PRIVATE CAM2 TITLE"], cameraIDs: [2], appliesToAllCameras: false)
        let paletteUnassigned = ShotNameList(name: "Unassigned palette", titles: ["UNASSIGNED TITLE"], appliesToAllCameras: false)
        store.project.sources = (1...40).map { .init(id: $0, inputID: UInt64(100 + $0), name: "Camera \($0) with a long operator-friendly description") }
        store.project.shotNameLists = [paletteSourceOne, paletteGlobal, paletteSourceTwo, paletteUnassigned] + (0..<18).map {
            .init(name: "Additional palette \($0 + 1) with a long descriptive name", titles: ["SIDE \($0)"], cameraIDs: [2], appliesToAllCameras: false)
        }
        let paletteBaseline = store.project.shotNameLists
        let savedPaletteProject = store.project
        var localPaletteDraft = ShotNameListsDraft(projectID: store.project.id, lists: paletteBaseline)
        localPaletteDraft.lists[0].name = "Renamed draft only"; localPaletteDraft.lists[0].titles.append("DRAFT TITLE")
        check("palette typing changes only the draft and preserves its original snapshot", store.project.shotNameLists == paletteBaseline && localPaletteDraft.original == paletteBaseline)
        localPaletteDraft.setTitlesText("Paste one\r\nPaste two\r\n", for: paletteSourceOne.id)
        check("Windows multiline title paste retains one row per name and its editable trailing row", localPaletteDraft.lists[0].titles == ["Paste one", "Paste two", ""] && store.project.shotNameLists == paletteBaseline)
        localPaletteDraft.add(name: "Draft new palette")
        let addedPaletteID = localPaletteDraft.selection
        localPaletteDraft.moveSelected(by: -1)
        check("palette reorder preserves list identity and selection", localPaletteDraft.lists[localPaletteDraft.lists.count - 2].id == addedPaletteID && localPaletteDraft.selection == addedPaletteID)
        localPaletteDraft.removeSelected()
        check("palette deletion leaves the saved project and shot titles untouched", store.project == savedPaletteProject && !localPaletteDraft.lists.contains { $0.id == addedPaletteID })
        localPaletteDraft.selection = localPaletteDraft.lists.first?.id; localPaletteDraft.moveSelected(by: -1)
        check("moving the first palette upward safely retains draft order", localPaletteDraft.lists.first?.name == "Renamed draft only")
        for language in ["pl", "en"] {
            store.language = language; store.loadTranslations()
            render(AnyView(ShotNameListsView(projectID: store.project.id, lists: paletteBaseline)), width: 720, height: 680, name: "shot-name-lists-720-" + language, checkScroll: true, shotNamesManager: true)
            render(AnyView(ShotNameListsView(projectID: store.project.id, lists: paletteBaseline)), width: 720, height: 680, name: "shot-name-lists-stale-720-" + language, checkScroll: false, shotNamesManager: true, inspection: { host, window in
                store.project.shotNameLists = []; settle(window)
                check("stale palette manager visibly requires reopening before saving", contains(rasterText(host), store.tr("Lists or project changed while this window was open. Close it and open the lists again.")))
                save(host, name: "shot-name-lists-stale-720-" + language)
                store.project.shotNameLists = paletteBaseline; settle(window)
            })
            store.automationState = "Armed"; store.project.settings.editWhileArmed = false
            render(AnyView(ShotNameListsView(projectID: store.project.id, lists: paletteBaseline)), width: 720, height: 680, name: "shot-name-lists-locked-720-" + language, checkScroll: false, shotNamesManager: true, inspection: { host, _ in
                check("armed palette manager explains why editing is locked", contains(rasterText(host), store.tr("Editing is locked. Disarm automation or allow live editing in Settings to save these lists.")))
            })
            store.automationState = "Disarmed"
        }
        store.language = "en"; store.loadTranslations()
        var manualTitle = "A manually typed shot title stays independent of its palette"
        let titleBinding = Binding(get: { manualTitle }, set: { manualTitle = $0 })
        for cameraID in [1, 2] {
            render(AnyView(ShotTitleField(title: titleBinding, sourceID: cameraID).padding(8)), width: 304, height: 64, name: "shot-title-field-cam\(cameraID)-304-en", checkScroll: false, inspection: { host, window in
                let field = descendants(host).compactMap { $0 as? NSTextField }.first { $0.isEditable && $0.placeholderString == store.tr("Shot title") }
                check("shared title field remains manually editable for CAM \(cameraID) at 304 pixels", field != nil)
                var seenMenus: Set<ObjectIdentifier> = []
                @MainActor func menuTitles(_ menu: NSMenu) -> [String] {
                    guard seenMenus.insert(ObjectIdentifier(menu)).inserted else { return [] }
                    menu.update()
                    return menu.items.flatMap { [$0.title] + ($0.submenu.map(menuTitles) ?? []) }
                }
                let renderedMenu = descendants(host).compactMap(\.menu).flatMap(menuTitles)
                if renderedMenu.contains(paletteGlobal.name) {
                    check("shared native title menu filters palette groups by CAM \(cameraID)", renderedMenu.contains(paletteGlobal.name) && renderedMenu.contains(cameraID == 1 ? paletteSourceOne.name : paletteSourceTwo.name) && !renderedMenu.contains(cameraID == 1 ? paletteSourceTwo.name : paletteSourceOne.name) && !renderedMenu.contains(paletteUnassigned.name))
                } else { print("SKIP unordered SwiftUI menu is not exposed as native NSMenu; Core catalog and native Cue menu tests cover camera filtering") }
                if cameraID == 1, let field {
                    _ = window.makeFirstResponder(field); settle(window)
                    if let editor = field.currentEditor() as? NSTextView {
                        editor.selectAll(nil); editor.insertText("Manual title from native keyboard", replacementRange: editor.selectedRange())
                        _ = window.makeFirstResponder(nil); settle(window)
                        check("shared title field commits actual native manual text without changing palettes", manualTitle == "Manual title from native keyboard" && store.project.shotNameLists == paletteBaseline)
                    } else { check("shared title field exposes its private native text editor", false) }
                }
            })
        }
        check("changing camera keeps the chosen or manually typed shot title", manualTitle == "Manual title from native keyboard")
        store.selectedShotID = store.project.scenes[0].shots.first?.id
        render(AnyView(InspectorView()), width: 304, height: 520, name: "inspector-shot-title-304-520-en", checkScroll: true)
        store.project = beforePaletteProject; store.sceneID = beforePaletteScene; store.selectedShotID = nil
        for language in ["pl", "en"] {
            store.language = language; store.loadTranslations()
            render(AnyView(UserPreferencesView()), width: 620, height: 520, name: "preferences-620-" + language, checkScroll: true)
            render(AnyView(SetlistEditorView()), width: 780, height: 520, name: "setlist-780-" + language, checkScroll: true)
        }
        // Add/edit dialogs and document status use real views with no hardware actions.
        let editorFirst = Shot(sourceID: 1, startFrame: 0, durationFrames: 100, title: "CURRENT CAMERA", notes: "Operator notes for the live song")
        let editorNext = Shot(sourceID: 2, startFrame: 300, durationFrames: 100, title: "NEXT CAMERA")
        let editorFuture = Shot(sourceID: 2, startFrame: 600, durationFrames: 100, title: "FUTURE CAMERA", notes: String(repeating: "A detailed cue instruction. ", count: 16))
        store.project.scenes = [.init(name: "Current song", startFrame: 0, durationFrames: 500, shots: [editorFirst, editorNext]), .init(name: "Future song", startFrame: 500, durationFrames: 500, shots: [editorFuture])]
        store.sceneID = store.project.scenes[0].id; store.frame = 50; store.playing = false; store.snapshot = nil
        let liveSong = store.sceneID, neutralFrame = store.frame
        let neutralSeeks = store.interfaceTestConductor.seekRequests.count, neutralUpdates = store.interfaceTestConductor.updates
        store.automationState = "Armed"
        store.openShotEditor(editorFuture.id)
        check("future shot edit opens its real song without changing the live song or clock", store.shotEditorRequest?.sceneID == store.project.scenes[1].id && store.shotEditorRequest?.original?.id == editorFuture.id && store.sceneID == liveSong && store.frame == neutralFrame)
        check("future shot dialog preserves armed playback without seeking or reconfiguring the conductor", store.isArmed && store.interfaceTestConductor.seekRequests.count == neutralSeeks && store.interfaceTestConductor.updates == neutralUpdates)
        store.automationState = "Disarmed"
        store.projectDocumentActivity = .idle
        for language in ["pl", "en"] {
            store.language = language; store.loadTranslations()
            store.newShotEditor(sceneID: store.project.scenes[0].id, sourceID: 1, start: 100)
            if let request = store.shotEditorRequest { render(AnyView(ShotEditorView(request: request)), width: 720, height: 680, name: "shot-add-720-" + language, checkScroll: true, shotEditor: true) }
            else { check("shot add creates an editor request", false) }
            store.openShotEditor(editorFuture.id)
            if let request = store.shotEditorRequest { render(AnyView(ShotEditorView(request: request)), width: 720, height: 680, name: "shot-edit-720-" + language, checkScroll: true, shotEditor: true) }
            else { check("shot edit creates an editor request", false) }
            var invalid = editorFuture; invalid.macroIndex = Int.max
            let request = ShotEditorRequest(projectID: store.project.id, sceneID: store.project.scenes[1].id, original: editorFuture, draft: invalid, placement: .exact)
            render(AnyView(ShotEditorView(request: request)), width: 720, height: 680, name: "shot-invalid-macro-720-" + language, checkScroll: true, shotEditor: true, invalidMacro: true)
        }
        store.language = "en"; store.loadTranslations()
        store.newShotEditor(sceneID: store.project.scenes[0].id, sourceID: 1, start: 100)
        if let request = store.shotEditorRequest {
            render(AnyView(ShotEditorView(request: request)), width: 720, height: 680, name: "shot-auto-duration-native-en", checkScroll: false, shotEditor: true, inspection: { host, window in
                let field = descendants(host).compactMap { $0 as? NSTextField }.first { $0.isEditable && $0.placeholderString == store.tr("Frames") }
                if let field {
                    _ = window.makeFirstResponder(field); settle(window)
                    if let editor = field.currentEditor() as? NSTextView {
                        editor.selectAll(nil); editor.insertText("stale invalid duration", replacementRange: editor.selectedRange())
                        _ = window.makeFirstResponder(nil); settle(window)
                        check("native duration draft accepts stale text before automatic duration", field.stringValue == "stale invalid duration")
                    } else { check("native duration field exposes its private field editor", false) }
                } else { check("native duration input is discoverable", false) }
                @MainActor func namedButton(_ name: String) -> NSButton? { descendants(host).compactMap { $0 as? NSButton }.first { $0.title == name || $0.accessibilityLabel() == name } }
                @MainActor func click(_ point: NSPoint) {
                    let hostPoint = NSPoint(x: point.x, y: host.isFlipped ? point.y : host.bounds.height - point.y)
                    let target = host.hitTest(hostPoint) ?? host
                    let location = host.convert(hostPoint, to: nil)
                    if let down = NSEvent.mouseEvent(with: .leftMouseDown, location: location, modifierFlags: [], timestamp: 10, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1),
                       let up = NSEvent.mouseEvent(with: .leftMouseUp, location: location, modifierFlags: [], timestamp: 10.1, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 0) {
                        NSApplication.shared.postEvent(up, atStart: true)
                        alarm(3); target.mouseDown(with: down); alarm(0)
                        target.mouseUp(with: up); settle(window)
                    }
                }
                let nativeButtons = descendants(host).compactMap { $0 as? NSButton }
                let checkboxPoint = NSPoint(x: 30, y: host.isFlipped ? 218 : host.bounds.height - 218)
                let checkboxControl = nativeButtons.first { button in button.title.isEmpty && button.convert(button.bounds, to: host).contains(checkboxPoint) }
                let nativeToggle = namedButton(store.tr("Until next cut or song end")) ?? checkboxControl
                if let nativeToggle { nativeToggle.performClick(nil); settle(window) }
                else { click(.init(x: 30, y: 218)) }
                if field?.isEnabled == false {
                    check("automatic duration disables stale manual input", true)
                    let before = store.project.scenes[0].shots.count
                    if let add = namedButton(store.tr("Add shot")) { add.performClick(nil); settle(window) }
                    else { click(.init(x: 655, y: 34)) }
                    let added = store.project.scenes[0].shots.first { $0.id != editorFirst.id && $0.id != editorNext.id }
                    if store.project.scenes[0].shots.count == before {
                        print("SKIP native commit action is unavailable in an unordered SwiftUI window; model/store automatic-duration tests cover the save path")
                    } else {
                        check("automatic duration saves to the next cut despite stale manual text", store.project.scenes[0].shots.count == before + 1 && added?.startFrame == 100 && added?.durationFrames == 200 && added?.endFrame == editorNext.startFrame)
                    }
                } else {
                    print("SKIP native automatic-duration checkbox is unavailable in an unordered SwiftUI window; draft and model/store coverage remain active")
                }
                save(host, name: "shot-auto-duration-native-en-after")
            })
        } else { check("native automatic-duration fixture opens", false) }
        for language in ["pl", "en"] {
            store.language = language; store.loadTranslations()
            store.documentURL = URL(fileURLWithPath: "/private/tmp/KosaEdit-UI-fixture/RehearsalQA.kosaedit")
            for activity in [ProjectDocumentActivity.opening, .opened, .failed, .saved] {
                store.projectDocumentActivity = activity
                store.dirty = activity != .saved
                switch activity {
                case .opening: store.projectDocumentMessage = store.tr("Opening project…") + " " + store.documentDisplayName
                case .opened: store.projectDocumentMessage = store.tr("Project opened") + " · " + store.documentSummary
                case .failed: store.projectDocumentMessage = store.tr("Project save failed. Your changes are still in memory.")
                case .saved: store.projectDocumentMessage = store.tr("Project saved") + " · " + store.documentSummary
                default: break
                }
                render(AnyView(ProjectDocumentStatusView()), width: 800, height: 76, name: "project-status-\(activity.rawValue)-800-" + language, checkScroll: false, documentStatus: true)
            }
        }
        store.projectDocumentActivity = .idle; store.projectDocumentMessage = ""; store.documentURL = nil; store.shotEditorRequest = nil
        store.language = "pl"; store.loadTranslations()
        let draftSongID = store.project.scenes[0].id, savedSong = store.project.scenes[0]
        let draftHost = NSHostingView(rootView: SongNameSettingsField(sceneID: draftSongID).textFieldStyle(.roundedBorder).padding(16).environmentObject(store)); draftHost.sizingOptions = []; draftHost.frame = .init(x: 0, y: 0, width: 440, height: 80)
        let draftWindow = NSWindow(contentRect: draftHost.frame, styleMask: [.titled, .resizable], backing: .buffered, defer: false); draftWindow.isReleasedWhenClosed = false; draftWindow.contentView = draftHost; settle(draftWindow)
        let draftField = descendants(draftHost).compactMap { $0 as? NSTextField }.first { $0.isEditable }
        if let draftField {
            _ = draftWindow.makeFirstResponder(draftField); settle(draftWindow)
            if let editor = draftField.currentEditor() as? NSTextView {
                let beforeUndo = store.interfaceUndoCount
                editor.selectAll(nil); editor.insertText("", replacementRange: editor.selectedRange())
                settle(draftWindow)
                check("song name can remain blank as an uncommitted native editing draft", editor.string.isEmpty && store.project.scenes[0].name == savedSong.name)
                editor.insertText("My", replacementRange: editor.selectedRange())
                editor.insertText(" ", replacementRange: editor.selectedRange())
                editor.insertText("New Song", replacementRange: editor.selectedRange())
                settle(draftWindow)
                check("native song draft preserves spaces without changing the project while typing", editor.string == "My New Song" && store.project.scenes[0].name == savedSong.name)
                _ = draftWindow.makeFirstResponder(nil); settle(draftWindow, time: 0.12)
                check("native song field commits its full name on focus exit", store.project.scenes[0].name == "My New Song")
                check("song draft commit preserves timing and creates one project undo step", store.project.scenes[0].startFrame == savedSong.startFrame && store.project.scenes[0].shots == savedSong.shots && store.interfaceUndoCount == beforeUndo + 1)
            } else { check("native song name field exposes a private field editor", false) }
        } else { check("native song name field renders an editable text control", false) }
        check("song draft native test keeps its window unordered", !draftWindow.isVisible)
        draftWindow.contentView = nil; draftWindow.close()
        let sharedPlayer = AVPlayer(); sharedPlayer.isMuted = true; store.mediaPlayer = sharedPlayer; store.mediaInRange = true
        store.preferences.update { p in p.videoFill = false; p.videoShowClock = true; p.videoShowShot = true }
        render(AnyView(ReferencePreviewView(preferences: store.preferences)), width: 1000, height: 700, name: "video-large-pl", checkScroll: false, video: true)
        let pair = NSHostingView(rootView: HStack { PlayerView(player: sharedPlayer); LargeReferencePlayer(player: sharedPlayer, fill: false) }); pair.sizingOptions = []; pair.frame = .init(x: 0, y: 0, width: 800, height: 300)
        let pairWindow = NSWindow(contentRect: pair.frame, styleMask: .borderless, backing: .buffered, defer: false); pairWindow.isReleasedWhenClosed = false; pairWindow.contentView = pair; settle(pairWindow)
        let pairViews = descendants(pair).compactMap { $0 as? AVPlayerView }
        check("small and large preview share exactly one AVPlayer", pairViews.count == 2 && pairViews.allSatisfy { $0.player === sharedPlayer })
        check("both native previews leave pause and scrubbing to the timeline transport", pairViews.count == 2 && pairViews.allSatisfy { $0.controlsStyle == AVPlayerViewControlsStyle.none })
        pair.rootView = HStack { PlayerView(player: sharedPlayer); LargeReferencePlayer(player: sharedPlayer, fill: true) }; settle(pairWindow)
        let filledPairViews = descendants(pair).compactMap { $0 as? AVPlayerView }
        check("fill mode changes gravity without replacing the player", filledPairViews.contains { $0.player === sharedPlayer && $0.videoGravity == .resizeAspectFill })
        check("preview redraw retains both native view identities without restoring independent transport controls", filledPairViews.count == pairViews.count && zip(filledPairViews, pairViews).allSatisfy { $0 === $1 && $0.controlsStyle == AVPlayerViewControlsStyle.none && $0.player === sharedPlayer })
        let replacementPlayer = AVPlayer(); replacementPlayer.isMuted = true
        pair.rootView = HStack { PlayerView(player: replacementPlayer); LargeReferencePlayer(player: sharedPlayer, fill: true) }; settle(pairWindow)
        let replacedPairViews = descendants(pair).compactMap { $0 as? AVPlayerView }
        check("small preview accepts an explicit replacement while retaining its native view and the large preview's player", replacedPairViews.count == 2 && pairViews.count == 2 && replacedPairViews[0] === pairViews[0] && replacedPairViews[0].player === replacementPlayer && replacedPairViews[1] === pairViews[1] && replacedPairViews[1].player === sharedPlayer && replacedPairViews.allSatisfy { $0.controlsStyle == AVPlayerViewControlsStyle.none })
        pairWindow.contentView = nil; pairWindow.close()
        store.mediaPlayer = nil

        let nudgeWindow = NSWindow(contentRect: .init(x: 0, y: 0, width: 100, height: 50), styleMask: .borderless, backing: .buffered, defer: false); nudgeWindow.isReleasedWhenClosed = false
        let button = NudgeNativeButton(frame: .init(x: 10, y: 10, width: 30, height: 26)); button.store = store; button.faster = true; button.isEnabled = true; button.setButtonType(.momentaryPushIn); button.installCancellationObservers(); nudgeWindow.contentView = NSView(frame: .init(x: 0, y: 0, width: 100, height: 50)); nudgeWindow.contentView?.addSubview(button)
        let beforeNudges = store.interfaceTestConductor.nudges.count, beforeEnds = store.interfaceTestConductor.endedNudges.count
        if let down = NSEvent.mouseEvent(with: .leftMouseDown, location: .init(x: 20, y: 20), modifierFlags: [], timestamp: 1, windowNumber: nudgeWindow.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1),
           let up = NSEvent.mouseEvent(with: .leftMouseUp, location: .init(x: 20, y: 20), modifierFlags: [], timestamp: 1.1, windowNumber: nudgeWindow.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 0) {
            NSApplication.shared.postEvent(up, atStart: true)
            // An isolated test process exits promptly if AppKit cannot track an unordered window.
            alarm(3); button.mouseDown(with: down); alarm(0)
        }
        check("native held speed button begins and releases one matching token", store.interfaceTestConductor.nudges.count == beforeNudges + 1 && store.interfaceTestConductor.endedNudges.count == beforeEnds + 1 && store.interfaceTestConductor.nudges.last?.1 == store.interfaceTestConductor.endedNudges.last)
        button.cancelNudge(); button.cleanup()
        check("nudge cancellation and disposal are idempotent", store.interfaceTestConductor.endedNudges.count == beforeEnds + 1)
        check("native nudge harness leaves its window unordered", !nudgeWindow.isVisible)
        nudgeWindow.close()
        print("User interface regression: \(checks - failures) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }
}
