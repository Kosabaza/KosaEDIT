import Foundation
import AVFoundation
import Darwin
import KosaCore

struct MediaInspection: Equatable, Sendable {
    var metadata: ReferenceMediaMetadata
    var nativePlayable: Bool
    var diagnostic: String
    var audioTrackCount: Int? = nil
    var hasAudio: Bool? { audioTrackCount.map { $0 > 0 } }
}

/// The reader stays on its inspection worker. Only its cancellation entry
/// point is shared with the task cancellation handler.
private final class MediaReaderCancellation: @unchecked Sendable {
    private let reader: AVAssetReader
    init(_ reader: AVAssetReader) { self.reader = reader }
    func cancel() { reader.cancelReading() }
}

private struct MediaInspectionFileIdentity: Hashable, Sendable {
    let path: String
    let device: Int64
    let inode: UInt64
    let size: Int64
    let modifiedSeconds: Int64
    let modifiedNanoseconds: Int64
    let changedSeconds: Int64
    let changedNanoseconds: Int64

    static func read(_ url: URL) -> Self? {
        guard url.isFileURL else { return nil }
        var info = stat()
        let success = url.withUnsafeFileSystemRepresentation { path in path.map { stat($0, &info) == 0 } ?? false }
        guard success, info.st_mode & S_IFMT == S_IFREG, info.st_size > 0 else { return nil }
        return .init(path: url.standardizedFileURL.path, device: Int64(info.st_dev), inode: UInt64(info.st_ino), size: info.st_size,
                     modifiedSeconds: Int64(info.st_mtimespec.tv_sec), modifiedNanoseconds: Int64(info.st_mtimespec.tv_nsec),
                     changedSeconds: Int64(info.st_ctimespec.tv_sec), changedNanoseconds: Int64(info.st_ctimespec.tv_nsec))
    }
}

private struct MediaInspectionCacheKey: Hashable, Sendable {
    let file: MediaInspectionFileIdentity
    let probe: MediaInspectionFileIdentity?
}

/// Bounded metadata work is independent of player ownership and selection.
/// Coalescing one source shared by many songs avoids repeatedly launching
/// ffprobe; inode/ctime also detect replacements retaining size and mtime.
private actor MediaInspectionCache {
    static let shared = MediaInspectionCache()
    private struct Entry { let result: MediaInspection; var accessed: UInt64 }
    private struct Job {
        let key: MediaInspectionCacheKey?
        let url: URL
        let probe: URL?
        let load: (@Sendable () async -> MediaInspection)?
        var subscribers: [UUID: CheckedContinuation<MediaInspection, Never>]
        var task: Task<Void, Never>?
        var deadline: Task<Void, Never>?
    }
    private var entries: [MediaInspectionCacheKey: Entry] = [:]
    private var inFlight: [MediaInspectionCacheKey: UUID] = [:]
    private var jobs: [UUID: Job] = [:]
    private var queue: [UUID] = []
    private var access: UInt64 = 0
    private var activeWorkers = 0
    private let timeout: TimeInterval
    init(timeout: TimeInterval = 20) { self.timeout = timeout }

    func inspect(key: MediaInspectionCacheKey?, url: URL, probe: URL?, load: (@Sendable () async -> MediaInspection)? = nil) async -> MediaInspection {
        let subscriber = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled else { continuation.resume(returning: Self.cancelled); return }
                access &+= 1
                if let key, var entry = entries[key] {
                    entry.accessed = access; entries[key] = entry; continuation.resume(returning: entry.result); return
                }
                if let key, let id = inFlight[key], jobs[id] != nil {
                    jobs[id]?.subscribers[subscriber] = continuation; return
                }
                let id = UUID()
                jobs[id] = Job(key: key, url: url, probe: probe, load: load, subscribers: [subscriber: continuation])
                if let key { inFlight[key] = id }
                queue.append(id)
                jobs[id]?.deadline = Task { [weak self, timeout] in
                    do { try await Task.sleep(nanoseconds: UInt64(max(0.001, timeout) * 1_000_000_000)) } catch { return }
                    await self?.expire(id)
                }
                startWorkers()
            }
        } onCancel: { Task { await self.cancel(subscriber) } }
    }
    private static var cancelled: MediaInspection { .init(metadata: .init(), nativePlayable: false, diagnostic: "Media inspection cancelled.") }
    private func cancel(_ subscriber: UUID) {
        guard let id = jobs.first(where: { $0.value.subscribers[subscriber] != nil })?.key,
              let continuation = jobs[id]?.subscribers.removeValue(forKey: subscriber) else { return }
        continuation.resume(returning: Self.cancelled)
        if jobs[id]?.subscribers.isEmpty == true { abandon(id) }
    }
    private func expire(_ id: UUID) {
        guard let job = jobs[id] else { return }
        jobs[id]?.subscribers = [:]
        for continuation in job.subscribers.values {
            continuation.resume(returning: .init(metadata: .init(), nativePlayable: false, diagnostic: "Media inspection timed out. Try again."))
        }
        abandon(id)
    }
    private func abandon(_ id: UUID) {
        guard let job = jobs[id] else { return }
        job.deadline?.cancel()
        if let key = job.key, inFlight[key] == id { inFlight[key] = nil }
        if let task = job.task { task.cancel() }
        else { jobs[id] = nil; queue.removeAll { $0 == id } }
    }
    private func startWorkers() {
        while activeWorkers < 2, !queue.isEmpty {
            let id = queue.removeFirst()
            guard let job = jobs[id], !job.subscribers.isEmpty else { continue }
            activeWorkers += 1
            jobs[id]?.task = Task.detached(priority: .utility) { [self] in
                let result: MediaInspection
                if let load = job.load { result = await load() }
                else { result = await MediaInspector.inspectUncached(job.url, probe: job.probe) }
                await finish(id, result: result, cancelled: Task.isCancelled)
            }
        }
    }
    private func finish(_ id: UUID, result: MediaInspection, cancelled: Bool) {
        guard let job = jobs.removeValue(forKey: id) else { return }
        activeWorkers -= 1; job.deadline?.cancel()
        if let key = job.key, inFlight[key] == id { inFlight[key] = nil }
        // Cancelled/timed out and incomplete results stay retryable.
        if !cancelled, !job.subscribers.isEmpty, let key = job.key,
           let duration = result.metadata.durationSeconds, duration.isFinite, duration > 0,
           let rate = result.metadata.videoFrameRate, rate.isFinite, rate > 0,
           result.metadata.codec?.isEmpty == false, MediaInspectionFileIdentity.read(job.url) == key.file {
            access &+= 1; entries[key] = .init(result: result, accessed: access)
            if entries.count > 24, let oldest = entries.min(by: { $0.value.accessed < $1.value.accessed })?.key { entries[oldest] = nil }
        }
        for continuation in job.subscribers.values { continuation.resume(returning: cancelled ? Self.cancelled : result) }
        startWorkers()
    }
}

enum MediaToolLocator {
    struct Selection: Equatable {
        var ffmpegPath: String?
        var ffprobePath: String?
    }
    private static let trustLock = NSLock()
    private static let trustedPathsKey = "mediaTools.trustedPaths.v1"
    private static let migrationKey = "mediaTools.localSelectionMigrated.v1"
    private static let toolNames = ["ffmpeg", "ffprobe"]

    /// Only existing, locally chosen tools are migrated. Project hints never
    /// enter the runnable selection or this ledger through a project restore.
    static func initializeTrustedPaths() {
        trustLock.lock(); defer { trustLock.unlock() }
        migrateLocalSelection()
    }
    static func projectSelection() -> Selection {
        trustLock.lock(); defer { trustLock.unlock() }
        migrateLocalSelection()
        return .init(ffmpegPath: UserDefaults.standard.string(forKey: "mediaTools.requested.ffmpeg"),
                     ffprobePath: UserDefaults.standard.string(forKey: "mediaTools.requested.ffprobe"))
    }
    /// Preserve portable hints for Save, but never execute a path merely
    /// because a .kosaedit file supplied it. Trust belongs to this Mac.
    static func restoreProjectSelection(ffmpegPath: String?, ffprobePath: String?) {
        trustLock.lock(); defer { trustLock.unlock() }
        migrateLocalSelection()
        let trusted = trustedPaths()
        for (tool, path) in [("ffmpeg", ffmpegPath), ("ffprobe", ffprobePath)] {
            if let path, !path.isEmpty { UserDefaults.standard.set(path, forKey: "mediaTools.requested.\(tool)") }
            else { UserDefaults.standard.removeObject(forKey: "mediaTools.requested.\(tool)") }
            if let path, let canonical = canonicalExecutablePath(path), trusted[tool]?.contains(canonical) == true {
                UserDefaults.standard.set(canonical, forKey: "mediaTools.\(tool)")
            } else { UserDefaults.standard.removeObject(forKey: "mediaTools.\(tool)") }
        }
    }
    static func url(_ tool: String) -> URL? {
        guard toolNames.contains(tool) else { return nil }
        var paths: [String] = []
        trustLock.lock()
        migrateLocalSelection()
        if let configured = UserDefaults.standard.string(forKey: "mediaTools.\(tool)"),
           let canonical = canonicalExecutablePath(configured), trustedPaths()[tool]?.contains(canonical) == true {
            paths.append(canonical)
        }
        trustLock.unlock()
        if let bundled = Bundle.main.url(forResource: tool, withExtension: nil, subdirectory: "MediaTools") { paths.append(bundled.path) }
        paths += ["/opt/homebrew/bin/\(tool)", "/usr/local/bin/\(tool)", "/usr/bin/\(tool)"]
        if let environment = ProcessInfo.processInfo.environment["PATH"] {
            paths += environment.split(separator: ":").map { "\($0)/\(tool)" }
        }
        return paths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }).map { URL(fileURLWithPath: $0) }
    }
    static func configure(ffmpeg: URL) {
        guard ffmpeg.isFileURL, let selected = canonicalExecutablePath(ffmpeg.path) else { return }
        let probe = ffmpeg.deletingLastPathComponent().appendingPathComponent("ffprobe")
        let selectedProbe = canonicalExecutablePath(probe.path)
        trustLock.lock(); defer { trustLock.unlock() }
        migrateLocalSelection()
        var trusted = trustedPaths()
        for (tool, path) in [("ffmpeg", Optional(selected)), ("ffprobe", selectedProbe)] {
            if let path {
                var paths = trusted[tool] ?? []
                if !paths.contains(path) { paths.append(path) }
                trusted[tool] = paths
                UserDefaults.standard.set(path, forKey: "mediaTools.\(tool)")
                UserDefaults.standard.set(path, forKey: "mediaTools.requested.\(tool)")
            } else {
                // A different FFmpeg without a sibling probe must not reuse
                // the previous project's configured ffprobe.
                UserDefaults.standard.removeObject(forKey: "mediaTools.\(tool)")
                UserDefaults.standard.removeObject(forKey: "mediaTools.requested.\(tool)")
            }
        }
        UserDefaults.standard.set(trusted, forKey: trustedPathsKey)
    }
    private static func trustedPaths() -> [String: [String]] {
        UserDefaults.standard.dictionary(forKey: trustedPathsKey) as? [String: [String]] ?? [:]
    }
    private static func canonicalExecutablePath(_ path: String) -> String? {
        guard path.hasPrefix("/"), !path.contains("\0") else { return nil }
        let canonical = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
        var directory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: canonical, isDirectory: &directory), !directory.boolValue,
              FileManager.default.isExecutableFile(atPath: canonical) else { return nil }
        return canonical
    }
    /// Called with trustLock held; the migration flag is independent of the
    /// project hints, so reopening the app never trusts an imported path.
    private static func migrateLocalSelection() {
        guard !UserDefaults.standard.bool(forKey: migrationKey) else { return }
        var trusted = trustedPaths()
        for tool in toolNames {
            if let selected = UserDefaults.standard.string(forKey: "mediaTools.\(tool)"),
               let canonical = canonicalExecutablePath(selected) {
                var paths = trusted[tool] ?? []
                if !paths.contains(canonical) { paths.append(canonical) }
                trusted[tool] = paths
                UserDefaults.standard.set(canonical, forKey: "mediaTools.\(tool)")
                UserDefaults.standard.set(canonical, forKey: "mediaTools.requested.\(tool)")
            } else {
                UserDefaults.standard.removeObject(forKey: "mediaTools.\(tool)")
            }
        }
        UserDefaults.standard.set(trusted, forKey: trustedPathsKey)
        UserDefaults.standard.set(true, forKey: migrationKey)
    }
}

enum MediaInspector {
    static func inspect(_ url: URL) async -> MediaInspection {
        let probe = MediaToolLocator.url("ffprobe")
        let key = MediaInspectionFileIdentity.read(url).map { MediaInspectionCacheKey(file: $0, probe: probe.flatMap(MediaInspectionFileIdentity.read)) }
        return await MediaInspectionCache.shared.inspect(key: key, url: url, probe: probe)
    }

    fileprivate static func inspectUncached(_ url: URL, probe: URL?) async -> MediaInspection {
        var metadata = ReferenceMediaMetadata(container: url.pathExtension.uppercased(), inspectionSource: "AVFoundation")
        var diagnostic = "", native = false, rejectedTimecode = false
        var audioTrackCount: Int?
        if url.pathExtension.lowercased() == "mxf" {
            do { metadata.embeddedTimecode = try MXFTimecodeMetadata.read(url: url) }
            catch MediaMetadataError.ambiguous { diagnostic = "MXF contains conflicting timecodes. Select the placement manually."; rejectedTimecode = true }
            catch MediaMetadataError.nonzeroTrackOrigin { diagnostic = "MXF track origin is not zero. Choose the placement manually."; rejectedTimecode = true }
            catch { diagnostic = "MXF header timecode could not be read." }
        }
        guard !Task.isCancelled else { return .init(metadata: .init(), nativePlayable: false, diagnostic: "Media inspection cancelled.") }
        let asset = AVURLAsset(url: url)
        return await withTaskCancellationHandler {
        do {
            try Task.checkCancellation()
            let playable = try await asset.load(.isPlayable)
            if playable, let audio = try? await asset.loadTracks(withMediaType: .audio) { audioTrackCount = audio.count }
            let video = try await asset.loadTracks(withMediaType: .video)
            native = playable && !video.isEmpty
            if let first = video.first {
                let rate = try await first.load(.nominalFrameRate)
                if rate > 0 { metadata.videoFrameRate = Double(rate) }
                if let description = try await first.load(.formatDescriptions).first { metadata.codec = fourCC(CMFormatDescriptionGetMediaSubType(description)) }
            }
            let duration = try await asset.load(.duration).seconds
            if duration.isFinite && duration > 0 { metadata.durationSeconds = duration }
            if !rejectedTimecode, let timecode = try? await nativeTimecode(asset) {
                if let previous = metadata.embeddedTimecode, previous.label != timecode.label { rejectedTimecode = true; metadata.embeddedTimecode = nil; diagnostic = "Media contains conflicting timecodes. Choose the placement manually." }
                else { metadata.embeddedTimecode = timecode }
            }
            if !native && !rejectedTimecode { diagnostic = "This file is not playable by AVFoundation. Create a playback proxy with FFmpeg." }
        } catch { if !rejectedTimecode { diagnostic = "This file is not playable by AVFoundation. Create a playback proxy with FFmpeg." } }
        if let probe {
            do {
                try Task.checkCancellation()
                let information = try probeInformation(probe, source: url)
                let discovered = information.metadata
                audioTrackCount = information.audioTrackCount ?? audioTrackCount
                metadata.durationSeconds = discovered.durationSeconds ?? metadata.durationSeconds
                metadata.videoFrameRate = discovered.videoFrameRate ?? metadata.videoFrameRate
                metadata.codec = discovered.codec ?? metadata.codec
                metadata.container = discovered.container ?? metadata.container
                if !rejectedTimecode, let tc = discovered.embeddedTimecode {
                    if let previous = metadata.embeddedTimecode, previous.label != tc.label || previous.nominalFrameRate != tc.nominalFrameRate || previous.dropFrame != tc.dropFrame { rejectedTimecode = true; metadata.embeddedTimecode = nil; diagnostic = "Media contains conflicting timecodes. Choose the placement manually." }
                    else { metadata.embeddedTimecode = tc }
                }
                metadata.inspectionSource = "AVFoundation / ffprobe"
            } catch MediaMetadataError.ambiguous { rejectedTimecode = true; metadata.embeddedTimecode = nil; diagnostic = "Media contains conflicting timecodes. Choose the placement manually." }
            catch { if metadata.embeddedTimecode == nil && diagnostic.isEmpty { diagnostic = "Embedded timecode is unavailable." } }
        }
        if var tc = metadata.embeddedTimecode, let rate = metadata.videoFrameRate, rate > 0 {
            let rational = rationalRate(rate)
            if Int(rate.rounded()) == tc.nominalFrameRate { tc.rateNumerator = rational.0; tc.rateDenominator = rational.1; metadata.embeddedTimecode = tc }
        }
        return .init(metadata: metadata, nativePlayable: native, diagnostic: diagnostic, audioTrackCount: audioTrackCount)
        } onCancel: { asset.cancelLoading() }
    }
    private static func nativeTimecode(_ asset: AVAsset) async throws -> EmbeddedVideoTimecode? {
        guard let track = try await asset.loadTracks(withMediaType: .timecode).first,
              let description = try await track.load(.formatDescriptions).first else { return nil }
        let format = CMFormatDescriptionGetMediaSubType(description)
        guard format == kCMTimeCodeFormatType_TimeCode32 || format == kCMTimeCodeFormatType_TimeCode64 else { return nil }
        let quanta = CMTimeCodeFormatDescriptionGetFrameQuanta(description)
        let duration = CMTimeCodeFormatDescriptionGetFrameDuration(description)
        guard quanta > 0, duration.value > 0, duration.timescale > 0 else { return nil }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        guard reader.canAdd(output) else { return nil }; reader.add(output)
        let cancellation = MediaReaderCancellation(reader)
        return await withTaskCancellationHandler {
        guard !Task.isCancelled, reader.startReading() else { return nil }
        defer { reader.cancelReading() }
        // AVAssetReader may emit an empty edit/gap sample before the first tmcd
        // payload. Skip those markers instead of treating them as absent TC.
        var selected: CMSampleBuffer?
        for _ in 0..<32 {
            guard let candidate = output.copyNextSampleBuffer() else { break }
            if CMSampleBufferGetDataBuffer(candidate) != nil { selected = candidate; break }
        }
        guard let sample = selected, let block = CMSampleBufferGetDataBuffer(sample) else { return nil }
        let presentation = CMSampleBufferGetPresentationTimeStamp(sample).seconds
        guard presentation.isFinite, abs(presentation) < 0.001 else { return nil }
        let count = format == kCMTimeCodeFormatType_TimeCode32 ? 4 : 8
        guard CMBlockBufferGetDataLength(block) >= count else { return nil }
        var bytes = [UInt8](repeating: 0, count: count)
        let status = bytes.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: count, destination: $0.baseAddress!) }
        guard status == noErr else { return nil }
        var value: UInt64 = 0; for byte in bytes { value = value << 8 | UInt64(byte) }
        // Timecode samples are signed; negative starting addresses need manual placement.
        guard bytes[0] & 0x80 == 0, value <= UInt64(Int64.max) else { return nil }
        let flags = CMTimeCodeFormatDescriptionGetTimeCodeFlags(description)
        let tc = EmbeddedVideoTimecode(startFrame: Int64(value), nominalFrameRate: Int(quanta), dropFrame: flags & kCMTimeCodeFlag_DropFrame != 0,
                                       rateNumerator: Int(duration.timescale), rateDenominator: Int(duration.value), source: "QuickTime timecode track")
        return tc.isValid ? tc : nil
        } onCancel: { cancellation.cancel() }
    }
    static func probeMetadata(_ executable: URL, source: URL) throws -> ReferenceMediaMetadata {
        try probeInformation(executable, source: source).metadata
    }
    private static func probeInformation(_ executable: URL, source: URL) throws -> (metadata: ReferenceMediaMetadata, audioTrackCount: Int?) {
        let result = try MediaProcess.run(executable: executable, arguments: ["-v", "error", "-show_format", "-show_streams", "-of", "json", source.path], timeout: 15)
        guard result.status == 0 else { throw NSError(domain: "KosaEdit.Media", code: Int(result.status), userInfo: [NSLocalizedDescriptionKey: "ffprobe could not inspect the source file."]) }
        return (try parseProbeJSON(result.stdout), try parseProbeAudioTrackCount(result.stdout))
    }
    static func parseProbeAudioTrackCount(_ data: Data) throws -> Int? {
        struct Stream: Decodable { var codec_type: String? }
        struct Document: Decodable { var streams: [Stream]? }
        return try JSONDecoder().decode(Document.self, from: data).streams.map { $0.filter { $0.codec_type == "audio" }.count }
    }
    static func parseProbeJSON(_ data: Data) throws -> ReferenceMediaMetadata {
        try FFprobeMetadataJSON.parse(data)
    }
    private static func rationalRate(_ rate: Double) -> (Int, Int) {
        for nominal in [24, 30, 60, 120] { if abs(rate - Double(nominal * 1000) / 1001) < 0.01 { return (nominal * 1000, 1001) } }
        return (Int((rate * 1000).rounded()), 1000)
    }
    private static func fourCC(_ value: UInt32) -> String { String(bytes: [UInt8((value >> 24) & 255), UInt8((value >> 16) & 255), UInt8((value >> 8) & 255), UInt8(value & 255)], encoding: .ascii) ?? "Unknown codec" }
}

struct MediaProcessResult { let status: Int32; let stdout: Data; let stderr: Data }
enum MediaProcess {
    /// Uses argv directly, never a shell. Temp-file output prevents pipe deadlocks.
    static func run(executable: URL, arguments: [String], timeout: TimeInterval? = nil, isCancelled: () -> Bool = { Task.isCancelled }, processCreated: ((Process) -> Void)? = nil) throws -> MediaProcessResult {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("KosaMedia-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let out = directory.appendingPathComponent("stdout"), err = directory.appendingPathComponent("stderr")
        FileManager.default.createFile(atPath: out.path, contents: nil); FileManager.default.createFile(atPath: err.path, contents: nil)
        let stdout = try FileHandle(forWritingTo: out), stderr = try FileHandle(forWritingTo: err)
        defer { try? stdout.close(); try? stderr.close() }
        let process = Process(); process.executableURL = executable; process.arguments = arguments; process.standardOutput = stdout; process.standardError = stderr; process.standardInput = FileHandle.nullDevice
        guard !isCancelled() else { throw CancellationError() }
        try process.run(); processCreated?(process)
        let started = ProcessInfo.processInfo.systemUptime
        var stoppedAt: TimeInterval?, timedOut = false, cancelled = false
        while process.isRunning {
            let now = ProcessInfo.processInfo.systemUptime
            if stoppedAt == nil {
                cancelled = isCancelled()
                timedOut = timeout.map { now - started >= $0 } ?? false
                if cancelled || timedOut { stoppedAt = now; process.terminate() }
            } else if now - stoppedAt! >= 0.5 {
                // Tools can ignore SIGTERM; a deadline must still release the worker.
                Darwin.kill(process.processIdentifier, SIGKILL)
            }
            Thread.sleep(forTimeInterval: 0.02)
        }
        process.waitUntilExit()
        if cancelled || isCancelled() { throw CancellationError() }
        if timedOut { throw NSError(domain: "KosaEdit.Media", code: 2, userInfo: [NSLocalizedDescriptionKey: "Media inspection timed out. Try again."]) }
        let outRead = try FileHandle(forReadingFrom: out), errRead = try FileHandle(forReadingFrom: err)
        defer { try? outRead.close(); try? errRead.close() }
        return .init(status: process.terminationStatus, stdout: try outRead.read(upToCount: 4 * 1024 * 1024) ?? Data(), stderr: try errRead.read(upToCount: 64 * 1024) ?? Data())
    }
}

final class ReferenceProxyConverter: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var cancelled = false
    private var inspectionTask: Task<MediaInspection, Never>?
    private let inspect: @Sendable (URL) async -> MediaInspection
    init(inspect: @escaping @Sendable (URL) async -> MediaInspection = { await MediaInspector.inspect($0) }) { self.inspect = inspect }
    func cancel() {
        lock.lock(); cancelled = true; let current = process, inspection = inspectionTask; lock.unlock()
        inspection?.cancel()
        if current?.isRunning == true { current?.terminate() }
    }
    func convert(source: URL, destination: URL, executable: URL, timecode: EmbeddedVideoTimecode?) async throws {
        guard source.standardizedFileURL != destination.standardizedFileURL, !FileManager.default.fileExists(atPath: destination.path) else { throw failure("Choose a new proxy filename; an existing file will not be overwritten.") }
        // Conversion keeps source start at zero and preserves frame rate. It makes
        // a new linked file; it never replaces the original MXF.
        defer { _ = finishProcess() }
        let temporary = destination.deletingLastPathComponent().appendingPathComponent(".kosa-proxy-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: temporary) }
        // A background proxy must leave CPU capacity for LTC, switching and
        // display. Bound decoding, filtering and encoding instead of FFmpeg's
        // automatic worker count; codec/profile/pixels/timestamps stay intact.
        let workers = String(max(1, min(4, ProcessInfo.processInfo.activeProcessorCount)))
        try checkCancellation()
        let original = await inspectCancellably(source)
        try checkCancellation()
        var arguments = ["-nostdin", "-v", "error", "-threads", workers, "-filter_threads", "2", "-i", source.path, "-map", "0:v:0", "-map", "0:a?", "-vf", "scale='min(1920,iw)':-2", "-c:v", "prores_ks", "-threads", workers, "-profile:v", "0", "-pix_fmt", "yuv422p10le", "-c:a", "pcm_s16le", "-disposition:a", "default"]
        if let timecode, timecode.isValid { arguments += ["-timecode", timecode.label] }
        arguments += [temporary.path]
        let worker = Task.detached(priority: .utility) { [self] in
            try MediaProcess.run(executable: executable, arguments: arguments, isCancelled: { [self] in self.isCancelled }) { [self] running in
                self.lock.lock(); self.process = running; let stopped = self.cancelled; self.lock.unlock(); if stopped && running.isRunning { running.terminate() }
            }
        }
        let result = try await withTaskCancellationHandler { try await worker.value } onCancel: { self.cancel(); worker.cancel() }
        let stopped = finishProcess()
        guard !stopped else { throw CancellationError() }
        guard result.status == 0 else { throw failure("FFmpeg proxy conversion failed. " + (String(data: result.stderr, encoding: .utf8) ?? "")) }
        try checkCancellation()
        let inspection = await inspectCancellably(temporary)
        try checkCancellation()
        guard inspection.nativePlayable else { throw failure("The generated proxy is not playable by AVFoundation.") }
        if let expected = original.audioTrackCount, expected > 0 {
            guard inspection.audioTrackCount == expected else { throw failure("The generated proxy did not preserve all source audio tracks.") }
        }
        try publish(temporary, to: destination)
    }
    private func inspectCancellably(_ url: URL) async -> MediaInspection {
        let task = beginInspection(url)
        return await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }
    private func beginInspection(_ url: URL) -> Task<MediaInspection, Never> {
        lock.lock(); defer { lock.unlock() }
        let task = Task { await inspect(url) }; inspectionTask = task
        if cancelled || Task.isCancelled { task.cancel() }
        return task
    }
    private func publish(_ temporary: URL, to destination: URL) throws {
        // Serialize publication with Cancel, including cancellation during validation.
        lock.lock(); defer { lock.unlock() }
        guard !cancelled, !Task.isCancelled else { throw CancellationError() }
        try FileManager.default.moveItem(at: temporary, to: destination)
    }
    private var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled || Task.isCancelled }
    private func checkCancellation() throws { if isCancelled { throw CancellationError() } }
    private func failure(_ text: String) -> NSError { NSError(domain: "KosaEdit.Media", code: 1, userInfo: [NSLocalizedDescriptionKey: text]) }
    private func finishProcess() -> Bool { lock.lock(); defer { lock.unlock() }; process = nil; return cancelled }
}
