import Foundation

public struct ProjectMediaEntry: Identifiable, Equatable, Sendable {
    public let path: String
    public let roles: [String]
    public let songNames: [String]
    public var id: String { path }
    public var filename: String { URL(fileURLWithPath: path).lastPathComponent }
}

/// A single physical concert file can back many songs. Every operation uses a
/// canonical path map, preserving source In/Out, timeline placement and LTC.
public struct ProjectMediaCopyProgress: Equatable, Sendable {
    public let completedFiles: Int
    public let totalFiles: Int
    public let copiedBytes: Int64
    public let totalBytes: Int64
    public let filename: String?
}

public enum ProjectMediaCatalog {
    public static func entries(in project: ShowProject) -> [ProjectMediaEntry] {
        var roles: [String: Set<String>] = [:], songs: [String: Set<String>] = [:]
        func append(_ path: String?, role: String, song: String) {
            guard let path, !path.isEmpty else { return }
            roles[path, default: []].insert(role); songs[path, default: []].insert(song)
        }
        for scene in project.scenes {
            append(scene.videoClip?.path ?? scene.videoPath, role: "Video", song: scene.name)
            append(scene.videoClip?.proxyPath, role: "Proxy", song: scene.name)
            append(scene.audioClip?.path ?? scene.audioPath, role: "Audio", song: scene.name)
            append(scene.ltcReference?.path, role: "LTC", song: scene.name)
        }
        for path in archivedRecordingPaths(project.applicationSettings) { append(path, role: "Recorded audio", song: project.name) }
        return roles.keys.sorted().map { .init(path: $0, roles: roles[$0]!.sorted(), songNames: songs[$0]!.sorted()) }
    }

    public static func rewriting(_ project: ShowProject, paths: [String: String]) -> ShowProject {
        var result = project
        for index in result.scenes.indices {
            if let old = result.scenes[index].videoPath, let path = paths[old] { result.scenes[index].videoPath = path }
            if let old = result.scenes[index].videoClip?.path, let path = paths[old] { result.scenes[index].videoClip?.path = path }
            if let old = result.scenes[index].videoClip?.proxyPath, let path = paths[old] { result.scenes[index].videoClip?.proxyPath = path }
            if let old = result.scenes[index].audioPath, let path = paths[old] { result.scenes[index].audioPath = path }
            if let old = result.scenes[index].audioClip?.path, let path = paths[old] { result.scenes[index].audioClip?.path = path }
            if let old = result.scenes[index].ltcReference?.path, let path = paths[old] { result.scenes[index].ltcReference?.path = path }
        }
        if var settings = result.applicationSettings {
            func rewrittenArchive(_ value: ProjectConfigurationValue) -> ProjectConfigurationValue {
                guard case .object(var fields) = value else { return value }
                if case .string(let old) = fields["path"], let path = paths[old] { fields["path"] = .string(path) }
                return .object(fields)
            }
            if case .array(let archives) = settings["pendingAudioPlacements"] { settings["pendingAudioPlacements"] = .array(archives.map(rewrittenArchive)) }
            if let archive = settings["lastRecordedAudioPlacement"] { settings["lastRecordedAudioPlacement"] = rewrittenArchive(archive) }
            result.applicationSettings = settings
        }
        return result
    }
    private static func archivedRecordingPaths(_ settings: [String: ProjectConfigurationValue]?) -> [String] {
        guard let settings else { return [] }
        var values: [ProjectConfigurationValue] = []
        if case .array(let pending) = settings["pendingAudioPlacements"] { values += pending }
        if let last = settings["lastRecordedAudioPlacement"] { values.append(last) }
        return values.compactMap { value in
            guard case .object(let fields) = value, case .string(let path) = fields["path"], !path.isEmpty else { return nil }; return path
        }
    }

    public static func resolvingRelativePaths(_ project: ShowProject, relativeTo directory: URL) -> ShowProject {
        var paths: [String: String] = [:]
        for entry in entries(in: project) where !NSString(string: entry.path).isAbsolutePath {
            paths[entry.path] = directory.appendingPathComponent(entry.path).standardizedFileURL.path
        }
        return rewriting(project, paths: paths)
    }

    /// Returns only unambiguous filename matches. The UI previews and confirms
    /// every proposal; ambiguous names are never assigned automatically.
    public static func relinkCandidates(_ project: ShowProject, searching directory: URL, cancellationCheck: () throws -> Void = { try Task.checkCancellation() }) throws -> [String: String] {
        try cancellationCheck()
        let missing = entries(in: project).filter { !FileManager.default.fileExists(atPath: $0.path) }
        let names = Set(missing.map(\.filename))
        var found: [String: [String]] = [:]
        guard let walker = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [:] }
        for case let url as URL in walker {
            try cancellationCheck()
            if names.contains(url.lastPathComponent), (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                found[url.lastPathComponent, default: []].append(url.path)
            }
        }
        try cancellationCheck()
        return Dictionary(uniqueKeysWithValues: missing.compactMap { entry in
            guard let matches = found[entry.filename], matches.count == 1 else { return nil }
            return (entry.path, matches[0])
        })
    }

    /// Creates a new portable folder. Existing destinations are never replaced;
    /// failure/cancellation removes only the private staging folder. Relative
    /// media paths are resolved by ProjectIO.load when the folder is moved.
    public static func collect(_ project: ShowProject, to destination: URL,
                               progress: @Sendable (ProjectMediaCopyProgress) -> Void = { _ in },
                               cancellationCheck: () throws -> Void = { try Task.checkCancellation() }) throws -> URL {
        let manager = FileManager.default
        try cancellationCheck()
        guard !manager.fileExists(atPath: destination.path) else { throw ProjectIOError.invalid("Choose a new folder for the collected project.") }
        let media = entries(in: project)
        var sources: [(url: URL, size: Int64)] = [], known = Set<String>(), totalBytes: Int64 = 0
        for entry in media {
            try cancellationCheck()
            let source = URL(fileURLWithPath: entry.path).resolvingSymlinksInPath().standardizedFileURL
            guard manager.isReadableFile(atPath: source.path),
                  let attributes = try? manager.attributesOfItem(atPath: source.path), attributes[.type] as? FileAttributeType == .typeRegular,
                  let size = attributes[.size] as? NSNumber else { throw ProjectIOError.invalid("Media is missing or unreadable: \(entry.filename)") }
            if known.insert(source.path).inserted {
                let bytes = size.int64Value
                guard bytes >= 0, totalBytes <= Int64.max - bytes else { throw ProjectIOError.invalid("The media collection is too large.") }
                sources.append((source, bytes)); totalBytes += bytes
            }
        }
        let parent = destination.deletingLastPathComponent()
        // An unknown capacity (network/removable filesystems) must not prevent
        // a copy. Reliable local capacity is checked before creating any stage.
        if let capacity = try? parent.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage,
           capacity >= 0, capacity < totalBytes {
            throw ProjectIOError.invalid("There is not enough available space to collect this project.")
        }
        let stage = parent.appendingPathComponent(".KosaEdit-\(UUID().uuidString).partial", isDirectory: true)
        try manager.createDirectory(at: stage.appendingPathComponent("Media"), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? manager.removeItem(at: stage) }
        var copied: [String: String] = [:], copiedBytes: Int64 = 0, lastProgress = -Double.infinity
        progress(.init(completedFiles: 0, totalFiles: sources.count, copiedBytes: 0, totalBytes: totalBytes, filename: nil))
        for (index, source) in sources.enumerated() {
            try cancellationCheck()
            let name = "Media/\(index + 1)-\(source.url.lastPathComponent)", output = stage.appendingPathComponent("Media/\(index + 1)-\(source.url.lastPathComponent)")
            guard manager.createFile(atPath: output.path, contents: nil, attributes: [.posixPermissions: 0o600]) else { throw ProjectIOError.invalid("Could not create collected media file.") }
            let input = try FileHandle(forReadingFrom: source.url), writer = try FileHandle(forWritingTo: output)
            do {
                defer { try? input.close(); try? writer.close() }
                var fileBytes: Int64 = 0
                while true {
                    try cancellationCheck()
                    guard let chunk = try input.read(upToCount: 1_048_576), !chunk.isEmpty else { break }
                    try cancellationCheck()
                    try writer.write(contentsOf: chunk)
                    fileBytes += Int64(chunk.count); copiedBytes += Int64(chunk.count)
                    guard fileBytes <= source.size else { throw ProjectIOError.invalid("Media changed while collecting. Repeat the operation.") }
                    let now = ProcessInfo.processInfo.systemUptime
                    if now - lastProgress >= 0.1 {
                        lastProgress = now
                        progress(.init(completedFiles: index, totalFiles: sources.count, copiedBytes: copiedBytes, totalBytes: totalBytes, filename: source.url.lastPathComponent))
                    }
                }
                guard fileBytes == source.size else { throw ProjectIOError.invalid("Media changed while collecting. Repeat the operation.") }
            }
            try cancellationCheck()
            copied[source.url.path] = name
            progress(.init(completedFiles: index + 1, totalFiles: sources.count, copiedBytes: copiedBytes, totalBytes: totalBytes, filename: source.url.lastPathComponent))
        }
        var paths: [String: String] = [:]
        for entry in media { paths[entry.path] = copied[URL(fileURLWithPath: entry.path).resolvingSymlinksInPath().standardizedFileURL.path] }
        try cancellationCheck()
        try ProjectIO.save(rewriting(project, paths: paths), to: stage.appendingPathComponent("Project.kosaedit"))
        try cancellationCheck()
        guard !manager.fileExists(atPath: destination.path) else { throw ProjectIOError.invalid("Choose a new folder for the collected project.") }
        try manager.moveItem(at: stage, to: destination)
        return destination.appendingPathComponent("Project.kosaedit")
    }
}
