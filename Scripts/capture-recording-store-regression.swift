// Real AppStore launch gates and callbacks with an inert capture controller.
// No save panel, permission request, capture device or user window is opened.
@MainActor private func captureRecordingFixture() -> AppStore {
    let store = recordingStore()
    store.captureSources = [.init(id: "avfoundation:offline-camera", name: "Offline camera", backend: .avFoundation)]
    store.captureSourceID = "avfoundation:offline-camera"; store.captureAudioDeviceID = ""
    store.captureActive = true
    return store
}
@MainActor private func waitForCaptureLaunch(_ store: AppStore, count: Int) async throws {
    for _ in 0..<200 where store.fakeCapture.recordedLaunches.count < count || store.captureRecordingBusy {
        try await Task.sleep(nanoseconds: 5_000_000)
    }
    try require(store.fakeCapture.recordedLaunches.count == count && !store.captureRecordingBusy, "Inert recording launch did not complete")
}
@MainActor private func captureRecordingDrain() async {
    await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
    await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
}
@MainActor private func captureStopImage(_ byte: UInt8) throws -> CGImage {
    let data = Data(repeating: byte, count: 4 * 4 * 4)
    guard let provider = CGDataProvider(data: data as CFData),
          let image = CGImage(width: 4, height: 4, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 16,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                              provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { throw AppStoreTestFailure("Cannot create private capture image") }
    return image
}
@MainActor private func waitForCaptureStopGate(_ gate: CaptureStopGate) async throws {
    for _ in 0..<200 where !gate.hasEntered { try await Task.sleep(nanoseconds: 5_000_000) }
    try require(gate.hasEntered, "Inert capture stop did not reach its controlled worker gate")
}
@MainActor private func waitForCaptureStop(_ store: AppStore, count: Int) async throws {
    for _ in 0..<200 where store.fakeCapture.stopCount < count { try await Task.sleep(nanoseconds: 5_000_000) }
    try require(store.fakeCapture.stopCount >= count, "Inert capture stop did not complete")
    // The serial worker barrier guarantees its earlier Main completion was
    // delivered, so a stale-state assertion cannot pass by checking too early.
    await store.drainCaptureControlForTest()
}
@MainActor func runCaptureRecordingStoreRegressions(
    test: (String, @MainActor () throws -> Void) -> Void,
    testAsync: (String, @MainActor () async throws -> Void) async -> Void
) async {
    test("Capture video-only readiness does not require a configured microphone") {
        let store = captureRecordingFixture()
        try require(!store.captureHasAudio && !store.captureRecordingIncludesAudio && store.canStartCaptureRecording,
                    "Camera capture still disables recording without audio")
        store.captureBusy = true; try require(!store.canStartCaptureRecording, "Capture transition accepted a recording launch")
        store.captureBusy = false; store.captureRecordingBusy = true
        try require(!store.canStartCaptureRecording, "Repeated recording launch was accepted")
        store.captureRecordingBusy = false; store.captureActive = false
        try require(!store.canStartCaptureRecording, "Stopped capture advertised recording readiness")
    }
    test("Capture chosen and embedded audio stays required unless explicitly disabled") {
        let store = captureRecordingFixture(); store.captureAudioDeviceID = "offline-microphone"
        try require(store.captureRecordingIncludesAudio && store.canStartCaptureRecording, "Chosen audio omitted from recording mode")
        store.project.settings.captureRecording.audioChannels = .none
        try require(!store.captureRecordingIncludesAudio && store.canStartCaptureRecording, "Explicit video-only could not record")
        store.captureAudioDeviceID = ""; store.captureSources = [.init(id: "decklink:offline", name: "Offline card", backend: .deckLink)]
        store.captureSourceID = "decklink:offline"; store.project.settings.captureRecording.audioChannels = .source
        try require(store.captureRecordingIncludesAudio && store.canStartCaptureRecording, "Embedded audio became optional")
    }
    await testAsync("Capture video-only uses the real recording entry point and preserves selected codec") {
        let store = captureRecordingFixture(); store.project.settings.captureRecording.videoCodec = .proRes422
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
        try require(store.startCaptureRecording(to: url), "Launch rejected no audio")
        try require(!store.startCaptureRecording(to: url), "Repeated launch was accepted while busy")
        try await waitForCaptureLaunch(store, count: 1)
        try require(store.fakeCapture.recordedLaunches[0].0 == url && store.fakeCapture.recordedLaunches[0].1.videoCodec == .proRes422,
                    "Real entry point lost destination or encoding settings")
        var status = CaptureRecordingStatus(); status.phase = .recording; status.recordsAudio = false; status.url = url
        store.fakeCapture.emitRecordingStatus(status); await captureRecordingDrain()
        try require(store.captureRecordingStatus == status && !store.canStartCaptureRecording, "Video-only recording status was not published")
    }
    await testAsync("Capture recording entry point preserves an existing file") {
        let store = captureRecordingFixture(), url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
        let bytes = Data("Keep existing capture fixture".utf8); try bytes.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        try require(!store.startCaptureRecording(to: url) && !store.captureRecordingBusy && store.fakeCapture.recordedLaunches.isEmpty,
                    "Existing file reached recording controller")
        let restored = try Data(contentsOf: url); try require(restored == bytes, "Recording replaced existing bytes")
    }
    await testAsync("Capture late recording status and error cannot enter a reopened same-UUID document") {
        let store = captureRecordingFixture(), url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
        try require(store.startCaptureRecording(to: url), "Fixture could not launch")
        try await waitForCaptureLaunch(store, count: 1)
        let projectID = store.project.id; store.documentSessionID = UUID()
        store.captureRecordingStatus = .init(); store.errorMessage = "Replacement document message"
        var delayed = CaptureRecordingStatus(); delayed.phase = .recording; delayed.url = url
        store.fakeCapture.emitRecordingStatus(delayed); store.fakeCapture.emitRecordingError("Old capture failure")
        await captureRecordingDrain()
        try require(store.project.id == projectID && store.captureRecordingStatus.phase == .idle && store.errorMessage == "Replacement document message",
                    "Old recording callback crossed the document epoch")
    }
    await testAsync("Capture normal asynchronous stop clears its own preview and transition state") {
        let store = captureRecordingFixture(), image = try captureStopImage(15)
        store.captureImage = image
        let gate = store.fakeCapture.pauseNextStop(); defer { gate.release() }
        let stops = store.fakeCapture.stopCount; store.toggleCapture()
        try await waitForCaptureStopGate(gate)
        try require(store.captureActive && store.captureBusy && store.captureImage === image, "Stop cleared the preview before its worker completed")
        gate.release(); try await waitForCaptureStop(store, count: stops + 1)
        try require(!store.captureActive && !store.captureBusy && store.captureImage == nil, "Current capture stop failed to clear its own state")
    }
    await testAsync("Capture delayed stop cannot clear a replacement document with the same project UUID") {
        let store = captureRecordingFixture(), image = try captureStopImage(37)
        let gate = store.fakeCapture.pauseNextStop(); defer { gate.release() }
        let stops = store.fakeCapture.stopCount, projectID = store.project.id; store.toggleCapture()
        try await waitForCaptureStopGate(gate)
        // Keep the capture generation unchanged to isolate the document epoch
        // guard rather than accidentally passing because a new generation won.
        store.documentSessionID = UUID(); store.captureActive = true; store.captureBusy = true; store.captureImage = image
        gate.release(); try await waitForCaptureStop(store, count: stops + 1)
        try require(store.project.id == projectID && store.captureActive && store.captureBusy && store.captureImage === image,
                    "Previous document stop cleared current capture state or image")
    }
    await testAsync("Capture delayed stop cannot clear a newer capture generation in the same document") {
        let store = captureRecordingFixture(), image = try captureStopImage(61), sessionID = store.documentSessionID
        let gate = store.fakeCapture.pauseNextStop(); defer { gate.release() }
        let stops = store.fakeCapture.stopCount; store.toggleCapture()
        try await waitForCaptureStopGate(gate)
        // Launch the next inert source through the real Start path while the
        // earlier worker's stop completion is deliberately held back.
        store.captureActive = false; store.captureBusy = false; store.toggleCapture()
        for _ in 0..<200 where !store.captureActive || store.captureBusy { try await Task.sleep(nanoseconds: 5_000_000) }
        try require(store.captureActive && !store.captureBusy, "New inert capture generation failed to start")
        store.captureImage = image
        gate.release(); try await waitForCaptureStop(store, count: stops + 1)
        try require(store.documentSessionID == sessionID && store.captureActive && !store.captureBusy && store.captureImage === image,
                    "Previous generation stop cleared new running capture or preview")
    }
}
