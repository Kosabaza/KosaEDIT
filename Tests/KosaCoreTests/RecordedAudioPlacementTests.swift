import Foundation
import Testing
@testable import KosaCore

@Suite struct RecordedAudioPlacementTests {
    private let path = "/recorded/Rehearsal Take.wav"
    private func anchor(_ frame: Double, rate: FrameRate = .fps25, speed: Double = 1) -> AudioTimecodeAnchor {
        .init(framePosition: frame, hostUptime: 100, frameRate: rate, clock: "LTC", playbackSpeed: speed)
    }
    private func project() -> ShowProject {
        .init(sources: [.init(id: 1, inputID: 1, name: "Camera")], scenes: [
            .init(name: "One", startFrame: 1000, durationFrames: 100), .init(name: "Two", startFrame: 1100, durationFrames: 100)])
    }
    @Test func legacyAudioAndNewClipRoundTripWithoutChangingSchema() throws {
        let legacy = ShowScene(name: "Song", startFrame: 100, durationFrames: 200, audioPath: path)
        #expect(legacy.effectiveAudioClip?.sourceSeconds(at: 150, in: legacy, rate: .fps25) == 2)
        #expect(legacy.effectiveAudioClip?.timelineStartFrame == 100)
        let restored = try JSONDecoder().decode(ShowScene.self, from: JSONEncoder().encode(legacy))
        #expect(restored.audioClip == nil && restored == legacy)
        var withClip = project()
        withClip.scenes[0].audioClip = .init(path: path, sourceInSeconds: 10, sourceOutSeconds: 12, timelineStartFrame: 1050)
        #expect(try JSONDecoder().decode(ShowProject.self, from: JSONEncoder().encode(withClip)) == withClip)
        #expect(withClip.schemaVersion == 1)
    }
    @Test func clipOffsetsAndSourceOutBoundPlaybackAtFractionalPositions() {
        let scene = ShowScene(name: "Song", startFrame: 100, durationFrames: 200)
        let clip = ReferenceAudioClip(path: path, sourceInSeconds: 10, sourceOutSeconds: 14, timelineStartFrame: 150)
        #expect(clip.timelineRange(in: scene, rate: .fps25) == 150..<250)
        #expect(clip.sourceSeconds(atPosition: 150.5, in: scene, rate: .fps25) == 10.02)
        #expect(clip.sourceSeconds(at: 149, in: scene, rate: .fps25) == nil)
        #expect(clip.sourceSeconds(at: 250, in: scene, rate: .fps25) == nil)
        #expect(clip.timelineRange(in: scene, rate: .fps25, assetDurationSeconds: 12) == 150..<200)
        #expect(clip.sourceSeconds(at: 200, in: scene, rate: .fps25, assetDurationSeconds: 12) == nil)
    }
    @Test func oneFileMapsAcrossSongsWithExactSubframeSourceOffset() throws {
        let original = project()
        let plan = try RecordedAudioPlacement.prepare(project: original, path: path, sampleRate: 48000, sampleFrames: 384000, anchor: anchor(1000.5))
        let one = try #require(plan.project.scenes[0].audioClip), two = try #require(plan.project.scenes[1].audioClip)
        #expect(plan.placedSceneIDs == original.scenes.map(\.id) && plan.createdSceneIDs.isEmpty && plan.issues.isEmpty)
        #expect(one.timelineStartFrame == 1001 && abs(one.sourceInSeconds - 0.02) < 0.000001)
        #expect(two.timelineStartFrame == 1100 && abs(two.sourceInSeconds - 3.98) < 0.000001)
        #expect(abs(one.sourceOutSeconds! - two.sourceInSeconds) < 0.000001 && abs(two.sourceOutSeconds! - 7.98) < 0.000001)
        #expect(plan.project.scenes.allSatisfy { $0.audioPath == path })
        #expect(original.scenes.allSatisfy { $0.audioClip == nil && $0.audioPath == nil })
    }
    @Test func recordingBeginningInsideSongLeavesItsPrefixEmpty() throws {
        let original = ShowProject(scenes: [.init(name: "One", startFrame: 1000, durationFrames: 200)])
        let plan = try RecordedAudioPlacement.prepare(project: original, path: path, sampleRate: 8000, sampleFrames: 32000, anchor: anchor(1050))
        let scene = plan.project.scenes[0], clip = try #require(scene.audioClip)
        #expect(clip.timelineStartFrame == 1050 && clip.sourceInSeconds == 0 && clip.sourceOutSeconds == 4)
        #expect(clip.sourceSeconds(at: 1049, in: scene, rate: .fps25) == nil)
        #expect(clip.sourceSeconds(at: 1050, in: scene, rate: .fps25) == 0)
        #expect(clip.sourceSeconds(at: 1150, in: scene, rate: .fps25) == nil)
    }
    @Test func emptySetlistCreatesEditableSongsIncludingMidnightRollover() throws {
        for rate in FrameRate.allCases {
            let original = ShowProject(frameRate: rate)
            let plan = try RecordedAudioPlacement.prepare(project: original, path: path, sampleRate: 48000, sampleFrames: 192000,
                anchor: anchor(Double(rate.framesPerDay) - rate.actual * 2, rate: rate), createdSongDescription: "Recorded concert audio")
            #expect(plan.createdSceneIDs.count == 2 && plan.placedSceneIDs == plan.createdSceneIDs)
            #expect(plan.project.scenes[0].name == "Rehearsal Take" && plan.project.scenes[1].name == "Rehearsal Take · 2")
            #expect(plan.project.scenes[0].startFrame + plan.project.scenes[0].durationFrames == rate.framesPerDay)
            #expect(plan.project.scenes[1].startFrame == 0 && plan.project.scenes[1].audioClip!.sourceInSeconds >= 1.99999)
            #expect(plan.project.scenes.allSatisfy { $0.songDescription == "Recorded concert audio" && $0.effectiveAudioClip!.validSourceRange })
        }
    }
    @Test func existingFilesArePreservedAndExplicitReplacementOnlyChangesSelectedSong() throws {
        var original = project(); original.scenes[0].audioPath = "/music.wav"; original.scenes[1].audioPath = "/another.wav"
        original.scenes[0].audioPlaybackSource = .videoAudio
        let kept = try RecordedAudioPlacement.prepare(project: original, path: path, sampleRate: 8000, sampleFrames: 64000, anchor: anchor(1000))
        #expect(!kept.isChanged && kept.project == original && kept.issues.map(\.kind) == [.existingAudio, .existingAudio])
        let replaced = try RecordedAudioPlacement.prepare(project: original, path: path, sampleRate: 8000, sampleFrames: 64000,
            anchor: anchor(1000), replacingExistingAudioForSceneID: original.scenes[0].id)
        #expect(replaced.project.scenes[0].audioClip?.path == path && replaced.placedSceneIDs == [original.scenes[0].id])
        #expect(replaced.project.scenes[1] == original.scenes[1] && replaced.project.scenes[0].audioPlaybackSource == .videoAudio)
        #expect(throws: RecordedAudioPlacementError.self) {
            try RecordedAudioPlacement.prepare(project: original, path: path, sampleRate: 8000, sampleFrames: 64000,
                anchor: anchor(1000), replacingExistingAudioForSceneID: UUID())
        }
    }
    @Test func pausedReverseAcceleratedAndUnmappedSectionsAreNeverFabricated() throws {
        let original = project()
        for speed in [0.0, -1.0, 2.0, 0.5] {
            let plan = try RecordedAudioPlacement.prepare(project: original, path: path, sampleRate: 8000, sampleFrames: 32000, anchor: anchor(1000, speed: speed))
            #expect(!plan.isChanged && plan.issues.first?.kind == .unsupportedClock)
        }
        let missing = try RecordedAudioPlacement.prepare(project: original, path: path, sampleRate: 8000, sampleFrames: 32000,
            anchor: anchor(1000), events: [.init(anchor: anchor(1100), sampleFrame: nil)])
        #expect(!missing.isChanged && missing.issues.first?.kind == .unmappedClockEvent)
        let mismatch = try RecordedAudioPlacement.prepare(project: original, path: path, sampleRate: 8000, sampleFrames: 32000, anchor: anchor(1000, rate: .fps24))
        #expect(!mismatch.isChanged && mismatch.issues.first?.kind == .frameRateMismatch)
    }
    @Test func clockJumpsKeepFirstPieceAndContinuousClockEventsMerge() throws {
        let original = ShowProject(scenes: [.init(name: "One", startFrame: 1000, durationFrames: 1000)])
        let jumped = try RecordedAudioPlacement.prepare(project: original, path: path, sampleRate: 8000, sampleFrames: 32000,
            anchor: anchor(1000), events: [.init(anchor: anchor(1300), sampleFrame: 16000)])
        #expect(jumped.project.scenes[0].audioClip?.sourceOutSeconds == 2 && jumped.issues.first?.kind == .multipleSegments)
        let continuous = try RecordedAudioPlacement.prepare(project: original, path: path, sampleRate: 8000, sampleFrames: 32000,
            anchor: anchor(1000), events: [.init(anchor: anchor(1050), sampleFrame: 16000)])
        #expect(continuous.project.scenes[0].audioClip?.sourceOutSeconds == 4 && continuous.issues.isEmpty)
    }
    @Test func movingAndDuplicatingSongsKeepRecordedFileInOutAndRelativePlacement() throws {
        var original = project()
        original.scenes[0].audioClip = .init(path: path, sourceInSeconds: 12, sourceOutSeconds: 14, timelineStartFrame: 1050)
        let moved = try SetlistEditing.editing(original.scenes[0].id, in: original,
            edit: .init(name: "One", startFrame: 2000, durationFrames: 100, bpm: 120))
        #expect(moved.scenes[0].audioClip?.timelineStartFrame == 2050 && moved.scenes[0].audioClip?.sourceInSeconds == 12)
        let duplicate = try SetlistEditing.duplicating(original.scenes[0].id, in: moved, startFrame: 3000)
        #expect(duplicate.scenes[1].audioClip?.timelineStartFrame == 3050 && duplicate.scenes[1].audioClip?.sourceOutSeconds == 14)
        let bounds = try SetlistEditing.editing(original.scenes[0].id, in: original,
            edit: .init(name: "One", startFrame: 900, durationFrames: 200, bpm: 120, timingMode: .boundariesOnly))
        #expect(bounds.scenes[0].audioClip == original.scenes[0].audioClip)
    }
    @Test func rippleEditsPreserveClipOnlyAudioWithTheExistingSafetyPolicy() throws {
        let scene = ShowScene(name: "Song", startFrame: 100, durationFrames: 200,
            shots: [.init(sourceID: 1, startFrame: 100, durationFrames: 100), .init(sourceID: 1, startFrame: 200, durationFrames: 100)],
            audioClip: .init(path: path, sourceInSeconds: 1, sourceOutSeconds: 5, timelineStartFrame: 125))
        #expect(throws: ProjectIOError.self) {
            try TimelineRippleEdit.prepare(scene: scene, playhead: 150, direction: .previous, scope: .song, route: nil, rate: .fps25)
        }
        let route = try TimelineRippleEdit.prepare(scene: scene, playhead: 150, direction: .previous, scope: .route, route: .init(), rate: .fps25)
        #expect(route.scene.audioClip == scene.audioClip && route.scene.durationFrames == scene.durationFrames)
    }
}
