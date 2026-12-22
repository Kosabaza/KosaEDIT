import Foundation

private actor ReferenceInspectionGate {
    private var continuation: CheckedContinuation<Void, Never>?
    private(set) var started = false
    func wait() async {
        started = true
        await withCheckedContinuation { continuation = $0 }
    }
    func release() { continuation?.resume(); continuation = nil }
}

@MainActor private extension AppStore {
    func invalidateReferenceInspectionLoadForTests() { mediaLoadToken = UUID() }
}

@MainActor private func referenceInspectionFixture() throws -> (AppStore, URL, MediaInspectionCacheKey) {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-inspection-\(UUID().uuidString).mov")
    try Data("Immutable metadata fixture".utf8).write(to: file)
    guard let identity = MediaInspectionFileIdentity.read(file) else { throw AppStoreTestFailure("Missing metadata fixture identity") }
    let key = MediaInspectionCacheKey(file: identity, probe: MediaToolLocator.url("ffprobe").flatMap(MediaInspectionFileIdentity.read))
    let store = recordingStore()
    store.project.scenes[0].videoClip = .init(path: file.path, timelineStartFrame: 100)
    store.mediaMetadata = .init(durationSeconds: 999, inspectionSource: "Current load")
    store.mediaDuration = 999; store.mediaMessage = "Current load status"
    return (store, file, key)
}

@MainActor private func holdReferenceInspection(_ file: URL, key: MediaInspectionCacheKey) async throws -> (ReferenceInspectionGate, Task<MediaInspection, Never>) {
    let gate = ReferenceInspectionGate()
    let task = Task {
        await MediaInspectionCache.shared.inspect(key: key, url: file, probe: nil) {
            await gate.wait()
            return .init(metadata: .init(durationSeconds: 5, videoFrameRate: 25, codec: "h264", inspectionSource: "Completed fixture"),
                         nativePlayable: true, diagnostic: "Completed fixture status", audioTrackCount: 1)
        }
    }
    for _ in 0..<200 {
        if await gate.started { return (gate, task) }
        try await Task.sleep(nanoseconds: 1_000_000)
    }
    throw AppStoreTestFailure("Metadata inspection gate did not begin")
}

private extension MediaInspectionCache {
    func referenceSubscriberCountForTests(_ key: MediaInspectionCacheKey) -> Int {
        guard let id = inFlight[key] else { return 0 }; return jobs[id]?.subscribers.count ?? 0
    }
}

@MainActor func runReferenceInspectionStoreRegressions(testAsync: (String, @MainActor () async throws -> Void) async -> Void) async {
    await testAsync("old media inspection cannot publish into another project retaining song UUID and file") {
        let (store, file, key) = try referenceInspectionFixture()
        defer { try? FileManager.default.removeItem(at: file) }
        let (gate, worker) = try await holdReferenceInspection(file, key: key)
        var delivered = false
        store.inspectReferenceMedia(file.path) { _ in delivered = true }
        store.project.id = UUID()
        await gate.release(); _ = await worker.value
        try await Task.sleep(nanoseconds: 20_000_000)
        try require(store.mediaInspecting && !delivered && store.mediaDuration == 999 && store.mediaMetadata?.inspectionSource == "Current load"
                    && store.mediaMessage == "Current load status" && !store.mediaNativePlayable, "Stale task mutated the replacement project's metadata or status")
        store.flushRecovery()
    }
    await testAsync("old media inspection cannot publish after the same project begins a new media load") {
        let (store, file, key) = try referenceInspectionFixture()
        defer { try? FileManager.default.removeItem(at: file) }
        let (gate, worker) = try await holdReferenceInspection(file, key: key)
        var delivered = false
        store.inspectReferenceMedia(file.path) { _ in delivered = true }
        store.invalidateReferenceInspectionLoadForTests()
        await gate.release(); _ = await worker.value
        try await Task.sleep(nanoseconds: 20_000_000)
        try require(store.mediaInspecting && !delivered && store.mediaDuration == 999 && store.mediaMetadata?.inspectionSource == "Current load"
                    && store.mediaMessage == "Current load status" && !store.mediaNativePlayable, "Old same-project load overwrote the current inspection")
        store.flushRecovery()
    }
    await testAsync("current media inspection completes and clears only its own status") {
        let (store, file, key) = try referenceInspectionFixture()
        defer { try? FileManager.default.removeItem(at: file) }
        let (gate, worker) = try await holdReferenceInspection(file, key: key)
        var delivered = false
        store.inspectReferenceMedia(file.path) { result in delivered = result.audioTrackCount == 1 }
        await gate.release(); _ = await worker.value
        for _ in 0..<200 where !delivered { try await Task.sleep(nanoseconds: 1_000_000) }
        try require(!store.mediaInspecting && delivered && store.mediaDuration == 5 && store.mediaMetadata?.inspectionSource == "Completed fixture"
                    && store.mediaMessage == "Completed fixture status" && store.mediaNativePlayable, "Current task did not publish its coherent result")
        store.flushRecovery()
    }
    await testAsync("a superseded reference load promptly detaches its inspection subscriber without cancelling another owner") {
        let (store, file, key) = try referenceInspectionFixture()
        defer { try? FileManager.default.removeItem(at: file) }
        let (gate, worker) = try await holdReferenceInspection(file, key: key)
        store.inspectReferenceMedia(file.path)
        for _ in 0..<200 {
            if await MediaInspectionCache.shared.referenceSubscriberCountForTests(key) == 2 { break }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        let subscribed = await MediaInspectionCache.shared.referenceSubscriberCountForTests(key)
        store.invalidateReferenceInspectionLoadForTests()
        for _ in 0..<200 {
            if await MediaInspectionCache.shared.referenceSubscriberCountForTests(key) == 1 { break }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        let remaining = await MediaInspectionCache.shared.referenceSubscriberCountForTests(key)
        await gate.release(); let result = await worker.value
        try require(subscribed == 2 && remaining == 1 && store.referenceInspectionTask == nil && result.nativePlayable,
                    "UI invalidation kept obsolete inspection work or cancelled another subscriber")
        store.flushRecovery()
    }
    await testAsync("editing video trim while inspection is pending retains the current file's metadata") {
        let (store, file, key) = try referenceInspectionFixture()
        defer { try? FileManager.default.removeItem(at: file) }
        let (gate, worker) = try await holdReferenceInspection(file, key: key)
        var delivered = false
        store.inspectReferenceMedia(file.path) { _ in delivered = true }
        store.project.scenes[0].videoClip?.sourceInSeconds = 2
        await gate.release(); _ = await worker.value
        for _ in 0..<200 where !delivered { try await Task.sleep(nanoseconds: 1_000_000) }
        try require(delivered && !store.mediaInspecting && store.mediaDuration == 5 && store.scene?.effectiveVideoClip?.sourceInSeconds == 2,
                    "A valid trim edit discarded the metadata or left the inspection pending")
        store.flushRecovery()
    }
}
