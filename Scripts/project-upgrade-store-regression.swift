import Foundation

@MainActor func runProjectUpgradeStoreRegression(test: (String, @MainActor () throws -> Void) -> Void,
                                                testAsync: (String, @MainActor () async throws -> Void) async -> Void) async {
    test("network role configuration survives project settings and revocation refreshes the director link") {
        let store = AppStore(initialProject: .demo())
        defer { store.flushRecovery() }
        store.networkAccess.operatorGrants = [.init(label: "CAM 2", sourceID: 2)]
        store.networkAccess.allowLegacyControl = false
        store.persistProjectConfiguration(markDirty: false)
        let configuration = try ProjectApplicationConfiguration.decode(store.project.applicationSettings!)
        guard configuration.networkAccess == store.networkAccess else { throw ProjectIOError.invalid("Network grants were not saved") }
        store.remoteEnabled = true
        let token = NetworkAccessConfiguration.newToken(); store.networkAccess.directorToken = token
        guard URLComponents(string: store.remoteURL)?.queryItems?.first(where: { $0.name == "token" })?.value == token else { throw ProjectIOError.invalid("Director link still uses revoked token") }
    }
    test("media relink is one Undo and rejects a reopened same-UUID document") {
        let store = AppStore(initialProject: .demo())
        defer { store.flushRecovery() }
        store.project.scenes[0].videoClip = .init(path: "/old/Concert.mov", sourceInSeconds: 12, sourceOutSeconds: 17, timelineStartFrame: store.project.scenes[0].startFrame)
        let original = store.project, session = store.documentSessionID, revision = store.projectRevision
        guard store.applyMediaRelinks(["/old/Concert.mov": "/new/Concert.mov"], projectID: original.id, session: session, revision: revision) else { throw ProjectIOError.invalid("Relink rejected") }
        guard store.project.scenes[0].videoClip?.path == "/new/Concert.mov", store.project.scenes[0].videoClip?.sourceInSeconds == 12 else { throw ProjectIOError.invalid("Media timing changed") }
        store.undo()
        guard store.project.scenes[0].videoClip == original.scenes[0].videoClip else { throw ProjectIOError.invalid("Relink cannot be undone") }
        store.documentSessionID = UUID()
        guard !store.applyMediaRelinks(["/old/Concert.mov": "/stale/Concert.mov"], projectID: original.id, session: session, revision: store.projectRevision) else { throw ProjectIOError.invalid("Stale relink edited a new document") }
    }
    func captured(_ store: AppStore, path: String, id: UUID = UUID()) -> PendingRecordedAudioPlacement {
        var status = PCMRecordingStatus(); status.phase = .completed; status.url = URL(fileURLWithPath: path)
        status.sessionID = id; status.sampleRate = 48_000; status.sampleFrames = 48_000; status.channels = 1
        status.firstSampleAnchor = .init(framePosition: 90_000, hostUptime: 100, frameRate: store.project.frameRate, clock: "LTC locked")
        return .init(id: id, status: status, projectID: store.project.id,
                     documentSessionID: store.documentSessionID, frameRate: store.project.frameRate)
    }
    test("archive-only relink is one Undo and Redo for queued and latest recording paths") {
        let store = AppStore(initialProject: .demo()); defer { store.flushRecovery() }
        let capture = captured(store, path: "/old/archive-only.wav")
        store.audioRecording.placementQueue = [capture]; store.audioRecording.lastCompletedPlacement = capture
        let unchanged = store.project.scenes
        guard store.applyMediaRelinks(["/old/archive-only.wav": "/new/archive-only.wav"], projectID: store.project.id,
                                    session: store.documentSessionID, revision: store.projectRevision) else { throw ProjectIOError.invalid("Archive relink rejected") }
        guard store.audioRecording.archivedPendingPlacements.first?.path == "/new/archive-only.wav",
              store.audioRecording.archivedLastPlacement?.path == "/new/archive-only.wav" else { throw ProjectIOError.invalid("Runtime archive paths were not relinked") }
        store.undo()
        let undone = try ProjectApplicationConfiguration.decode(store.project.applicationSettings!)
        guard store.project.scenes == unchanged, store.audioRecording.archivedPendingPlacements.first?.path == "/old/archive-only.wav",
              store.audioRecording.archivedLastPlacement?.path == "/old/archive-only.wav",
              undone.pendingAudioPlacements?.first?.path == "/old/archive-only.wav",
              undone.lastRecordedAudioPlacement?.path == "/old/archive-only.wav" else { throw ProjectIOError.invalid("Archive-only Undo left rewritten paths") }
        store.redo()
        guard store.audioRecording.archivedPendingPlacements.first?.path == "/new/archive-only.wav",
              store.audioRecording.archivedLastPlacement?.path == "/new/archive-only.wav",
              store.audioRecording.archivedPendingPlacements.first?.firstSampleAnchor == capture.status.firstSampleAnchor else { throw ProjectIOError.invalid("Archive-only Redo lost paths or TC coordinates") }
    }
    test("mixed scene and recording relink undo and redo together without changing source timing") {
        let store = AppStore(initialProject: .demo()); defer { store.flushRecovery() }
        let capture = captured(store, path: "/old/mixed.wav")
        store.audioRecording.lastCompletedPlacement = capture
        store.project.scenes[0].audioClip = .init(path: "/old/mixed.wav", sourceInSeconds: 12, sourceOutSeconds: 17, timelineStartFrame: store.project.scenes[0].startFrame)
        let before = store.project.scenes[0].audioClip
        guard store.applyMediaRelinks(["/old/mixed.wav": "/new/mixed.wav"], projectID: store.project.id,
                                     session: store.documentSessionID, revision: store.projectRevision) else { throw ProjectIOError.invalid("Mixed relink rejected") }
        store.undo()
        guard store.project.scenes[0].audioClip == before, store.audioRecording.archivedLastPlacement?.path == "/old/mixed.wav" else { throw ProjectIOError.invalid("Mixed Undo split scene and recording paths") }
        store.redo()
        guard store.project.scenes[0].audioClip?.path == "/new/mixed.wav", store.project.scenes[0].audioClip?.sourceInSeconds == 12,
              store.project.scenes[0].audioClip?.sourceOutSeconds == 17, store.audioRecording.archivedLastPlacement?.path == "/new/mixed.wav" else { throw ProjectIOError.invalid("Mixed Redo lost timing or recording path") }
    }
    test("archive relink history preserves newer recordings queue order and current connection settings") {
        let store = AppStore(initialProject: .demo()); defer { store.flushRecovery() }
        let first = captured(store, path: "/old/first.wav")
        store.audioRecording.placementQueue = [first]; store.audioRecording.lastCompletedPlacement = first
        guard store.applyMediaRelinks(["/old/first.wav": "/new/first.wav"], projectID: store.project.id,
                                    session: store.documentSessionID, revision: store.projectRevision) else { throw ProjectIOError.invalid("Initial archive relink rejected") }
        let newer = captured(store, path: "/recordings/newer.wav")
        store.audioRecording.placementQueue.append(newer); store.audioRecording.lastCompletedPlacement = newer
        store.host = "10.20.30.40"; store.remoteToken = "newer-connection-token-12345678"
        let director = NetworkAccessConfiguration.newToken(); store.networkAccess.directorToken = director
        store.persistProjectConfiguration(markDirty: false)
        store.undo()
        let undone = try ProjectApplicationConfiguration.decode(store.project.applicationSettings!)
        guard store.audioRecording.placementQueue.map(\.id) == [first.id, newer.id],
              store.audioRecording.archivedPendingPlacements.map(\.path) == ["/old/first.wav", "/recordings/newer.wav"],
              store.audioRecording.lastCompletedPlacement?.id == newer.id,
              undone.pendingAudioPlacements?.map(\.path) == ["/old/first.wav", "/recordings/newer.wav"],
              undone.lastRecordedAudioPlacement?.id == newer.id,
              undone.switcherHost == "10.20.30.40", undone.accessToken == "newer-connection-token-12345678",
              undone.networkAccess.directorToken == director else { throw ProjectIOError.invalid("Undo overwrote newer recording or current connection settings") }
        store.redo()
        let redone = try ProjectApplicationConfiguration.decode(store.project.applicationSettings!)
        guard store.audioRecording.archivedPendingPlacements.map(\.path) == ["/new/first.wav", "/recordings/newer.wav"],
              store.audioRecording.lastCompletedPlacement?.id == newer.id,
              redone.lastRecordedAudioPlacement?.path == "/recordings/newer.wav",
              redone.switcherHost == "10.20.30.40", redone.networkAccess.directorToken == director else { throw ProjectIOError.invalid("Redo replaced newer recording or connection settings") }
    }
    await testAsync("restoring project history preserves current file and credentials and can be undone") {
        let store = AppStore(initialProject: .demo()), file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".kosaedit")
        defer { store.flushRecovery(); try? FileManager.default.removeItem(at: file) }
        var old = store.project; old.name = "Recovered earlier edit"; old.scenes.removeLast(); try ProjectIO.save(old, to: file)
        store.project.sources.append(.init(id: 20, inputID: 20, name: "Temporary source"))
        store.sceneID = store.project.scenes.last?.id; store.selectedSourceID = 20
        let original = store.project, token = store.remoteToken
        let document = FileManager.default.temporaryDirectory.appendingPathComponent("Current.kosaedit"); store.documentURL = document
        store.restoreProjectHistory(file)
        let deadline = ProcessInfo.processInfo.systemUptime + 3
        while store.project.name != old.name, ProcessInfo.processInfo.systemUptime < deadline { try await Task.sleep(nanoseconds: 10_000_000) }
        guard store.project.name == old.name, store.documentURL == document, store.remoteToken == token, store.dirty, store.sceneID == old.scenes.first?.id, store.source(store.selectedSourceID) != nil else { throw ProjectIOError.invalid("History restore lost document state") }
        store.undo()
        guard store.project.name == original.name else { throw ProjectIOError.invalid("History restore cannot be undone") }
    }
}
