import Testing
import Foundation
@testable import KosaCore

@Suite struct TimelineRippleEditTests {
    let program = SwitcherRoute()
    let preview = SwitcherRoute(kind: .preview)
    let aux = SwitcherRoute(kind: .aux)
    func song() -> ShowScene {
        ShowScene(name: "Ripple", startFrame: 100, durationFrames: 400,
            shots: [Shot(sourceID: 1, startFrame: 100, durationFrames: 100, title: "A"),
                    Shot(sourceID: 2, startFrame: 200, durationFrames: 100, title: "B"),
                    Shot(sourceID: 1, startFrame: 300, durationFrames: 100, title: "C"),
                    Shot(sourceID: 1, startFrame: 120, durationFrames: 200, route: preview),
                    Shot(sourceID: 2, startFrame: 100, durationFrames: 400, route: aux)],
            markers: [.init(frame: 180, title: "Before"), .init(frame: 225, title: "Inside"), .init(frame: 350, title: "After")])
    }
    @Test func qTrimsPreviousBoundaryAndClosesGapOnAllOutputs() throws {
        let old = song(), result = try TimelineRippleEdit.prepare(scene: old, playhead: 250, direction: .previous, scope: .song, route: nil, rate: .fps25)
        #expect(result.removedRange == 200..<250)
        #expect(result.scene.durationFrames == 350)
        #expect(result.scene.shots.first(where: { $0.title == "B" })?.durationFrames == 50)
        #expect(result.scene.shots.first(where: { $0.title == "C" })?.startFrame == 250)
        #expect(result.scene.shots.first(where: { $0.route == preview })?.durationFrames == 150)
        #expect(result.scene.shots.first(where: { $0.route == aux })?.durationFrames == 350)
        #expect(result.scene.markers.map(\.frame) == [180, 200, 300])
        #expect(result.scene.shots.map(\.id) == old.shots.map(\.id))
    }
    @Test func wTrimsToNextEditIncludingOtherOutputBoundary() throws {
        let result = try TimelineRippleEdit.prepare(scene: song(), playhead: 310, direction: .next, scope: .song, route: nil, rate: .fps25)
        #expect(result.removedRange == 310..<320)
        #expect(result.scene.shots.first(where: { $0.title == "C" })?.durationFrames == 90)
        #expect(result.scene.shots.first(where: { $0.route == preview })?.endFrame == 310)
    }
    @Test func routeScopeLeavesOtherOutputsMediaMarkersAndSongTimeUntouched() throws {
        var old = song(); old.audioPath = "/private/rehearsal.wav"; old.videoClip = .init(path: "/private/video.mov", timelineStartFrame: 100)
        let result = try TimelineRippleEdit.prepare(scene: old, playhead: 250, direction: .previous, scope: .route, route: program, rate: .fps25)
        #expect(result.scene.durationFrames == old.durationFrames)
        #expect(result.scene.markers == old.markers)
        #expect(result.scene.videoClip == old.videoClip)
        #expect(result.scene.audioPath == old.audioPath)
        #expect(result.scene.shots.filter { $0.route != program } == old.shots.filter { $0.route != program })
        #expect(result.scene.shots.first(where: { $0.title == "C" })?.startFrame == 250)
    }
    @Test func qAtEditBoundaryUsesStrictlyPreviousEdit() throws {
        let result = try TimelineRippleEdit.prepare(scene: song(), playhead: 200, direction: .previous, scope: .route, route: program, rate: .fps25)
        #expect(result.removedRange == 100..<200)
        #expect(result.scene.shots.contains(where: { $0.title == "A" }) == false)
        #expect(result.scene.shots.first(where: { $0.title == "B" })?.startFrame == 100)
    }
    @Test func gapsCanRippleWithoutRemovingAdjacentShots() throws {
        let scene = ShowScene(name: "Gap", startFrame: 0, durationFrames: 200, shots: [.init(sourceID: 1, startFrame: 0, durationFrames: 20), .init(sourceID: 2, startFrame: 100, durationFrames: 20)])
        let result = try TimelineRippleEdit.prepare(scene: scene, playhead: 50, direction: .previous, scope: .song, route: nil, rate: .fps25)
        #expect(result.removedRange == 20..<50)
        #expect(result.scene.shots.map(\.durationFrames) == [20,20])
        #expect(result.scene.shots.last?.startFrame == 70)
    }
    @Test func standaloneReferenceAudioRetainsItsExistingGuard() {
        var scene = song(); scene.audioPath = "/private/rehearsal.wav"
        #expect(throws: ProjectIOError.self) { try TimelineRippleEdit.prepare(scene: scene, playhead: 250, direction: .previous, scope: .song, route: nil, rate: .fps25) }
    }
    @Test(arguments: [TimelineRippleDirection.previous, .next])
    func interiorVideoDoesNotBlockCameraEditsOrShortenTheSong(_ direction: TimelineRippleDirection) throws {
        var scene = song(); scene.videoClip = .init(path: "/private/missing-fx6.MXF", sourceInSeconds: 3, sourceOutSeconds: 40, timelineStartFrame: 100, proxyPath: "/private/missing-proxy.mov")
        let baseline = scene
        var sameSceneWithoutVideo = scene; sameSceneWithoutVideo.videoClip = nil
        let withoutVideo = try TimelineRippleEdit.prepare(scene: sameSceneWithoutVideo, playhead: 250, direction: direction, scope: .song, route: nil, rate: .fps25)
        let result = try TimelineRippleEdit.prepare(scene: scene, playhead: 250, direction: direction, scope: .song, route: nil, rate: .fps25)
        #expect(result.scene.shots == withoutVideo.scene.shots)
        #expect(result.scene.markers == withoutVideo.scene.markers)
        #expect(result.scene.videoClip == baseline.videoClip)
        #expect(result.scene.startFrame == baseline.startFrame)
        #expect(result.scene.durationFrames == baseline.durationFrames)
        #expect(result.scene.videoClip?.sourceSeconds(at: 499, in: result.scene, rate: .fps25) == baseline.videoClip?.sourceSeconds(at: 499, in: baseline, rate: .fps25))
        #expect(result.scene.videoClip?.timelineRange(in: result.scene, rate: .fps25) == baseline.videoClip?.timelineRange(in: baseline, rate: .fps25))
        #expect(scene == baseline)
    }
    @Test(arguments: [Int64(50), 100, 200, 240, 300, 480])
    func referenceSegmentPlacementAndInOutNeverParticipateInRipple(_ placement: Int64) throws {
        var scene = song(); scene.videoClip = .init(path: "/private/video.mov", sourceInSeconds: 3, sourceOutSeconds: 10, timelineStartFrame: placement)
        for direction in [TimelineRippleDirection.previous, .next] {
            let result = try TimelineRippleEdit.prepare(scene: scene, playhead: 250, direction: direction, scope: .song, route: nil, rate: .fps25)
            #expect(result.removedRange == (direction == .previous ? 200..<250 : 250..<300))
            #expect(result.scene.videoClip == scene.videoClip)
            #expect(result.scene.durationFrames == scene.durationFrames)
        }
    }
    @Test func removingCuesAcrossTheEntireVideoRangeKeepsItsAttachment() throws {
        var scene = song(); scene.videoPath = "/private/video.mov"; scene.videoClip = .init(path: "/private/video.mov", sourceInSeconds: 3, sourceOutSeconds: 4, timelineStartFrame: 200)
        let result = try TimelineRippleEdit.prepare(scene: scene, playhead: 250, direction: .previous, scope: .song, route: nil, rate: .fps25)
        #expect(result.removedRange == 200..<250)
        #expect(result.scene.videoClip == scene.videoClip)
        #expect(result.scene.videoPath == scene.videoPath)
        #expect(result.scene.durationFrames == scene.durationFrames)
    }
    @Test func referenceBeforeTheSongRetainsItsAbsoluteSourcePhase() throws {
        var scene = song(); scene.videoClip = .init(path: "/private/video.mov", sourceInSeconds: 3, sourceOutSeconds: 15, timelineStartFrame: 50)
        let sourceBefore = scene.videoClip!.sourceSeconds(at: 120, in: scene, rate: .fps25)
        let result = try TimelineRippleEdit.prepare(scene: scene, playhead: 120, direction: .previous, scope: .song, route: nil, rate: .fps25)
        #expect(result.removedRange == 100..<120)
        #expect(result.scene.videoClip == scene.videoClip)
        #expect(result.scene.videoClip?.sourceSeconds(at: 120, in: result.scene, rate: .fps25) == sourceBefore)
    }
    @Test func legacyVideoAndSeparateAudioRemainFixedAndDoNotBlockRipple() throws {
        var scene = song(); scene.videoPath = "/private/legacy.MXF"; scene.audioPath = "/private/guide.wav"
        let result = try TimelineRippleEdit.prepare(scene: scene, playhead: 250, direction: .previous, scope: .song, route: nil, rate: .fps25)
        #expect(result.scene.videoClip == nil)
        #expect(result.scene.videoPath == scene.videoPath)
        #expect(result.scene.audioPath == scene.audioPath)
        #expect(result.scene.durationFrames == scene.durationFrames)
        #expect(result.scene.shots.first(where: { $0.title == "C" })?.startFrame == 250)
    }
    @Test func invalidNoOutputAndSongBoundariesRejectWithoutMutation() {
        let scene = song()
        #expect(throws: ProjectIOError.self) { try TimelineRippleEdit.prepare(scene: scene, playhead: 100, direction: .previous, scope: .song, route: nil, rate: .fps25) }
        #expect(throws: ProjectIOError.self) { try TimelineRippleEdit.prepare(scene: scene, playhead: 500, direction: .next, scope: .song, route: nil, rate: .fps25) }
        #expect(throws: ProjectIOError.self) { try TimelineRippleEdit.prepare(scene: scene, playhead: 200, direction: .previous, scope: .route, route: nil, rate: .fps25) }
        var invalid = scene; invalid.shots[0].durationFrames = Int64.max
        #expect(throws: ProjectIOError.self) { try TimelineRippleEdit.prepare(scene: invalid, playhead: 200, direction: .previous, scope: .song, route: nil, rate: .fps25) }
    }
    @Test func pastePreservesCueMetadataAndRequiresFreeRangeSameProjectAndRate() throws {
        let clip = Shot(sourceID: 1, startFrame: 100, durationFrames: 40, transition: .mix, transitionFrames: 12, title: "Wide", notes: "Hold", macroIndex: 4, alternativeSourceID: 2, cameraChoiceLeadSeconds: 8)
        let scene = ShowScene(name: "Paste", startFrame: 0, durationFrames: 500)
        let project = ShowProject(sources: [.init(id: 1, inputID: 1, name: "1"), .init(id: 2, inputID: 2, name: "2")], scenes: [scene])
        let payload = TimelineShotClipboard(projectID: project.id, frameRate: project.frameRate, shot: clip)
        let pasted = try payload.pasted(in: project, scene: scene, at: 200, neighbours: [])
        var expected = clip; expected.id = pasted.id; expected.startFrame = 200
        #expect(pasted == expected); #expect(pasted.id != clip.id)
        #expect(throws: ProjectIOError.self) { try payload.pasted(in: project, scene: scene, at: 200, neighbours: [pasted]) }
        #expect(throws: ProjectIOError.self) { try payload.pasted(in: project, scene: scene, at: 490, neighbours: []) }
        var other = project; other.id = UUID()
        #expect(throws: ProjectIOError.self) { try payload.pasted(in: other, scene: scene, at: 200, neighbours: []) }
        other = project; other.frameRate = .fps30
        #expect(throws: ProjectIOError.self) { try payload.pasted(in: other, scene: scene, at: 200, neighbours: []) }
        other = project; other.sources.removeLast()
        #expect(throws: ProjectIOError.self) { try payload.pasted(in: other, scene: scene, at: 200, neighbours: []) }
    }
}
