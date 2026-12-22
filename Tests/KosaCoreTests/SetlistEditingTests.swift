import Foundation
import Testing
@testable import KosaCore

@Suite struct SetlistEditingTests {
    private func project(rate: FrameRate = .fps25) -> ShowProject {
        let shot = Shot(sourceID: 1, startFrame: 110, durationFrames: 30, transition: .mix,
                        transitionFrames: 12, title: "Solo", notes: "Hold", macroIndex: 2, alternativeSourceID: 2)
        let clip = ReferenceVideoClip(path: "/ref.MXF", sourceInSeconds: 10, sourceOutSeconds: 13,
                                      timelineStartFrame: 105, proxyPath: "/proxy.mov")
        return .init(frameRate: rate, sources: [.init(id: 1, inputID: 1, name: "Wide"), .init(id: 2, inputID: 2, name: "Close")], scenes: [
            .init(name: "One", startFrame: 100, durationFrames: 100, bpm: 123, shots: [shot], markers: [.init(frame: 125, title: "Verse")], audioPath: "/audio.wav", videoClip: clip),
            .init(name: "Two", startFrame: 300, durationFrames: 100)
        ])
    }
    @Test func retimePreservesAllIdentityAndRelativeContent() throws {
        let original = project(), before = original.scenes[0]
        let edited = try SetlistEditing.editing(before.id, in: original, edit: .init(name: "  Intro  ", startFrame: 500, durationFrames: 120, bpm: 98))
        let scene = edited.scenes[0]
        #expect(scene.id == before.id && scene.name == "Intro" && scene.bpm == 98)
        #expect(scene.startFrame == 500 && scene.durationFrames == 120)
        var shot = before.shots[0]; shot.startFrame += 400
        #expect(scene.shots == [shot])
        #expect(scene.markers[0].id == before.markers[0].id && scene.markers[0].frame == 525)
        var clip = before.videoClip!; clip.timelineStartFrame += 400
        #expect(scene.videoClip == clip && scene.audioPath == before.audioPath)
        #expect(edited.scenes[1] == original.scenes[1])
        #expect(original.scenes[0] == before)
    }
    @Test func boundaryOnlyLeavesEveryStoredContentValueUntouched() throws {
        let original = project(), before = original.scenes[0]
        let edited = try SetlistEditing.editing(before.id, in: original, edit: .init(name: before.name, startFrame: 120, durationFrames: 30, bpm: before.bpm, timingMode: .boundariesOnly))
        #expect(edited.scenes[0].shots == before.shots && edited.scenes[0].markers == before.markers)
        #expect(edited.scenes[0].videoClip == before.videoClip)
        let warning = try #require(SetlistEditing.warnings(for: before.id, in: edited))
        #expect(warning.shotsOutsideSong == 1 && warning.markersOutsideSong == 0)
        #expect(!warning.referenceVideoOutsideSong)
    }
    @Test func failedRetimeLeavesOriginalExactlyUnchanged() {
        let original = project(), copy = original
        for start in [Int64.min, -1, original.frameRate.framesPerDay, Int64.max] {
            #expect(throws: SetlistEditingError.self) {
                try SetlistEditing.editing(original.scenes[0].id, in: original, edit: .init(name: "X", startFrame: start, durationFrames: 100, bpm: 120))
            }
        }
        #expect(original == copy)
    }
    @Test func movedContentBeforeDayOrAcrossMidnightIsRejectedWithoutArithmeticTrap() {
        var original = project(); original.scenes[0].shots[0].startFrame = 90
        #expect(throws: SetlistEditingError.self) {
            try SetlistEditing.editing(original.scenes[0].id, in: original, edit: .init(name: "X", startFrame: 0, durationFrames: 100, bpm: 120))
        }
        original.scenes[0].shots[0].startFrame = Int64.max
        #expect(throws: SetlistEditingError.self) {
            try SetlistEditing.editing(original.scenes[0].id, in: original, edit: .init(name: "X", startFrame: 200, durationFrames: 100, bpm: 120))
        }
        original.scenes[0].shots[0].startFrame = 199; original.scenes[0].shots[0].durationFrames = 100
        #expect(throws: SetlistEditingError.self) {
            try SetlistEditing.editing(original.scenes[0].id, in: original, edit: .init(name: "X", startFrame: original.frameRate.framesPerDay - 100, durationFrames: 100, bpm: 120))
        }
    }
    @Test func duplicateMakesFreshIDsWhilePreservingCueAndMediaMetadata() throws {
        let original = project(), source = original.scenes[0]
        let edited = try SetlistEditing.duplicating(source.id, in: original)
        let copy = edited.scenes[1]
        #expect(edited.scenes.count == 3 && edited.scenes[0] == source && edited.scenes[2] == original.scenes[1])
        #expect(copy.id != source.id && copy.shots[0].id != source.shots[0].id && copy.markers[0].id != source.markers[0].id)
        var expected = source.shots[0]; expected.id = copy.shots[0].id; expected.startFrame += 100
        #expect(copy.shots[0] == expected)
        #expect(copy.videoClip?.sourceInSeconds == 10 && copy.videoClip?.sourceOutSeconds == 13)
        #expect(copy.videoClip?.timelineStartFrame == 205 && copy.videoClip?.proxyPath == "/proxy.mov")
        #expect(ProjectIO.validate(edited).isEmpty)
    }
    @Test func reorderPreservesAbsoluteTimecodesAndEverythingElse() throws {
        let original = project()
        let moved = try SetlistEditing.moving(original.scenes[1].id, in: original, before: original.scenes[0].id)
        #expect(moved.scenes == original.scenes.reversed())
        let back = try SetlistEditing.moving(original.scenes[1].id, in: moved, before: nil)
        #expect(back == original)
        #expect(try SetlistEditing.moving(original.scenes[0].id, in: original, before: original.scenes[0].id) == original)
        #expect(throws: SetlistEditingError.self) { try SetlistEditing.moving(UUID(), in: original, before: nil) }
        #expect(throws: SetlistEditingError.self) { try SetlistEditing.moving(original.scenes[0].id, in: original, before: UUID()) }
    }
    @Test func arrangingIsAtomicAndUsesSetlistOrderWithGap() throws {
        let original = project()
        let arranged = try SetlistEditing.arranging(original, from: 500, gapFrames: 50)
        #expect(arranged.scenes.map(\.startFrame) == [500, 650])
        #expect(arranged.scenes.map(\.id) == original.scenes.map(\.id))
        #expect(arranged.scenes[0].shots[0].startFrame == 510 && arranged.scenes[0].markers[0].frame == 525)
        #expect(throws: SetlistEditingError.self) { try SetlistEditing.arranging(original, from: original.frameRate.framesPerDay - 200, gapFrames: 100) }
        #expect(throws: SetlistEditingError.self) { try SetlistEditing.arranging(original, from: 0, gapFrames: Int64.max) }
        #expect(throws: SetlistEditingError.self) { try SetlistEditing.arranging(original, from: 0, gapFrames: -1) }
        #expect(original.scenes.map(\.startFrame) == [100, 300])
    }
    @Test func namesBpmAndMissingSongsAreValidated() {
        let original = project()
        for bpm in [0, -1, Double.infinity, .nan] {
            #expect(throws: SetlistEditingError.self) { try SetlistEditing.editing(original.scenes[0].id, in: original, edit: .init(name: "X", startFrame: 100, durationFrames: 100, bpm: bpm)) }
        }
        #expect(throws: SetlistEditingError.self) { try SetlistEditing.adding(to: original, name: " \n", startFrame: 500, durationFrames: 100) }
        #expect(throws: SetlistEditingError.self) { try SetlistEditing.removing(UUID(), from: original) }
    }
    @Test func addDeleteAndLegacyVideoPlacementPreserveOtherSongs() throws {
        let original = project()
        let added = try SetlistEditing.adding(to: original, name: "Three", startFrame: 500, durationFrames: 100, after: original.scenes[0].id)
        #expect(added.scenes.map(\.name) == ["One", "Three", "Two"])
        #expect(try SetlistEditing.removing(added.scenes[1].id, from: added) == original)
        var legacy = original; legacy.scenes[0].videoClip = nil; legacy.scenes[0].videoPath = "/old.mov"
        let shifted = try SetlistEditing.editing(legacy.scenes[0].id, in: legacy, edit: .init(name: "One", startFrame: 600, durationFrames: 100, bpm: 120))
        #expect(shifted.scenes[0].videoClip == nil && shifted.scenes[0].effectiveVideoClip?.timelineStartFrame == 600)
        #expect(shifted.scenes[0].videoPath == "/old.mov")
    }
    @Test func dayEndSupportsEveryRateWithoutWrappingOrInvalidDropLabels() throws {
        for rate in FrameRate.allCases {
            let day = rate.framesPerDay
            #expect(try SetlistEditing.parseBoundaryTimecode(SetlistEditing.boundaryTimecode(day, rate: rate), rate: rate, allowDayEnd: true) == day)
            #expect(throws: TimecodeError.self) { try SetlistEditing.parseBoundaryTimecode("24:00:00:00", rate: rate) }
            let added = try SetlistEditing.adding(to: .init(frameRate: rate), name: "Last frame", startFrame: day - 1, durationFrames: 1)
            #expect(added.scenes[0].startFrame + added.scenes[0].durationFrames == day)
        }
        #expect(throws: TimecodeError.self) { try SetlistEditing.parseBoundaryTimecode("24:00:00;00", rate: .fps25, allowDayEnd: true) }
        #expect(throws: TimecodeError.self) { try SetlistEditing.parseBoundaryTimecode("00:01:00;00", rate: .fps2997DF) }
    }
    @Test func warningsSafelyHandleInvalidContentAndOverlappingSongs() {
        var original = project(); original.scenes[1].startFrame = 150
        original.scenes[0].shots[0].startFrame = Int64.max; original.scenes[0].shots[0].durationFrames = Int64.max
        original.scenes[0].markers[0].frame = 200; original.scenes[0].videoClip?.timelineStartFrame = 400
        let warning = SetlistEditing.warnings(for: original.scenes[0].id, in: original)
        #expect(warning?.shotsOutsideSong == 1 && warning?.markersOutsideSong == 1)
        #expect(warning?.referenceVideoOutsideSong == true && warning?.overlappingSongs == 1)
    }
}
