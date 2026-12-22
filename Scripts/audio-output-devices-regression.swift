import Foundation
import CoreAudio

private enum AudioDevicesRegressionFailure: Error {
    case property(OSStatus)
    case invalidSize
}

/// Read-only inspection of the default route; no setter or audio I/O API is
/// used anywhere in this harness or in the production enumerator under test.
private func defaultDevice(_ selector: AudioObjectPropertySelector) throws -> AudioDeviceID {
    var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                            mElement: kAudioObjectPropertyElementMain)
    var device = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
    let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
    guard status == noErr else { throw AudioDevicesRegressionFailure.property(status) }
    guard size == MemoryLayout<AudioDeviceID>.size else { throw AudioDevicesRegressionFailure.invalidSize }
    return device
}

@main private enum AudioOutputDevicesRegressions {
    static func main() {
        setbuf(stdout, nil)
        var passed = 0, failed = 0
        func check(_ name: String, _ condition: @autoclosure () -> Bool) {
            if condition() { passed += 1; print("PASS: " + name) }
            else { failed += 1; print("FAIL: " + name) }
        }
        do {
            let outputBefore = try defaultDevice(kAudioHardwarePropertyDefaultOutputDevice)
            let inputBefore = try defaultDevice(kAudioHardwarePropertyDefaultInputDevice)
            let alertBefore = try defaultDevice(kAudioHardwarePropertyDefaultSystemOutputDevice)
            let devices = try AudioOutputDevices.devices()
            check("unique persistent UIDs", Set(devices.map(\.id)).count == devices.count)
            check("nonempty device UIDs", devices.allSatisfy { !$0.id.isEmpty })
            check("nonempty display names", devices.allSatisfy { !$0.name.isEmpty })
            let sorted = devices.sorted {
                let order = $0.name.localizedStandardCompare($1.name)
                return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
            }
            check("stable localized name ordering", devices == sorted)
            let repeated = try AudioOutputDevices.devices()
            check("repeat enumeration retains names and identities", devices == repeated)
            let repeatedAgain = try AudioOutputDevices.devices()
            check("second repeat retains names and identities", devices == repeatedAgain)
            let outputAfter = try defaultDevice(kAudioHardwarePropertyDefaultOutputDevice)
            let inputAfter = try defaultDevice(kAudioHardwarePropertyDefaultInputDevice)
            let alertAfter = try defaultDevice(kAudioHardwarePropertyDefaultSystemOutputDevice)
            check("default output unchanged", outputBefore == outputAfter)
            check("default input unchanged", inputBefore == inputAfter)
            check("system alert output unchanged", alertBefore == alertAfter)
            let value = AudioOutputDevice(id: "fixture-output-uid", name: "Fixture output")
            check("public value API", value.id == "fixture-output-uid" && value.name == "Fixture output" &&
                value == AudioOutputDevice(id: "fixture-output-uid", name: "Fixture output"))
            print("Audio output devices: \(passed) passed, \(failed) failed; \(devices.count) available output devices")
            if failed > 0 { exit(1) }
        } catch {
            print("FAIL: read-only audio output enumeration: \(error)")
            exit(1)
        }
    }
}
