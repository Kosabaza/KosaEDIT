@MainActor private extension AppStore { var protectionTestUndoCount: Int { undoHistory.count } }

@MainActor private func waitForPassword(_ store: AppStore) async throws {
    for _ in 0..<1000 {
        if !store.projectPasswordBusy { return }
        try await Task.sleep(nanoseconds: 10_000_000)
    }
    throw AppStoreTestFailure("Password derivation timed out")
}

@MainActor private func waitForLockFeedback(_ server: RemoteServer, locked: Bool) async throws {
    for _ in 0..<300 {
        if let data = server.lastState,
           let fields = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           fields["projectLocked"] as? Bool == locked { return }
        try await Task.sleep(nanoseconds: 10_000_000)
    }
    throw AppStoreTestFailure("Remote editing-lock feedback was not published")
}

@MainActor func runProjectProtectionStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void,
    testAsync: (String, @MainActor () async throws -> Void) async -> Void) async {
    await testAsync("password creation runs asynchronously and persists a verifier without plaintext") {
        let store = recordingStore(), before = store.project
        store.performProjectPassword(.create, newPassword: "Fixture password 090", confirmation: "Fixture password 090")
        try require(store.projectPasswordBusy && store.project.editProtection == nil, "Password derivation blocked the caller or committed early")
        try await waitForPassword(store)
        let protection = try requireValue(store.project.editProtection, "Password was not created")
        let json = try JSONEncoder().encode(store.project)
        let verified = try protection.verifies(password: "Fixture password 090")
        try require(verified, "Saved verifier rejected correct password")
        try require(!String(decoding: json, as: UTF8.self).contains("Fixture password 090") && store.project.scenes == before.scenes && !store.isProjectLocked && store.dirty, "Credential save changed cues or retained plaintext")
    }
    await testAsync("locked project rejects timing, metadata, camera and Undo edits while transport remains available") {
        let store = recordingStore()
        store.project.editProtection = try ProjectEditProtection.make(password: "Fixture password 090")
        store.selectedShotID = store.project.scenes[0].shots[0].id
        store.lockProject()
        let before = store.project, shot = store.selectedShot!, undo = store.protectionTestUndoCount, disarms = store.fake.disarmRequests
        try require(store.isProjectLocked && !store.canEdit && store.canNavigateTimeline, "Editing lock also disabled transport or failed to lock")
        store.mutate { $0.name = "Forbidden" }; store.deleteShot(); store.undo()
        _ = store.updateShotTitle("Forbidden", shotID: shot.id, sceneID: store.sceneID!, projectID: before.id)
        _ = store.updateShotNotes("Forbidden", shotID: shot.id, sceneID: store.sceneID!, projectID: before.id)
        _ = store.mutateSourceName(1, to: "Forbidden")
        let remoteRename = store.performRemoteCommand(.renameCamera(sourceID: 1, name: "Forbidden"))
        let remoteImport = store.performRemoteCommand(.syncCameraNames([.init(sourceID: 1, name: "Forbidden"), .init(sourceID: 2, name: "Forbidden")]))
        try require(remoteRename == .conflict("Unlock the project before editing.") && remoteImport == .conflict("Unlock the project before editing."), "Companion camera rename/import bypassed the lock")
        store.setManagedRoute(.init(), enabled: false); store.setAllowMacros(true)
        store.toggleRecording()
        try require(store.project == before && store.protectionTestUndoCount == undo && !store.recording && store.fake.disarmRequests == disarms, "An edit bypassed the lock or altered live automation")
        store.seek(121)
        try require(store.fake.seekRequests.last == 121, "Transport could not navigate a locked project")
        store.performProjectPassword(.unlock, currentPassword: "Wrong password")
        try await waitForPassword(store)
        try require(store.isProjectLocked && !store.projectProtectionMessage.isEmpty, "Incorrect password unlocked the project")
        store.performProjectPassword(.unlock, currentPassword: "Fixture password 090")
        try await waitForPassword(store)
        try require(!store.isProjectLocked && store.canEdit && store.project == before, "Correct unlock changed the document")
    }
    await testAsync("change and removal verify current password and survive timeline Undo") {
        let store = recordingStore()
        store.mutate { $0.name = "Undo fixture" }
        store.performProjectPassword(.create, newPassword: "Fixture password 090", confirmation: "Fixture password 090")
        try await waitForPassword(store)
        let original = store.project.editProtection!
        store.undo(); try require(store.project.editProtection == original, "Timeline Undo removed password protection")
        store.redo(); try require(store.project.editProtection == original, "Timeline Redo changed the protection record")
        store.performProjectPassword(.change, currentPassword: "Wrong password", newPassword: "New fixture password", confirmation: "New fixture password")
        try await waitForPassword(store)
        try require(store.project.editProtection == original, "Wrong current password changed the credential")
        store.performProjectPassword(.change, currentPassword: "Fixture password 090", newPassword: "New fixture password", confirmation: "New fixture password")
        try await waitForPassword(store)
        let changed = store.project.editProtection!
        let newVerified = try changed.verifies(password: "New fixture password"), oldVerified = try changed.verifies(password: "Fixture password 090")
        try require(newVerified, "Changed password was not saved")
        try require(!oldVerified, "Old password still unlocked changed protection")
        store.performProjectPassword(.remove, currentPassword: "New fixture password")
        try await waitForPassword(store)
        try require(store.project.editProtection == nil && !store.isProjectLocked, "Password removal failed")
        store.undo(); try require(store.project.editProtection == nil, "Undo resurrected a removed password")
    }
    await testAsync("a password result cannot unlock a replacement project or a renewed session") {
        let store = recordingStore()
        store.project.editProtection = try ProjectEditProtection.make(password: "Fixture password 090")
        store.lockProject()
        store.performProjectPassword(.unlock, currentPassword: "Fixture password 090")
        let credential = store.project.editProtection
        var replacement = store.project; replacement.id = UUID(); replacement.name = "Replacement"
        store.project = replacement
        try await Task.sleep(nanoseconds: 800_000_000)
        try require(store.isProjectLocked && store.project.id == replacement.id && store.project.editProtection == credential && !store.projectPasswordBusy, "Late unlock affected a new project")
        store.performProjectPassword(.unlock, currentPassword: "Fixture password 090")
        store.resetProjectProtectionSession()
        try await Task.sleep(nanoseconds: 800_000_000)
        try require(store.isProjectLocked && !store.projectPasswordBusy, "Late unlock affected a renewed protection session")
    }
    await testAsync("reopening the same protected project requires a fresh unlock") {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-password-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = recordingStore(), url = folder.appendingPathComponent("Protected.kosaedit")
        store.project.editProtection = try ProjectEditProtection.make(password: "Fixture password 090")
        try ProjectIO.save(store.project, to: url)
        store.testLoadAndWait(url); try require(store.isProjectLocked, "Opened protected project was unlocked")
        store.performProjectPassword(.unlock, currentPassword: "Fixture password 090")
        try await waitForPassword(store)
        store.testLoadAndWait(url)
        try require(store.isProjectLocked && !store.canEdit, "Reopen reused a previous unlocked session")
    }
    await testAsync("lock and unlock publish fresh remote status with the clock stopped") {
        let store = recordingStore()
        store.project.editProtection = try ProjectEditProtection.make(password: "Fixture password 090")
        store.toggleRemote(); defer { if store.remoteEnabled { store.toggleRemote() } }
        let server = try requireValue(store.fakeRemote, "Missing inert feedback server")
        try await waitForLockFeedback(server, locked: false)
        store.lockProject(); try await waitForLockFeedback(server, locked: true)
        store.performProjectPassword(.unlock, currentPassword: "Fixture password 090")
        try await waitForPassword(store); try await waitForLockFeedback(server, locked: false)
        try require(!store.playing && !store.ltcActive && !store.isArmed && !server.updatedOnMain, "Lock feedback activated show control or moved encoding onto Main")
    }
    test("mismatched confirmation and active rehearsal recording are rejected before locking") {
        let store = recordingStore()
        store.performProjectPassword(.create, newPassword: "Fixture password 090", confirmation: "Different password")
        try require(!store.projectPasswordBusy && store.project.editProtection == nil && !store.projectProtectionMessage.isEmpty, "Mismatched confirmation reached derivation")
        store.project.editProtection = try ProjectEditProtection.make(password: "Fixture password 090")
        store.recording = true; store.lockProject()
        try require(!store.isProjectLocked && store.errorMessage != nil, "Lock silently interrupted rehearsal recording")
    }
}
