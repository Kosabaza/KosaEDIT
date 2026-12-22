import AppKit
import KosaCore

@MainActor extension AppStore {
    func restoreProjectHistory(_ url: URL) {
        guard canEdit, !recording, !projectDocumentActivity.isBusy else { return }
        let expectedID = project.id, session = documentSessionID, revision = projectRevision
        Task {
            let result = await Task.detached(priority: .userInitiated) { Result { try ProjectIO.load(from: url) } }.value
            guard documentSessionID == session, project.id == expectedID, projectRevision == revision, canEdit, !recording else { return }
            do {
                let candidate = try result.get()
                guard candidate.id == expectedID else { return }
                mutate { current in
                    let settings = current.applicationSettings, protection = current.editProtection
                    current = candidate; current.applicationSettings = settings; current.editProtection = protection
                }
                restoreSelectionAfterHistoryChange(); loadMedia(); log("Restored project history: " + url.lastPathComponent)
            } catch { errorMessage = error.localizedDescription }
        }
    }
    func applyMediaRelinks(_ paths: [String: String], projectID: UUID, session: UUID, revision: UInt64) -> Bool {
        guard canEdit, project.id == projectID, documentSessionID == session, projectRevision == revision else { return false }
        let archives = audioRecording.archivedPendingPlacements + [audioRecording.archivedLastPlacement].compactMap { $0 }
        var seen = Set<RecordedAudioPathRelink>()
        let forward = archives.compactMap { archive -> RecordedAudioPathRelink? in
            guard let path = paths[archive.path], path != archive.path else { return nil }
            let change = RecordedAudioPathRelink(recordingID: archive.id, fromPath: archive.path, toPath: path)
            return seen.insert(change).inserted ? change : nil
        }
        guard forward.isEmpty || (!audioRecording.audioStatus.isActive && !audioRecording.placementBusy) else { return false }
        persistProjectConfiguration(markDirty: false)
        let candidate = ProjectMediaCatalog.rewriting(project, paths: paths)
        mutate(recordedAudioRelinks: forward.map(\.reversed)) { $0 = candidate }
        let applied = audioRecording.relinkArchivedPaths(forward)
        if !applied.isEmpty { persistProjectConfiguration(markDirty: false) }
        loadMedia()
        log("Relinked media: \(paths.count)"); return true
    }
    func exportSupportReport() {
        let panel = NSSavePanel(); panel.nameFieldStringValue = "KosaEdit-Support-\(Int(Date().timeIntervalSince1970))"
        panel.message = tr("Create a new diagnostic folder. Project media and access tokens are excluded.")
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        guard !FileManager.default.fileExists(atPath: destination.path) else { errorMessage = tr("Choose a new folder."); return }
        do { try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]) }
        catch { errorMessage = error.localizedDescription; return }
        let summary: [String: String] = ["version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "development",
            "build": Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "development",
            "system": ProcessInfo.processInfo.operatingSystemVersionString,
            "songs": String(project.scenes.count), "shots": String(project.scenes.reduce(0) { $0 + $1.shots.count }),
            "frameRate": project.frameRate.rawValue, "mode": simulation ? "virtual" : "hardware",
            "documentSession": documentSessionID.uuidString]
        let interfaceReport = interfacePerformance.report
        let journal = sessionJournal, conductor = conductor!
        Task {
            do {
                try JSONSerialization.data(withJSONObject: interfaceReport, options: [.prettyPrinted, .sortedKeys]).write(to: destination.appendingPathComponent("interface.json"), options: .atomic)
                try await Task.detached(priority: .utility) { try JSONSerialization.data(withJSONObject: summary, options: [.prettyPrinted, .sortedKeys]).write(to: destination.appendingPathComponent("session.json"), options: .atomic) }.value
                try await withCheckedThrowingContinuation { (reply: CheckedContinuation<Void, Error>) in
                    journal.export(to: destination) { reply.resume(with: $0) }
                }
                try await withCheckedThrowingContinuation { (reply: CheckedContinuation<Void, Error>) in
                    conductor.exportPerformanceDiagnostics(to: destination.appendingPathComponent("performance.json")) { reply.resume(with: $0) }
                }
                NSWorkspace.shared.activateFileViewerSelecting([destination]); log("Support report exported")
            } catch { errorMessage = error.localizedDescription }
        }
    }
}
