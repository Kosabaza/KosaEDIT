import Foundation

public struct RecoverySaveStatus: Equatable, Sendable {
    public var projectID: UUID
    public var lastSuccessfulSave: Date?
    public var error: String?
    public var savedVersion: URL?
}

public struct ProjectHistoryVersion: Identifiable, Equatable, Sendable {
    public let url: URL
    public let date: Date
    public var id: String { url.path }
}

/// Serial, debounced writes never block editing or the show clock. The recovery
/// file remains compatible with previous releases; optional durable history is
/// isolated by project UUID. Failed pending saves remain retryable on flush.
public final class ProjectRecoveryWriter: @unchecked Sendable {
    private let queue = DispatchQueue(label: "pl.kosa.project.recovery", qos: .utility)
    private let lock = NSLock()
    private let url: URL
    private let delay: Double
    private let historyDirectory: URL?
    private let maximumVersions: Int
    private let versionInterval: TimeInterval
    private let onStatus: (@Sendable (RecoverySaveStatus) -> Void)?
    private var pending: ShowProject?
    private var generation: UInt64 = 0
    private var work: DispatchWorkItem?
    private var lastVersion: [UUID: Date] = [:]
    private var lastSuccessful: [UUID: Date] = [:]

    public init(url: URL, delay: Double = 0.35, historyDirectory: URL? = nil,
                maximumVersions: Int = 30, versionInterval: TimeInterval = 30,
                onStatus: (@Sendable (RecoverySaveStatus) -> Void)? = nil) {
        self.url = url; self.delay = max(0, delay); self.historyDirectory = historyDirectory
        self.maximumVersions = max(1, maximumVersions); self.versionInterval = max(0, versionInterval)
        self.onStatus = onStatus
    }
    deinit { work?.cancel() }

    public func submit(_ project: ShowProject) {
        lock.lock()
        generation &+= 1; let token = generation
        pending = project; work?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.persist(generation: token) }
        work = item; lock.unlock()
        queue.asyncAfter(deadline: .now() + delay, execute: item)
    }
    /// Only the explicit shutdown/document replacement barrier waits for disk.
    public func flush() { queue.sync { persist(generation: nil) } }

    public static func versions(in directory: URL, projectID: UUID) -> [ProjectHistoryVersion] {
        let root = directory.appendingPathComponent(projectID.uuidString, isDirectory: true)
        let files = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])) ?? []
        return files.filter { $0.pathExtension == "kosaedit" }.map {
            ProjectHistoryVersion(url: $0, date: (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast)
        }.sorted { $0.date == $1.date ? $0.url.lastPathComponent > $1.url.lastPathComponent : $0.date > $1.date }
    }
    private func persist(generation token: UInt64?) {
        lock.lock()
        guard token == nil || token == generation else { lock.unlock(); return }
        let project = pending; pending = nil; work?.cancel(); work = nil
        let savingGeneration = generation
        lock.unlock()
        guard let project else { return }
        let now = Date()
        do {
            try ProjectIO.save(project, to: url)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            lastSuccessful[project.id] = now
            var versionURL: URL?
            if let historyDirectory, token == nil || now.timeIntervalSince(lastVersion[project.id] ?? .distantPast) >= versionInterval {
                let folder = historyDirectory.appendingPathComponent(project.id.uuidString, isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                let file = folder.appendingPathComponent("\(Int64(now.timeIntervalSince1970 * 1000))-\(UUID().uuidString).kosaedit")
                // Copy the completed atomic recovery snapshot; avoid a second
                // validation and encoding of a potentially large show.
                try FileManager.default.copyItem(at: url, to: file)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
                lastVersion[project.id] = now; versionURL = file
                for old in Self.versions(in: historyDirectory, projectID: project.id).dropFirst(maximumVersions) { try FileManager.default.removeItem(at: old.url) }
            }
            onStatus?(.init(projectID: project.id, lastSuccessfulSave: now, error: nil, savedVersion: versionURL))
        } catch {
            lock.lock()
            if generation == savingGeneration && pending == nil { pending = project }
            lock.unlock()
            onStatus?(.init(projectID: project.id, lastSuccessfulSave: lastSuccessful[project.id], error: error.localizedDescription, savedVersion: nil))
        }
    }
}
