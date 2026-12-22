import AVFoundation
import Accelerate
import Foundation

/// Reads reference audio outside the UI thread. Calls for the same pending path
/// share one read; changing the path or calling cancel discards older callbacks.
/// Completion always runs on the serial utility queue, including cached results.
final class ReferenceWaveformLoader: @unchecked Sendable {
    typealias Waveform = (peaks: [Float], duration: Double)
    typealias Completion = (Result<Waveform, Error>) -> Void

    private final class Request {
        let path: String?
        var completions: [Completion]
        init(path: String?, completion: @escaping Completion) {
            self.path = path
            completions = [completion]
        }
    }

    private struct CacheKey: Hashable {
        let path: String
        let modified: Date
        let size: UInt64
    }

    private enum LoadingError: LocalizedError {
        case invalidFormat, fileChanged
        var errorDescription: String? {
            switch self {
            case .invalidFormat: return "The reference audio format could not be read."
            case .fileChanged: return "The reference audio file changed while its waveform was being read."
            }
        }
    }

    private let queue = DispatchQueue(label: "KosaEdit.reference-waveform", qos: .utility)
    private let lock = NSLock()
    private let binCount: Int
    private let cacheLimit: Int
    private var request: Request?
    private var workerScheduled = false
    // Only the utility queue touches the cache and its LRU order.
    private var cache: [CacheKey: Waveform] = [:]
    private var cacheOrder: [CacheKey] = []

    init(binCount: Int = 1200, cacheLimit: Int = 8) {
        self.binCount = min(120_000, max(1, binCount))
        self.cacheLimit = min(64, max(1, cacheLimit))
    }

    func load(path: String?, completion: @escaping Completion) {
        let normalized = path.map { URL(fileURLWithPath: $0).standardizedFileURL.path }
        lock.lock()
        if let request, request.path == normalized {
            request.completions.append(completion)
            lock.unlock()
            return
        }
        request = Request(path: normalized, completion: completion)
        let schedule = !workerScheduled
        workerScheduled = true
        lock.unlock()
        if schedule { queue.async { [weak self] in self?.drain() } }
    }

    /// Cooperative cancellation is checked between bounded audio blocks. Already
    /// delivered callbacks cannot be recalled; callers must guard their UI token.
    func cancel() {
        lock.lock()
        request = nil
        lock.unlock()
    }

    private func isCurrent(_ candidate: Request) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return request === candidate
    }

    private func drain() {
        while true {
            lock.lock()
            guard let candidate = request else {
                workerScheduled = false
                lock.unlock()
                return
            }
            lock.unlock()

            let result: Result<Waveform, Error>
            do {
                guard let waveform = try read(candidate) else { continue }
                result = .success(waveform)
            } catch {
                result = .failure(error)
            }

            lock.lock()
            guard request === candidate else { lock.unlock(); continue }
            let callbacks = candidate.completions
            request = nil
            lock.unlock()
            for callback in callbacks { callback(result) }
        }
    }

    private func key(for path: String) throws -> CacheKey {
        let attributes = try FileManager.default.attributesOfItem(atPath: path)
        guard let modified = attributes[.modificationDate] as? Date,
              let size = attributes[.size] as? NSNumber else { throw LoadingError.invalidFormat }
        return CacheKey(path: path, modified: modified, size: size.uint64Value)
    }

    private func read(_ candidate: Request) throws -> Waveform? {
        guard isCurrent(candidate) else { return nil }
        guard let path = candidate.path else { return ([], 0) }
        let cacheKey = try key(for: path)
        if let waveform = cache[cacheKey] {
            touch(cacheKey)
            return waveform
        }
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: path), commonFormat: .pcmFormatFloat32, interleaved: false)
        let length = file.length
        let format = file.processingFormat
        guard length >= 0, format.sampleRate.isFinite, format.sampleRate > 0,
              format.channelCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16_384) else { throw LoadingError.invalidFormat }
        var peaks = [Float](repeating: 0, count: binCount)
        var offset: AVAudioFramePosition = 0
        while offset < length {
            guard isCurrent(candidate) else { return nil }
            let frames = AVAudioFrameCount(min(Int64(buffer.frameCapacity), length - offset))
            try file.read(into: buffer, frameCount: frames)
            guard buffer.frameLength > 0, let channels = buffer.floatChannelData else { throw LoadingError.invalidFormat }
            accumulate(channels, channelCount: Int(format.channelCount), frameCount: Int(buffer.frameLength),
                       offset: offset, length: length, peaks: &peaks)
            offset += Int64(buffer.frameLength)
        }
        guard isCurrent(candidate) else { return nil }
        guard try key(for: path) == cacheKey else { throw LoadingError.fileChanged }
        let waveform: Waveform = (peaks, Double(length) / format.sampleRate)
        // Replace older metadata versions of the same path, then enforce LRU size.
        for previous in cacheOrder.filter({ $0.path == path }) {
            cache.removeValue(forKey: previous)
            cacheOrder.removeAll { $0 == previous }
        }
        cache[cacheKey] = waveform
        touch(cacheKey)
        while cacheOrder.count > cacheLimit {
            cache.removeValue(forKey: cacheOrder.removeFirst())
        }
        return waveform
    }

    private func touch(_ key: CacheKey) {
        cacheOrder.removeAll { $0 == key }
        cacheOrder.append(key)
    }

    /// Audio blocks usually span only a few display bins. Reduce each channel's
    /// contiguous range with Accelerate instead of recomputing a bin and updating
    /// the same peak for every sample. Integer boundaries avoid large products.
    private func accumulate(_ channels: UnsafePointer<UnsafeMutablePointer<Float>>, channelCount: Int,
                            frameCount: Int, offset: Int64, length: Int64, peaks: inout [Float]) {
        let bins = Int64(binCount), quotient = length / bins, remainder = length % bins
        func boundary(_ bin: Int64) -> Int64 {
            bin * quotient + (bin * remainder + bins - 1) / bins
        }
        var frame = 0
        var bin = min(binCount - 1, Int(Double(offset) * Double(binCount) / Double(max(1, length))))
        while frame < frameCount {
            // Files shorter than the bin count have empty bins. Every sample
            // must land in its own true bin rather than filling those gaps.
            while bin < binCount - 1 && boundary(Int64(bin + 1)) <= offset + Int64(frame) { bin += 1 }
            let end = min(frameCount, Int(min(Int64(frameCount), boundary(Int64(bin + 1)) - offset)))
            guard end > frame else { break }
            var peak = peaks[bin]
            for channel in 0..<channelCount {
                let samples = channels[channel].advanced(by: frame)
                var maximum: Float = 0
                vDSP_maxmgv(samples, 1, &maximum, vDSP_Length(end - frame))
                if maximum.isFinite { peak = max(peak, maximum) }
                else {
                    // A corrupt non-finite PCM sample must not hide valid
                    // neighbours or contaminate the entire waveform.
                    for index in 0..<(end - frame) {
                        let value = abs(samples[index])
                        if value.isFinite { peak = max(peak, value) }
                    }
                }
            }
            peaks[bin] = peak
            frame = end
        }
    }
}
