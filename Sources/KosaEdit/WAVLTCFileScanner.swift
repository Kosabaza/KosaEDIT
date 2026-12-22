import Foundation
import AVFoundation
import KosaCore
import KosaHardware

enum WAVLTCScanError: Error, Equatable, LocalizedError {
    case unsupportedFile, invalidFile, changedFile, unreadable(String), invalidChannel(Int, Int), noLTC, ambiguousChannels([Int]), discontinuity(Int, Int64), rateMismatch, missingTail
    var errorDescription: String? {
        switch self {
        case .unsupportedFile: return "Select a PCM or floating-point WAV file containing an audio LTC signal."
        case .invalidFile: return "The WAV file is empty, incomplete or has an invalid audio format."
        case .changedFile: return "The WAV file changed during inspection. Finish recording or copying it, then scan again."
        case .unreadable(let detail): return "The WAV file could not be read: \(detail)"
        case .invalidChannel(let channel, let count): return "LTC channel \(channel + 1) is unavailable; the WAV file has \(count) channels."
        case .noLTC: return "No continuous LTC signal was found. Check the channel and the project frame rate, including drop frame."
        case .ambiguousChannels(let channels): return "LTC was found on multiple channels (\(channels.map { String($0 + 1) }.joined(separator: ", "))). Select the LTC channel explicitly."
        case .discontinuity(let channel, let sample): return "The LTC signal on channel \(channel + 1) jumps, repeats or has a gap near audio sample \(sample). Use a continuous LTC recording."
        case .rateMismatch: return "The LTC signal speed does not match the project frame rate. Check 24/25/29.97/30 and drop frame."
        case .missingTail: return "The LTC signal ends before the WAV recording. Use a file containing continuous LTC to its end."
        }
    }
}

/// Offline inspection never opens AVPlayer, the audio engine or any device.
/// Only one fixed-size Float32 buffer and bounded per-channel decoder state
/// exist, regardless of recording duration. All file IO/decoding is off Main.
enum WAVLTCFileScanner {
    static func inspect(url: URL, rate: FrameRate, channel: Int? = nil,
                        progress: (@Sendable (Double) -> Void)? = nil) async throws -> WAVLTCInspection {
        try Task.checkCancellation()
        let task = Task.detached(priority: .utility) {
            try scan(url: url, rate: rate, channel: channel, progress: progress)
        }
        return try await withTaskCancellationHandler(operation: { try await task.value }, onCancel: { task.cancel() })
    }

    private struct Fingerprint: Equatable {
        let size: UInt64
        let modification: Date
        let inode: UInt64
        init(_ url: URL) throws {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard let size = attributes[.size] as? NSNumber, let modified = attributes[.modificationDate] as? Date,
                  attributes[.type] as? FileAttributeType == .typeRegular else { throw WAVLTCScanError.invalidFile }
            self.size = size.uint64Value; modification = modified
            inode = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
        }
    }

    /// RIFF chunk sizes are verified independently of AVAudioFile; some readers
    /// accept an unfinished/truncated PCM data chunk as a shorter valid asset.
    private struct Header {
        let sampleCount: Int64
        let channels: Int
        let sampleRate: Double
        init(url: URL, size: UInt64) throws {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            func read(at offset: UInt64, count: Int) throws -> [UInt8] {
                guard offset <= size, UInt64(count) <= size - offset else { throw WAVLTCScanError.invalidFile }
                try handle.seek(toOffset: offset)
                let data = try handle.read(upToCount: count) ?? Data()
                guard data.count == count else { throw WAVLTCScanError.invalidFile }
                return Array(data)
            }
            func u16(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
                UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
            }
            func u32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
                (0..<4).reduce(0) { $0 | UInt32(bytes[offset + $1]) << ($1 * 8) }
            }
            func u64(_ bytes: [UInt8], _ offset: Int) -> UInt64 {
                (0..<8).reduce(0) { $0 | UInt64(bytes[offset + $1]) << ($1 * 8) }
            }
            let initial = try read(at: 0, count: 12)
            let container = String(bytes: initial[0..<4], encoding: .ascii)
            guard (container == "RIFF" || container == "RF64"), String(bytes: initial[8..<12], encoding: .ascii) == "WAVE" else { throw WAVLTCScanError.unsupportedFile }
            let rf64 = container == "RF64"
            var end = size
            if !rf64 {
                let declared = UInt64(u32(initial, 4)) + 8
                guard declared >= 12, declared <= size else { throw WAVLTCScanError.invalidFile }
                end = declared
            } else if u32(initial, 4) != UInt32.max { throw WAVLTCScanError.invalidFile }
            var offset: UInt64 = 12
            var format: (channels: Int, rate: Double, alignment: UInt64)?
            var rf64DataSize: UInt64?
            var dataSize: UInt64?
            var iterations = 0
            while offset + 8 <= end {
                try Task.checkCancellation()
                iterations += 1
                guard iterations <= 10_000 else { throw WAVLTCScanError.invalidFile }
                let chunk = try read(at: offset, count: 8)
                let id = String(bytes: chunk[0..<4], encoding: .ascii)
                var chunkSize = UInt64(u32(chunk, 4))
                let body = offset + 8
                if id == "data", rf64, chunkSize == UInt64(UInt32.max) {
                    guard let largeSize = rf64DataSize else { throw WAVLTCScanError.invalidFile }
                    chunkSize = largeSize
                }
                guard body <= end, chunkSize <= end - body else { throw WAVLTCScanError.invalidFile }
                if id == "ds64", rf64 {
                    guard chunkSize >= 28 else { throw WAVLTCScanError.invalidFile }
                    let values = try read(at: body, count: 28)
                    let riffSize = u64(values, 0)
                    guard riffSize <= UInt64.max - 8, riffSize + 8 <= size, riffSize + 8 >= body + chunkSize else { throw WAVLTCScanError.invalidFile }
                    end = riffSize + 8; rf64DataSize = u64(values, 8)
                } else if id == "fmt " {
                    guard format == nil, chunkSize >= 16 else { throw WAVLTCScanError.invalidFile }
                    let values = try read(at: body, count: Int(min(chunkSize, 40)))
                    var encoding = u16(values, 0)
                    let count = Int(u16(values, 2)), sampleRate = Double(u32(values, 4))
                    let alignment = UInt64(u16(values, 12)), bits = UInt64(u16(values, 14))
                    if encoding == 0xFFFE {
                        guard values.count >= 40, u16(values, 16) >= 22,
                              Array(values[26..<40]) == [0, 0, 0, 0, 0x10, 0, 0x80, 0, 0, 0xAA, 0, 0x38, 0x9B, 0x71] else { throw WAVLTCScanError.unsupportedFile }
                        encoding = u16(values, 24)
                    }
                    guard encoding == 1 || encoding == 3 else { throw WAVLTCScanError.unsupportedFile }
                    guard count > 0, count <= 64, sampleRate >= 8_000, sampleRate <= 384_000,
                          [8, 16, 24, 32, 64].contains(bits), encoding != 3 || bits == 32 || bits == 64,
                          alignment == UInt64(count) * (bits / 8), alignment > 0 else { throw WAVLTCScanError.invalidFile }
                    format = (count, sampleRate, alignment)
                } else if id == "data" {
                    guard dataSize == nil else { throw WAVLTCScanError.invalidFile }
                    dataSize = chunkSize
                }
                let padded = chunkSize + (chunkSize & 1)
                guard padded <= UInt64.max - body else { throw WAVLTCScanError.invalidFile }
                offset = body + padded
            }
            guard let format, let dataSize, dataSize > 0, dataSize % format.alignment == 0,
                  !rf64 || rf64DataSize != nil, dataSize / format.alignment <= UInt64(Int64.max) else { throw WAVLTCScanError.invalidFile }
            channels = format.channels; sampleRate = format.rate
            sampleCount = Int64(dataSize / format.alignment)
        }
    }

    private final class ChannelState {
        let channel: Int
        let decoder: LTCDecoder
        var first: LTCDecodedFrame?
        var last: LTCDecodedFrame?
        var count: Int64 = 0
        var consecutive = 0
        var maximumConsecutive = 0
        var wraps = 0
        var discontinuitySample: Int64?
        init(channel: Int, sampleRate: Double, rate: FrameRate) {
            self.channel = channel; decoder = LTCDecoder(sampleRate: sampleRate, frameRate: rate)
        }
        func accept(_ frame: LTCDecodedFrame, rate: FrameRate) {
            if first == nil { first = frame }
            if let previous = last {
                let distance = Timecode.forwardDistance(from: previous.absoluteFrame, to: frame.absoluteFrame, rate: rate)
                let sampleDistance = Double(frame.sampleIndex - previous.sampleIndex)
                let expected = decoder.sampleRate / rate.actual
                // A missing/invalid word is a real gap, even if later addresses
                // appear consistent with the recording clock.
                let follows = distance == 1 && abs(sampleDistance - expected) <= max(4, expected * 0.015)
                if follows {
                    consecutive += 1
                    if frame.absoluteFrame < previous.absoluteFrame { wraps += 1 }
                } else {
                    discontinuitySample = discontinuitySample ?? frame.sampleIndex
                    consecutive = 1
                }
            } else { consecutive = 1 }
            maximumConsecutive = max(maximumConsecutive, consecutive)
            last = frame; count += 1
        }
    }

    private static func scan(url: URL, rate: FrameRate, channel: Int?, progress: (@Sendable (Double) -> Void)?) throws -> WAVLTCInspection {
        guard url.isFileURL, url.pathExtension.lowercased() == "wav" else { throw WAVLTCScanError.unsupportedFile }
        do {
            try Task.checkCancellation()
            let initial = try Fingerprint(url)
            let header = try Header(url: url, size: initial.size)
            if let channel, !(0..<header.channels).contains(channel) { throw WAVLTCScanError.invalidChannel(channel, header.channels) }
            let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
            let format = file.processingFormat
            guard file.length == header.sampleCount, Int(format.channelCount) == header.channels,
                  format.sampleRate == header.sampleRate,
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16_384) else { throw WAVLTCScanError.invalidFile }
            let channels = channel.map { [$0] } ?? Array(0..<header.channels)
            let states = channels.map { ChannelState(channel: $0, sampleRate: format.sampleRate, rate: rate) }
            var samples: Int64 = 0
            var lastProgress = Date.distantPast
            var lastFingerprint = Date()
            progress?(0)
            while samples < header.sampleCount {
                try Task.checkCancellation()
                let remaining = header.sampleCount - samples
                try file.read(into: buffer, frameCount: AVAudioFrameCount(min(16_384, remaining)))
                let count = Int(buffer.frameLength)
                guard count > 0, let pointers = buffer.floatChannelData else { throw WAVLTCScanError.invalidFile }
                for state in states {
                    try Task.checkCancellation()
                    let decoded = state.decoder.process(UnsafeBufferPointer(start: pointers[state.channel], count: count))
                    for frame in decoded { state.accept(frame, rate: rate) }
                }
                samples += Int64(count)
                let now = Date()
                if now.timeIntervalSince(lastProgress) >= 0.1 {
                    progress?(Double(samples) / Double(header.sampleCount)); lastProgress = now
                }
                if now.timeIntervalSince(lastFingerprint) >= 0.5 {
                    guard try Fingerprint(url) == initial else { throw WAVLTCScanError.changedFile }
                    lastFingerprint = now
                }
            }
            try Task.checkCancellation()
            guard samples == header.sampleCount, try Fingerprint(url) == initial else { throw WAVLTCScanError.changedFile }
            let candidates = states.filter { $0.maximumConsecutive >= 3 }
            guard !candidates.isEmpty else { throw WAVLTCScanError.noLTC }
            guard candidates.count == 1 else { throw WAVLTCScanError.ambiguousChannels(candidates.map(\.channel)) }
            let selected = candidates[0]
            guard let first = selected.first, let last = selected.last else { throw WAVLTCScanError.noLTC }
            if let sample = selected.discontinuitySample { throw WAVLTCScanError.discontinuity(selected.channel, sample) }
            let measured = Double(last.sampleIndex - first.sampleIndex) / Double(selected.count - 1)
            let expected = format.sampleRate / rate.actual
            // This average distinguishes 29.97 NDF from 30 fps; address bits
            // alone do not. Two sample positions absorb quantization at short
            // durations while long recordings retain a 400 ppm speed check.
            guard abs(measured - expected) <= max(2 / Double(selected.count - 1), expected * 0.0004) else { throw WAVLTCScanError.rateMismatch }
            let tail = Double(header.sampleCount - last.sampleIndex) / expected
            guard tail <= 2.25 else { throw WAVLTCScanError.missingTail }
            let durationSeconds = Double(header.sampleCount) / format.sampleRate
            let frames = durationSeconds * rate.actual
            guard frames.isFinite, frames > 0, frames < Double(Int64.max) else { throw WAVLTCScanError.invalidFile }
            // The decoder timestamps the start of the word, so no additional
            // decode latency may be subtracted here. Round to the nearest
            // project-frame boundary if capture began inside an LTC word.
            let offsetFrames = Int64((Double(first.sampleIndex) / expected).rounded())
            let detectedStart = Timecode.normalized(first.absoluteFrame - offsetFrames, rate: rate)
            let reference = WAVLTCReference(path: url.path, channel: selected.channel, frameRate: rate,
                sampleRate: format.sampleRate, sampleCount: header.sampleCount,
                firstDecodedFrame: first.absoluteFrame, firstSampleIndex: first.sampleIndex,
                detectedStartFrame: detectedStart)
            var diagnostics: [String] = []
            if Double(first.sampleIndex) > expected * 2 { diagnostics.append("Leading audio before LTC lock is included in the song duration.") }
            if selected.wraps > 0 { diagnostics.append("LTC crosses midnight; the imported song must fit within one project timecode day.") }
            progress?(1)
            try Task.checkCancellation()
            return WAVLTCInspection(reference: reference, suggestedName: url.deletingPathExtension().lastPathComponent,
                channelCount: header.channels, durationSeconds: durationSeconds, durationFrames: Int64(frames.rounded()),
                decodedFrameCount: selected.count, lastDecodedFrame: last.absoluteFrame,
                lastSampleIndex: last.sampleIndex, midnightWrapCount: selected.wraps, diagnostics: diagnostics)
        } catch is CancellationError { throw CancellationError() }
        catch let error as WAVLTCScanError { throw error }
        catch { throw WAVLTCScanError.unreadable(error.localizedDescription) }
    }
}
