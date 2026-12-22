import Foundation

/// Bounded append-only diagnostic journal. Disk I/O stays off the main thread;
/// callers supply active credentials for redaction before a message is queued.
public final class SessionJournal: @unchecked Sendable {
    private let queue = DispatchQueue(label: "pl.kosa.session.journal", qos: .utility)
    private let folder: URL
    private let limit: Int
    public init(directory: URL, maximumBytes: Int = 2_000_000) { folder = directory; limit = max(1024, maximumBytes) }
    public static func redacted(_ text: String, secrets: [String]) -> String {
        var result = text
        for secret in secrets.filter({ $0.count >= 8 }).sorted(by: { $0.count > $1.count }) { result = result.replacingOccurrences(of: secret, with: "[REDACTED]") }
        if let regex = try? NSRegularExpression(pattern: "(?i)(token=|Bearer\\s+)[^\\s&\\\"<>]+") {
            result = regex.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result), withTemplate: "$1[REDACTED]")
        }
        return String(result.prefix(8192))
    }
    public func record(_ text: String, secrets: [String] = []) {
        let message = Self.redacted(text, secrets: secrets)
        queue.async { [self] in
            do {
                let manager = FileManager.default
                try manager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                let current = folder.appendingPathComponent("session.log")
                if let size = try? current.resourceValues(forKeys: [.fileSizeKey]).fileSize, size >= limit {
                    try? manager.removeItem(at: folder.appendingPathComponent("session-3.log"))
                    for index in stride(from: 2, through: 1, by: -1) {
                        let source = folder.appendingPathComponent("session-\(index).log")
                        if manager.fileExists(atPath: source.path) { try manager.moveItem(at: source, to: folder.appendingPathComponent("session-\(index + 1).log")) }
                    }
                    try manager.moveItem(at: current, to: folder.appendingPathComponent("session-1.log"))
                }
                if !manager.fileExists(atPath: current.path) { manager.createFile(atPath: current.path, contents: nil, attributes: [.posixPermissions: 0o600]) }
                let line = ISO8601DateFormatter().string(from: Date()) + " " + message.replacingOccurrences(of: "\n", with: " ") + "\n"
                let handle = try FileHandle(forWritingTo: current); defer { try? handle.close() }
                try handle.seekToEnd(); try handle.write(contentsOf: Data(line.utf8))
            } catch { /* Journal failure must never stop show control. */ }
        }
    }
    public func export(to destination: URL, completion: @escaping @Sendable (Result<Void, Error>) -> Void) {
        queue.async { [self] in
            completion(Result {
                let manager = FileManager.default
                try manager.createDirectory(at: destination, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                guard manager.fileExists(atPath: folder.path) else { return }
                for file in try manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where file.pathExtension == "log" {
                    try manager.copyItem(at: file, to: destination.appendingPathComponent(file.lastPathComponent))
                }
            })
        }
    }
    public func flush() { queue.sync {} }
}
