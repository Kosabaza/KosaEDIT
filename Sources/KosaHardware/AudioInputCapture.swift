import AVFoundation
import AudioToolbox
import CoreAudio
import Foundation

/// Input-only AUHAL avoids AVAudioEngine's shared input/output graph on USB
/// interfaces. It never changes the system default input or hardware rate.
/// The buffer passed to onSamples is valid only for the duration of its callback.
public final class AudioInputCapture: @unchecked Sendable {
    public var onSamples: ((AVAudioPCMBuffer, Double) -> Void)?
    public var onError: ((String) -> Void)?
    private var negotiatedRate: Double = 0
    private var negotiatedChannels = 0
    public var sampleRate: Double { lifecycle.lock(); defer { lifecycle.unlock() }; return negotiatedRate }
    public var channelCount: Int { lifecycle.lock(); defer { lifecycle.unlock() }; return negotiatedChannels }
    private var unit: AudioUnit?
    private var renderBuffer: AVAudioPCMBuffer?
    private let lifecycle = NSRecursiveLock()
    private var listeners: [(AudioDeviceID, AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
    private let changeQueue = DispatchQueue(label: "KosaEdit.audio.input.changes", qos: .userInitiated)
    private var generation: UInt64 = 0
    private let generationLock = NSLock()
    public init() {}
    deinit { stop() }

    public func start(deviceID: UInt32) throws {
        lifecycle.lock(); defer { lifecycle.unlock() }; stop()
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            throw LTCAudioError.message("Microphone access is unavailable. Enable KosaEdit in System Settings → Privacy & Security → Microphone.")
        }
        var description = AudioComponentDescription(componentType: kAudioUnitType_Output,
            componentSubType: kAudioUnitSubType_HALOutput, componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0, componentFlagsMask: 0)
        guard let component = AudioComponentFindNext(nil, &description) else {
            throw LTCAudioError.message("The audio input unit is unavailable.")
        }
        var created: AudioUnit?
        try Self.check(AudioComponentInstanceNew(component, &created), "Create audio input")
        guard let created else { throw LTCAudioError.message("The audio input unit is unavailable.") }
        unit = created
        do {
            try Self.configureInputOnly(deviceID: deviceID, set: { property, scope, element, data, size in
                AudioUnitSetProperty(created, property, scope, element, data, size)
            }, get: { property, scope, element, data, size in
                AudioUnitGetProperty(created, property, scope, element, data, size)
            })
            var size: UInt32 = 0
            var hardwareFormat = AudioStreamBasicDescription(); size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
            try Self.check(AudioUnitGetProperty(created, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 1, &hardwareFormat, &size), "Read native input format")
            guard hardwareFormat.mSampleRate.isFinite, (8_000...384_000).contains(hardwareFormat.mSampleRate),
                  (1...64).contains(hardwareFormat.mChannelsPerFrame),
                  let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: hardwareFormat.mSampleRate,
                    channels: hardwareFormat.mChannelsPerFrame, interleaved: false) else {
                throw LTCAudioError.message("The selected input does not provide a supported audio format/channel.")
            }
            var clientFormat = format.streamDescription.pointee
            try Self.check(AudioUnitSetProperty(created, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 1,
                &clientFormat, UInt32(MemoryLayout<AudioStreamBasicDescription>.size)), "Set audio input format")
            var maximumFrames: UInt32 = 16_384
            try Self.check(AudioUnitSetProperty(created, kAudioUnitProperty_MaximumFramesPerSlice, kAudioUnitScope_Global, 0, &maximumFrames, 4), "Set audio input buffer capacity")
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: maximumFrames) else {
                throw LTCAudioError.message("Cannot allocate the audio input buffer.")
            }
            renderBuffer = buffer; negotiatedRate = format.sampleRate; negotiatedChannels = Int(format.channelCount)
            var callback = AURenderCallbackStruct(inputProc: { context, flags, timestamp, _, frames, _ in
                return Unmanaged<AudioInputCapture>.fromOpaque(context).takeUnretainedValue().render(flags: flags, timestamp: timestamp, frames: frames)
            }, inputProcRefCon: Unmanaged.passUnretained(self).toOpaque())
            try Self.check(AudioUnitSetProperty(created, kAudioOutputUnitProperty_SetInputCallback, kAudioUnitScope_Global, 0,
                &callback, UInt32(MemoryLayout<AURenderCallbackStruct>.size)), "Set audio input callback")
            try Self.check(AudioUnitInitialize(created), "Initialize audio input")
            try Self.check(AudioOutputUnitStart(created), "Start audio input")
            generationLock.lock(); generation &+= 1; let token = generation; generationLock.unlock()
            for selector in [kAudioDevicePropertyDeviceIsAlive, kAudioDevicePropertyNominalSampleRate, kAudioDevicePropertyStreamConfiguration] {
                var address = AudioObjectPropertyAddress(mSelector: selector, mScope: selector == kAudioDevicePropertyStreamConfiguration ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
                let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                    guard let self else { return }
                    self.generationLock.lock(); let current = self.generation == token; self.generationLock.unlock()
                    guard current else { return }
                    // USB drivers can announce an unchanged stream during
                    // startup. Only an actual loss/format change ends capture.
                    guard !Self.configurationMatches(deviceID: deviceID, rate: format.sampleRate, channels: Int(format.channelCount)) else { return }
                    self.stop(); self.onError?("Audio device configuration changed. Input stopped; select the device and start it again.")
                }
                let status = AudioObjectAddPropertyListenerBlock(deviceID, &address, changeQueue, listener)
                if status == noErr { listeners.append((deviceID, address, listener)) }
            }
        } catch { stop(); throw error }
    }

    public func stop() {
        lifecycle.lock(); defer { lifecycle.unlock() }
        generationLock.lock(); generation &+= 1; generationLock.unlock()
        for (device, value, listener) in listeners { var address = value; AudioObjectRemovePropertyListenerBlock(device, &address, changeQueue, listener) }
        listeners.removeAll()
        if let unit { AudioOutputUnitStop(unit); AudioUnitUninitialize(unit); AudioComponentInstanceDispose(unit) }
        unit = nil; renderBuffer = nil; negotiatedRate = 0; negotiatedChannels = 0
    }
    private func render(flags: UnsafeMutablePointer<AudioUnitRenderActionFlags>, timestamp: UnsafePointer<AudioTimeStamp>, frames: UInt32) -> OSStatus {
        guard let unit, let buffer = renderBuffer, frames <= buffer.frameCapacity else { return kAudio_ParamError }
        buffer.frameLength = frames
        let status = AudioUnitRender(unit, flags, timestamp, 1, frames, buffer.mutableAudioBufferList)
        guard status == noErr else { return status }
        let host = timestamp.pointee.mHostTime
        let uptime = timestamp.pointee.mFlags.contains(.hostTimeValid)
            ? AVAudioTime.seconds(forHostTime: host)
            : ProcessInfo.processInfo.systemUptime - Double(frames) / buffer.format.sampleRate
        onSamples?(buffer, uptime)
        return noErr
    }
    private static func check(_ status: OSStatus, _ operation: String) throws {
        guard status == noErr else { throw LTCAudioError.message("\(operation) failed (CoreAudio \(status)).") }
    }
    /// Injected property access lets regression tests prove route selection and
    /// error handling without creating or opening a physical audio unit.
    static func configureInputOnly(deviceID: AudioDeviceID,
        set: (AudioUnitPropertyID, AudioUnitScope, AudioUnitElement, UnsafeRawPointer, UInt32) -> OSStatus,
        get: (AudioUnitPropertyID, AudioUnitScope, AudioUnitElement, UnsafeMutableRawPointer, UnsafeMutablePointer<UInt32>) -> OSStatus) throws {
        var enabled: UInt32 = 1
        try check(set(kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Input, 1, &enabled, 4), "Enable audio input")
        enabled = 0
        try check(set(kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Output, 0, &enabled, 4), "Disable audio output")
        var selected = deviceID
        try check(set(kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &selected, 4), "Select audio input device")
        var actual: AudioDeviceID = 0; var size: UInt32 = 4
        try check(get(kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &actual, &size), "Verify audio input device")
        guard actual == deviceID else { throw LTCAudioError.message("CoreAudio did not select the requested LTC device.") }
    }
    private static func configurationMatches(deviceID: AudioDeviceID, rate: Double, channels: Int) -> Bool {
        var aliveAddress = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceIsAlive, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var alive: UInt32 = 0, size: UInt32 = 4
        guard AudioObjectGetPropertyData(deviceID, &aliveAddress, 0, nil, &size, &alive) == noErr, alive != 0 else { return false }
        var rateAddress = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyNominalSampleRate, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var actualRate: Double = 0; size = 8
        guard AudioObjectGetPropertyData(deviceID, &rateAddress, 0, nil, &size, &actualRate) == noErr, abs(actualRate - rate) < 0.001 else { return false }
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreamConfiguration, mScope: kAudioObjectPropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr, size >= MemoryLayout<AudioBufferList>.size, size <= 65_536 else { return false }
        let storage = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { storage.deallocate() }
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, storage) == noErr else { return false }
        let count = UnsafeMutableAudioBufferListPointer(storage.assumingMemoryBound(to: AudioBufferList.self)).reduce(0) { $0 + Int($1.mNumberChannels) }
        return count == channels
    }
}
