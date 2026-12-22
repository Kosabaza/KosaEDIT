import Foundation
import Testing
@testable import KosaCore

@Suite struct RecordedAudioArchiveTests {
    @Test func pendingCoordinatesRoundTripWithoutDependingOnThePreviousAppSession() throws {
        let anchor = AudioTimecodeAnchor(framePosition: 90000.25, hostUptime: 124.5, frameRate: .fps25, clock: "LTC")
        let archive = RecordedAudioPlacementArchive(id: UUID(), path: "/recorded/Take.wav", sampleRate: 48000,
            sampleFrames: 480000, channels: 2, firstSampleAnchor: anchor,
            clockEvents: [.init(anchor: .init(framePosition: 90500, hostUptime: 130, frameRate: .fps25, clock: "LTC"), sampleFrame: 264000)], frameRate: .fps25)
        #expect(archive.isValid)
        #expect(try JSONDecoder().decode(RecordedAudioPlacementArchive.self, from: JSONEncoder().encode(archive)) == archive)
    }
    @Test func invalidArchivedCoordinatesAreRejectedButUnknownClockMappingsRemainReviewable() {
        let anchor = AudioTimecodeAnchor(framePosition: 100, hostUptime: 12, frameRate: .fps25, clock: "Internal clock")
        func archive(samples: Int64, channelCount: Int, eventSample: Int64?) -> RecordedAudioPlacementArchive {
            .init(id: UUID(), path: "/offline/Take.wav", sampleRate: 48000, sampleFrames: samples, channels: channelCount,
                firstSampleAnchor: anchor, clockEvents: [.init(anchor: anchor, sampleFrame: eventSample)], frameRate: .fps25)
        }
        #expect(!archive(samples: 0, channelCount: 2, eventSample: nil).isValid)
        #expect(!archive(samples: 100, channelCount: 0, eventSample: 0).isValid)
        #expect(!archive(samples: 100, channelCount: 2, eventSample: 101).isValid)
        #expect(archive(samples: 100, channelCount: 2, eventSample: nil).isValid)
        let huge = RecordedAudioPlacementArchive(id: UUID(), path: "/offline/Take.wav", sampleRate: 48000,
            sampleFrames: 100, channels: 2,
            firstSampleAnchor: .init(framePosition: 1e30, hostUptime: 1, frameRate: .fps25, clock: "LTC"),
            clockEvents: [], frameRate: .fps25)
        #expect(!huge.isValid)
    }
}
