import Foundation
import AVFoundation

private final class ProgressProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Double] = []
    private var background = true
    func append(_ value: Double) { lock.lock(); defer { lock.unlock() }; values.append(value); background = background && !Thread.isMainThread }
    var snapshot: ([Double], Bool) { lock.lock(); defer { lock.unlock() }; return (values, background) }
}

@main private struct WAVLTCFileRegression {
    static var passes = 0
    static var failures = 0
    static func check(_ condition: @autoclosure () -> Bool, _ label: String) {
        if condition() { passes += 1; print("PASS \(label)") }
        else { failures += 1; print("FAIL \(label)") }
    }
    static func expectedError(_ expected: (WAVLTCScanError) -> Bool, label: String, operation: () async throws -> Void) async {
        do { try await operation(); check(false, label) }
        catch let error as WAVLTCScanError { check(expected(error), label) }
        catch { check(false, "\(label): \(error)") }
    }
    static func main() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-wav-ltc-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        for rate in FrameRate.allCases {
            for sampleRate in [44_100.0, 48_000.0, 96_000.0] {
                let start = try Timecode.parse(rate.dropFrame ? "01:01:00;02" : "01:01:00:02", rate: rate)
                let generated = waveform((0..<12).map { start + Int64($0) }, rate: rate, sampleRate: sampleRate)
                let url = directory.appendingPathComponent("Song \(rate.rawValue) \(Int(sampleRate)).WAV")
                try writeWAV(url, channels: [generated], sampleRate: Int(sampleRate))
                let probe = ProgressProbe()
                let result = try await WAVLTCFileScanner.inspect(url: url, rate: rate, progress: { probe.append($0) })
                check(result.detectedStartFrame == start, "\(rate.rawValue) \(Int(sampleRate)) Hz uses frame start without decode latency")
                check(result.reference.firstSampleIndex == 23 && result.decodedFrameCount == 12,
                      "\(rate.rawValue) \(Int(sampleRate)) Hz reads actual words across chunk boundaries")
                check(result.suggestedName == url.deletingPathExtension().lastPathComponent && result.reference.channel == 0 && result.channelCount == 1,
                      "\(rate.rawValue) \(Int(sampleRate)) Hz preserves basename and mono channel")
                check(result.durationFrames == 12 && result.reference.sampleCount == Int64(generated.count),
                      "\(rate.rawValue) \(Int(sampleRate)) Hz derives song duration from file samples")
                let progress = probe.snapshot
                check(progress.0.first == 0 && progress.0.last == 1 && progress.0 == progress.0.sorted() && progress.1,
                      "\(rate.rawValue) \(Int(sampleRate)) Hz scan and progress run off Main")
            }
        }
        let rate = FrameRate.fps25
        let base: Int64 = 90_000
        let clean = waveform((0..<20).map { base + Int64($0) }, rate: rate, sampleRate: 48_000)
        for (bits, float, extensible, rf64) in [(24, false, false, false), (32, false, true, false), (32, true, false, false), (64, true, true, false), (16, false, false, true)] {
            let formatURL = directory.appendingPathComponent("format-\(bits)-\(float)-\(extensible)-\(rf64).wav")
            try writeWAV(formatURL, channels: [clean], sampleRate: 48_000, bitDepth: bits, floatingPoint: float, extensible: extensible, rf64: rf64)
            let formatResult = try await WAVLTCFileScanner.inspect(url: formatURL, rate: rate)
            check(formatResult.detectedStartFrame == base && formatResult.decodedFrameCount == 20 && formatResult.reference.sampleCount == Int64(clean.count),
                  "Actual \(bits)-bit \(float ? "float" : "PCM") \(extensible ? "extensible" : "standard") \(rf64 ? "RF64" : "RIFF") decodes with bounded Float32 conversion")
        }
        let stereo = directory.appendingPathComponent("My music.wav")
        try writeWAV(stereo, channels: [[Float](repeating: 0, count: clean.count), clean], sampleRate: 48_000)
        let automatic = try await WAVLTCFileScanner.inspect(url: stereo, rate: rate)
        check(automatic.selectedChannel == 1 && automatic.channelCount == 2, "Auto detects the right stereo channel")
        let explicit = try await WAVLTCFileScanner.inspect(url: stereo, rate: rate, channel: 1)
        check(explicit == automatic, "Manual zero-based channel matches auto inspection")
        await expectedError({ $0 == .noLTC }, label: "Wrong manual channel reports no LTC") {
            _ = try await WAVLTCFileScanner.inspect(url: stereo, rate: rate, channel: 0)
        }
        await expectedError({ $0 == .invalidChannel(2, 2) }, label: "Unavailable channel is rejected") {
            _ = try await WAVLTCFileScanner.inspect(url: stereo, rate: rate, channel: 2)
        }
        let duplicate = directory.appendingPathComponent("duplicate.wav")
        try writeWAV(duplicate, channels: [clean, clean], sampleRate: 48_000)
        await expectedError({ $0 == .ambiguousChannels([0, 1]) }, label: "Auto never silently chooses ambiguous duplicate LTC channels") {
            _ = try await WAVLTCFileScanner.inspect(url: duplicate, rate: rate)
        }
        let chosen = try await WAVLTCFileScanner.inspect(url: duplicate, rate: rate, channel: 0)
        check(chosen.selectedChannel == 0 && chosen.detectedStartFrame == base, "Explicit channel resolves duplicate ambiguity")
        let mixed = directory.appendingPathComponent("different addresses.wav")
        let other = waveform((0..<20).map { base + 10_000 + Int64($0) }, rate: rate, sampleRate: 48_000)
        try writeWAV(mixed, channels: [clean, other], sampleRate: 48_000)
        await expectedError({ $0 == .ambiguousChannels([0, 1]) }, label: "Auto refuses conflicting valid timecodes") {
            _ = try await WAVLTCFileScanner.inspect(url: mixed, rate: rate)
        }
        let leading = directory.appendingPathComponent("Leading.wav")
        let leader = [Float](repeating: 0, count: 96_000) + clean
        try writeWAV(leading, channels: [leader], sampleRate: 48_000)
        let leadResult = try await WAVLTCFileScanner.inspect(url: leading, rate: rate)
        check(leadResult.detectedStartFrame == base - 50 && leadResult.reference.firstSampleIndex == 96_023,
              "Leading audio is back-calculated from first word sample position")
        check(leadResult.durationFrames == 70 && !leadResult.diagnostics.isEmpty, "Leading audio stays in duration with explicit diagnostic")
        let partial = directory.appendingPathComponent("partial word.wav")
        try writeWAV(partial, channels: [Array(clean.dropFirst(571))], sampleRate: 48_000)
        let partialResult = try await WAVLTCFileScanner.inspect(url: partial, rate: rate)
        check(partialResult.reference.firstDecodedFrame == base + 1 && partialResult.detectedStartFrame == base,
              "Capture inside first word anchors next word to nearest file-start frame")
        await expectedError({ $0 == .noLTC }, label: "24/25 mismatch cannot import plausible BCD at wrong speed") {
            _ = try await WAVLTCFileScanner.inspect(url: stereo, rate: .fps24)
        }
        let nearRate = directory.appendingPathComponent("29.97.wav")
        try writeWAV(nearRate, channels: [waveform((0..<60).map { base + Int64($0) }, rate: .fps2997, sampleRate: 48_000)], sampleRate: 48_000)
        await expectedError({ $0 == .rateMismatch }, label: "Measured signal clock distinguishes 29.97 NDF from 30") {
            _ = try await WAVLTCFileScanner.inspect(url: nearRate, rate: .fps30)
        }
        await expectedError({ $0 == .noLTC }, label: "Drop-frame flag mismatch is rejected") {
            _ = try await WAVLTCFileScanner.inspect(url: nearRate, rate: .fps2997DF)
        }
        let dfURL = directory.appendingPathComponent("drop-frame-minute.wav")
        let dfStart = try Timecode.parse("00:00:59;28", rate: .fps2997DF)
        try writeWAV(dfURL, channels: [waveform((0..<8).map { dfStart + Int64($0) }, rate: .fps2997DF, sampleRate: 44_100)], sampleRate: 44_100)
        let dfResult = try await WAVLTCFileScanner.inspect(url: dfURL, rate: .fps2997DF)
        check(dfResult.detectedStartFrame == dfStart && dfResult.decodedFrameCount == 8 && dfResult.lastDecodedFrame == dfStart + 7 &&
              Timecode.format(dfResult.lastDecodedFrame, rate: .fps2997DF) == "00:01:00;07",
              "Actual drop-frame minute transition skips labels 00/01 without treating them as a gap")
        let tooShort = directory.appendingPathComponent("two words.wav")
        try writeWAV(tooShort, channels: [waveform([base, base + 1], rate: rate, sampleRate: 48_000)], sampleRate: 48_000)
        await expectedError({ $0 == .noLTC }, label: "Two isolated valid addresses are not a sustained lock") {
            _ = try await WAVLTCFileScanner.inspect(url: tooShort, rate: rate)
        }
        let silence = directory.appendingPathComponent("silence.wav")
        try writeWAV(silence, channels: [[Float](repeating: 0, count: 48_000)], sampleRate: 48_000)
        await expectedError({ $0 == .noLTC }, label: "Pure silence cannot create a song") {
            _ = try await WAVLTCFileScanner.inspect(url: silence, rate: rate)
        }
        for (label, addresses) in [
            ("forward jump", [base, base + 1, base + 2, base + 3, base + 40, base + 41, base + 42]),
            ("repeated word", [base, base + 1, base + 2, base + 2, base + 3, base + 4, base + 5]),
            ("backward jump", [base, base + 1, base + 2, base - 4, base - 3, base - 2, base - 1])
        ] {
            let url = directory.appendingPathComponent(label + ".wav")
            try writeWAV(url, channels: [waveform(addresses, rate: rate, sampleRate: 48_000)], sampleRate: 48_000)
            await expectedError({ if case .discontinuity = $0 { return true }; return false }, label: "Full-file scan rejects \(label) after initial lock") {
                _ = try await WAVLTCFileScanner.inspect(url: url, rate: rate)
            }
        }
        let gap = directory.appendingPathComponent("signal gap.wav")
        var gapSamples = clean
        gapSamples.insert(contentsOf: [Float](repeating: 0, count: 7_680), at: 23 + 5 * 1_920)
        try writeWAV(gap, channels: [gapSamples], sampleRate: 48_000)
        await expectedError({ if case .discontinuity = $0 { return true }; return false }, label: "Audio silence between LTC words cannot be joined into continuous timeline") {
            _ = try await WAVLTCFileScanner.inspect(url: gap, rate: rate)
        }
        let invalidWord = directory.appendingPathComponent("bad word.wav")
        try writeWAV(invalidWord, channels: [waveform((0..<20).map { base + Int64($0) }, rate: rate, sampleRate: 48_000, corruptIndex: 8)], sampleRate: 48_000)
        await expectedError({ if case .discontinuity = $0 { return true }; return false }, label: "Missing malformed LTC word fails whole-file continuity") {
            _ = try await WAVLTCFileScanner.inspect(url: invalidWord, rate: rate)
        }
        let tail = directory.appendingPathComponent("missing tail.wav")
        try writeWAV(tail, channels: [clean + [Float](repeating: 0, count: 48_000)], sampleRate: 48_000)
        await expectedError({ $0 == .missingTail }, label: "Trailing silence cannot silently extend valid LTC song") {
            _ = try await WAVLTCFileScanner.inspect(url: tail, rate: rate)
        }
        let midnight = directory.appendingPathComponent("midnight.wav")
        try writeWAV(midnight, channels: [waveform((0..<8).map { (rate.framesPerDay - 4 + Int64($0)) % rate.framesPerDay }, rate: rate, sampleRate: 48_000)], sampleRate: 48_000)
        let midnightResult = try await WAVLTCFileScanner.inspect(url: midnight, rate: rate)
        check(midnightResult.midnightWrapCount == 1 && midnightResult.detectedStartFrame == rate.framesPerDay - 4,
              "Midnight wrap is correctly unwrapped and reported")
        let dfMidnightURL = directory.appendingPathComponent("DF midnight.wav")
        let dfRate = FrameRate.fps2997DF
        try writeWAV(dfMidnightURL, channels: [waveform((0..<8).map { (dfRate.framesPerDay - 4 + Int64($0)) % dfRate.framesPerDay }, rate: dfRate, sampleRate: 96_000)], sampleRate: 96_000)
        let dfMidnight = try await WAVLTCFileScanner.inspect(url: dfMidnightURL, rate: dfRate)
        check(dfMidnight.midnightWrapCount == 1 && dfMidnight.decodedFrameCount == 8 && dfMidnight.detectedStartFrame == dfRate.framesPerDay - 4,
              "Actual drop-frame midnight uses project framesPerDay rather than nominal30fps day")
        do {
            _ = try WAVSongImport.prepare(requests: [.init(inspection: midnightResult)], project: .init(frameRate: rate))
            check(false, "Midnight import must not silently truncate")
        } catch let error as WAVSongImportError {
            if case .invalidRange = error { check(true, "Midnight import must not silently truncate") }
            else { check(false, "Midnight import wrong error: \(error)") }
        }
        let normalized = try WAVSongImport.prepare(requests: [.init(inspection: midnightResult, startFrame: 0)], project: .init(frameRate: rate))
        check(normalized.count == 1 && normalized[0].ltcReference == midnightResult.reference && normalized[0].audioPath == nil,
              "Operator timing override retains original LTC provenance without audible attachment")
        let changedExtension = directory.appendingPathComponent("not wav.mp3")
        try FileManager.default.copyItem(at: stereo, to: changedExtension)
        await expectedError({ $0 == .unsupportedFile }, label: "Non-WAV extension is rejected") {
            _ = try await WAVLTCFileScanner.inspect(url: changedExtension, rate: rate)
        }
        let truncated = directory.appendingPathComponent("truncated.wav")
        try FileManager.default.copyItem(at: stereo, to: truncated)
        let truncatedHandle = try FileHandle(forWritingTo: truncated)
        try truncatedHandle.truncate(atOffset: UInt64(44 + clean.count)); try truncatedHandle.close()
        await expectedError({ $0 == .invalidFile }, label: "Truncated declared WAV data is rejected before decoding") {
            _ = try await WAVLTCFileScanner.inspect(url: truncated, rate: rate)
        }
        let canceled = Task { try await WAVLTCFileScanner.inspect(url: stereo, rate: rate) }
        canceled.cancel()
        do { _ = try await canceled.value; check(false, "Cancellation propagates to detached scanner") }
        catch is CancellationError { check(true, "Cancellation propagates to detached scanner") }
        let sparseURL = directory.appendingPathComponent("hour-long-sparse.wav")
        try writeSparseWAV(sparseURL, sampleCount: 172_800_000)
        let firstChunk = DispatchSemaphore(value: 0)
        let proceed = DispatchSemaphore(value: 0)
        let sparse = Task {
            try await WAVLTCFileScanner.inspect(url: sparseURL, rate: rate, progress: { value in
                if value > 0 { firstChunk.signal(); _ = proceed.wait(timeout: .now() + 2) }
            })
        }
        let didRead = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: firstChunk.wait(timeout: .now() + 5) == .success)
            }
        }
        sparse.cancel(); proceed.signal()
        do { _ = try await sparse.value; check(false, "Cancellation interrupts real streamed hour-long sparse WAV after a bounded chunk") }
        catch is CancellationError { check(didRead, "Cancellation interrupts real streamed hour-long sparse WAV after a bounded chunk") }
        let changingURL = directory.appendingPathComponent("changed.wav")
        try FileManager.default.copyItem(at: stereo, to: changingURL)
        let writer = try FileHandle(forWritingTo: changingURL)
        let changedProbe = ProgressProbe()
        await expectedError({ $0 == .changedFile }, label: "Changing WAV during asynchronous scan is rejected atomically") {
            _ = try await WAVLTCFileScanner.inspect(url: changingURL, rate: rate, progress: { value in
                changedProbe.append(value)
                if value == 0 { _ = try? writer.seekToEnd(); try? writer.write(contentsOf: Data([0])) }
            })
        }
        try writer.close()
        let imported = try WAVSongImport.prepare(requests: [.init(inspection: automatic, name: "  Editable song  ")], project: .init(frameRate: rate))
        check(imported[0].name == "Editable song" && imported[0].startFrame == base && imported[0].durationFrames == 20 &&
              imported[0].audioPath == nil && imported[0].videoPath == nil && imported[0].shots.isEmpty,
              "Actual WAV inspection creates editable named song without playing LTC")
        let project = ShowProject(frameRate: rate, scenes: imported)
        let encoded = try JSONEncoder().encode(project)
        let decoded = try JSONDecoder().decode(ShowProject.self, from: encoded)
        check(decoded == project && decoded.scenes[0].ltcReference == automatic.reference,
              "Actual decoded LTC path/channel/sample provenance round-trips in project")
        let sourceText = try String(contentsOfFile: "Sources/KosaEdit/WAVLTCFileScanner.swift", encoding: .utf8)
        check(!sourceText.contains("AVPlayer(") && !sourceText.contains("AVAudioEngine("), "Offline scanner does not create playback or device engines")
        print("WAV LTC FILE REGRESSIONS: \(passes) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }

    /// Independent LTC word encoder and PCM WAV writer. No production decoder
    /// or import code is used to generate the test signal.
    private static func waveform(_ addresses: [Int64], rate: FrameRate, sampleRate: Double, corruptIndex: Int? = nil) -> [Float] {
        var samples = [Float](repeating: 0, count: 23)
        var elapsed = 23.0
        var polarity: Float = 0.8
        let half = sampleRate / (rate.actual * 160)
        func segment(_ duration: Double) {
            elapsed += duration
            while samples.count < Int(elapsed.rounded()) { samples.append(polarity) }
        }
        for (wordIndex, address) in addresses.enumerated() {
            let c = Timecode.format(address, rate: rate).split(whereSeparator: { $0 == ":" || $0 == ";" }).map { Int($0)! }
            var bits = [Bool](repeating: false, count: 80)
            func digit(_ value: Int, _ start: Int, _ width: Int) { for bit in 0..<width { bits[start + bit] = value & (1 << bit) != 0 } }
            digit(c[3] % 10, 0, 4); digit(c[3] / 10, 8, 2); digit(c[2] % 10, 16, 4); digit(c[2] / 10, 24, 3)
            digit(c[1] % 10, 32, 4); digit(c[1] / 10, 40, 3); digit(c[0] % 10, 48, 4); digit(c[0] / 10, 56, 2)
            bits[10] = rate.dropFrame; for bit in 66...77 { bits[bit] = true }; bits[79] = true
            let parity = rate == .fps25 ? 59 : 27
            bits[parity] = !bits.filter({ !$0 }).count.isMultiple(of: 2)
            if wordIndex == corruptIndex { bits[12].toggle() }
            for bit in bits {
                polarity = -polarity
                if bit { segment(half); polarity = -polarity; segment(half) } else { segment(half * 2) }
            }
        }
        polarity = -polarity; segment(half * 2)
        return samples
    }
    private static func writeWAV(_ url: URL, channels: [[Float]], sampleRate: Int, bitDepth: Int = 16,
                                 floatingPoint: Bool = false, extensible: Bool = false, rf64: Bool = false) throws {
        guard let first = channels.first, channels.allSatisfy({ $0.count == first.count }) else { fatalError("Invalid test waveform") }
        var data = Data()
        func text(_ value: String) { data.append(contentsOf: value.utf8) }
        func u16(_ value: UInt16) { var v = value.littleEndian; withUnsafeBytes(of: &v) { data.append(contentsOf: $0) } }
        func u32(_ value: UInt32) { var v = value.littleEndian; withUnsafeBytes(of: &v) { data.append(contentsOf: $0) } }
        func u64(_ value: UInt64) { var v = value.littleEndian; withUnsafeBytes(of: &v) { data.append(contentsOf: $0) } }
        let byteWidth = bitDepth / 8
        let bytes = UInt32(first.count * channels.count * byteWidth)
        let fmtSize: UInt32 = extensible ? 40 : 16
        let totalBytes = UInt64(12 + (rf64 ? 36 : 0) + 8 + fmtSize + 8 + bytes + (bytes & 1))
        text(rf64 ? "RF64" : "RIFF"); u32(rf64 ? UInt32.max : UInt32(totalBytes - 8)); text("WAVE")
        if rf64 { text("ds64"); u32(28); u64(totalBytes - 8); u64(UInt64(bytes)); u64(UInt64(first.count)); u32(0) }
        text("fmt "); u32(fmtSize)
        let encoding: UInt16 = floatingPoint ? 3 : 1
        u16(extensible ? 0xFFFE : encoding); u16(UInt16(channels.count)); u32(UInt32(sampleRate)); u32(UInt32(sampleRate * channels.count * byteWidth))
        u16(UInt16(channels.count * byteWidth)); u16(UInt16(bitDepth))
        if extensible { u16(22); u16(UInt16(bitDepth)); u32(0); u32(UInt32(encoding)); u16(0); u16(0x10); data.append(contentsOf: [0x80, 0, 0, 0xAA, 0, 0x38, 0x9B, 0x71]) }
        text("data"); u32(rf64 ? UInt32.max : bytes)
        for index in first.indices {
            for channel in channels {
                if floatingPoint {
                    if bitDepth == 32 { u32(channel[index].bitPattern) } else { u64(Double(channel[index]).bitPattern) }
                } else {
                    let maximum = (Int64(1) << (bitDepth - 1)) - 1
                    let value = Int64((Double(channel[index]) * Double(maximum)).rounded())
                    for byte in 0..<byteWidth { data.append(UInt8(truncatingIfNeeded: value >> (byte * 8))) }
                }
            }
        }
        if bytes & 1 == 1 { data.append(0) }
        try data.write(to: url, options: .atomic)
    }
    private static func writeSparseWAV(_ url: URL, sampleCount: Int64) throws {
        try writeWAV(url, channels: [[]], sampleRate: 48_000)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        var riff = UInt32(36 + sampleCount * 2).littleEndian
        var data = UInt32(sampleCount * 2).littleEndian
        try handle.seek(toOffset: 4); try withUnsafeBytes(of: &riff) { try handle.write(contentsOf: $0) }
        try handle.seek(toOffset: 40); try withUnsafeBytes(of: &data) { try handle.write(contentsOf: $0) }
        try handle.truncate(atOffset: UInt64(44 + sampleCount * 2))
    }
}
