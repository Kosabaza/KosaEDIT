import AppKit
import AVFoundation
import AVKit
import SwiftUI
import Combine
import Darwin

private struct PreviewRegressionFailure: Error { let message: String }
private final class MatchPreviewWindow: NSWindow {
    // Exercise native layout/observer work without ordering a window on screen.
    override var isVisible: Bool { true }
    override var occlusionState: NSWindow.OcclusionState { [.visible] }
    var physicallyVisible: Bool { super.isVisible }
}
@MainActor private func matchPreviewPump(_ host: NSView, window: NSWindow, iterations: Int = 3) {
    for _ in 0..<iterations {
        host.layoutSubtreeIfNeeded(); window.displayIfNeeded()
        window.recalculateKeyViewLoop()
        RunLoop.current.run(until: Date().addingTimeInterval(0.015))
    }
}
@MainActor private func matchPreviewDescendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(matchPreviewDescendants) }
@MainActor private func exerciseMatchPreviewKeyLoop(_ host: NSView, window: NSWindow) -> Bool {
    window.recalculateKeyViewLoop()
    let candidates = matchPreviewDescendants(host).filter { $0.acceptsFirstResponder }
    for view in candidates.prefix(12) {
        _ = view.nextValidKeyView; _ = view.previousValidKeyView
    }
    if let nativeButton = matchPreviewDescendants(host).compactMap({ $0 as? NSButton }).first(where: { String(describing: type(of: $0)).contains("AVDesktop") && $0.acceptsFirstResponder && $0.isEnabled }) {
        return window.makeFirstResponder(nativeButton)
    }
    if let target = candidates.first { _ = window.makeFirstResponder(target) }
    window.selectNextKeyView(nil); window.selectPreviousKeyView(nil)
    return false
}

@MainActor private func matchPreviewItemReady(_ player: AVPlayer, host: NSView, window: NSWindow) async -> Bool {
    for _ in 0..<150 {
        matchPreviewPump(host, window: window, iterations: 1)
        if player.currentItem?.status == .readyToPlay { return true }
        if player.currentItem?.status == .failed { return false }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return false
}

@MainActor private func previewRegressionProject() -> ShowProject {
    .init(name: "Private preview regression", frameRate: .fps25,
          sources: [.init(id: 1, inputID: 1, name: "Private camera")],
          scenes: [.init(name: "Private song", startFrame: 100, durationFrames: 125,
                         shots: [.init(sourceID: 1, startFrame: 100, durationFrames: 100, title: "Preserved shot")])])
}
@MainActor private func previewRegressionReview(_ store: AppStore, movie: String) {
    let scene = store.scene!
    let query = ReferenceAudioClip(path: "/offline/private-query-never-decoded.wav", timelineStartFrame: scene.startFrame)
    let context = AudioReferenceMatchContext(projectID: store.project.id, documentSessionID: store.documentSessionID,
        songID: scene.id, frameRate: store.project.frameRate, expectedAudio: scene.effectiveAudioClip,
        expectedVideo: scene.effectiveVideoClip, expectedSongStart: scene.startFrame, expectedSongDuration: scene.durationFrames,
        query: query, queryAnalysisInSeconds: 0, sourcePath: movie, playbackPath: movie)
    let state = store.audioReferenceMatch
    state.audioPath = query.path; state.videoPath = movie; state.queryInSeconds = 0
    state.showReview(.init(candidates: [.init(offsetFrames: 50, similarity: 0.95, matchingAnchors: 90, coverage: 0.9),
                                        .init(offsetFrames: 80, similarity: 0.81, matchingAnchors: 70, coverage: 0.8)],
                           ambiguous: true, queryDuration: 4, sourceDuration: 10), context: context, sourceDuration: 10)
    state.preview()
}

@main @MainActor private enum AudioMatchPreviewRegression {
    static func main() async throws {
        setbuf(stdout, nil)
        _ = NSApplication.shared
        guard let movie = ProcessInfo.processInfo.environment["KOSA_MATCH_PREVIEW_MOVIE"] else { throw PreviewRegressionFailure(message: "Missing private movie") }
        let tracks = try await AVURLAsset(url: URL(fileURLWithPath: movie)).loadTracks(withMediaType: .audio)
        guard tracks.isEmpty else { throw PreviewRegressionFailure(message: "Fixture must have no audio track") }
        let namespace = "pl.kosa.KosaEdit.tests.MatchPreview." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: namespace) else { throw PreviewRegressionFailure(message: "Missing private preferences") }
        defer { defaults.removePersistentDomain(forName: namespace) }
        let store = AppStore(preferences: UserPreferencesStore(defaults: defaults), initialProject: previewRegressionProject())
        store.sceneID = store.project.scenes[0].id; store.mediaMuted = true
        var checks = 0
        func check(_ title: String, _ condition: Bool) throws {
            checks += 1
            guard condition else { throw PreviewRegressionFailure(message: title) }
            print("PASS " + title)
        }
        let root = NSHostingView(rootView: AudioReferenceMatchView(state: store.audioReferenceMatch, initiallyExpanded: true).environmentObject(store))
        root.sizingOptions = []; root.frame = .init(x: 0, y: 0, width: 680, height: 1000)
        let window = MatchPreviewWindow(contentRect: root.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.appearance = NSAppearance(named: .darkAqua); window.contentView = root
        matchPreviewPump(root, window: window)
        try check("fixture stays physically invisible", !window.physicallyVisible)
        try check("private reference has no audio device playback path", tracks.isEmpty && store.mediaMuted)
        var focusedNativeAVKitButton = false
        for cycle in 0..<24 {
            previewRegressionReview(store, movie: movie)
            matchPreviewPump(root, window: window, iterations: 4)
            try check("mounted candidate has real paused muted AVPlayerItem \(cycle)", store.audioReferenceMatch.previewPlayer?.currentItem != nil && store.audioReferenceMatch.previewPlayer?.isMuted == true && store.audioReferenceMatch.previewPlayer?.rate == 0)
            if let player = store.audioReferenceMatch.previewPlayer {
                try check("real mounted video item is ready before teardown \(cycle)", await matchPreviewItemReady(player, host: root, window: window))
            }
            let playerViews = matchPreviewDescendants(root).filter { $0 is AVPlayerView }
            #if !KOSA_PREVIEW_BASELINE
            let mountedLayers = matchPreviewDescendants(root).compactMap { $0 as? AudioMatchPreviewView.LayerView }
            try check("fixed native surface binds the actual candidate player \(cycle)", mountedLayers.count == 1 && mountedLayers.first?.playerLayer.player === store.audioReferenceMatch.previewPlayer)
            try check("fixed native surface cannot enter the key view chain \(cycle)", mountedLayers.allSatisfy { !$0.acceptsFirstResponder && !$0.canBecomeKeyView })
            try check("mounted player layer has a real backing layer \(cycle)", mountedLayers.allSatisfy { $0.playerLayer.superlayer != nil && $0.playerLayer.frame == $0.bounds })
            try check("fixed candidate has no AVKit desktop control descendants \(cycle)", !matchPreviewDescendants(root).contains { String(describing: type(of: $0)).contains("AVDesktop") })
            #endif
            #if KOSA_PREVIEW_BASELINE
            try check("baseline actually mounts AVPlayerView \(cycle)", !playerViews.isEmpty)
            #else
            try check("fixed candidate contains no AVPlayerView \(cycle)", playerViews.isEmpty)
            #endif
            focusedNativeAVKitButton = exerciseMatchPreviewKeyLoop(root, window: window) || focusedNativeAVKitButton
            switch cycle % 4 {
            case 0:
                let beforeShots = store.project.scenes[0].shots, beforeFrame = store.frame
                try check("Apply is valid while preview is mounted \(cycle)", store.canApplyReferenceAudioMatch(store.audioReferenceMatch))
                try check("actual mounted Apply succeeds \(cycle)", store.applyReferenceAudioMatch(store.audioReferenceMatch))
                matchPreviewPump(root, window: window, iterations: 4)
                try check("Apply preserves timeline and removes preview \(cycle)", store.project.scenes[0].shots == beforeShots && store.frame == beforeFrame && store.audioReferenceMatch.previewPlayer == nil)
                #if !KOSA_PREVIEW_BASELINE
                try check("mounted Apply dismantle unbinds the retained native layer \(cycle)", mountedLayers.allSatisfy { $0.playerLayer.player == nil })
                #endif
                store.undo(); store.mediaPlayer?.pause(); store.mediaPlayer = nil
            case 1:
                store.audioReferenceMatch.selectedCandidateID = 80; store.audioReferenceMatch.cancelPreview()
                matchPreviewPump(root, window: window, iterations: 4)
                try check("candidate replacement dismantles while mounted \(cycle)", store.audioReferenceMatch.previewPlayer == nil)
                store.audioReferenceMatch.selectedCandidateID = store.audioReferenceMatch.result?.candidates.last?.id
                store.audioReferenceMatch.preview(); matchPreviewPump(root, window: window)
                try check("candidate can reopen after dismantle \(cycle)", store.audioReferenceMatch.previewPlayer?.currentItem != nil)
                store.audioReferenceMatch.cancelPreview()
            case 2:
                store.audioReferenceMatch.invalidate(); matchPreviewPump(root, window: window, iterations: 4)
                try check("invalidation removes mounted preview \(cycle)", store.audioReferenceMatch.previewPlayer == nil && store.audioReferenceMatch.result == nil)
            default:
                store.documentSessionID = UUID(); matchPreviewPump(root, window: window, iterations: 4)
                try check("document replacement removes mounted preview \(cycle)", store.audioReferenceMatch.previewPlayer == nil && store.audioReferenceMatch.context == nil)
            }
            _ = exerciseMatchPreviewKeyLoop(root, window: window)
            try check("teardown leaves private window invisible \(cycle)", !window.physicallyVisible)
        }
        #if !KOSA_PREVIEW_BASELINE
        let directLayer = AudioMatchPreviewView.LayerView(frame: .init(x: 0, y: 0, width: 320, height: 180))
        let directA = AVPlayer(url: URL(fileURLWithPath: movie)), directB = AVPlayer(url: URL(fileURLWithPath: movie))
        directA.isMuted = true; directB.isMuted = true
        directLayer.bind(directA); directLayer.layoutSubtreeIfNeeded()
        try check("direct layer attach uses the actual private AVPlayerItem", directLayer.playerLayer.player === directA && directA.currentItem != nil)
        try check("direct surface installs the AVPlayerLayer inside its backing layer", directLayer.playerLayer.superlayer != nil)
        try check("direct surface never contains AVPlayerView or AVDesktopButton", !matchPreviewDescendants(directLayer).contains { $0 is AVPlayerView || String(describing: type(of: $0)).contains("AVDesktop") })
        try check("direct layer is excluded from native first responder traversal", !directLayer.acceptsFirstResponder && !directLayer.canBecomeKeyView)
        directLayer.setFrameSize(.init(width: 480, height: 270)); directLayer.layoutSubtreeIfNeeded()
        try check("layer resize follows its bounds without implicit animation", directLayer.playerLayer.frame == directLayer.bounds && directLayer.playerLayer.animationKeys()?.isEmpty != false)
        directLayer.bind(directB)
        try check("direct player replacement releases the preceding surface binding", directLayer.playerLayer.player === directB && directA.rate == 0)
        AudioMatchPreviewView.Surface.dismantleNSView(directLayer, coordinator: ())
        try check("direct representable dismantle clears the player binding", directLayer.playerLayer.player == nil)
        AudioMatchPreviewView.Surface.dismantleNSView(directLayer, coordinator: ())
        try check("repeated dismantle is harmless", directLayer.playerLayer.player == nil)
        directLayer.bind(directA)
        try check("native surface can reattach after dismantle", directLayer.playerLayer.player === directA)
        directLayer.bind(nil)
        var previewPublications = 0
        let subscription = store.audioReferenceMatch.objectWillChange.sink { previewPublications += 1 }
        store.audioReferenceMatch.cancelPreview(); let afterFirstCancel = previewPublications
        store.audioReferenceMatch.cancelPreview()
        try check("already cleared preview cancellation does not republish during teardown", previewPublications == afterFirstCancel)
        store.audioReferenceMatch.pausePreview()
        try check("onDisappear pause does not publish into the view graph", previewPublications == afterFirstCancel)
        subscription.cancel()
        #endif
        previewRegressionReview(store, movie: movie); matchPreviewPump(root, window: window)
        _ = exerciseMatchPreviewKeyLoop(root, window: window)
        #if !KOSA_PREVIEW_BASELINE
        let retainedPausedPlayer = store.audioReferenceMatch.previewPlayer
        let retainedReview = store.audioReferenceMatch.result
        #endif
        window.contentView = nil
        matchPreviewPump(root, window: window)
        #if !KOSA_PREVIEW_BASELINE
        try check("section dismissal preserves the same paused player and review", store.audioReferenceMatch.previewPlayer === retainedPausedPlayer && retainedPausedPlayer?.rate == 0 && store.audioReferenceMatch.result == retainedReview)
        window.contentView = root; matchPreviewPump(root, window: window)
        let reopenedLayer = matchPreviewDescendants(root).compactMap { $0 as? AudioMatchPreviewView.LayerView }.first
        try check("reopening binds the same paused player without recreating AVKit controls", reopenedLayer?.playerLayer.player === retainedPausedPlayer && !window.physicallyVisible)
        #else
        window.contentView = root; matchPreviewPump(root, window: window)
        #endif
        store.audioReferenceMatch.invalidate()
        root.rootView = AudioReferenceMatchView(state: store.audioReferenceMatch, initiallyExpanded: true).environmentObject(store)
        matchPreviewPump(root, window: window)
        try check("explicit invalidation removes reopened preview", store.audioReferenceMatch.previewPlayer == nil && !window.physicallyVisible)
        window.contentView = nil; window.close(); store.shutdown()
        #if !KOSA_PREVIEW_BASELINE
        checks += try await runBatchAudioMatchRegressions(movie: movie)
        #endif
        print("Native AVKit button became first responder: \(focusedNativeAVKitButton)")
        #if KOSA_PREVIEW_BASELINE
        print("BASELINE SURVIVED hidden-window sequence; this does not invalidate the user's real crash report")
        #endif
        print("Audio match preview regression: \(checks) passed, 0 failed")
    }
}
