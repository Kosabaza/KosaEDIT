import Foundation
import Accelerate

public struct AudioMatchCandidate: Identifiable, Equatable, Sendable {
    public var id: Int { offsetFrames }
    public let offsetFrames: Int
    /// Position in the long recording corresponding to the start of the query.
    public var sourceInSeconds: Double { Double(offsetFrames) * AudioFingerprint.hopSeconds }
    /// Similarity of changing frequency bands. This is a score, not a probability.
    public let similarity: Double
    public let matchingAnchors: Int
    public let coverage: Double
    public var tentative: Bool { similarity < 0.57 || coverage < 0.52 }
    public init(offsetFrames: Int, similarity: Double, matchingAnchors: Int, coverage: Double) {
        self.offsetFrames = offsetFrames; self.similarity = similarity
        self.matchingAnchors = matchingAnchors; self.coverage = coverage
    }
}

public struct AudioMatchResult: Equatable, Sendable {
    public let candidates: [AudioMatchCandidate]
    public let ambiguous: Bool
    public let queryDuration: Double
    public let sourceDuration: Double
    public var precisionSeconds: Double { AudioFingerprint.hopSeconds }
    public init(candidates: [AudioMatchCandidate], ambiguous: Bool, queryDuration: Double, sourceDuration: Double) {
        self.candidates = candidates; self.ambiguous = ambiguous
        self.queryDuration = queryDuration; self.sourceDuration = sourceDuration
    }
}

/// Compact 24-byte spectral/temporal descriptors, independent of PCM duration.
/// Input must be mono 8 kHz; streaming builders reject more than six hours.
public struct AudioFingerprint: Sendable {
    public static let sampleRate = 8_000.0
    public static let windowSize = 512
    public static let hopSize = 256
    public static let hopSeconds = Double(hopSize) / sampleRate
    public static let maximumSeconds = 6 * 60 * 60.0
    public let features: [Int8]
    public let hashes: [UInt32]
    public let frameCount: Int
    public var duration: Double { Double(frameCount) * Self.hopSeconds }
    public init(features: [Int8], hashes: [UInt32]) {
        self.features = features; self.hashes = hashes
        frameCount = min(features.count / 24, hashes.count / 2)
    }
}

public enum AudioMatchingError: LocalizedError {
    case tooLong, insufficientAudio, noDistinctiveAudio, invalidFormat
    public var errorDescription: String? {
        switch self {
        case .tooLong: return "Audio matching supports recordings up to six hours. Split longer recordings first."
        case .insufficientAudio: return "Choose at least four seconds of reference audio and a longer video soundtrack."
        case .noDistinctiveAudio: return "The reference contains too little distinctive sound. Choose a longer section with music or speech."
        case .invalidFormat: return "The soundtrack could not be decoded for audio matching."
        }
    }
}

/// FFT scratch and input storage stay bounded; descriptors use about 3.6 MB/hour.
public final class AudioFingerprintBuilder {
    private let setup: FFTSetup
    private var hann = [Float](repeating: 0, count: AudioFingerprint.windowSize)
    private var real = [Float](repeating: 0, count: AudioFingerprint.windowSize / 2)
    private var imaginary = [Float](repeating: 0, count: AudioFingerprint.windowSize / 2)
    private var window = [Float](repeating: 0, count: AudioFingerprint.windowSize)
    private var pending: [Float] = []
    private var features: [Int8] = []
    private var hashes: [UInt32] = []
    private var previous: [[Float]] = []
    private var consumed = 0
    private let maximumSamples: Int
    private let boundaries = [5, 8, 11, 15, 21, 29, 40, 55, 76, 104, 143, 195, 249]
    public init(maximumSeconds: Double = AudioFingerprint.maximumSeconds) {
        maximumSamples = Int(min(AudioFingerprint.maximumSeconds, max(0.5, maximumSeconds.isFinite ? maximumSeconds : AudioFingerprint.maximumSeconds)) * AudioFingerprint.sampleRate)
        setup = vDSP_create_fftsetup(9, FFTRadix(kFFTRadix2))!
        vDSP_hann_window(&hann, vDSP_Length(hann.count), Int32(vDSP_HANN_NORM))
    }
    deinit { vDSP_destroy_fftsetup(setup) }
    public func append(_ samples: [Float]) throws {
        guard samples.count <= maximumSamples - consumed else { throw AudioMatchingError.tooLong }
        consumed += samples.count
        pending.append(contentsOf: samples.map { $0.isFinite ? $0 : 0 })
        var start = 0
        while pending.count - start >= AudioFingerprint.windowSize {
            for i in window.indices { window[i] = pending[start + i] * hann[i] }
            real.withUnsafeMutableBufferPointer { r in imaginary.withUnsafeMutableBufferPointer { im in
                var split = DSPSplitComplex(realp: r.baseAddress!, imagp: im.baseAddress!)
                window.withUnsafeBufferPointer { w in w.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: 256) {
                    vDSP_ctoz($0, 2, &split, 1, 256)
                } }
                vDSP_fft_zrip(setup, &split, 1, 9, FFTDirection(FFT_FORWARD))
            } }
            var bands = [Float](repeating: 0, count: 12)
            for b in bands.indices {
                var energy: Float = 0
                for bin in boundaries[b]..<boundaries[b + 1] { energy += real[bin] * real[bin] + imaginary[bin] * imaginary[bin] }
                bands[b] = log10(max(1e-12, energy / Float(boundaries[b + 1] - boundaries[b])))
            }
            let mean = bands.reduce(0, +) / 12
            var spectrum = bands.map { $0 - mean }
            normalize(&spectrum)
            var delta = previous.first.map { old in zip(bands, old).map { $0 - $1 } } ?? [Float](repeating: 0, count: 12)
            // Remove broadband gain changes. Musical frequency changes survive.
            let deltaMean = delta.reduce(0, +) / 12
            delta = delta.map { $0 - deltaMean }; normalize(&delta)
            previous.append(bands); if previous.count > 3 { previous.removeFirst() }
            features.append(contentsOf: (spectrum + delta).map { Int8(max(-127, min(127, ($0 * 100).rounded()))) })
            let peak = spectrum.indices.sorted { spectrum[$0] > spectrum[$1] }
            let transient = delta.indices.sorted { abs(delta[$0]) > abs(delta[$1]) }
            hashes.append(UInt32(peak[0] | peak[1] << 4 | peak[2] << 8) + 1)
            hashes.append(0x10000 | UInt32(transient[0] | transient[1] << 4 | (delta[transient[0]] > 0 ? 1 : 0) << 8 | (delta[transient[1]] > 0 ? 1 : 0) << 9))
            start += AudioFingerprint.hopSize
        }
        if start > 0 { pending.removeFirst(start) }
    }
    public func finish() -> AudioFingerprint { .init(features: features, hashes: hashes) }
    private func normalize(_ vector: inout [Float]) {
        let norm = sqrt(vector.reduce(Float(0)) { $0 + $1 * $1 })
        if norm > 0.01 { for i in vector.indices { vector[i] /= norm } }
        else { vector = [Float](repeating: 0, count: vector.count) }
    }
}

public enum AudioReferenceMatcher {
    /// Sparse hash votes nominate positions; complete temporal/spectral features
    /// verify them. Repeated choruses remain separate candidates, never auto-applied.
    public static func match(query: AudioFingerprint, source: AudioFingerprint,
                             cancelled: () -> Bool = { false }, progress: (Double) -> Void = { _ in }) throws -> AudioMatchResult {
        guard query.frameCount >= 120, source.frameCount >= query.frameCount else { throw AudioMatchingError.insufficientAudio }
        var changingWindows = 0
        for frame in stride(from: 2, to: query.frameCount, by: 4) {
            var energy = 0
            for band in 12..<24 {
                let value = Int(query.features[frame * 24 + band]); energy += value * value
            }
            if energy > 100 { changingWindows += 1 }
        }
        guard changingWindows >= min(30, query.frameCount / 8) else { throw AudioMatchingError.noDistinctiveAudio }
        let count = source.frameCount, maxOffset = count - query.frameCount
        var postings: [UInt32: [Int32]] = [:]
        // Sample dense repeated buckets uniformly. This prevents both quadratic
        // matching and the beginning of a long repeated song monopolising a key.
        var occurrences: [UInt32: Int] = [:]
        for frame in 0..<count {
            if frame % 2048 == 0 { if cancelled() { throw CancellationError() }; progress(Double(frame) / Double(count) * 0.35) }
            for hash in source.hashes[(frame * 2)..<(frame * 2 + 2)] {
                let seen = (occurrences[hash] ?? 0) + 1; occurrences[hash] = seen
                if seen <= 256 { postings[hash, default: []].append(Int32(frame)) }
                else {
                    // Deterministic reservoir, bounded to 256 positions per key.
                    var mixed = UInt64(seen) &* 0x9e3779b97f4a7c15
                    mixed ^= mixed >> 29
                    let slot = Int(mixed % UInt64(seen))
                    if slot < 256 { postings[hash]![slot] = Int32(frame) }
                }
            }
        }
        var votes: [Int: Int] = [:]
        for frame in stride(from: 2, to: query.frameCount - 2, by: 3) {
            if frame % 99 == 2 { if cancelled() { throw CancellationError() }; progress(0.35 + Double(frame) / Double(query.frameCount) * 0.25) }
            for hash in query.hashes[(frame * 2)..<(frame * 2 + 2)] {
                for sourceFrame in postings[hash] ?? [] {
                    let offset = Int(sourceFrame) - frame
                    if offset >= 0, offset <= maxOffset { votes[offset / 2, default: 0] += 1 }
                }
            }
        }
        let ranked = votes.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(80)
        let correlationPositions = try correlationNominations(query: query, source: source, cancelled: cancelled)
        let nominations = ranked.map { (offset: $0.key * 2, votes: $0.value) } + correlationPositions.map { (offset: $0, votes: 0) }
        var evaluated: Set<Int> = [], candidates: [AudioMatchCandidate] = []
        for (index, bin) in nominations.enumerated() {
            if cancelled() { throw CancellationError() }; progress(0.6 + 0.4 * Double(index) / Double(nominations.count))
            for offset in max(0, bin.offset - 2)...min(maxOffset, bin.offset + 3) where !evaluated.contains(offset) {
                evaluated.insert(offset)
                let (score, coverage) = similarity(query: query, source: source, offset: offset)
                if score >= 0.45, coverage >= 0.45 {
                    candidates.append(.init(offsetFrames: offset, similarity: score, matchingAnchors: bin.votes, coverage: coverage))
                }
            }
        }
        candidates.sort { $0.similarity == $1.similarity ? $0.offsetFrames < $1.offsetFrames : $0.similarity > $1.similarity }
        var separate: [AudioMatchCandidate] = []
        for candidate in candidates where !separate.contains(where: { abs($0.offsetFrames - candidate.offsetFrames) < 32 }) {
            separate.append(candidate); if separate.count == 5 { break }
        }
        let ambiguous = separate.count > 1
        progress(1)
        return .init(candidates: separate, ambiguous: ambiguous, queryDuration: query.duration, sourceDuration: source.duration)
    }
    /// FFT correlation examines every possible offset, including soundtracks
    /// whose EQ/reverberation changes make sparse hashes less consistent.
    /// Complex buffers have a strict six-hour upper bound (under 32 MB).
    private static func correlationNominations(query: AudioFingerprint, source: AudioFingerprint, cancelled: () -> Bool) throws -> [Int] {
        let qCount = query.frameCount, sCount = source.frameCount, offsets = sCount - qCount + 1
        var size = 1, exponent = 0
        while size < sCount + qCount { size *= 2; exponent += 1 }
        guard let setup = vDSP_create_fftsetup(vDSP_Length(exponent), FFTRadix(kFFTRadix2)) else { return [] }
        defer { vDSP_destroy_fftsetup(setup) }
        var sr = [Float](repeating: 0, count: size), si = sr, qr = sr, qi = sr
        var sums = [Float](repeating: 0, count: offsets)
        for band in 0..<24 {
            if cancelled() { throw CancellationError() }
            sr.withUnsafeMutableBufferPointer { $0.initialize(repeating: 0) }
            si.withUnsafeMutableBufferPointer { $0.initialize(repeating: 0) }
            qr.withUnsafeMutableBufferPointer { $0.initialize(repeating: 0) }
            qi.withUnsafeMutableBufferPointer { $0.initialize(repeating: 0) }
            var qMean: Float = 0, sMean: Float = 0
            for frame in 0..<qCount { qMean += Float(query.features[frame * 24 + band]) }
            for frame in 0..<sCount { sMean += Float(source.features[frame * 24 + band]) }
            qMean /= Float(qCount); sMean /= Float(sCount)
            for frame in 0..<qCount { qr[qCount - frame - 1] = (Float(query.features[frame * 24 + band]) - qMean) / 100 }
            for frame in 0..<sCount { sr[frame] = (Float(source.features[frame * 24 + band]) - sMean) / 100 }
            sr.withUnsafeMutableBufferPointer { srp in si.withUnsafeMutableBufferPointer { sip in
                qr.withUnsafeMutableBufferPointer { qrp in qi.withUnsafeMutableBufferPointer { qip in
                    var a = DSPSplitComplex(realp: srp.baseAddress!, imagp: sip.baseAddress!)
                    var b = DSPSplitComplex(realp: qrp.baseAddress!, imagp: qip.baseAddress!)
                    vDSP_fft_zip(setup, &a, 1, vDSP_Length(exponent), FFTDirection(FFT_FORWARD))
                    vDSP_fft_zip(setup, &b, 1, vDSP_Length(exponent), FFTDirection(FFT_FORWARD))
                    for i in 0..<size {
                        let re = srp[i] * qrp[i] - sip[i] * qip[i]
                        sip[i] = srp[i] * qip[i] + sip[i] * qrp[i]; srp[i] = re
                    }
                    vDSP_fft_zip(setup, &a, 1, vDSP_Length(exponent), FFTDirection(FFT_INVERSE))
                } }
            } }
            let scale = Float(band < 12 ? 0.35 : 0.65) / Float(size * qCount)
            for offset in 0..<offsets { sums[offset] += sr[offset + qCount - 1] * scale }
        }
        let ranked = sums.indices.sorted { sums[$0] > sums[$1] }
        var selected: [Int] = []
        for offset in ranked where !selected.contains(where: { abs($0 - offset) < 16 }) {
            selected.append(offset); if selected.count == 40 { break }
        }
        return selected
    }
    private static func similarity(query: AudioFingerprint, source: AudioFingerprint, offset: Int) -> (Double, Double) {
        var total = 0.0, good = 0, samples = 0
        // At most 360 evenly spaced windows per nomination; cost does not grow
        // with a long reference query or six-hour source recording.
        let step = max(1, query.frameCount / 360)
        for frame in stride(from: 2, to: query.frameCount - 2, by: step) {
            let q = frame * 24, s = (offset + frame) * 24
            var staticDot = 0.0, dynamicDot = 0.0, qNorm = 0.0, sNorm = 0.0, qDynamic = 0.0, sDynamic = 0.0
            for b in 0..<12 {
                let a = Double(query.features[q + b]), z = Double(source.features[s + b])
                staticDot += a * z; qNorm += a * a; sNorm += z * z
                let ad = Double(query.features[q + 12 + b]), zd = Double(source.features[s + 12 + b])
                dynamicDot += ad * zd; qDynamic += ad * ad; sDynamic += zd * zd
            }
            guard qNorm > 100, sNorm > 100, qDynamic > 100, sDynamic > 100 else { continue }
            let score = 0.35 * staticDot / sqrt(qNorm * sNorm) + 0.65 * dynamicDot / sqrt(qDynamic * sDynamic)
            total += score; good += score > 0.5 ? 1 : 0; samples += 1
        }
        guard samples >= 30 else { return (0, 0) }
        return (total / Double(samples), Double(good) / Double(samples))
    }
}
