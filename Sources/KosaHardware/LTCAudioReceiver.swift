import AVFoundation
import AudioToolbox
import CoreAudio
import Foundation
import KosaCore

public struct AudioInputDevice: Identifiable, Equatable, Sendable {
    public let id: UInt32
    public let name: String
    public let channels: Int
    public let uid: String
    public init(id: UInt32, name: String, channels: Int, uid: String = "") { self.id = id; self.name = name; self.channels = channels; self.uid = uid }
}

public enum LTCAudioError: LocalizedError {
    case message(String)
    public var errorDescription: String? { if case let .message(text) = self { return text }; return nil }
}

/// Selects a particular CoreAudio input device without changing macOS's
/// default input. All callbacks run on a background decoder queue.
/// start/stop are internally serialized lifecycle operations.
public final class LTCAudioReceiver {
    /// Absolute project frame and its audio-host-clock timestamp in uptime
    /// seconds. The timestamp corresponds to the beginning of the LTC word.
    public var onFrame: ((Int64, Double) -> Void)?
    /// A consumer that forwards work to another queue must validate this token
    /// there, so callbacks queued before an input/rate restart cannot relock it.
    public var onSessionFrame: ((Int64, Double, UInt64) -> Void)?
    public var onLevel: ((Float) -> Void)?
    public var onError: ((String) -> Void)?
    public var onSessionError: ((String, UInt64) -> Void)?
    public var sessionGeneration: UInt64 { mailboxLock.lock(); defer { mailboxLock.unlock() }; return generation }
    public var onRawAudio: (([Float], Double, Double, UInt64) -> Void)?
    private var capture: AudioInputCapture?
    private var activeInput: (device: UInt32, channel: Int, rate: FrameRate)?
    private let lifecycleLock = NSRecursiveLock()
    private let decodeQueue = DispatchQueue(label: "KosaEdit.LTC.decoder", qos: .userInteractive)
    private let mailboxLock = NSLock()
    private var mailbox: [Block] = []
    private var drainScheduled = false
    private var generation: UInt64 = 0
    private var isRunning = false
    // These two properties are used only by decodeQueue.
    private var previousDecoder: LTCDecoder?
    private var expectedAudioUptime: Double?
    private struct Block {
        let samples: [Float]
        let uptime: Double
        let generation: UInt64
        let decoder: LTCDecoder
        let hasHostTime: Bool
        var gap: Bool = false
    }

    public init() {}
    deinit { stop() }

    public static func devices() throws -> [AudioInputDevice] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                                mScope: kAudioObjectPropertyScopeGlobal,
                                                mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        try check(AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size), "Read audio devices")
        guard size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        try ids.withUnsafeMutableBytes { storage in
            try check(AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, storage.baseAddress!), "Read audio devices")
        }
        return ids.compactMap { deviceID in
            guard let channels = try? inputChannels(deviceID), channels > 0 else { return nil }
            var nameAddress = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName,
                                                        mScope: kAudioObjectPropertyScopeGlobal,
                                                        mElement: kAudioObjectPropertyElementMain)
            var returnedName: Unmanaged<CFString>?
            var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            let status = AudioObjectGetPropertyData(deviceID, &nameAddress, 0, nil, &nameSize, &returnedName)
            // CoreAudio's property contract transfers ownership of the name.
            let name = status == noErr ? returnedName?.takeRetainedValue() as String? : nil
            var uidAddress = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceUID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var returnedUID: Unmanaged<CFString>?
            var uidSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            let uidStatus = AudioObjectGetPropertyData(deviceID, &uidAddress, 0, nil, &uidSize, &returnedUID)
            let uid = uidStatus == noErr ? returnedUID?.takeRetainedValue() as String? : nil
            return AudioInputDevice(id: deviceID, name: name ?? "Audio input \(deviceID)", channels: channels, uid: uid ?? "")
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// channel is zero-based, independently of the device's channel count.
    /// The caller should obtain microphone permission before invoking start.
    public func start(deviceID: UInt32, channel: Int, frameRate: FrameRate) throws {
        lifecycleLock.lock()
        defer { lifecycleLock.unlock() }
        if isCapturing(deviceID: deviceID, channel: channel, frameRate: frameRate) { return }
        stop()
        let permission = AVCaptureDevice.authorizationStatus(for: .audio)
        guard permission == .authorized else {
            throw LTCAudioError.message(permission == .notDetermined
                ? "Grant microphone access before starting LTC."
                : "Microphone access is unavailable. Enable KosaEdit in System Settings → Privacy & Security → Microphone.")
        }
        let channels = try Self.inputChannels(deviceID)
        guard channel >= 0 && channel < channels else { throw LTCAudioError.message("The selected LTC channel is unavailable on this audio device.") }
        let inputCapture = AudioInputCapture()
        mailboxLock.lock(); generation &+= 1; let currentGeneration = generation; isRunning = true; mailboxLock.unlock()
        // The HAL starts with its native hardware rate. Decoder allocation is
        // deferred to the first block, after that format has been negotiated.
        var decoder: LTCDecoder?
        inputCapture.onSamples = { [weak self] buffer, uptime in
            guard let self, let data = buffer.floatChannelData, channel < Int(buffer.format.channelCount) else { return }
            let count = Int(buffer.frameLength)
            let samples = Array(UnsafeBufferPointer(start: data[channel], count: count))
            if decoder == nil { decoder = LTCDecoder(sampleRate: buffer.format.sampleRate, frameRate: frameRate) }
            self.mailboxLock.lock(); let active = self.isRunning && self.generation == currentGeneration; self.mailboxLock.unlock()
            guard active, let decoder else { return }
            self.onRawAudio?(samples, buffer.format.sampleRate, uptime, currentGeneration)
            self.enqueue(Block(samples: samples, uptime: uptime, generation: currentGeneration, decoder: decoder, hasHostTime: true))
        }
        inputCapture.onError = { [weak self, weak inputCapture] message in
            guard let self else { return }
            self.lifecycleLock.lock()
            guard self.capture === inputCapture else { self.lifecycleLock.unlock(); return }
            self.stop(); let stoppedGeneration = self.sessionGeneration; self.lifecycleLock.unlock()
            self.decodeQueue.async { [weak self] in
                guard let self, self.sessionGeneration == stoppedGeneration else { return }
                let text = "Audio device configuration changed. LTC input stopped; select the device and start it again. " + message
                self.onSessionError?(text, stoppedGeneration); self.onError?(text)
            }
        }
        do {
            capture = inputCapture
            try inputCapture.start(deviceID: deviceID)
            guard channel < inputCapture.channelCount else { throw LTCAudioError.message("The selected LTC channel is unavailable on this audio device.") }
            activeInput = (deviceID, channel, frameRate)
        } catch { stop(); throw error }
    }

    public func isCapturing(deviceID: UInt32, channel: Int, frameRate: FrameRate) -> Bool {
        lifecycleLock.lock(); defer { lifecycleLock.unlock() }
        mailboxLock.lock(); let running = isRunning; mailboxLock.unlock()
        return running && capture != nil && activeInput?.device == deviceID && activeInput?.channel == channel && activeInput?.rate == frameRate
    }

    public func stop() {
        lifecycleLock.lock(); defer { lifecycleLock.unlock() }
        // Invalidate queued words before waiting for the hardware callback.
        invalidateMailbox(); capture?.stop(); capture = nil; activeInput = nil
    }

    private func invalidateMailbox() {
        mailboxLock.lock()
        generation &+= 1; isRunning = false; mailbox.removeAll(keepingCapacity: true)
        mailboxLock.unlock()
    }

    private func enqueue(_ block: Block) {
        mailboxLock.lock()
        guard isRunning, block.generation == generation else { mailboxLock.unlock(); return }
        var next = block
        // Bound latency/memory if the UI or a callback momentarily stalls.
        // A dropped buffer invalidates the partial LTC word before resuming.
        if mailbox.count >= 4 { mailbox.removeAll(keepingCapacity: true); next.gap = true }
        mailbox.append(next)
        let schedule = !drainScheduled
        if schedule { drainScheduled = true }
        mailboxLock.unlock()
        if schedule { decodeQueue.async { [weak self] in self?.drain() } }
    }

    private func drain() {
        while true {
            mailboxLock.lock()
            guard !mailbox.isEmpty else { drainScheduled = false; mailboxLock.unlock(); return }
            let block = mailbox.removeFirst()
            let activeGeneration = generation
            let active = isRunning
            mailboxLock.unlock()
            guard active, block.generation == activeGeneration else { continue }
            let decoder = block.decoder
            if previousDecoder !== decoder { expectedAudioUptime = nil; previousDecoder = decoder }
            let missingAudio = block.hasHostTime && expectedAudioUptime.map { abs(block.uptime - $0) > 0.002 } == true
            if block.gap || missingAudio {
                decoder.reset()
                let message = "LTC audio capture discontinuity — reacquiring timecode."
                onSessionError?(message, block.generation); onError?(message)
            }
            expectedAudioUptime = block.hasHostTime ? block.uptime + Double(block.samples.count) / decoder.sampleRate : nil
            let origin = decoder.totalSamples
            let frames = decoder.process(block.samples)
            let rms = sqrt(block.samples.reduce(Float(0)) { $0 + $1 * $1 } / Float(max(1, block.samples.count)))
            mailboxLock.lock()
            let stillActive = isRunning && generation == block.generation
            mailboxLock.unlock()
            guard stillActive else { continue }
            onLevel?(rms)
            for frame in frames {
                mailboxLock.lock()
                let frameStillActive = isRunning && generation == block.generation
                mailboxLock.unlock()
                guard frameStillActive else { break }
                let frameUptime = block.uptime + Double(frame.sampleIndex - origin) / decoder.sampleRate
                onSessionFrame?(frame.absoluteFrame, frameUptime, block.generation)
                onFrame?(frame.absoluteFrame, frameUptime)
            }
        }
    }

    private static func inputChannels(_ id: AudioDeviceID) throws -> Int {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreamConfiguration,
                                                mScope: kAudioDevicePropertyScopeInput,
                                                mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        try check(AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size), "Read audio input channels")
        guard size >= MemoryLayout<AudioBufferList>.size else { return 0 }
        let storage = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { storage.deallocate() }
        try check(AudioObjectGetPropertyData(id, &address, 0, nil, &size, storage), "Read audio input channels")
        return UnsafeMutableAudioBufferListPointer(storage.assumingMemoryBound(to: AudioBufferList.self)).reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private static func check(_ status: OSStatus, _ operation: String) throws {
        guard status == noErr else { throw LTCAudioError.message("\(operation) failed (CoreAudio \(status)).") }
    }
}
