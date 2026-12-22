import AppKit
import SwiftUI
import Vision

/// Called by the isolated user-interface harness, using its real AppStore and
/// inert adapters. UserDefaults belongs exclusively to that test bundle.
@MainActor func runOperatorViewRegression(store: AppStore, check: (String, Bool) -> Void, folder: URL) {
    let savedProject = store.project, savedScene = store.sceneID, savedFrame = store.frame
    let savedSnapshot = store.snapshot, savedActive = store.activeShotIDs, savedSimulation = store.simulation
    let savedAutomation = store.automationState, savedLanguage = store.language
    let savedMonitors = store.monitorConfiguration
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let savedCamera = UserDefaults.standard.object(forKey: "operator.cameraID")
    let savedScale = UserDefaults.standard.object(forKey: "operator.textScale")
    defer {
        store.project = savedProject; store.sceneID = savedScene; store.frame = savedFrame
        store.snapshot = savedSnapshot; store.activeShotIDs = savedActive; store.simulation = savedSimulation
        store.automationState = savedAutomation; store.language = savedLanguage; store.loadTranslations()
        store.monitorConfiguration = savedMonitors
        if let savedCamera { UserDefaults.standard.set(savedCamera, forKey: "operator.cameraID") } else { UserDefaults.standard.removeObject(forKey: "operator.cameraID") }
        if let savedScale { UserDefaults.standard.set(savedScale, forKey: "operator.textScale") } else { UserDefaults.standard.removeObject(forKey: "operator.textScale") }
    }
    store.language = "pl"; store.loadTranslations()
    store.monitorConfiguration = .standard
    let sources = [CameraSource(id: 3, inputID: 103, name: "Wide", operatorName: "Ola"), CameraSource(id: 9, inputID: 109, name: "Close", operatorName: "Piotr")]
    let ownCue = Shot(sourceID: 9, startFrame: 0, durationFrames: 100, route: .init(kind: .aux, index: 6), notes: "OWN CAMERA INSTRUCTIONS")
    let otherCue = Shot(sourceID: 3, startFrame: 0, durationFrames: 100, notes: "OTHER CAMERA INSTRUCTIONS")
    let nextCue = Shot(sourceID: 9, startFrame: 100, durationFrames: 100, notes: "OWN NEXT CAMERA INSTRUCTIONS")
    store.project = .init(name: "Operator native QA", sources: sources, scenes: [.init(name: "Song One", startFrame: 0, durationFrames: 500, shots: [ownCue, otherCue, nextCue], markers: [.init(frame: 0, title: "Verse"), .init(frame: 125, title: "Chorus")])])
    store.sceneID = store.project.scenes[0].id; store.frame = 50
    store.snapshot = .init(model: "Fixture", inputs: [], program: [103], preview: [103], aux: [103, 103, 103, 103, 103, 103, 109])
    store.activeShotIDs = [ownCue.id, otherCue.id]; store.simulation = false; store.automationState = "Armed"
    UserDefaults.standard.set(9, forKey: "operator.cameraID"); UserDefaults.standard.set(1.0, forKey: "operator.textScale")
    let host = NSHostingView(rootView: OperatorView().environmentObject(store).preferredColorScheme(.dark))
    host.sizingOptions = []; host.frame = .init(x: 0, y: 0, width: 1200, height: 850)
    let window = NSWindow(contentRect: host.frame, styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.appearance = .init(named: .darkAqua); window.contentView = host
    var recognizedLabels: String?
    func settle() { recognizedLabels = nil; for _ in 0..<4 { host.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.05)) }; host.layoutSubtreeIfNeeded() }
    func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    // SwiftUI suppresses its accessibility tree in an unordered window.
    // Inspect the actual rasterized view through Vision, without showing it.
    func labels() -> String {
        if let recognizedLabels { return recognizedLabels }
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return "" }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard let image = bitmap.cgImage else { return "" }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate; request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-US"]
        try? VNImageRequestHandler(cgImage: image).perform([request])
        let result = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        recognizedLabels = result; return result
    }
    func normalized(_ text: String) -> String { String(text.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }).lowercased() }
    func contains(_ text: String) -> Bool { normalized(labels()).contains(normalized(text)) }
    func save(_ name: String) {
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        if let png = bitmap.representation(using: .png, properties: [:]) { try? png.write(to: folder.appendingPathComponent(name + ".png")) }
    }
    settle()
    check("native operator restores a concrete remembered camera", contains("CAM 9 · Close") && contains("Piotr"))
    check("native operator shows instructions only for its own camera", contains("OWN CAMERA INSTRUCTIONS") && !contains("OTHER CAMERA INSTRUCTIONS"))
    check("native operator removes general camera and technical status banks", !contains("PROGRAM · M/E 1") && !contains("PREVIEW · M/E 1") && !contains(store.tr("All cameras")) && !contains(store.tr("Armed")) && !contains("LTC"))
    check("native operator retains its own actual output", contains("AUX 7"))
    check("native operator uses one large independent timecode", descendants(host).compactMap { $0 as? ClockDisplay.ClockTextView }.filter { $0.frame.width > 300 && $0.frame.height > 70 }.count == 1)
    save("operator-native-camera9-pl")
    store.project.scenes[0].songDescription = "SONG INSTRUCTIONS\nKeep the audience in the chorus"; store.project.scenes[0].colorLabel = .purple; settle()
    check("native operator displays the current song multiline description", contains("SONG INSTRUCTIONS") && contains("Keep the audience in the chorus"))
    save("operator-native-song-description-pl")
    store.monitorConfiguration.showSongDescription = false; settle()
    check("native monitor visibility hides the song description", !contains("SONG INSTRUCTIONS"))
    store.monitorConfiguration.showSongDescription = true; store.project.scenes[0].songDescription = nil; settle()
    check("removing the description removes old operator instructions", !contains("SONG INSTRUCTIONS"))
    if let scroll = descendants(host).compactMap({ $0 as? NSScrollView }).last, let document = scroll.documentView {
        scroll.contentView.scroll(to: .init(x: 0, y: max(0, document.frame.height - scroll.contentView.bounds.height)))
        scroll.reflectScrolledClipView(scroll.contentView); settle()
        check("native operator can reach its own next instructions", contains("OWN NEXT CAMERA INSTRUCTIONS") && !contains("OTHER CAMERA INSTRUCTIONS"))
        check("native operator can reach its configured marker section", contains("Verse") && contains("Chorus"))
        scroll.contentView.scroll(to: .zero); scroll.reflectScrolledClipView(scroll.contentView); settle()
    } else { check("native operator has a scrolling cue view", false) }
    var allMonitor = MonitorViewConfiguration.allCameras
    allMonitor.hiddenOperatorSections = Set(OperatorMonitorSection.allCases.filter { $0 != .cues })
    store.monitorConfiguration = allMonitor; settle()
    check("native all-camera mode preserves current and upcoming instructions from every camera", contains("OWN CAMERA INSTRUCTIONS") && contains("OTHER CAMERA INSTRUCTIONS") && contains("CAM 3") && contains("CAM 9"))
    save("operator-native-all-cameras-pl")
    allMonitor.showCueNotes = false; allMonitor.showCueCountdown = false; allMonitor.showCueRoute = false; allMonitor.showCueStartTimecode = false
    store.monitorConfiguration = allMonitor; settle()
    check("native cue card fields obey project visibility", !contains("OWN CAMERA INSTRUCTIONS") && !contains("OTHER CAMERA INSTRUCTIONS") && !contains("AUX 7") && !contains(store.tr("NOW")))
    var reordered = MonitorViewConfiguration.standard
    reordered.operatorSections = [.cues, .timecode, .camera, .song, .outputs, .markers, .technicalStatus]
    reordered.hiddenOperatorSections = [.timecode, .camera, .song, .outputs, .markers]
    store.monitorConfiguration = reordered; settle()
    check("native sections can be reordered with technical status explicitly enabled", contains("OWN CAMERA INSTRUCTIONS") && contains(store.tr("Technical status")) && !contains("Piotr"))
    store.monitorConfiguration = .standard; settle()
    store.project.sources[1].name = "Renamed Close"; settle()
    check("native camera rename preserves remembered source ID", contains("CAM 9 · Renamed Close") && UserDefaults.standard.integer(forKey: "operator.cameraID") == 9)
    store.project.sources.removeLast(); settle()
    check("missing remembered camera falls back to first available camera", contains("CAM 3 · Wide") && contains("Ola") && contains("OTHER CAMERA INSTRUCTIONS") && !contains("OWN CAMERA INSTRUCTIONS"))
    save("operator-native-missing-camera-pl")
    store.project.sources = []; settle()
    check("empty native operator never falls back to all cameras", !contains("OWN CAMERA INSTRUCTIONS") && !contains("OTHER CAMERA INSTRUCTIONS") && !contains(store.tr("All cameras")))
    save("operator-native-empty-project-pl")
    store.project.sources = sources; UserDefaults.standard.set(0, forKey: "operator.cameraID"); settle()
    check("default native operator selects the first valid nonzero camera", contains("CAM 3 · Wide") && contains("OTHER CAMERA INSTRUCTIONS"))
    for (width, height, scale) in [(CGFloat(700), CGFloat(700), 1.5), (CGFloat(1200), CGFloat(850), 1.0)] {
        host.frame.size = .init(width: width, height: height); store.monitorConfiguration.operatorTextScale = scale; settle()
        let controls = descendants(host).compactMap { $0 as? NSControl }.filter { !$0.isHiddenOrHasHiddenAncestor }
        check("native operator controls fit \(Int(width))px at \(scale) text scale", controls.allSatisfy { let rect = $0.convert($0.bounds, to: host); return rect.minX >= -1 && rect.maxX <= width + 1 })
        if width == 700 { check("compact operator keeps current camera instructions ahead of markers", contains("OTHER CAMERA INSTRUCTIONS")) }
        save("operator-native-\(Int(width))-scale\(scale)-pl")
    }
    check("native operator regression keeps its window invisible", !window.isVisible)
    window.contentView = nil; window.close()
}
