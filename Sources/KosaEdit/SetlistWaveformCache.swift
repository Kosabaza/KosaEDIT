import Foundation
import Combine
import KosaCore

/// One sequential reader serves all timeline windows. Decoding and file stats
/// run on utility queues; only compact peak envelopes reach the main actor.
/// The peak budget is shared across the setlist, rather than multiplied by its
/// duration. Files containing LTC provenance alone are deliberately excluded.
@MainActor final class SetlistWaveformCache: ObservableObject {
    struct Waveform: Equatable { let peaks: [Float]; let duration: Double }
    private struct Signature: Equatable, Sendable {
        let modified: Date?
        let size: UInt64?
    }
    @Published private(set) var revision: UInt64 = 0
    private(set) var waveforms: [String: Waveform] = [:]
    private var signatures: [String: Signature] = [:]
    private var requestedPaths: [String] = []
    private var automaticPaths: [String]?
    private var pendingPaths: [String] = []
    private var pendingIndex = 0
    private var loadedPaths = Set<String>()
    private var projectID: UUID?
    private var generation = UUID()
    private var syncToken = UUID()
    private var workerActive = false
    private var bins = 1200
    private var loader = ReferenceWaveformLoader(binCount: 1200, cacheLimit: 1)
    private static let totalPeakBudget = 1_048_576 // at most 4 MiB of Float peaks.

    func waveform(for scene: ShowScene) -> Waveform? {
        guard let path = Self.listeningPath(scene) else { return nil }
        return waveforms[path]
    }

    /// A single-path update, e.g. adding audio to another song, does not cancel
    /// unchanged results. Project replacement invalidates pending callbacks.
    func sync(project: ShowProject, checkFiles: Bool = true) {
        var seen = Set<String>()
        let paths = project.scenes.compactMap(Self.listeningPath).filter { seen.insert($0).inserted }
        if !checkFiles, projectID == project.id, automaticPaths == paths { return }
        automaticPaths = paths
        let token = UUID(); syncToken = token
        let id = project.id
        if projectID != id {
            projectID = id; resetReader(clear: true)
        }
        Task.detached(priority: .utility) { [weak self] in
            let metadata = Dictionary(uniqueKeysWithValues: paths.map { path in
                let attributes = try? FileManager.default.attributesOfItem(atPath: path)
                return (path, Signature(modified: attributes?[.modificationDate] as? Date,
                                        size: (attributes?[.size] as? NSNumber)?.uint64Value))
            })
            await self?.accept(paths: paths, signatures: metadata, projectID: id, token: token)
        }
    }

    func cancel() { automaticPaths = nil; syncToken = UUID(); resetReader(clear: true); requestedPaths = []; signatures = [:] }

    private static func listeningPath(_ scene: ShowScene) -> String? {
        guard let raw = scene.effectiveAudioClip?.path, !raw.isEmpty else { return nil }
        let path = URL(fileURLWithPath: raw).standardizedFileURL.path
        // Even an old/manual project cannot turn its known LTC WAV into a
        // reference-audio waveform or listening-file source.
        if let ltc = scene.ltcReference,
           URL(fileURLWithPath: ltc.path).standardizedFileURL.path == path { return nil }
        return path
    }

    private func accept(paths: [String], signatures next: [String: Signature], projectID: UUID, token: UUID) {
        guard token == syncToken, self.projectID == projectID else { return }
        let nextBins = max(1, min(1200, Self.totalPeakBudget / max(1, paths.count)))
        let changed = Set(paths.filter { signatures[$0] != next[$0] })
        let removed = Set(requestedPaths).subtracting(paths)
        let pathSetChanged = requestedPaths != paths
        if nextBins != bins {
            bins = nextBins; resetReader(clear: true)
            loader = ReferenceWaveformLoader(binCount: bins, cacheLimit: 1)
        } else if pathSetChanged || !changed.isEmpty {
            // A new work list replaces its pending read, never racing two
            // decoders. Already decoded unchanged files remain available.
            resetReader(clear: false)
        }
        for path in changed.union(removed) {
            waveforms.removeValue(forKey: path); loadedPaths.remove(path)
        }
        requestedPaths = paths; signatures = next
        pendingPaths = paths.filter { !loadedPaths.contains($0) }
        pendingIndex = 0
        if !changed.isEmpty || !removed.isEmpty { revision &+= 1 }
        readNext()
    }

    private func resetReader(clear: Bool) {
        generation = UUID(); loader.cancel(); workerActive = false; pendingPaths = []; pendingIndex = 0
        if clear {
            waveforms = [:]; loadedPaths = []; revision &+= 1
        }
    }

    private func readNext() {
        while pendingIndex < pendingPaths.count, loadedPaths.contains(pendingPaths[pendingIndex]) { pendingIndex += 1 }
        guard !workerActive, pendingIndex < pendingPaths.count else { return }
        let path = pendingPaths[pendingIndex], token = generation
        pendingIndex += 1
        workerActive = true
        loader.load(path: path) { [weak self] result in
            Task { @MainActor in
                guard let self, self.generation == token, self.requestedPaths.contains(path) else { return }
                self.workerActive = false; self.loadedPaths.insert(path)
                if case .success(let result) = result {
                    self.waveforms[path] = Waveform(peaks: result.peaks, duration: result.duration)
                    self.revision &+= 1
                }
                self.readNext()
            }
        }
    }
}
