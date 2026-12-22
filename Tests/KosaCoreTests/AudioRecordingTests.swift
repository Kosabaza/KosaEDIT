import AVFoundation
import Foundation
import Testing
import KosaCore
@testable import KosaHardware

@Suite struct AudioRecordingTests {
    private func directory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-audio-recording-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    private func chunks(_ data: Data) -> [String: Data] {
        var result: [String: Data] = [:], offset = 12
        while offset + 8 <= data.count {
            let key = String(data: data[offset..<(offset + 4)], encoding: .ascii) ?? ""
            let size = Int(u32(data, offset + 4)); offset += 8
            guard size <= data.count - offset else { break }
            result[key] = Data(data[offset..<(offset + size)]); offset += size + size % 2
        }
        return result
    }
    private func u32(_ data: Data, _ at: Int) -> UInt32 { (0..<4).reduce(0) { $0 | UInt32(data[at + $1]) << ($1 * 8) } }
    private func u64(_ data: Data, _ at: Int) -> UInt64 { (0..<8).reduce(0) { $0 | UInt64(data[at + $1]) << ($1 * 8) } }
    @Test func bwfTimeReferenceAndIXMLAtEveryProjectRate() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        for rate in FrameRate.allCases {
            let url = root.appendingPathComponent("\(rate.rawValue).wav")
            let frame = try Timecode.parse(rate.dropFrame ? "01:02:03;04" : "01:02:03:04", rate: rate)
            let anchor = AudioTimecodeAnchor(framePosition: Double(frame) + 0.25, hostUptime: 100, frameRate: rate, clock: "LTC locked")
            let writer = try BWFPCMWriter(url: url, sampleRate: 48_000, channels: 2, anchor: anchor, description: "Show · song")
            try writer.append(interleaved: [0.5, -0.5, 0.25, -0.25, 0, 1]); try writer.finish()
            let data = try Data(contentsOf: url), contents = chunks(data)
            #expect(String(data: data.prefix(4), encoding: .ascii) == "RIFF")
            #expect(u32(data, 4) == UInt32(data.count - 8))
            let bext = try #require(contents["bext"])
            #expect(u64(bext, 338) == anchor.sampleReference(sampleRate: 48_000))
            #expect(bext[346] == 1 && bext[347] == 0)
            #expect(bext.count > 602)
            let xmlData = try #require(contents["iXML"])
            let xml = try #require(String(data: xmlData, encoding: .utf8))
            #expect(xml.contains("<TIMECODE_FLAG>\(rate.dropFrame ? "DF" : "NDF")</TIMECODE_FLAG>"))
            #expect(xml.contains("<START_TIMECODE>\(Timecode.format(frame, rate: rate))</START_TIMECODE>"))
            let audio = try AVAudioFile(forReading: url)
            #expect(audio.length == 3)
            #expect(audio.processingFormat.channelCount == 2)
            #expect(audio.processingFormat.sampleRate == 48_000)
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: 3)); try audio.read(into: buffer)
            #expect(abs(buffer.floatChannelData![0][0] - 0.5) < 0.000_001)
            #expect(abs(buffer.floatChannelData![1][0] + 0.5) < 0.000_001)
        }
    }
    @Test func pcmClippingOddDataPaddingAndExclusiveDestination() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("actual-LTC.wav")
        let writer = try BWFPCMWriter(url: url, sampleRate: 96_000, channels: 1)
        try writer.append(interleaved: [-2, 2, .nan, .infinity, 0.125]); try writer.finish(); try writer.finish()
        let before = try Data(contentsOf: url), contents = chunks(before)
        #expect(contents["bext"] == nil && contents["iXML"] == nil)
        #expect(contents["data"]?.count == 15)
        #expect(before.count.isMultiple(of: 2))
        #expect(u32(before, 4) == UInt32(before.count - 8))
        #expect(throws: (any Error).self) { _ = try BWFPCMWriter(url: url, sampleRate: 96_000, channels: 1) }
        #expect(try Data(contentsOf: url) == before)
        let audio = try AVAudioFile(forReading: url)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: 5)); try audio.read(into: buffer)
        #expect(buffer.floatChannelData![0][0] == -1)
        #expect(buffer.floatChannelData![0][1] < 1 && buffer.floatChannelData![0][1] > 0.999)
        #expect(buffer.floatChannelData![0][2] == 0 && buffer.floatChannelData![0][3] == 0)
        #expect(abs(buffer.floatChannelData![0][4] - 0.125) < 0.000_001)
        #expect(throws: (any Error).self) { try writer.append(interleaved: [0]) }
    }
    @Test func firstSampleClockPrecisionAndOptionRoundTrip() throws {
        for rate in FrameRate.allCases {
            let anchor = AudioTimecodeAnchor(framePosition: -0.5, hostUptime: 5, frameRate: rate, clock: "Internal clock")
            let expected = UInt64(((Double(rate.framesPerDay) - 0.5) / rate.actual * 44_100).rounded())
            #expect(anchor.sampleReference(sampleRate: 44_100) == expected)
            #expect(AudioTimecodeAnchor(framePosition: .nan, hostUptime: 5, frameRate: rate, clock: "").sampleReference(sampleRate: 48_000) == nil)
            #expect(AudioTimecodeAnchor(framePosition: 0, hostUptime: .infinity, frameRate: rate, clock: "").sampleReference(sampleRate: 48_000) == nil)
        }
        let choice = AudioRecordingOptions(deviceUID: "Scarlett USB stable UID", deviceName: "Scarlett 2i2 USB", channel: 1, channelCount: 1, directoryPath: "/offline/show")
        #expect(try JSONDecoder().decode(AudioRecordingOptions.self, from: JSONEncoder().encode(choice)) == choice)
        #expect(AudioRecordingOptions(channel: -10, channelCount: 80).normalized.channel == 0)
        #expect(AudioRecordingOptions(channel: 100, channelCount: 80).normalized.channelCount == 2)
        #expect(try JSONDecoder().decode(AudioRecordingOptions.self, from: Data("{}".utf8)).automaticallyPlaceOnTimeline)
        #expect(!AudioRecordingOptions(automaticallyPlaceOnTimeline: false).normalized.automaticallyPlaceOnTimeline)
    }
    @Test func workerWritesNativeAudioAndMetadataWithoutDroppingTail() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("independent-audio.wav")
        let session = PCMRecordingSession(), completed = DispatchSemaphore(value: 0)
        let result = LockedRecordingStatus()
        session.onStatus = { status in if status.phase == .completed || status.phase == .failed { result.set(status); completed.signal() } }
        let anchor = AudioTimecodeAnchor(framePosition: 90_000.125, hostUptime: 500, frameRate: .fps25, clock: "LTC locked")
        try session.start(url: url) { uptime, completion in
            #expect(uptime == 500)
            completion(anchor)
        }
        for block in 0..<30 { session.enqueue(interleaved: [Float](repeating: 0.125, count: 512), sampleRate: 48_000, channels: 1, uptime: 500 + Double(block * 512) / 48_000) }
        session.addClockEvent(.init(framePosition: 100_000, hostUptime: 500.1, frameRate: .fps25, clock: "LTC jump"))
        session.stop()
        #expect(completed.wait(timeout: .now() + 4) == .success)
        let final = try #require(result.get())
        #expect(final.phase == .completed)
        #expect(final.sampleFrames == 30 * 512)
        #expect(final.bytesWritten == 30 * 512 * 3)
        #expect(final.firstSampleTimecode == "01:00:00:00")
        #expect(final.firstSampleAnchor == anchor)
        #expect(final.clockEvents.first?.sampleFrame == 4_800)
        #expect(try AVAudioFile(forReading: url).length == 30 * 512)
        let sidecar = try Data(contentsOf: url.appendingPathExtension("clock-events.json"))
        let log = try #require(JSONSerialization.jsonObject(with: sidecar) as? [String: Any])
        #expect((log["clockChanges"] as? [[String: Any]])?.count == 1)
        #expect((log["firstSample"] as? [String: Any])?["hostUptime"] as? Double == 500)
    }
    @Test func workerFailsClosedOnGapAndCanRestartAfterFinalization() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let first = root.appendingPathComponent("gap.wav"), second = root.appendingPathComponent("clean.wav")
        let session = PCMRecordingSession(), completed = DispatchSemaphore(value: 0), result = LockedRecordingStatus()
        session.onStatus = { status in if status.phase == .completed || status.phase == .failed { result.set(status); completed.signal() } }
        try session.start(url: first)
        session.enqueue(interleaved: [Float](repeating: 0.1, count: 512), sampleRate: 48_000, channels: 1, uptime: 2)
        session.enqueue(interleaved: [Float](repeating: 0.1, count: 512), sampleRate: 48_000, channels: 1, uptime: 3)
        session.stop()
        #expect(completed.wait(timeout: .now() + 4) == .success)
        #expect(result.get()?.phase == .failed)
        #expect(result.get()?.message.contains("discontinuity") == true)
        #expect(try AVAudioFile(forReading: first).length == 512)
        // A status notification occurs just before the worker clears its final
        // ownership; wait for a new Start to become admissible, without I/O retry.
        var started = false
        for _ in 0..<20 { do { try session.start(url: second); started = true; break } catch { Thread.sleep(forTimeInterval: 0.005) } }
        #expect(started)
        session.enqueue(interleaved: [0.25], sampleRate: 44_100, channels: 1, uptime: 5); session.stop()
        #expect(completed.wait(timeout: .now() + 4) == .success)
        #expect(result.get()?.phase == .completed)
        #expect(try AVAudioFile(forReading: second).length == 1)
    }
    @Test func noSamplesAndUnresolvedFirstSampleNeverProduceMislabelledAudio() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("cancelled.wav")
        let session = PCMRecordingSession(), done = DispatchSemaphore(value: 0), result = LockedRecordingStatus()
        session.onStatus = { status in if status.phase == .failed { result.set(status); done.signal() } }
        try session.start(url: url) { _, completion in completion(nil) }
        session.enqueue(interleaved: [0.1], sampleRate: 48_000, channels: 1, uptime: 1); session.stop()
        #expect(done.wait(timeout: .now() + 4) == .success)
        #expect(result.get()?.phase == .failed)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
    @Test func longRecordingPromotesToRF64AndRetainsPCMAnd64BitCounts() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("RF64.wav")
        let writer = try BWFPCMWriter(url: url, sampleRate: 48_000, channels: 1)
        writer.riff32BitLimit = 1
        try writer.append(interleaved: [0.5, 0.25, -0.25, -0.5]); try writer.finish()
        let data = try Data(contentsOf: url)
        #expect(String(data: data.prefix(4), encoding: .ascii) == "RF64")
        #expect(u32(data, 4) == UInt32.max)
        #expect(String(data: data[12..<16], encoding: .ascii) == "ds64")
        #expect(u64(data, 20) == UInt64(data.count - 8))
        #expect(u64(data, 28) == 12 && u64(data, 36) == 4)
        let audio = try AVAudioFile(forReading: url)
        #expect(audio.length == 4 && audio.processingFormat.sampleRate == 48_000)
    }
    @Test func recordedReceivedLTCRemainsDecodableAtItsOriginalSamplePositions() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("received-LTC.wav")
        var signal = [Float](repeating: 0, count: 23), polarity: Float = 0.77
        for frame in 0..<12 {
            let packed: [UInt8] = [UInt8(frame % 10), UInt8(frame / 10), 0, 0, 0, 0, 1, 0, 0xFC, 0xBF]
            var bits: [Bool] = packed.flatMap { (byte: UInt8) -> [Bool] in (0..<8).map { (byte & (UInt8(1) << $0)) != 0 } }
            bits[59] = !bits.filter { !$0 }.count.isMultiple(of: 2)
            for bit in bits {
                polarity = -polarity
                signal.append(contentsOf: repeatElement(polarity, count: bit ? 12 : 24))
                if bit { polarity = -polarity; signal.append(contentsOf: repeatElement(polarity, count: 12)) }
            }
        }
        polarity = -polarity; signal.append(contentsOf: repeatElement(polarity, count: 24))
        let original = LTCDecoder(sampleRate: 48_000, frameRate: .fps25).process(signal)
        let writer = try BWFPCMWriter(url: url, sampleRate: 48_000, channels: 1)
        for offset in stride(from: 0, to: signal.count, by: 511) { try writer.append(interleaved: Array(signal[offset..<min(signal.count, offset + 511)])) }
        try writer.finish()
        let audio = try AVAudioFile(forReading: url)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(signal.count)))
        try audio.read(into: buffer)
        let recorded = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
        let decoded = LTCDecoder(sampleRate: 48_000, frameRate: .fps25).process(recorded)
        #expect(decoded.map(\.absoluteFrame) == (0..<12).map { Int64(90_000 + $0) })
        #expect(decoded.map(\.sampleIndex) == original.map(\.sampleIndex))
        #expect(recorded.count == signal.count)
        #expect(zip(recorded, signal).allSatisfy { abs($0.0 - $0.1) < 0.000_001 })
    }
    @Test func immediateStopWithoutSamplesFailsClearlyAndDoesNotCreateAWAV() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("empty.wav"), session = PCMRecordingSession(), done = DispatchSemaphore(value: 0), result = LockedRecordingStatus()
        session.onStatus = { value in if value.phase == .failed || value.phase == .completed { result.set(value) } }
        try session.start(url: url); session.stop { done.signal() }
        #expect(done.wait(timeout: .now() + 3) == .success)
        #expect(result.get()?.phase == .failed)
        #expect(result.get()?.message.contains("No audio samples") == true)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
    @Test func clockChangesUseExactWrittenSampleOffsetsAndIgnoreAfterFileEvents() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("sample-mapped.wav"), session = PCMRecordingSession(), done = DispatchSemaphore(value: 0), result = LockedRecordingStatus()
        session.onStatus = { value in if value.phase == .failed || value.phase == .completed { result.set(value) } }
        let origin = AudioTimecodeAnchor(framePosition: 90_000, hostUptime: 5, frameRate: .fps25, clock: "LTC locked")
        try session.start(url: url) { _, completion in completion(origin) }
        for index in 0..<10 { session.enqueue(interleaved: [Float](repeating: 0.1, count: 513), sampleRate: 48_000, channels: 1, uptime: 5 + Double(index * 513) / 48_000) }
        session.addClockEvent(.init(framePosition: 100_000, hostUptime: 5 + 2_300.0 / 48_000, frameRate: .fps25, clock: "LTC jump"))
        session.addClockEvent(.init(framePosition: 110_000, hostUptime: 8, frameRate: .fps25, clock: "Later stop", playbackSpeed: 0))
        session.stop { done.signal() }
        #expect(done.wait(timeout: .now() + 3) == .success)
        let final = try #require(result.get())
        #expect(final.phase == .completed && final.sampleFrames == 5_130)
        #expect(final.clockEvents.count == 1)
        #expect(final.clockEvents[0].sampleFrame == 2_300)
        #expect(abs(final.clockEvents[0].anchor.framePosition - 100_000) < 0.000_001)
    }
    @Test func invalidHugeOrNonfiniteClockCoordinatesNeverTrapOrProducePlacement() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let huge = AudioTimecodeAnchor(framePosition: 1e100, hostUptime: 1, frameRate: .fps25, clock: "Invalid")
        #expect(huge.sampleReference(sampleRate: 48_000) == nil)
        #expect(throws: (any Error).self) { _ = try BWFPCMWriter(url: root.appendingPathComponent("invalid.wav"), sampleRate: 48_000, channels: 1, anchor: huge) }
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("invalid.wav").path))
        let session = PCMRecordingSession(), done = DispatchSemaphore(value: 0), result = LockedRecordingStatus()
        session.onStatus = { value in if value.phase == .failed || value.phase == .completed { result.set(value) } }
        try session.start(url: root.appendingPathComponent("bad-event.wav"))
        session.addClockEvent(.init(framePosition: 0, hostUptime: .nan, frameRate: .fps25, clock: "Invalid"))
        session.stop { done.signal() }
        #expect(done.wait(timeout: .now() + 3) == .success)
        #expect(result.get()?.phase == .failed)
    }
}

private final class LockedRecordingStatus: @unchecked Sendable {
    private let lock = NSLock(); private var status: PCMRecordingStatus?
    func set(_ value: PCMRecordingStatus) { lock.lock(); status = value; lock.unlock() }
    func get() -> PCMRecordingStatus? { lock.lock(); defer { lock.unlock() }; return status }
}
