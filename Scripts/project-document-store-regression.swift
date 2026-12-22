@MainActor private func waitForDocument(_ store: AppStore) async throws {
    for _ in 0..<500 {
        if !store.projectDocumentActivity.isBusy { return }
        try await Task.sleep(nanoseconds: 10_000_000)
    }
    throw AppStoreTestFailure("Document operation timed out")
}

@MainActor func runProjectDocumentStoreRegressions(testAsync: (String, @MainActor () async throws -> Void) async -> Void) async {
    await testAsync("async open has explicit progress and a final filename with project counts") {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-document-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        var project = preferencesProject(); project.name = "Loaded title"
        let url = folder.appendingPathComponent("Opened.kosaedit"); try ProjectIO.save(project, to: url)
        let store = AppStore(initialProject: .demo()); store.openProjectFile(url)
        try require(store.projectDocumentActivity == .opening && !store.canEdit && store.projectDocumentMessage.contains("Opened.kosaedit"), "Opening is not visible or editing remained enabled")
        try await waitForDocument(store)
        try require(store.project.id == project.id && store.documentURL == url && store.documentDisplayName == "Opened.kosaedit" && store.projectDocumentActivity == .opened && !store.dirty, "Open did not install the requested document")
        try require(store.projectDocumentMessage.contains(String(project.scenes.count)) && store.projectDocumentBannerVisible, "Completion confirmation missing")
        store.flushRecovery()
    }
    await testAsync("cancelled asynchronous open cannot install its late result") {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-cancel-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("Cancelled.kosaedit"); try ProjectIO.save(preferencesProject(), to: url)
        let store = AppStore(initialProject: .demo()), before = store.project
        store.openProjectFile(url); store.cancelProjectOpening()
        try await Task.sleep(nanoseconds: 100_000_000)
        try require(store.project == before && store.documentURL == nil && store.projectDocumentActivity == .idle && store.canEdit, "Late result replaced cancelled document")
    }
    await testAsync("failed background open preserves the active document and settings") {
        let store = AppStore(initialProject: .demo()), before = store.project, host = store.host, token = store.remoteToken
        store.openProjectFile(URL(fileURLWithPath: "/tmp/kosa-does-not-exist-\(UUID().uuidString).kosaedit"))
        try await waitForDocument(store)
        try require(store.project == before && store.host == host && store.remoteToken == token && store.documentURL == nil && store.projectDocumentActivity == .failed && store.errorMessage != nil, "Failed open partly replaced project")
    }
    await testAsync("a changed setting during background open is preserved instead of being overwritten") {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-change-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("Candidate.kosaedit"); try ProjectIO.save(preferencesProject(), to: url)
        let store = AppStore(initialProject: .demo()), originalID = store.project.id
        store.openProjectFile(url); store.host = "192.0.2.90"
        try await waitForDocument(store)
        try require(store.project.id == originalID && store.host == "192.0.2.90" && store.dirty && store.projectDocumentActivity == .failed, "Background result overwrote a newer setting")
        store.flushRecovery()
    }
    await testAsync("the shared load entry point cannot replace an active rehearsal recording") {
        let store = AppStore(initialProject: .demo()), before = store.project
        store.recording = true
        store.load(URL(fileURLWithPath: "/tmp/kosa-unused-recording-gate.kosaedit"))
        try require(store.project == before && store.projectDocumentActivity == .idle && store.recording, "load bypassed the normal Open recording gate")
    }
    await testAsync("load returns before installation and rejects a changed document session with the same project ID") {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-load-session-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("Candidate.kosaedit"); try ProjectIO.save(preferencesProject(), to: url)
        let store = AppStore(initialProject: .demo()), before = store.project
        store.load(url)
        try require(store.project == before && store.projectDocumentActivity == .opening, "load performed document IO/installation synchronously")
        store.documentSessionID = UUID()
        try await waitForDocument(store)
        try require(store.project == before && store.documentURL == nil && store.projectDocumentActivity == .failed, "Stale reader replaced another session of the same project")
    }
    await testAsync("startup restoration remains asynchronous and restores the remembered song and playhead after installation") {
        let suite = "pl.kosa.KosaEdit.tests.AsyncStartup." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!, folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: folder) }
        let preferences = UserPreferencesStore(defaults: defaults), project = preferencesProject(), url = folder.appendingPathComponent("Last.kosaedit")
        try ProjectIO.save(project, to: url); preferences.remember(url, sceneID: project.scenes[1].id, frame: 350)
        let store = AppStore(preferences: preferences, initialProject: .demo()), before = store.project
        store.restoreLastSessionIfNeeded()
        try require(store.project == before && store.projectDocumentActivity == .opening, "Startup blocked on document loading")
        try await waitForDocument(store)
        try require(store.project.id == project.id && store.sceneID == project.scenes[1].id && store.frame == 350, "Deferred startup installation lost the saved song/playhead")
        try require(preferences.recentProjects.first?.frame == 350 && !store.dirty && !store.playing && !store.isArmed, "Startup changed transport or persisted the temporary initial playhead")
    }
    await testAsync("cancelled startup cannot restore its late playhead into a subsequently opened document") {
        let suite = "pl.kosa.KosaEdit.tests.CancelStartup." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!, folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: folder) }
        let preferences = UserPreferencesStore(defaults: defaults), startup = preferencesProject(), startupURL = folder.appendingPathComponent("Startup.kosaedit")
        var explicit = preferencesProject(); explicit.name = "Explicit replacement"
        let explicitURL = folder.appendingPathComponent("Explicit.kosaedit")
        try ProjectIO.save(startup, to: startupURL); try ProjectIO.save(explicit, to: explicitURL)
        preferences.remember(startupURL, sceneID: startup.scenes[1].id, frame: 350)
        let store = AppStore(preferences: preferences, initialProject: .demo())
        store.restoreLastSessionIfNeeded(); store.cancelProjectOpening(); store.openProjectFile(explicitURL)
        try await waitForDocument(store)
        try require(store.project.id == explicit.id && store.sceneID == explicit.scenes[0].id && store.frame == 100 && store.documentURL == explicitURL, "Cancelled startup applied its old scene/playhead to another document")
    }
    await testAsync("recovery reads asynchronously and cancelled recovery cannot publish an unsaved replacement") {
        let store = AppStore(initialProject: .demo()), before = store.project, url = store.testRecoveryURL
        var recovered = preferencesProject(); recovered.name = "Recovery candidate"
        try ProjectIO.save(recovered, to: url); defer { try? FileManager.default.removeItem(at: url) }
        store.restoreRecovery()
        try require(store.project == before && store.projectDocumentActivity == .opening, "Recovery read or replaced the active document synchronously")
        store.cancelProjectOpening()
        try await Task.sleep(nanoseconds: 100_000_000)
        try require(store.project == before && !store.dirty && store.documentURL == nil && store.projectDocumentActivity == .idle, "Cancelled recovery published a late snapshot")
        store.restoreRecovery(); try await waitForDocument(store)
        try require(store.project.id == recovered.id && store.project.name == recovered.name && store.documentURL == nil && store.dirty, "Valid async recovery was not installed as unsaved content")
        store.flushRecovery()
    }
    await testAsync("background save preserves later edits and reports a saved snapshot") {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-save-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = AppStore(initialProject: .demo()); store.documentURL = folder.appendingPathComponent("Saved.kosaedit")
        store.mutate { $0.name = "Saved snapshot" }; store.save()
        try require(store.projectDocumentActivity == .saving, "Saving status missing")
        store.mutate { $0.name = "Newer unsaved edit" }
        try await waitForDocument(store)
        let onDisk = try ProjectIO.load(from: store.documentURL!)
        try require(onDisk.name == "Saved snapshot" && store.project.name == "Newer unsaved edit" && store.dirty && store.projectDocumentActivity == .saved, "Save discarded later edits or cleared dirty")
        try require(store.projectDocumentMessage == store.tr("Snapshot saved. Newer changes still need saving."), "Snapshot result is misleading")
        store.save(); try await waitForDocument(store)
        let latest = try ProjectIO.load(from: store.documentURL!)
        try require(latest.name == "Newer unsaved edit" && !store.dirty, "Second save did not capture latest edit")
        store.flushRecovery()
    }
    await testAsync("a failed save keeps edits in memory and leaves the existing project file untouched") {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-save-fail-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = AppStore(initialProject: .demo()); let url = folder.appendingPathComponent("Good.kosaedit")
        try ProjectIO.save(store.project, to: url); let bytes = try Data(contentsOf: url)
        store.documentURL = url; store.mutate { $0.scenes[0].durationFrames = -1 }; store.save()
        try await waitForDocument(store)
        try require(store.dirty && store.project.scenes[0].durationFrames == -1 && store.projectDocumentActivity == .failed && store.errorMessage != nil, "Failed save lost in-memory changes")
        let preserved = try Data(contentsOf: url)
        try require(preserved == bytes, "Failed save replaced valid file")
        store.flushRecovery()
    }
}
