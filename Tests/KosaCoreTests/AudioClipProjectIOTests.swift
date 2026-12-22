import Foundation
import Testing
@testable import KosaCore

@Suite struct AudioClipProjectIOTests {
    private func project() -> ShowProject {
        .init(scenes: [.init(name: "Song", startFrame: 100, durationFrames: 500,
            audioClip: .init(path: "/recordings/take.wav", sourceInSeconds: 12.5,
                             sourceOutSeconds: 20.5, timelineStartFrame: 200))])
    }
    @Test func offsetsPersistAndInvalidAudioCannotReplaceASavedTimeline() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("show.kosaedit"), valid = project()
        try ProjectIO.save(valid, to: file)
        #expect(try ProjectIO.load(from: file) == valid)
        let before = try Data(contentsOf: file)
        var invalid = valid; invalid.scenes[0].audioClip?.sourceOutSeconds = 10
        #expect(throws: ProjectIOError.self) { try ProjectIO.save(invalid, to: file) }
        #expect(try Data(contentsOf: file) == before)
    }
    @Test func forgedClipCoordinatesAreRejectedWithoutMediaAccess() {
        for clip in [
            ReferenceAudioClip(path: " ", timelineStartFrame: 100),
            .init(path: "/offline/take.wav", sourceInSeconds: -.infinity, timelineStartFrame: 100),
            .init(path: "/offline/take.wav", sourceInSeconds: 3, sourceOutSeconds: 3, timelineStartFrame: 100),
            .init(path: "/offline/take.wav", timelineStartFrame: -1),
            .init(path: "/offline/take.wav", timelineStartFrame: FrameRate.fps25.framesPerDay)
        ] {
            var show = project(); show.scenes[0].audioClip = clip
            #expect(ProjectIO.validate(show).contains { $0.severity == .error })
        }
    }
    @Test func anotherSongsKnownLTCSourceCannotBecomeListeningAudio() {
        var show = project()
        show.scenes.append(.init(name: "LTC source song", startFrame: 800, durationFrames: 100,
            ltcReference: .init(path: "/recordings/ltc.wav", channel: 0, frameRate: .fps25,
                sampleRate: 48_000, sampleCount: 192_000, firstDecodedFrame: 800,
                firstSampleIndex: 0, detectedStartFrame: 800)))
        #expect(!ProjectIO.validate(show).contains { $0.severity == .error })
        show.scenes[0].audioClip?.path = "/recordings/../recordings/ltc.wav"
        #expect(ProjectIO.validate(show).contains { $0.message.contains("LTC-only WAV") && $0.severity == .error })
    }
}
