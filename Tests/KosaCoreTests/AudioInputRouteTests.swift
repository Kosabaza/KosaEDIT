import AudioToolbox
import CoreAudio
import Foundation
import Testing
@testable import KosaHardware

@Suite struct AudioInputRouteTests {
    @Test func scarlettInputRoutingDoesNotDependOnAnOutputDevice() throws {
        var writes: [(AudioUnitPropertyID, AudioUnitScope, AudioUnitElement, UInt32)] = []
        var checks = 0
        try AudioInputCapture.configureInputOnly(deviceID: 42, set: { property, scope, element, pointer, size in
            #expect(size == 4)
            writes.append((property, scope, element, pointer.load(as: UInt32.self))); return noErr
        }, get: { property, scope, element, pointer, size in
            checks += 1
            #expect(property == kAudioOutputUnitProperty_CurrentDevice && scope == kAudioUnitScope_Global && element == 0)
            #expect(size.pointee == 4)
            pointer.storeBytes(of: UInt32(42), as: UInt32.self); return noErr
        })
        #expect(writes.count == 3 && checks == 1)
        #expect(writes[0].0 == kAudioOutputUnitProperty_EnableIO && writes[0].1 == kAudioUnitScope_Input && writes[0].2 == 1 && writes[0].3 == 1)
        #expect(writes[1].0 == kAudioOutputUnitProperty_EnableIO && writes[1].1 == kAudioUnitScope_Output && writes[1].2 == 0 && writes[1].3 == 0)
        #expect(writes[2].0 == kAudioOutputUnitProperty_CurrentDevice && writes[2].3 == 42)
        #expect(writes.allSatisfy { $0.0 == kAudioOutputUnitProperty_EnableIO || $0.0 == kAudioOutputUnitProperty_CurrentDevice })
    }
    @Test func usbInputFailuresNeverFallBackToAnotherDeviceOrStartFollowing() {
        var writes = 0, verification = 0
        #expect(throws: (any Error).self) {
            try AudioInputCapture.configureInputOnly(deviceID: 42, set: { _, _, _, _, _ in writes += 1; return writes == 2 ? kAudioHardwareBadDeviceError : noErr }, get: { _, _, _, _, _ in verification += 1; return noErr })
        }
        #expect(writes == 2 && verification == 0)
        #expect(throws: (any Error).self) {
            try AudioInputCapture.configureInputOnly(deviceID: 42, set: { _, _, _, _, _ in noErr }, get: { _, _, _, pointer, _ in pointer.storeBytes(of: UInt32(99), as: UInt32.self); return noErr })
        }
        #expect(throws: (any Error).self) {
            try AudioInputCapture.configureInputOnly(deviceID: 42, set: { _, _, _, _, _ in noErr }, get: { _, _, _, _, _ in kAudioHardwareBadDeviceError })
        }
    }
}
