import Foundation
import Testing
@testable import KosaCore

@Suite struct SongMetadataTests {
    @Test func legacySchemaOneRemainsReadableAndNewMetadataRoundTrips() throws {
        let scene = ShowScene(name: "Intro", startFrame: 100, durationFrames: 300,
                              songDescription: "Verse\nHold wide", colorLabel: .purple)
        let project = ShowProject(scenes: [scene])
        let encoded = try JSONEncoder().encode(project)
        #expect(try JSONDecoder().decode(ShowProject.self, from: encoded) == project)
        var legacy = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        var scenes = try #require(legacy["scenes"] as? [[String: Any]])
        scenes[0].removeValue(forKey: "songDescription"); scenes[0].removeValue(forKey: "colorLabel")
        legacy["scenes"] = scenes
        let decoded = try JSONDecoder().decode(ShowProject.self, from: JSONSerialization.data(withJSONObject: legacy))
        #expect(decoded.schemaVersion == 1 && decoded.scenes[0].songDescription == nil && decoded.scenes[0].colorLabel == nil)
        #expect(decoded.scenes[0].id == scene.id && decoded.scenes[0].durationFrames == scene.durationFrames)
    }

    @Test func songMetadataIsOneAtomicEditWithoutMovingContent() throws {
        let scene = ShowScene(name: "One", startFrame: 100, durationFrames: 300,
                              shots: [.init(sourceID: 1, startFrame: 150, durationFrames: 50)],
                              markers: [.init(frame: 180, title: "Chorus")], audioPath: "/music.wav", videoPath: "/camera.mov")
        let original = ShowProject(scenes: [scene])
        let edited = try SetlistEditing.editing(scene.id, in: original,
            edit: .init(name: scene.name, startFrame: scene.startFrame, durationFrames: scene.durationFrames,
                        bpm: scene.bpm, songDescription: "  Line 1\r\nLine 2  ", colorLabel: .green, updatesColorLabel: true))
        let result = edited.scenes[0]
        #expect(result.songDescription == "Line 1\nLine 2" && result.colorLabel == .green)
        #expect(result.shots == scene.shots && result.markers == scene.markers && result.audioPath == scene.audioPath && result.videoPath == scene.videoPath)
        #expect(original.scenes[0] == scene)
    }

    @Test func oldEditingCallersPreserveNotesColorsAndDuplicates() throws {
        let scene = ShowScene(name: "One", startFrame: 100, durationFrames: 300, songDescription: "Keep", colorLabel: .teal)
        let project = ShowProject(scenes: [scene])
        let shifted = try SetlistEditing.editing(scene.id, in: project, edit: .init(name: "Renamed", startFrame: 500, durationFrames: 300, bpm: 125))
        #expect(shifted.scenes[0].songDescription == "Keep" && shifted.scenes[0].colorLabel == .teal)
        let duplicate = try SetlistEditing.duplicating(scene.id, in: shifted)
        #expect(duplicate.scenes[1].songDescription == "Keep" && duplicate.scenes[1].colorLabel == .teal)
        let cleared = try SetlistEditing.editing(scene.id, in: project, edit: .init(name: "One", startFrame: 100, durationFrames: 300, bpm: 120, songDescription: " \n ", updatesColorLabel: true))
        #expect(cleared.scenes[0].songDescription == nil && cleared.scenes[0].colorLabel == nil)
    }

    @Test func invalidDescriptionRejectsTheWholeEdit() throws {
        let scene = ShowScene(name: "One", startFrame: 100, durationFrames: 300)
        let project = ShowProject(scenes: [scene])
        for description in [String(repeating: "a", count: SongMetadata.maximumDescriptionLength + 1), "Injected\u{0000} text"] {
            #expect(throws: SongMetadataError.self) {
                try SetlistEditing.editing(scene.id, in: project, edit: .init(name: "Changed", startFrame: 400, durationFrames: 300, bpm: 100, songDescription: description, colorLabel: .red, updatesColorLabel: true))
            }
        }
        #expect(project.scenes[0] == scene)
        #expect(try SongMetadata.normalizedDescription("Tabs\tare allowed\n") == "Tabs\tare allowed")
    }
}
