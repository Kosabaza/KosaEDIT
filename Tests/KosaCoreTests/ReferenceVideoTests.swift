import Foundation
import Testing
@testable import KosaCore

struct ReferenceVideoTests {
    @Test func continuousPositionPreservesSubframesAndExactSourceOut() throws {
        let clip = ReferenceVideoClip(path: "/reference.mov", sourceInSeconds: 2, sourceOutSeconds: 3.035, timelineStartFrame: 100)
        let scene = ShowScene(name: "Song", startFrame: 100, durationFrames: 200)
        let seconds = try #require(clip.sourceSeconds(atPosition: 125.5, in: scene, rate: .fps25))
        #expect(abs(seconds - 3.02) < 0.000_001)
        #expect(clip.sourceSeconds(atPosition: 125.875, in: scene, rate: .fps25) == nil)
        #expect(clip.sourceSeconds(atPosition: 99.99, in: scene, rate: .fps25) == nil)
        for invalid in [Double.nan, .infinity, -.infinity] {
            #expect(clip.sourceSeconds(atPosition: invalid, in: scene, rate: .fps25) == nil)
        }
    }
    @Test func sourceTrimmingMapsAbsoluteTimecodeToFileSeconds() {
        let clip = ReferenceVideoClip(path: "/reference.mov", sourceInSeconds: 12, sourceOutSeconds: 32, timelineStartFrame: 90_000)
        let song = ShowScene(name: "Song", startFrame: 90_000, durationFrames: 3000, videoClip: clip)
        #expect(clip.timelineRange(in: song, rate: .fps25) == 90_000..<90_500)
        #expect(clip.sourceSeconds(at: 90_000, in: song, rate: .fps25) == 12)
        #expect(clip.sourceSeconds(at: 90_250, in: song, rate: .fps25) == 22)
        #expect(clip.sourceSeconds(at: 90_499, in: song, rate: .fps25) == 31.96)
        #expect(clip.sourceSeconds(at: 90_500, in: song, rate: .fps25) == nil)
        #expect(clip.sourceSeconds(at: 89_999, in: song, rate: .fps25) == nil)
    }
    @Test func songBoundsAndFileEndBothLimitPlayback() {
        let clip = ReferenceVideoClip(path: "/reference.mov", sourceInSeconds: 5, sourceOutSeconds: 100, timelineStartFrame: 90_000)
        let song = ShowScene(name: "Song", startFrame: 90_050, durationFrames: 100)
        #expect(clip.timelineRange(in: song, rate: .fps25) == 90_050..<90_150)
        #expect(clip.sourceSeconds(at: 90_050, in: song, rate: .fps25) == 7)
        #expect(clip.sourceSeconds(at: 90_150, in: song, rate: .fps25) == nil)
        #expect(clip.timelineRange(in: song, rate: .fps25, assetDurationSeconds: 9) == 90_050..<90_100)
        #expect(clip.sourceSeconds(at: 90_100, in: song, rate: .fps25, assetDurationSeconds: 9) == nil)
    }
    @Test func independentlyAssignedSongSegmentsKeepTheirOwnRanges() throws {
        let first = ReferenceVideoClip(path: "/same-file.mov", sourceInSeconds: 0, sourceOutSeconds: 60, timelineStartFrame: 90_000)
        let second = ReferenceVideoClip(path: "/same-file.mov", sourceInSeconds: 120, sourceOutSeconds: 200, timelineStartFrame: 100_000)
        let show = ShowProject(scenes: [.init(name: "First", startFrame: 90_000, durationFrames: 1500, videoClip: first), .init(name: "Second", startFrame: 100_000, durationFrames: 2000, videoClip: second)])
        let result = try JSONDecoder().decode(ShowProject.self, from: JSONEncoder().encode(show))
        #expect(result == show)
        #expect(result.scenes[1].effectiveVideoClip?.sourceSeconds(at: 100_250, in: result.scenes[1], rate: .fps25) == 130)
    }
    @Test func oldVideoPathWithoutNewClipStillDecodes() throws {
        let old = ShowScene(name: "Legacy", startFrame: 90_000, durationFrames: 250, videoPath: "/legacy.mov")
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        object.removeValue(forKey: "videoClip")
        let decoded = try JSONDecoder().decode(ShowScene.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(decoded.videoClip == nil)
        #expect(decoded.effectiveVideoClip?.path == "/legacy.mov")
        #expect(decoded.effectiveVideoClip?.sourceSeconds(at: 90_125, in: decoded, rate: .fps25) == 5)
    }
    @Test func invalidSourceRangesCannotPlay() {
        let scene = ShowScene(name: "Song", startFrame: 0, durationFrames: 1000)
        for clip in [
            ReferenceVideoClip(path: "", timelineStartFrame: 0),
            .init(path: "/file.mov", sourceInSeconds: -1, timelineStartFrame: 0),
            .init(path: "/file.mov", sourceInSeconds: .nan, timelineStartFrame: 0),
            .init(path: "/file.mov", sourceInSeconds: 12, sourceOutSeconds: 11, timelineStartFrame: 0),
            .init(path: "/file.mov", sourceOutSeconds: .infinity, timelineStartFrame: 0),
            .init(path: "/file.mov", timelineStartFrame: -1),
            .init(path: "/file.mov", timelineStartFrame: Int64.max)
        ] { #expect(clip.timelineRange(in: scene, rate: .fps25) == nil) }
    }
    @Test func fractionalRateUsesActualTimeForMedia() throws {
        let clip = ReferenceVideoClip(path: "/file.mov", sourceInSeconds: 1, sourceOutSeconds: 60, timelineStartFrame: 0)
        let scene = ShowScene(name: "Song", startFrame: 0, durationFrames: 1800)
        let seconds = try #require(clip.sourceSeconds(at: 30, in: scene, rate: .fps2997DF))
        #expect(abs(seconds - 2.001) < 0.000_001)
    }
}
