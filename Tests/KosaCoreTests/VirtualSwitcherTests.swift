import Foundation
import Testing
@testable import KosaCore

@Suite struct VirtualSwitcherTests {
    @Test func legacyProjectsRetainFourMEAndEightAuxAndDisplayAll() throws {
        let settings = try JSONDecoder().decode(AutomationSettings.self, from: Data("{}".utf8))
        #expect(settings.virtualSwitcher == .init())
        #expect(settings.virtualSwitcher.routes.count == 16)
        #expect(settings.switcherMonitor.displays(.init(kind: .aux, index: 7)))
        #expect(settings.captureRecording == .init())
    }
    @Test func boundsProduceSafeTopologyAndIndependentProgramPreview() {
        let small = VirtualSwitcherConfiguration(meCount: -100, auxCount: -100)
        #expect(small.routes == [.init(), .init(kind: .preview)])
        #expect(small.contains(.init()))
        #expect(!small.contains(.init(kind: .aux)))
        let large = VirtualSwitcherConfiguration(meCount: .max, auxCount: .max)
        #expect(large.meCount == 4 && large.auxCount == 64)
        #expect(large.routes.count == 72)
        #expect(!large.contains(.init(kind: .program, index: 4)))
    }
    @Test func reconfigurationKeepsSurvivingOutputsAndSeedsNewOnesBlack() {
        let previous = ATEMSnapshot(model: "Rehearsal outputs", inputs: [], program: [1, 2], preview: [3, 4], aux: [5, 6])
        let source = CameraSource(id: 10, inputID: 42, name: "Renamed camera")
        let value = VirtualSwitcherConfiguration(meCount: 3, auxCount: 1).snapshot(sources: [source], preserving: previous)
        #expect(value.program == [1, 2, 0] && value.preview == [3, 4, 0] && value.aux == [5])
        #expect(value.inputs[0].name == "Renamed camera")
        #expect(value.availableInputIDs(for: .init(kind: .program, index: 2)) == [0, 42])
        #expect(value.availableInputIDs(for: .init(kind: .aux)) == [0, 42])
        #expect(value.input(on: .init(kind: .aux, index: 1)) == nil)
    }
    @Test func realSnapshotsNeverSeedVirtualOutputs() {
        let hardware = ATEMSnapshot(model: "ATEM", inputs: [], program: [99], preview: [55], aux: [88])
        let value = VirtualSwitcherConfiguration(meCount: 1, auxCount: 1).snapshot(sources: [], preserving: hardware)
        #expect(value.program == [0] && value.preview == [0] && value.aux == [0])
        #expect(hardware.program == [99] && hardware.preview == [55] && hardware.aux == [88])
    }
    @Test func monitorSelectionKeepsEmptyDifferentFromAllAndDoesNotChangePermissions() throws {
        var settings = AutomationSettings()
        let permissions = settings.controlPermissions, recording = settings.rehearsalRoutes
        settings.switcherMonitor = .init(routes: [])
        settings.virtualSwitcher = .init(meCount: 2, auxCount: 0)
        settings.captureRecording = .init(videoCodec: .proRes422, audioChannels: .mono, maximumDurationSeconds: 60)
        let saved = try JSONDecoder().decode(AutomationSettings.self, from: JSONEncoder().encode(settings))
        #expect(saved == settings && !saved.switcherMonitor.displays(.init()))
        #expect(saved.controlPermissions == permissions && saved.rehearsalRoutes == recording)
        var monitor = SwitcherMonitorConfiguration()
        let routes = VirtualSwitcherConfiguration(meCount: 1, auxCount: 1).routes
        monitor.set(.init(kind: .preview), visible: false, available: routes)
        #expect(monitor.displays(.init()) && !monitor.displays(.init(kind: .preview)) && monitor.displays(.init(kind: .aux)))
    }
    @Test func partialConfigurationUsesSafeDefaultsAndCanonicalMonitorOrdering() throws {
        let settings = try JSONDecoder().decode(AutomationSettings.self, from: Data(#"{"virtualSwitcher":{"meCount":2},"captureRecording":{"videoCodec":"HEVC"},"switcherMonitor":{"routes":[]}}"#.utf8))
        #expect(settings.virtualSwitcher.meCount == 2 && settings.virtualSwitcher.auxCount == 8)
        #expect(settings.captureRecording.videoCodec == .hevc && settings.captureRecording.captureResolution == .hd720 && settings.captureRecording.signalTimeoutSeconds == 3)
        #expect(settings.switcherMonitor.routes == [])
        let first = SwitcherMonitorConfiguration(routes: [.init(kind: .aux), .init(kind: .preview), .init(), .init()])
        let second = SwitcherMonitorConfiguration(routes: [.init(), .init(kind: .preview), .init(kind: .aux)])
        #expect(first == second)
    }
}
