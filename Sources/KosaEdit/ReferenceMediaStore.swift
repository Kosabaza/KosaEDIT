import AppKit
import AVFoundation
import UniformTypeIdentifiers
import KosaCore

@MainActor extension AppStore {
    /// loadMedia calls this whenever it changes the original reference path.
    /// Completion may install a player; the caller must still check its load token.
    func inspectReferenceMedia(_ path: String, completion: ((MediaInspection) -> Void)? = nil) {
        let songID = sceneID, projectID = project.id, loadIdentity = referenceMediaLoadIdentity
        referenceInspectionTask?.cancel()
        mediaInspecting = true
        referenceInspectionTask = Task { [weak self] in
            let result = await MediaInspector.inspect(URL(fileURLWithPath: path))
            // A project can retain the same song ID and linked file when it is
            // reopened. The old task must not publish into its new media load.
            guard let self, !Task.isCancelled, self.project.id == projectID, self.referenceMediaLoadIdentity == loadIdentity,
                  self.sceneID == songID, self.scene?.effectiveVideoClip?.path == path else { return }
            self.referenceInspectionTask = nil
            self.mediaInspecting = false; self.mediaMetadata = result.metadata; self.mediaNativePlayable = result.nativePlayable
            if let duration = result.metadata.durationSeconds, duration > 0 { self.mediaDuration = duration }
            if !result.diagnostic.isEmpty { self.mediaMessage = result.diagnostic }
            completion?(result)
        }
    }
    func alignReferenceVideoToEmbeddedTimecode() {
        guard var clip = scene?.effectiveVideoClip, let metadata = mediaMetadata ?? clip.metadata,
              let tc = metadata.embeddedTimecode else { errorMessage = tr("Embedded timecode is unavailable."); return }
        guard let placement = tc.projectFrame(sourceInSeconds: clip.sourceInSeconds, rate: project.frameRate) else {
            errorMessage = tr("File timecode and project frame rate do not match. Choose the placement manually."); return
        }
        clip.timelineStartFrame = placement; clip.metadata = metadata
        updateReferenceVideo(clip)
    }
    func chooseFFmpeg() {
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = false; panel.canChooseDirectories = false
        panel.message = tr("Choose the FFmpeg executable. Its sibling ffprobe will be used for metadata when available.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard FileManager.default.isExecutableFile(atPath: url.path) else { errorMessage = tr("Choose an executable FFmpeg file."); return }
        MediaToolLocator.configure(ffmpeg: url); objectWillChange.send()
    }
    func createReferenceProxy() {
        guard canEdit, !proxyCreating, let clip = scene?.effectiveVideoClip else { return }
        guard let tool = MediaToolLocator.url("ffmpeg") else { errorMessage = tr("FFmpeg was not found. Install it separately or choose its executable."); return }
        let panel = NSSavePanel(); panel.allowedContentTypes = [.quickTimeMovie]
        panel.nameFieldStringValue = URL(fileURLWithPath: clip.path).deletingPathExtension().lastPathComponent + "-KosaProxy.mov"
        panel.message = tr("The proxy is a new linked ProRes file. The original video is retained.")
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        guard !FileManager.default.fileExists(atPath: destination.path) else { errorMessage = tr("Choose a new proxy filename; an existing file will not be overwritten."); return }
        let songID = sceneID, originalPath = clip.path, projectID = project.id, session = documentSessionID, loadIdentity = referenceMediaLoadIdentity
        let converter = ReferenceProxyConverter(); proxyConversion = converter; proxyCreating = true
        mediaMessage = "Creating ProRes playback proxy…"
        let metadata = mediaMetadata ?? clip.metadata
        Task { [weak self] in
            do {
                try await converter.convert(source: URL(fileURLWithPath: originalPath), destination: destination, executable: tool, timecode: metadata?.embeddedTimecode)
                guard let self, self.proxyConversion === converter else { return }
                self.proxyCreating = false; self.proxyConversion = nil
                guard self.documentSessionID == session, self.referenceMediaLoadIdentity == loadIdentity else { return }
                // Switching projects or songs during a long conversion must not edit the new selection.
                guard self.project.id == projectID, self.sceneID == songID, var current = self.scene?.effectiveVideoClip, current.path == originalPath else {
                    self.log(self.tr("Proxy created; the selected song changed. Relink the proxy manually.") + " " + destination.path); return
                }
                guard self.canEdit else {
                    self.mediaMessage = "Proxy created; editing is locked. Link the proxy after disarming."
                    self.log(self.tr(self.mediaMessage) + " " + destination.path); return
                }
                current.proxyPath = destination.path; current.metadata = metadata
                self.updateReferenceVideo(current); self.mediaMessage = "Playback proxy ready"
            } catch {
                guard let self, self.proxyConversion === converter else { return }; self.proxyCreating = false; self.proxyConversion = nil
                guard self.documentSessionID == session, self.referenceMediaLoadIdentity == loadIdentity else { return }
                guard self.project.id == projectID, self.sceneID == songID else { return }
                self.mediaMessage = error is CancellationError ? "Proxy conversion cancelled" : "Proxy conversion failed"
                if !(error is CancellationError) { self.errorMessage = error.localizedDescription }
            }
        }
    }
    func cancelReferenceProxy() { proxyConversion?.cancel() }
    func linkReferenceProxy() {
        guard canEdit, !proxyCreating, let original = scene?.effectiveVideoClip else { return }
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = false; panel.allowedContentTypes = [.movie, .video]
        panel.message = tr("Link a playable proxy that starts at the original file's beginning and covers the selected Source In/Out.")
        guard panel.runModal() == .OK, let file = panel.url else { return }
        let songID = sceneID, projectID = project.id, session = documentSessionID, loadIdentity = referenceMediaLoadIdentity, expectedDuration = (mediaMetadata ?? original.metadata)?.durationSeconds
        let originalTimecode = (mediaMetadata ?? original.metadata)?.embeddedTimecode
        referenceProxyInspectionTask?.cancel()
        referenceProxyInspectionTask = Task { [weak self] in
            let inspection = await MediaInspector.inspect(file)
            guard let self, !Task.isCancelled, self.canEdit, self.documentSessionID == session, self.referenceMediaLoadIdentity == loadIdentity, self.project.id == projectID, self.sceneID == songID, var clip = self.scene?.effectiveVideoClip, clip.path == original.path else { return }
            self.referenceProxyInspectionTask = nil
            guard inspection.nativePlayable else { self.errorMessage = self.tr("The selected proxy is not playable by AVFoundation."); return }
            if let requiredEnd = clip.sourceOutSeconds ?? expectedDuration, let actual = inspection.metadata.durationSeconds, actual + 0.001 < requiredEnd {
                self.errorMessage = self.tr("The proxy is too short for the selected source segment."); return
            }
            if let expected = originalTimecode, let actual = inspection.metadata.embeddedTimecode, expected.label != actual.label {
                self.errorMessage = self.tr("The proxy start timecode does not match the original source file."); return
            }
            clip.proxyPath = file.path; clip.metadata = self.mediaMetadata ?? clip.metadata
            self.updateReferenceVideo(clip)
        }
    }
    func removeReferenceProxy() {
        guard var clip = scene?.effectiveVideoClip else { return }; clip.proxyPath = nil; updateReferenceVideo(clip)
    }
}
