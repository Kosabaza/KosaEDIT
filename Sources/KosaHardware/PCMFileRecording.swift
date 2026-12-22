import AVFoundation
import Foundation
import KosaCore
import Darwin

public struct PCMRecordingStatus: Equatable, Sendable {
    public enum Phase: String, Sendable { case idle, waitingForSamples, recording, finishing, completed, failed }
    public var phase: Phase = .idle
    public var url: URL?
    public var sessionID: UUID?
    public var sampleRate: Double = 0
    public var channels: Int = 0
    public var sampleFrames: Int64 = 0
    public var bytesWritten: Int64 = 0
    public var message = ""
    public var firstSampleTimecode: String?
    public var clock: String?
    public var firstSampleAnchor: AudioTimecodeAnchor?
    public var clockEvents: [RecordedAudioClockEvent] = []
    public var isActive: Bool { phase == .waitingForSamples || phase == .recording || phase == .finishing }
    public var elapsedSeconds: Double { sampleRate > 0 ? Double(sampleFrames) / sampleRate : 0 }
    public init() {}
}

/// Little-endian 24-bit PCM with native input sample rate. The RIFF header
/// reserves ds64 space, so a long recording can become RF64 without rewriting
/// the audio. A file is opened exclusively and is never silently overwritten.
public final class BWFPCMWriter {
    public private(set) var framesWritten: Int64 = 0
    public private(set) var dataBytes: UInt64 = 0
    public let sampleRate: Double
    public let channels: Int
    private let handle: FileHandle
    private let dataSizeOffset: UInt64
    private let dataOffset: UInt64
    private var closed = false
    // Lowered by inert regression tests to exercise RF64 promotion on a small
    // real WAV instead of writing several gigabytes of synthetic audio.
    var riff32BitLimit: UInt64 = UInt64(UInt32.max)
    public init(url: URL, sampleRate: Double, channels: Int, anchor: AudioTimecodeAnchor? = nil,
                description: String = "KosaEdit audio recording", date: Date = Date()) throws {
        guard url.isFileURL, url.pathExtension.lowercased() == "wav", sampleRate.isFinite,
              (8_000...384_000).contains(sampleRate), sampleRate.rounded() == sampleRate,
              (1...2).contains(channels), anchor == nil || anchor!.sampleReference(sampleRate: sampleRate) != nil else {
            throw LTCAudioError.message("Choose a valid WAV destination and audio format.")
        }
        let descriptor = open(url.path, O_WRONLY | O_CREAT | O_EXCL, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else {
            throw LTCAudioError.message(errno == EEXIST ? "Choose a new recording filename. Existing files are not overwritten." : "Cannot create the audio recording at the selected location.")
        }
        handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        self.sampleRate = sampleRate; self.channels = channels
        var header = Data()
        header.ascii("RIFF"); header.le(UInt32(0)); header.ascii("WAVE")
        header.ascii("JUNK"); header.le(UInt32(28)); header.append(Data(repeating: 0, count: 28))
        var format = Data(); format.le(UInt16(1)); format.le(UInt16(channels)); format.le(UInt32(sampleRate))
        format.le(UInt32(sampleRate) * UInt32(channels * 3)); format.le(UInt16(channels * 3)); format.le(UInt16(24))
        header.chunk("fmt ", format)
        if let anchor {
            var bext = Data()
            bext.fixedASCII(description, count: 256); bext.fixedASCII("KosaEdit", count: 32)
            bext.fixedASCII(UUID().uuidString.replacingOccurrences(of: "-", with: ""), count: 32)
            let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = TimeZone(identifier: "Europe/Warsaw")
            formatter.dateFormat = "yyyy-MM-dd"; bext.fixedASCII(formatter.string(from: date), count: 10)
            formatter.dateFormat = "HH:mm:ss"; bext.fixedASCII(formatter.string(from: date), count: 8)
            bext.le(anchor.sampleReference(sampleRate: sampleRate)!); bext.le(UInt16(1))
            bext.append(Data(repeating: 0, count: 254))
            let history = "A=PCM,F=\(Int(sampleRate)),W=24,M=\(channels == 1 ? "mono" : "stereo"),T=KosaEdit \(anchor.frameRate.rawValue) \(anchor.clock)\r\n"
            bext.ascii(history)
            header.chunk("bext", bext)
            let rate = anchor.frameRate == .fps2997 || anchor.frameRate == .fps2997DF ? "30000/1001" : "\(anchor.frameRate.nominal)/1"
            let label = Timecode.format(Int64(anchor.framePosition.rounded(.down)), rate: anchor.frameRate)
            let reference = anchor.sampleReference(sampleRate: sampleRate)!
            let xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><BWFXML><IXML_VERSION>1.5</IXML_VERSION><SPEED><MASTER_SPEED>\(rate)</MASTER_SPEED><CURRENT_SPEED>\(rate)</CURRENT_SPEED><TIMECODE_RATE>\(rate)</TIMECODE_RATE><TIMECODE_FLAG>\(anchor.frameRate.dropFrame ? "DF" : "NDF")</TIMECODE_FLAG></SPEED><BEXT><BWF_TIME_REFERENCE_LOW>\(UInt32(truncatingIfNeeded: reference))</BWF_TIME_REFERENCE_LOW><BWF_TIME_REFERENCE_HIGH>\(reference >> 32)</BWF_TIME_REFERENCE_HIGH></BEXT><KOSAEDIT><START_TIMECODE>\(label)</START_TIMECODE><CLOCK>\(Self.xmlEscaped(anchor.clock))</CLOCK><TIMECODE_SCOPE>first audio sample; subsequent timeline changes are in the clock-events JSON sidecar</TIMECODE_SCOPE></KOSAEDIT></BWFXML>"
            header.chunk("iXML", Data(xml.utf8))
        }
        header.ascii("data"); dataSizeOffset = UInt64(header.count); header.le(UInt32(0)); dataOffset = UInt64(header.count)
        do { try handle.write(contentsOf: header) }
        catch { try? handle.close(); try? FileManager.default.removeItem(at: url); throw error }
    }
    deinit { try? finish() }
    public func append(interleaved: [Float]) throws {
        guard !closed, !interleaved.isEmpty, interleaved.count.isMultiple(of: channels) else {
            throw LTCAudioError.message("Invalid audio block while recording.")
        }
        var encoded = Data(capacity: interleaved.count * 3)
        for sample in interleaved {
            let value = sample.isFinite ? min(1, max(-1, Double(sample))) : 0
            let integer = Int32(min(8_388_607, max(-8_388_608, (value * 8_388_608).rounded())))
            let bits = UInt32(bitPattern: integer)
            encoded.append(UInt8(truncatingIfNeeded: bits)); encoded.append(UInt8(truncatingIfNeeded: bits >> 8)); encoded.append(UInt8(truncatingIfNeeded: bits >> 16))
        }
        try handle.write(contentsOf: encoded)
        dataBytes += UInt64(encoded.count); framesWritten += Int64(interleaved.count / channels)
    }
    public func finish() throws {
        guard !closed else { return }; closed = true
        defer { try? handle.close() }
        if !dataBytes.isMultiple(of: 2) { try handle.write(contentsOf: Data([0])) }
        let riffSize = dataOffset + dataBytes + (dataBytes % 2) - 8
        if riffSize > riff32BitLimit || dataBytes > riff32BitLimit {
            try handle.seek(toOffset: 0); var prefix = Data(); prefix.ascii("RF64"); prefix.le(UInt32.max); try handle.write(contentsOf: prefix)
            try handle.seek(toOffset: 12); var ds = Data(); ds.ascii("ds64"); ds.le(UInt32(28)); ds.le(riffSize); ds.le(dataBytes); ds.le(UInt64(framesWritten)); ds.le(UInt32(0)); try handle.write(contentsOf: ds)
            try handle.seek(toOffset: dataSizeOffset); var length = Data(); length.le(UInt32.max); try handle.write(contentsOf: length)
        } else {
            try handle.seek(toOffset: 4); var length = Data(); length.le(UInt32(riffSize)); try handle.write(contentsOf: length)
            try handle.seek(toOffset: dataSizeOffset); length = Data(); length.le(UInt32(dataBytes)); try handle.write(contentsOf: length)
        }
        try handle.synchronize()
    }
    private static func xmlEscaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
}

private extension Data {
    mutating func ascii(_ value: String) { append(contentsOf: value.utf8) }
    mutating func le<T: FixedWidthInteger>(_ value: T) { var little = value.littleEndian; Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) } }
    mutating func fixedASCII(_ text: String, count: Int) {
        let bytes = text.unicodeScalars.map { $0.value < 128 ? UInt8($0.value) : UInt8(63) }.prefix(count)
        append(contentsOf: bytes); append(Data(repeating: 0, count: count - bytes.count))
    }
    mutating func chunk(_ id: String, _ body: Data) { ascii(id); le(UInt32(body.count)); append(body); if !body.count.isMultiple(of: 2) { append(0) } }
}

/// Audio callback only copies samples into a bounded queue. PCM conversion,
/// file creation/finalization, metadata and callbacks run on the writer queue.
public final class PCMRecordingSession: @unchecked Sendable {
    private var statusCallback: ((PCMRecordingStatus) -> Void)?
    public var onStatus: ((PCMRecordingStatus) -> Void)? {
        get { lock.lock(); defer { lock.unlock() }; return statusCallback }
        set { lock.lock(); statusCallback = newValue; lock.unlock() }
    }
    public typealias AnchorProvider = (Double, @escaping (AudioTimecodeAnchor?) -> Void) -> Void
    private struct Block { let samples: [Float]; let rate: Double; let channels: Int; let uptime: Double }
    private let lock = NSLock()
    private let worker = DispatchQueue(label: "KosaEdit.PCM.writer", qos: .userInitiated)
    private var blocks: [Block] = []
    private var queuedBytes = 0
    private var draining = false
    private var accepting = false
    private var stopRequested = false
    private var failure: String?
    private var url: URL?
    private var provider: AnchorProvider?
    private var metadataDescription = ""
    private var writer: BWFPCMWriter?
    private var status = PCMRecordingStatus()
    private var anchor: AudioTimecodeAnchor?
    private var requestingAnchor = false
    private var generation: UInt64 = 0
    private struct SampleSpan { let firstSample: Int64; let count: Int64; let uptime: Double; let rate: Double; var end: Double { uptime + Double(count) / rate } }
    private let spanCapacity = 8_192
    private var spans = [SampleSpan?](repeating: nil, count: 8_192)
    private var spanCursor = 0
    private var spanCount = 0
    private var events: [RecordedAudioClockEvent] = []
    private var unresolvedEvents: [Int] = []
    private var lastPublish: Double = 0
    private var completionHandlers: [() -> Void] = []
    public init() {}
    deinit { try? writer?.finish() }
    public func start(url: URL, description: String = "KosaEdit audio recording", sessionID: UUID = UUID(), anchorProvider: AnchorProvider? = nil) throws {
        lock.lock(); defer { lock.unlock() }
        guard !accepting, !draining, writer == nil, !requestingAnchor else { throw LTCAudioError.message("An audio recording is already active or finishing.") }
        guard url.isFileURL, url.pathExtension.lowercased() == "wav", !FileManager.default.fileExists(atPath: url.path),
              !FileManager.default.fileExists(atPath: url.appendingPathExtension("clock-events.json").path),
              FileManager.default.isWritableFile(atPath: url.deletingLastPathComponent().path) else {
            throw LTCAudioError.message("Choose a new writable WAV destination. Existing files are not overwritten.")
        }
        generation &+= 1; self.url = url; provider = anchorProvider; metadataDescription = description
        accepting = true; stopRequested = false; failure = nil; anchor = nil; events = []; unresolvedEvents = []; spanCursor = 0; spanCount = 0; spans = [SampleSpan?](repeating: nil, count: spanCapacity); blocks = []; queuedBytes = 0
        status = .init(); status.phase = .waitingForSamples; status.url = url; status.sessionID = sessionID
        let initial = status; worker.async { [weak self] in self?.onStatus?(initial) }
    }
    public func enqueue(buffer: AVAudioPCMBuffer, channels: Range<Int>, uptime: Double) {
        guard let pointers = buffer.floatChannelData, channels.lowerBound >= 0,
              channels.upperBound <= Int(buffer.format.channelCount), !channels.isEmpty,
              channels.count <= 2 else { fail("The selected recording channels are unavailable."); return }
        lock.lock(); let active = accepting; lock.unlock(); guard active else { return }
        let count = Int(buffer.frameLength)
        var samples = [Float](); samples.reserveCapacity(count * channels.count)
        for frame in 0..<count { for channel in channels { samples.append(pointers[channel][frame]) } }
        enqueue(interleaved: samples, sampleRate: buffer.format.sampleRate, channels: channels.count, uptime: uptime)
    }
    public func enqueue(interleaved: [Float], sampleRate: Double, channels: Int, uptime: Double) {
        guard !interleaved.isEmpty else { return }
        lock.lock()
        guard accepting else { lock.unlock(); return }
        let size = interleaved.count * MemoryLayout<Float>.stride
        guard sampleRate.isFinite, uptime.isFinite, (8_000...384_000).contains(sampleRate),
              (1...2).contains(channels), interleaved.count.isMultiple(of: channels), size <= 8 * 1024 * 1024 - queuedBytes else {
            accepting = false; stopRequested = true; failure = "Audio writer queue overflow or invalid input. Recording stopped; the partial WAV is preserved."
            scheduleLocked(); lock.unlock(); return
        }
        blocks.append(.init(samples: interleaved, rate: sampleRate, channels: channels, uptime: uptime)); queuedBytes += size
        scheduleLocked(); lock.unlock()
    }
    public func stop(completion: (() -> Void)? = nil) {
        lock.lock()
        guard accepting || draining || requestingAnchor || writer != nil || !blocks.isEmpty else {
            lock.unlock(); if let completion { worker.async(execute: completion) }; return
        }
        if let completion { completionHandlers.append(completion) }
        accepting = false; stopRequested = true; scheduleLocked(); lock.unlock()
    }
    public func fail(_ message: String) { lock.lock(); guard accepting || draining else { lock.unlock(); return }; accepting = false; stopRequested = true; failure = message; scheduleLocked(); lock.unlock() }
    public func addClockEvent(_ event: AudioTimecodeAnchor) {
        lock.lock()
        if accepting || draining {
            guard event.framePosition.isFinite, abs(event.framePosition) < Double(Int64.max),
                  event.hostUptime.isFinite, event.playbackSpeed.isFinite else {
                accepting = false; stopRequested = true
                failure = "Invalid timecode clock event. Recording stopped; the partial WAV is preserved."
                scheduleLocked(); lock.unlock(); return
            }
            if events.count < 10_000 {
                let index = events.count
                events.append(.init(anchor: event, sampleFrame: nil))
                unresolvedEvents.append(index)
                resolveClockEventsLocked()
            }
            else { accepting = false; stopRequested = true; failure = "Too many timecode changes. Recording stopped; the partial WAV is preserved."; scheduleLocked() }
        }
        lock.unlock()
    }
    /// Search a bounded circular block history by CoreAudio host time. Source
    /// offsets come from written PCM sample counts, not nominal-rate wall time.
    private func resolveClockEventsLocked() {
        guard spanCount > 0 else { return }
        func span(_ logical: Int) -> SampleSpan { spans[(spanCursor - spanCount + spanCapacity + logical) % spanCapacity]! }
        let earliest = span(0), latest = span(spanCount - 1)
        var waiting: [Int] = []
        for index in unresolvedEvents {
            let event = events[index].anchor, timestamp = event.hostUptime
            if timestamp > latest.end + 0.5 / latest.rate { waiting.append(index); continue }
            if timestamp < earliest.uptime {
                // A pre-first-sample clock event is irrelevant to audio already
                // described by its numeric first-sample anchor. An older event
                // after that first sample stays explicitly unmappable.
                if spanCount < spanCapacity, earliest.firstSample == 0 {
                    let delta = earliest.uptime - timestamp
                    let aligned = AudioTimecodeAnchor(framePosition: event.framePosition + delta * event.frameRate.actual * event.playbackSpeed,
                        hostUptime: earliest.uptime, frameRate: event.frameRate, clock: event.clock, playbackSpeed: event.playbackSpeed)
                    events[index] = .init(anchor: aligned, sampleFrame: 0)
                }
                continue
            }
            var low = 0, high = spanCount
            while low < high { let middle = (low + high) / 2; if span(middle).uptime <= timestamp { low = middle + 1 } else { high = middle } }
            let block = span(max(0, low - 1))
            guard timestamp <= block.end + 0.5 / block.rate else { continue }
            let offset = min(block.count, max(0, Int64(((timestamp - block.uptime) * block.rate).rounded())))
            let alignedTime = block.uptime + Double(offset) / block.rate
            let aligned = AudioTimecodeAnchor(framePosition: event.framePosition + (alignedTime - timestamp) * event.frameRate.actual * event.playbackSpeed,
                hostUptime: alignedTime, frameRate: event.frameRate, clock: event.clock, playbackSpeed: event.playbackSpeed)
            events[index] = .init(anchor: aligned, sampleFrame: block.firstSample + offset)
        }
        unresolvedEvents = waiting
    }
    private func scheduleLocked() {
        guard !draining, !requestingAnchor else { return }; draining = true
        worker.async { [weak self] in self?.drain() }
    }
    private func drain() {
        while true {
            lock.lock()
            if let first = blocks.first, writer == nil, let provider, anchor == nil {
                requestingAnchor = true; draining = false; let token = generation
                lock.unlock()
                provider(first.uptime) { [weak self] value in
                    guard let self else { return }; self.lock.lock()
                    guard self.generation == token, self.requestingAnchor else { self.lock.unlock(); return }
                    self.requestingAnchor = false
                    if let value { self.anchor = value }
                    else { self.failure = "The project clock changed before the first audio sample. Recording cancelled."; self.accepting = false; self.stopRequested = true; self.provider = nil; self.blocks.removeAll(); self.queuedBytes = 0 }
                    self.scheduleLocked(); self.lock.unlock()
                }
                return
            }
            if blocks.isEmpty {
                if !stopRequested { draining = false; lock.unlock(); return }
                let error = failure
                let lastSpan = spanCount > 0 ? spans[(spanCursor - 1 + spanCapacity) % spanCapacity] : nil
                // A clock command after the final captured sample cannot affect
                // this WAV. Do not let an outside-file event invalidate placement.
                let events = self.events.filter { point in
                    point.sampleFrame != nil || lastSpan.map { point.anchor.hostUptime <= $0.end + 0.5 / $0.rate } == true
                }
                lock.unlock()
                finalize(error: error, events: events)
                lock.lock(); draining = false; stopRequested = false; provider = nil; writer = nil
                let callbacks = completionHandlers; completionHandlers.removeAll(); let final = status; lock.unlock()
                onStatus?(final); callbacks.forEach { $0() }
                return
            }
            let block = blocks.removeFirst(); queuedBytes -= block.samples.count * MemoryLayout<Float>.stride
            let target = url!; let description = metadataDescription; let firstAnchor = anchor; lock.unlock()
            do {
                if writer == nil {
                    writer = try BWFPCMWriter(url: target, sampleRate: block.rate, channels: block.channels, anchor: firstAnchor, description: description)
                    status.sampleRate = block.rate; status.channels = block.channels; status.phase = .recording
                    if let firstAnchor { status.firstSampleTimecode = Timecode.format(Int64(firstAnchor.framePosition.rounded(.down)), rate: firstAnchor.frameRate); status.clock = firstAnchor.clock; status.firstSampleAnchor = firstAnchor }
                }
                guard writer!.sampleRate == block.rate, writer!.channels == block.channels else { throw LTCAudioError.message("Audio input format changed. Recording stopped; the partial WAV is preserved.") }
                if let expected = previousBlockEnd, abs(block.uptime - expected) > max(0.002, 2 / block.rate) {
                    throw LTCAudioError.message("Audio capture discontinuity. Recording stopped; the partial WAV is preserved.")
                }
                previousBlockEnd = block.uptime + Double(block.samples.count / block.channels) / block.rate
                let firstSample = writer!.framesWritten
                try writer!.append(interleaved: block.samples)
                lock.lock()
                spans[spanCursor] = .init(firstSample: firstSample, count: Int64(block.samples.count / block.channels), uptime: block.uptime, rate: block.rate)
                spanCursor = (spanCursor + 1) % spanCapacity; spanCount = min(spanCapacity, spanCount + 1)
                resolveClockEventsLocked(); lock.unlock()
                status.sampleFrames = writer!.framesWritten; status.bytesWritten = Int64(writer!.dataBytes)
                let now = ProcessInfo.processInfo.systemUptime
                if now - lastPublish >= 0.15 { lastPublish = now; onStatus?(status) }
            } catch {
                lock.lock(); failure = error.localizedDescription; accepting = false; stopRequested = true; blocks.removeAll(); queuedBytes = 0; lock.unlock()
            }
        }
    }
    private var previousBlockEnd: Double?
    private func finalize(error: String?, events: [RecordedAudioClockEvent]) {
        status.phase = .finishing; onStatus?(status)
        var message = error
        do {
            try writer?.finish()
            if let url, let anchor, writer != nil {
                struct ClockLog: Codable { let version: Int; let firstSample: AudioTimecodeAnchor; let clockChanges: [RecordedAudioClockEvent]; let warning: String? }
                let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                let data = try encoder.encode(ClockLog(version: 2, firstSample: anchor, clockChanges: events, warning: error))
                try data.write(to: url.appendingPathExtension("clock-events.json"), options: .withoutOverwriting)
            }
        } catch { message = error.localizedDescription }
        if status.sampleFrames == 0, message == nil { message = "No audio samples were received; no recording file was created." }
        status.clockEvents = events
        status.phase = message == nil ? .completed : .failed; status.message = message ?? "Recording saved"
        previousBlockEnd = nil
    }
}
