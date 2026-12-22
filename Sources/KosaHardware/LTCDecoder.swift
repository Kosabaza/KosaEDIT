import Foundation
import KosaCore

/// One validated forward LTC word. sampleIndex is the start of the word, not
/// the later instant at which its sync word could finally be decoded.
public struct LTCDecodedFrame: Equatable, Sendable {
    public let hours: Int
    public let minutes: Int
    public let seconds: Int
    public let frames: Int
    public let dropFrame: Bool
    public let absoluteFrame: Int64
    public let sampleIndex: Int64
}

/// Streaming SMPTE ST 12-1, 80-bit biphase-mark LTC decoder. Keep this instance
/// on one serial queue. The fixed-size bit ring does not grow during silence,
/// malformed input, or long recordings. Reverse tape playback is not supported.
public final class LTCDecoder {
    public let sampleRate: Double
    public let frameRate: FrameRate
    public private(set) var totalSamples: Int64 = 0
    private var halfPeriod: Double
    private var sign = 0
    private var envelope: Float = 0
    private var dc: Float = 0
    private var previousEdge: Int64?
    private var pendingHalfStart: Int64?
    private var bits = [Bool](repeating: false, count: 80)
    private var bitStarts = [Int64](repeating: 0, count: 80)
    private var ringPosition = 0
    private var bitCount = 0
    private var sync: UInt16 = 0

    public init(sampleRate: Double, frameRate: FrameRate) {
        precondition(sampleRate.isFinite && sampleRate >= 8_000)
        self.sampleRate = sampleRate
        self.frameRate = frameRate
        halfPeriod = sampleRate / (frameRate.actual * 160)
    }

    /// Drop decoding lock after a missing capture buffer; do not join audio
    /// from opposite sides of a gap into an apparently valid timecode word.
    public func reset() {
        totalSamples = 0
        halfPeriod = sampleRate / (frameRate.actual * 160)
        sign = 0; envelope = 0; dc = 0; previousEdge = nil
        pendingHalfStart = nil; ringPosition = 0; bitCount = 0; sync = 0
    }

    public func process(_ samples: [Float]) -> [LTCDecodedFrame] {
        samples.withUnsafeBufferPointer { process($0) }
    }

    public func process(_ samples: UnsafeBufferPointer<Float>) -> [LTCDecodedFrame] {
        var decoded: [LTCDecodedFrame] = []
        for raw in samples {
            let index = totalSamples
            totalSamples += 1
            guard raw.isFinite else { loseLock(); continue }
            // Remove slowly varying DC, then use a Schmitt detector to avoid
            // multiple edges near zero in a bandwidth-limited/noisy waveform.
            dc += (raw - dc) * 0.0002
            let sample = raw - dc
            envelope = max(abs(sample), envelope * 0.9995)
            let threshold = max(Float(0.002), envelope * 0.12)
            guard envelope >= 0.006 else { continue }
            let nextSign: Int
            if sample > threshold { nextSign = 1 }
            else if sample < -threshold { nextSign = -1 }
            else { continue }
            guard nextSign != sign else { continue }
            sign = nextSign
            guard let last = previousEdge else { previousEdge = index; continue }
            let interval = Double(index - last)
            // Very short excursions cannot be a legal LTC edge.
            guard interval >= halfPeriod * 0.45 else { continue }
            previousEdge = index
            let ratio = interval / halfPeriod
            if ratio >= 0.55 && ratio < 1.5 {
                updatePeriod(interval)
                if let first = pendingHalfStart {
                    pendingHalfStart = nil
                    if let frame = append(true, start: first, end: index) { decoded.append(frame) }
                } else { pendingHalfStart = last }
            } else if ratio >= 1.5 && ratio <= 2.5 {
                updatePeriod(interval / 2)
                if pendingHalfStart != nil { bitCount = 0; sync = 0 }
                pendingHalfStart = nil
                if let frame = append(false, start: last, end: index) { decoded.append(frame) }
            } else {
                pendingHalfStart = nil; bitCount = 0; sync = 0
                halfPeriod = sampleRate / (frameRate.actual * 160)
            }
        }
        return decoded
    }

    private func loseLock() {
        previousEdge = nil; pendingHalfStart = nil; bitCount = 0; sync = 0; sign = 0
    }

    private func updatePeriod(_ measured: Double) {
        let nominal = sampleRate / (frameRate.actual * 160)
        halfPeriod = min(nominal * 1.06, max(nominal * 0.94, halfPeriod * 0.98 + measured * 0.02))
    }

    private func append(_ bit: Bool, start: Int64, end: Int64) -> LTCDecodedFrame? {
        bits[ringPosition] = bit
        bitStarts[ringPosition] = start
        ringPosition = (ringPosition + 1) % 80
        bitCount = min(80, bitCount + 1)
        // Chronological sync bits 64...79: 0011 1111 1111 1101.
        sync = (sync << 1) | (bit ? 1 : 0)
        guard bitCount == 80 && sync == 0x3FFD else { return nil }
        let firstSample = bitStarts[ringPosition]
        let duration = Double(end - firstSample)
        let expected = sampleRate / frameRate.actual
        // Frame rate is selected by the project. A 24/25/30 mismatch must not
        // quietly reinterpret the address, even if the BCD digits are legal.
        guard abs(duration - expected) <= expected * 0.015 else { return nil }
        let ordered = (0..<80).map { bits[(ringPosition + $0) % 80] }
        return Self.decodeWord(ordered, frameRate: frameRate, sampleIndex: firstSample)
    }

    /// Public for deterministic validation of codewords and format mismatch.
    /// Binary groups are intentionally left uninterpreted.
    public static func decodeWord(_ bits: [Bool], frameRate: FrameRate, sampleIndex: Int64 = 0) -> LTCDecodedFrame? {
        guard bits.count == 80 else { return nil }
        let expectedSync: [Bool] = [false, false] + [Bool](repeating: true, count: 12) + [false, true]
        guard Array(bits[64..<80]) == expectedSync else { return nil }
        // ST 12-1 biphase polarity correction: every codeword has an even
        // number of zero bits (bit 59 at 25 fps, bit 27 at the other rates).
        guard bits.filter({ !$0 }).count.isMultiple(of: 2) else { return nil }
        func value(_ start: Int, _ count: Int) -> Int {
            (0..<count).reduce(0) { $0 | (bits[start + $1] ? (1 << $1) : 0) }
        }
        let fu = value(0, 4), ft = value(8, 2)
        let su = value(16, 4), st = value(24, 3)
        let mu = value(32, 4), mt = value(40, 3)
        let hu = value(48, 4), ht = value(56, 2)
        guard fu <= 9, su <= 9, mu <= 9, hu <= 9,
              st <= 5, mt <= 5, ht <= 2 else { return nil }
        let frames = fu + ft * 10, seconds = su + st * 10
        let minutes = mu + mt * 10, hours = hu + ht * 10
        let drop = bits[10]
        guard frames < frameRate.nominal, hours < 24,
              drop == frameRate.dropFrame else { return nil }
        if drop && !minutes.isMultiple(of: 10) && seconds == 0 && frames < 2 { return nil }
        let totalMinutes = hours * 60 + minutes
        let address = Int64(((hours * 3600 + minutes * 60 + seconds) * frameRate.nominal) + frames)
        let skipped = drop ? Int64(2 * (totalMinutes - totalMinutes / 10)) : 0
        return LTCDecodedFrame(hours: hours, minutes: minutes, seconds: seconds, frames: frames,
                               dropFrame: drop, absoluteFrame: address - skipped, sampleIndex: sampleIndex)
    }
}
