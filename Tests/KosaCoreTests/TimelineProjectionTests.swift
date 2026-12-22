import Foundation
import Testing
@testable import KosaCore

@Suite struct TimelineProjectionTests {
    @Test func songsAreAdjacentWithoutChangingAbsoluteTimecodes() {
        let first = ShowScene(name: "First", startFrame: 90_000, durationFrames: 100)
        let second = ShowScene(name: "Second", startFrame: 180_000, durationFrames: 200)
        let projection = TimelineProjection(scenes: [first, second])
        #expect(projection.duration == 300)
        #expect(projection.segments[1].visualStart == 100)
        #expect(projection.location(at: 125)?.frame == 180_025)
        #expect(projection.visualFrame(for: 180_025) == 125)
        #expect(first.startFrame == 90_000)
    }
    @Test func repeatedAndDescendingTimecodesRespectSetlistOrder() {
        let first = ShowScene(name: "First", startFrame: 500, durationFrames: 100)
        let repeated = ShowScene(name: "Repeated", startFrame: 500, durationFrames: 100)
        let earlier = ShowScene(name: "Earlier", startFrame: 10, durationFrames: 50)
        let projection = TimelineProjection(scenes: [first, repeated, earlier])
        #expect(projection.visualFrame(for: 520, preferredSceneID: repeated.id) == 120)
        #expect(projection.visualFrame(for: 520, preferredSceneID: first.id) == 20)
        #expect(projection.location(at: 205)?.frame == 15)
        #expect(projection.location(at: 205)?.sceneID == earlier.id)
    }
    @Test func boundariesSeekNextSongAndClampAtBothEnds() {
        let first = ShowScene(name: "First", startFrame: 20, durationFrames: 10)
        let second = ShowScene(name: "Second", startFrame: 90, durationFrames: 15)
        let projection = TimelineProjection(scenes: [first, second])
        #expect(projection.location(at: -10)?.frame == 20)
        #expect(projection.location(at: 9)?.frame == 29)
        #expect(projection.location(at: 10)?.frame == 90)
        #expect(projection.location(at: 500)?.frame == 104)
        #expect(projection.visualFrame(for: 30) == nil)
        #expect(projection.visualFrame(for: 105) == nil)
    }
    @Test func emptyAndInvalidSegmentsDoNotOverflowOrCreatePhantomSongs() {
        let empty = ShowScene(name: "Empty", startFrame: 0, durationFrames: 0)
        let overflow = ShowScene(name: "Overflow", startFrame: Int64.max, durationFrames: 2)
        #expect(TimelineProjection(scenes: [empty, overflow]).duration == 0)
        #expect(TimelineProjection(scenes: []).location(at: 0) == nil)
    }
    @Test func largeAbsoluteTimecodesDoNotOverflowDisplayConversion() {
        let first = ShowScene(name: "First", startFrame: 0, durationFrames: 100)
        let last = ShowScene(name: "Last", startFrame: Int64.max - 100, durationFrames: 100)
        let projection = TimelineProjection(scenes: [first, last])
        #expect(projection.visualFrame(for: Int64.max - 1) == 199)
        #expect(projection.location(at: 199)?.frame == Int64.max - 1)
    }
}
