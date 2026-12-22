import CoreAudio
import Foundation

public struct AudioOutputDevice: Identifiable, Equatable, Sendable {
    /// CoreAudio's persistent UID, suitable for saving a device choice on this Mac.
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// Lists output destinations without opening an audio stream or changing macOS routing.
public enum AudioOutputDevices {
    public static func devices() throws -> [AudioOutputDevice] {
        let ids = try deviceIDs()
        var seenUIDs = Set<String>()
        return ids.compactMap { deviceID -> AudioOutputDevice? in
            guard isAvailableOutput(deviceID),
                  let uid = stringProperty(kAudioDevicePropertyDeviceUID, on: deviceID),
                  !uid.isEmpty, seenUIDs.insert(uid).inserted else { return nil }
            let name = stringProperty(kAudioObjectPropertyName, on: deviceID) ?? ""
            return AudioOutputDevice(id: uid, name: name.isEmpty ? "Audio output" : name)
        }.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }

    private static func deviceIDs() throws -> [AudioDeviceID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        // Devices can appear/disappear between the size query and the data query.
        for attempt in 0..<3 {
            var size: UInt32 = 0
            let sizeStatus = AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size)
            guard sizeStatus == noErr else { throw EnumerationError(status: sizeStatus) }
            guard size > 0 else { return [] }
            let stride = MemoryLayout<AudioDeviceID>.stride
            guard Int(size).isMultiple(of: stride) else { throw EnumerationError(status: kAudioHardwareBadPropertySizeError) }
            var ids = [AudioDeviceID](repeating: 0, count: Int(size) / stride)
            let capacity = size
            let status = ids.withUnsafeMutableBytes {
                AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, $0.baseAddress!)
            }
            if status == kAudioHardwareBadPropertySizeError, attempt < 2 { continue }
            guard status == noErr else { throw EnumerationError(status: status) }
            guard size <= capacity, Int(size).isMultiple(of: stride) else {
                throw EnumerationError(status: kAudioHardwareBadPropertySizeError)
            }
            return Array(ids.prefix(Int(size) / stride))
        }
        throw EnumerationError(status: kAudioHardwareBadPropertySizeError)
    }

    private static func isAvailableOutput(_ deviceID: AudioDeviceID) -> Bool {
        var aliveAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsAlive,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var alive: UInt32 = 0
        var aliveSize = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &aliveAddress, 0, nil, &aliveSize, &alive) == noErr,
              aliveSize == MemoryLayout<UInt32>.size, alive != 0 else { return false }
        var streamsAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
        var streamsSize: UInt32 = 0
        return AudioObjectGetPropertyDataSize(deviceID, &streamsAddress, 0, nil, &streamsSize) == noErr
            && streamsSize >= MemoryLayout<AudioStreamID>.stride
            && Int(streamsSize).isMultiple(of: MemoryLayout<AudioStreamID>.stride)
    }

    private static func stringProperty(_ selector: AudioObjectPropertySelector, on deviceID: AudioDeviceID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value)
        // CoreAudio transfers ownership of both the name and device UID properties.
        guard status == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private struct EnumerationError: LocalizedError {
        let status: OSStatus
        var errorDescription: String? { "Read audio output devices failed (CoreAudio \(status))." }
    }
}
