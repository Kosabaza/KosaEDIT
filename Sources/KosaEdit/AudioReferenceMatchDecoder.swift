import Foundation
import AVFoundation
import Darwin
import KosaCore

private struct AudioMatchFingerprintCacheKey: Hashable {
    let path: String
    let start: Double
    let duration: Double?
    let device: Int64
    let inode: UInt64
    let size: Int64
    let modifiedSeconds: Int64
    let modifiedNanoseconds: Int64
    let changedSeconds: Int64
    let changedNanoseconds: Int64
    static func read(_ url: URL, start: Double, duration: Double?) -> Self? {
        var info = stat()
        guard url.withUnsafeFileSystemRepresentation({ $0.map { stat($0, &info) == 0 } ?? false }),
              info.st_mode & S_IFMT == S_IFREG else { return nil }
        return .init(path: url.standardizedFileURL.path, start: start, duration: duration, device: Int64(info.st_dev), inode: UInt64(info.st_ino), size: info.st_size,
            modifiedSeconds: Int64(info.st_mtimespec.tv_sec), modifiedNanoseconds: Int64(info.st_mtimespec.tv_nsec),
            changedSeconds: Int64(info.st_ctimespec.tv_sec), changedNanoseconds: Int64(info.st_ctimespec.tv_nsec))
    }
}

/// The most recent long source survives changing the reference song/section.
/// File-only data can be reused across projects; no project result is cached.
private final class AudioMatchFingerprintCache: @unchecked Sendable {
    static let shared = AudioMatchFingerprintCache()
    private let lock = NSLock()
    private var entries: [(AudioMatchFingerprintCacheKey, AudioReferenceMatchJob.Decoded)] = []
    private let maximumBytes = 48 * 1024 * 1024
    private func bytes(_ value: AudioReferenceMatchJob.Decoded) -> Int { value.fingerprint.features.count + value.fingerprint.hashes.count * 4 }
    func value(for key: AudioMatchFingerprintCacheKey) -> AudioReferenceMatchJob.Decoded? {
        lock.lock(); defer { lock.unlock() }
        guard let index = entries.firstIndex(where: { $0.0 == key }) else { return nil }
        let item = entries.remove(at: index); entries.append(item)
        return .init(fingerprint: item.1.fingerprint, assetDuration: item.1.assetDuration, method: item.1.method + " (cached fingerprint)")
    }
    func store(_ value: AudioReferenceMatchJob.Decoded, key: AudioMatchFingerprintCacheKey) {
        guard bytes(value) <= maximumBytes else { return }
        lock.lock(); defer { lock.unlock() }
        entries.removeAll { $0.0 == key || $0.0.path == key.path && $0.0.start == key.start && $0.0.duration == key.duration }
        entries.append((key, value))
        while entries.count > 4 || entries.reduce(0, { $0 + bytes($1.1) }) > maximumBytes { entries.removeFirst() }
    }
}

/// Reads only audio samples, never video frames or a playback/output device.
/// A single utility worker owns the reader and checks cancellation per PCM block.
final class AudioReferenceMatchJob: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    private var reader: AVAssetReader?
    private var asset: AVAsset?
    private var process: Process?
    func cancel() {
        lock.lock(); cancelled = true; let activeReader = reader, activeProcess = process, activeAsset = asset; lock.unlock()
        activeAsset?.cancelLoading()
        activeReader?.cancelReading()
        if activeProcess?.isRunning == true { activeProcess?.terminate() }
    }
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
    func checkCancellation() throws { if isCancelled { throw CancellationError() } }
    private func install(asset value: AVAsset?) {
        lock.lock(); asset = value; let stop = cancelled; lock.unlock()
        if stop { value?.cancelLoading() }
    }
    private func install(reader value: AVAssetReader?) {
        lock.lock(); reader = value; let stop = cancelled; lock.unlock()
        if stop { value?.cancelReading() }
    }
    private func install(process value: Process?) {
        lock.lock(); process = value; let stop = cancelled; lock.unlock()
        if stop, value?.isRunning == true { value?.terminate() }
    }
    struct Decoded: Sendable { let fingerprint: AudioFingerprint; let assetDuration: Double; let method: String }
    func decode(url: URL, start: Double, duration: Double?, ffmpeg: URL?, progress: @escaping @Sendable (Double) -> Void) async throws -> Decoded {
        try checkCancellation()
        guard url.isFileURL, start.isFinite, start >= 0,
              duration.map({ $0.isFinite && $0 > 0 }) ?? true else { throw AudioMatchingError.invalidFormat }
        let cacheKey = AudioMatchFingerprintCacheKey.read(url, start: start, duration: duration)
        if let cacheKey, let cached = AudioMatchFingerprintCache.shared.value(for: cacheKey) { progress(1); return cached }
        let originalAttributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let originalSize = originalAttributes[.size] as? NSNumber, originalDate = originalAttributes[.modificationDate] as? Date
        let decoded: Decoded
        do { decoded = try await readNative(url: url, start: start, duration: duration, method: "AVFoundation", progress: progress) }
        catch {
            try checkCancellation()
            // The bundled approved FFmpeg handles MXF/MOV; a selected tool may
            // support more formats. An imported project never grants tool trust.
            guard let ffmpeg else { throw error }
            let inspection = await MediaInspector.inspect(url)
            guard let length = inspection.metadata.durationSeconds, length.isFinite, length > start,
                  (duration ?? length - start) <= AudioFingerprint.maximumSeconds else { throw error }
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("KosaAudioMatch-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let temporary = folder.appendingPathComponent("soundtrack.mov")
            // PCM16 mono 8k caps temporary storage to 346 MB at the six-hour
            // limit. The app's minimal approved build includes MOV/PCM16.
            var args = ["-nostdin", "-v", "error", "-threads", "2", "-filter_threads", "1", "-ss", String(start), "-i", url.path,
                        "-map", "0:a:0", "-vn", "-sn", "-dn", "-t", String(min(duration ?? length - start, AudioFingerprint.maximumSeconds)),
                        "-ac", "1", "-ar", "8000", "-c:a", "pcm_s16le", "-n"]
            args.append(temporary.path)
            let result = try MediaProcess.run(executable: ffmpeg, arguments: args, processCreated: { [self] in install(process: $0) })
            install(process: nil); try checkCancellation()
            guard result.status == 0 else { throw NSError(domain: "KosaEdit.AudioMatch", code: 1, userInfo: [NSLocalizedDescriptionKey: "The video has no decodable audio soundtrack. " + String((String(data: result.stderr, encoding: .utf8) ?? "").prefix(1200))]) }
            let converted = try await readNative(url: temporary, start: 0, duration: duration, method: "FFmpeg audio-only conversion", progress: progress)
            decoded = .init(fingerprint: converted.fingerprint, assetDuration: length, method: converted.method)
        }
        let final = try FileManager.default.attributesOfItem(atPath: url.path)
        guard final[.size] as? NSNumber == originalSize, final[.modificationDate] as? Date == originalDate else {
            throw NSError(domain: "KosaEdit.AudioMatch", code: 2, userInfo: [NSLocalizedDescriptionKey: "A reference file changed during audio matching. Analyse it again."])
        }
        guard AudioMatchFingerprintCacheKey.read(url, start: start, duration: duration) == cacheKey else {
            throw NSError(domain: "KosaEdit.AudioMatch", code: 2, userInfo: [NSLocalizedDescriptionKey: "A reference file changed during audio matching. Analyse it again."])
        }
        if let cacheKey { AudioMatchFingerprintCache.shared.store(decoded, key: cacheKey) }
        return decoded
    }
    private func readNative(url: URL, start: Double, duration: Double?, method: String,
                            progress: @escaping @Sendable (Double) -> Void) async throws -> Decoded {
        let asset = AVURLAsset(url: url)
        install(asset: asset); defer { install(asset: nil) }
        let length = try await asset.load(.duration).seconds
        guard length.isFinite, length > start else { throw AudioMatchingError.invalidFormat }
        let requested = min(duration ?? length - start, length - start)
        guard requested <= AudioFingerprint.maximumSeconds else { throw AudioMatchingError.tooLong }
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        guard let track = tracks.first else { throw AudioMatchingError.invalidFormat }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: AudioFingerprint.sampleRate,
            AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw AudioMatchingError.invalidFormat }
        reader.add(output)
        reader.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 48_000), duration: CMTime(seconds: requested, preferredTimescale: 48_000))
        install(reader: reader); defer { install(reader: nil) }
        guard reader.startReading() else { throw reader.error ?? AudioMatchingError.invalidFormat }
        let builder = AudioFingerprintBuilder()
        var samplesRead = 0, lastProgress = 0.0
        let maximumSamples = Int((requested * AudioFingerprint.sampleRate).rounded(.down))
        while let sample = output.copyNextSampleBuffer() {
            try checkCancellation()
            guard let description = CMSampleBufferGetFormatDescription(sample),
                  let format = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee,
                  format.mFormatID == kAudioFormatLinearPCM, format.mBitsPerChannel == 32,
                  format.mFormatFlags & kAudioFormatFlagIsFloat != 0, format.mFormatFlags & kAudioFormatFlagIsBigEndian == 0,
                  format.mChannelsPerFrame == 1, abs(format.mSampleRate - AudioFingerprint.sampleRate) < 0.1,
                  let buffer = CMSampleBufferGetDataBuffer(sample) else { throw AudioMatchingError.invalidFormat }
            let count = CMBlockBufferGetDataLength(buffer)
            guard count % 4 == 0 else { throw AudioMatchingError.invalidFormat }
            let presentation = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            let relative = (presentation - start) * AudioFingerprint.sampleRate
            guard relative.isFinite, abs(relative) < Double(Int.max / 4) else { throw AudioMatchingError.invalidFormat }
            let target = Int(relative.rounded())
            // Honour nonzero audio-track starts, edit lists and decoder preroll.
            // File source coordinates include gaps; skipping them would return
            // a convincing match at an incorrect video Source In.
            let gap = max(0, min(maximumSamples, target) - samplesRead)
            if gap > 0 {
                var remaining = gap
                while remaining > 0 {
                    try checkCancellation()
                    let chunk = min(16384, remaining); try builder.append([Float](repeating: 0, count: chunk))
                    samplesRead += chunk; remaining -= chunk
                }
            }
            let skippedSamples = min(count / 4, max(0, samplesRead - target))
            var offset = skippedSamples * 4
            let allowedEnd = min(count, offset + max(0, maximumSamples - samplesRead) * 4)
            while offset < allowedEnd {
                try checkCancellation()
                let bytes = min(65_536, allowedEnd - offset)
                var pcm = [Float](repeating: 0, count: bytes / 4)
                let status = pcm.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(buffer, atOffset: offset, dataLength: bytes, destination: $0.baseAddress!) }
                guard status == kCMBlockBufferNoErr else { throw AudioMatchingError.invalidFormat }
                try builder.append(pcm); samplesRead += pcm.count; offset += bytes
            }
            let current = min(1, Double(samplesRead) / (requested * AudioFingerprint.sampleRate))
            if current - lastProgress >= 0.005 { progress(current); lastProgress = current }
        }
        try checkCancellation()
        guard reader.status == .completed else { throw reader.error ?? AudioMatchingError.invalidFormat }
        progress(1)
        return .init(fingerprint: builder.finish(), assetDuration: length, method: method)
    }
}
