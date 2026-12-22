import AppKit
import SwiftUI
import AVFoundation
import KosaCore

/// The coordinator's visibility gates are exercised without ordering a real
/// window. The native superclass state separately proves it stays unordered.
@MainActor private final class TimelineRenderTestWindow: NSWindow {
    override var isVisible: Bool { true }
    override var occlusionState: NSWindow.OcclusionState { [.visible] }
    var actuallyVisible: Bool { super.isVisible }
}

/// Production native host stays unordered. A new project deliberately reuses
/// scene/shot UUIDs and geometry, isolating document identity from layout size.
@MainActor func runSongTimelineInterfaceRegression(store: AppStore, check: (String, Bool) -> Void,
    folder: URL, renderedText: (NSView) -> String) {
    let originalProject = store.project, originalScene = store.sceneID, originalFrame = store.frame
    let originalLanguage = store.language, originalZoom = store.zoom, originalDirty = store.dirty
    let originalPlaying = store.playing, originalLTC = store.ltcActive, originalRecording = store.recording
    defer {
        store.project = originalProject; store.sceneID = originalScene; store.frame = originalFrame
        store.language = originalLanguage; store.loadTranslations(); store.zoom = originalZoom; store.dirty = originalDirty
        store.playing = originalPlaying; store.ltcActive = originalLTC; store.recording = originalRecording
    }
    let sharedSceneID = UUID(), sharedShotID = UUID()
    let shot = Shot(id: sharedShotID, sourceID: 1, startFrame: 100, durationFrames: 100, title: "ALPHA CUE")
    var first = ShowProject(name: "ALPHA PROJECT", sources: [.init(id: 1, inputID: 1, name: "ALPHA CAMERA")],
        scenes: [.init(id: sharedSceneID, name: "ALPHA SONG", startFrame: 100, durationFrames: 200, shots: [shot], songDescription: "Alpha instruction", colorLabel: .red)])
    store.language = "en"; store.loadTranslations(); store.project = first; store.sceneID = sharedSceneID
    store.playing = false; store.ltcActive = false; store.recording = false; store.zoom = 65
    let frame = NSRect(x: 0, y: 0, width: 1100, height: 480)
    let host = NSHostingView(rootView: CameraTimelineView(scope: .constant(true)).environmentObject(store))
    host.frame = frame
    let window = TimelineRenderTestWindow(contentRect: frame, styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.appearance = .init(named: .darkAqua); window.contentView = host
    func settle() { host.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.12)); host.layoutSubtreeIfNeeded() }
    func text() -> String { renderedText(host).uppercased() }
    func save(_ name: String) {
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        if let png = bitmap.representation(using: .png, properties: [:]) { try? png.write(to: folder.appendingPathComponent(name + ".png")) }
    }
    settle()
    save("song-timeline-project-alpha-en"); print("SONG TIMELINE OCR ALPHA: " + text())
    check("actual timeline renders the first project song", text().contains("ALPHA SONG"))
    let revision = store.projectRevision
    var replacement = first; replacement.id = UUID(); replacement.name = "BETA PROJECT"
    replacement.scenes[0].name = "BETA SONG"; replacement.scenes[0].shots[0].title = "BETA CUE"
    replacement.sources[0].name = "BETA CAMERA"; replacement.scenes[0].colorLabel = .blue
    store.project = replacement; settle()
    let replacementText = text()
    save("song-timeline-project-beta-en"); print("SONG TIMELINE OCR BETA: " + replacementText)
    check("project A to B replaces the native timeline with equal scene IDs and geometry",
          replacementText.contains("BETA SONG") && !replacementText.contains("ALPHA SONG"))
    func contentKey(_ id: UUID) -> TimelineContentRevision {
        .init(projectID: id, project: revision, sceneID: sharedSceneID, wholeSetlist: true,
              layout: "Cameras", zoom: 65, rowHeight: 62, beatGrid: false, snapToBeat: false,
              magnet: true, playheadSnap: true, selectedShotID: nil, selectedShotIDs: [], canEdit: true,
              language: "en", translations: 0, setlistWaveformRevision: 0, mediaDuration: 0)
    }
    check("timeline host revision includes document identity even if the edit revision is equal", contentKey(first.id) != contentKey(replacement.id))
    let oldLabels = TimelineLabelContentRevision(projectID: first.id, project: revision, sceneID: sharedSceneID, wholeSetlist: true,
                                                 layout: "Cameras", rowHeight: 62, language: "en", titles: ["REFERENCE"])
    let newLabels = TimelineLabelContentRevision(projectID: replacement.id, project: revision, sceneID: sharedSceneID, wholeSetlist: true,
                                                 layout: "Cameras", rowHeight: 62, language: "en", titles: ["REFERENCE"])
    check("native camera-label revision includes document identity", oldLabels != newLabels)
    check("project A camera labels cannot remain in project B", replacementText.contains("BETA CAMERA") && !replacementText.contains("ALPHA CAMERA"))
    check("empty reference-video track stays free of import notices", !replacementText.contains("IMPORT REFERENCE VIDEO"))
    replacement.scenes[0].name = "GAMMA SONG"; store.project = replacement; store.changed(); settle()
    save("song-timeline-project-gamma-en"); print("SONG TIMELINE OCR GAMMA: " + text())
    check("same document UUID refreshes song content after revision change", text().contains("GAMMA SONG") && !text().contains("BETA SONG"))
    first.scenes[0].name = "OPENING SEGMENT"; first.scenes[0].colorLabel = .orange
    first.scenes.append(.init(name: "MAIN SET", startFrame: 400, durationFrames: 200, songDescription: "Keep the audience visible", colorLabel: .teal))
    store.project = first; store.sceneID = sharedSceneID; store.changed(); settle(); save("song-timeline-colors-en")
    print("SONG TIMELINE OCR SETLIST: " + text())
    check("whole-setlist timeline displays both song headers", text().contains("OPENING SEGMENT") && text().contains("MAIN SET"))
    // Decode one private PCM file into two song segments. The unselected song
    // uses its own source-In; the first segment begins two seconds into its song.
    let audioURL = folder.appendingPathComponent("synthetic-recorded-offsets.wav")
    defer { try? FileManager.default.removeItem(at: audioURL) }
    do {
        let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1)!
        let file = try AVAudioFile(forWriting: audioURL, settings: format.settings)
        let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 192000)!
        pcm.frameLength = pcm.frameCapacity
        for index in 0..<Int(pcm.frameLength) { pcm.floatChannelData![0][index] = index < 96000 ? 0.25 : 0.75 }
        try file.write(from: pcm)
    } catch { check("native waveform offset fixture is readable", false) }
    let late = ShowScene(name: "LATE RECORDING", startFrame: 0, durationFrames: 150,
        audioClip: .init(path: audioURL.path, sourceInSeconds: 2, sourceOutSeconds: 4, timelineStartFrame: 50))
    let early = ShowScene(name: "SECOND SONG", startFrame: 200, durationFrames: 150,
        audioClip: .init(path: audioURL.path, sourceInSeconds: 0, sourceOutSeconds: 2, timelineStartFrame: 200))
    store.project = .init(sources: first.sources, scenes: [late, early]); store.sceneID = late.id; store.frame = 0; settle()
    let deadline = Date().addingTimeInterval(3)
    while store.setlistWaveforms.waveform(for: early) == nil && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
    settle(); save("song-timeline-recorded-audio-offsets-en")
    let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
    host.cacheDisplay(in: host.bounds, to: bitmap)
    func greenPixels(column: Int) -> Int {
        guard column >= 0, column < bitmap.pixelsWide else { return 0 }
        return (0..<bitmap.pixelsHigh).filter { y in
            guard let color = bitmap.colorAt(x: column, y: y)?.usingColorSpace(.deviceRGB) else { return false }
            return color.greenComponent > 0.35 && color.greenComponent > color.redComponent + 0.1 && color.greenComponent > color.blueComponent + 0.03
        }.count
    }
    check("recorded waveform leaves the song prefix before its timeline placement empty", greenPixels(column: 210) == 0)
    let high = greenPixels(column: 330), low = greenPixels(column: 590)
    print("SONG WAVEFORM PIXELS: delayed source-In2 amplitude=\(high); unselected source-In0 amplitude=\(low)")
    check("recorded waveform reads the source-In section at its delayed timeline origin", high >= 20)
    check("unselected song waveform has its own source-In and source-Out bounds", low > 0 && low < high && greenPixels(column: 730) == 0)
    check("timeline identity regression never orders a window", !window.actuallyVisible)
    window.close()
}
