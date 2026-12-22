import Foundation
import Testing
import KosaCore

@Suite struct WAVSongImportTests {
    private func inspection(name: String = "Song", start: Int64 = 10_000, rate: FrameRate = .fps25) -> WAVLTCInspection {
        let reference = WAVLTCReference(path: "/offline/\(name).wav", channel: 1, frameRate: rate, sampleRate: 48_000,
            sampleCount: 480_000, firstDecodedFrame: start, firstSampleIndex: 23, detectedStartFrame: start)
        return WAVLTCInspection(reference: reference, suggestedName: name, channelCount: 2, durationSeconds: 10,
            durationFrames: Int64((10 * rate.actual).rounded()), decodedFrameCount: 250,
            lastDecodedFrame: start + 249, lastSampleIndex: 478_103)
    }

    @Test func basenameNameOverrideAndNoAudibleAttachment() throws {
        let result = inspection(name: "Song.take 01")
        let scenes = try WAVSongImport.prepare(requests: [.init(inspection: result)], project: .init())
        #expect(scenes.count == 1)
        #expect(scenes[0].name == "Song.take 01")
        #expect(scenes[0].startFrame == 10_000)
        #expect(scenes[0].durationFrames == 250)
        #expect(scenes[0].ltcReference == result.reference)
        #expect(scenes[0].audioPath == nil)
        #expect(scenes[0].videoPath == nil)
        #expect(scenes[0].videoClip == nil)
        #expect(scenes[0].shots.isEmpty)
        #expect(scenes[0].markers.isEmpty)
        let edited = try WAVSongImport.prepare(requests: [.init(inspection: result, name: "  Custom song  ", startFrame: 12_000, durationFrames: 100)], project: .init())
        #expect(edited[0].name == "Custom song")
        #expect(edited[0].startFrame == 12_000)
        #expect(edited[0].durationFrames == 100)
        #expect(edited[0].ltcReference == result.reference, "Operator override must preserve original decoded sample provenance")
    }

    @Test func batchOverlapAndAtomicValidation() throws {
        let original = ShowProject(scenes: [.init(name: "Existing", startFrame: 10_300, durationFrames: 100)])
        let first = WAVSongImportRequest(inspection: inspection(name: "First", start: 10_000))
        let second = WAVSongImportRequest(inspection: inspection(name: "Second", start: 10_200))
        #expect(throws: WAVSongImportError.overlap("Second", "First")) {
            _ = try WAVSongImport.prepare(requests: [first, second], project: .init())
        }
        #expect(throws: WAVSongImportError.overlap("Second", "Existing")) {
            _ = try WAVSongImport.prepare(requests: [first, second], project: original)
        }
        #expect(original.scenes.count == 1)
        #expect(original.scenes[0].startFrame == 10_300)
        var touching = second
        touching.startFrame = 10_250
        let planned = try WAVSongImport.prepare(requests: [first, touching], project: .init())
        #expect(planned.map(\.name) == ["First", "Second"])
        #expect(planned.map(\.startFrame) == [10_000, 10_250], "Ordering must not silently retime import rows")
        #expect(planned[1].ltcReference?.detectedStartFrame == 10_200)
        #expect(throws: WAVSongImportError.emptyBatch) { _ = try WAVSongImport.prepare(requests: [], project: .init()) }
    }

    @Test func decodedPreviewOrderIsStableAcrossScanCompletionAndRetainsErrors() {
        let inspections: [WAVLTCInspection?] = [
            inspection(name: "Last", start: 30_000), nil,
            inspection(name: "First A", start: 10_000),
            inspection(name: "Middle", start: 20_000),
            inspection(name: "First B", start: 10_000), nil
        ]
        for completionOrder in [[0, 2, 3, 4], [4, 3, 2, 0], [3, 0, 4, 2]] {
            var completed = Array<WAVLTCInspection?>(repeating: nil, count: inspections.count)
            for index in completionOrder {
                completed[index] = inspections[index]
                let permutation = WAVSongImport.decodedPreviewOrder(completed)
                #expect(permutation.count == completed.count)
                #expect(Set(permutation) == Set(completed.indices), "No pending, failed, or decoded file may be discarded")
                for pendingIndex in completed.indices where completed[pendingIndex] == nil {
                    #expect(permutation[pendingIndex] == pendingIndex, "A failed/pending file must keep its visible slot")
                }
            }
            #expect(WAVSongImport.decodedPreviewOrder(completed) == [2, 1, 4, 3, 0, 5],
                    "Chronological preview and equal-TC selection order must not depend on scan completion")
        }
        #expect(WAVSongImport.decodedPreviewOrder([]).isEmpty)
        #expect(WAVSongImport.decodedPreviewOrder([nil, nil]) == [0, 1])
    }

    @Test func reverseChronologicalFilesImportInLTCOrderAtEveryFrameRate() throws {
        for rate in FrameRate.allCases {
            let requests = [30_000, 20_000, 10_000].map { start in
                WAVSongImportRequest(inspection: inspection(name: "Song \(start)", start: Int64(start), rate: rate))
            }
            let scenes = try WAVSongImport.prepare(requests: requests, project: .init(frameRate: rate))
            #expect(scenes.map(\.startFrame) == [10_000, 20_000, 30_000])
            #expect(scenes.map(\.name) == ["Song 10000", "Song 20000", "Song 30000"])
            #expect(scenes.compactMap { $0.ltcReference?.detectedStartFrame } == [10_000, 20_000, 30_000])
            #expect(scenes.allSatisfy { $0.audioPath == nil && $0.videoPath == nil }, "Sorting must never turn LTC provenance into playback media")
        }
    }

    @Test func editedStartTimecodesOrderOnlyTheNewBatchAndRetainProvenance() throws {
        let existing = ShowProject(scenes: [
            .init(name: "Manual encore first", startFrame: 50_000, durationFrames: 250),
            .init(name: "Manual opener second", startFrame: 1_000, durationFrames: 250)
        ])
        let early = WAVSongImportRequest(inspection: inspection(name: "Decoded early", start: 10_000),
                                         name: "Moved later", startFrame: 40_000)
        let late = WAVSongImportRequest(inspection: inspection(name: "Decoded late", start: 30_000),
                                        name: "Moved earlier", startFrame: 20_000)
        let scenes = try WAVSongImport.prepare(requests: [early, late], project: existing)
        #expect(scenes.map(\.name) == ["Moved earlier", "Moved later"])
        #expect(scenes.map(\.startFrame) == [20_000, 40_000])
        #expect(scenes.compactMap { $0.ltcReference?.detectedStartFrame } == [30_000, 10_000])
        #expect(existing.scenes.map(\.name) == ["Manual encore first", "Manual opener second"])
        #expect(existing.scenes.map(\.startFrame) == [50_000, 1_000])
    }

    @Test func equalTimecodesKeepInputOrderForDeterministicAtomicCollision() {
        let first = WAVSongImportRequest(inspection: inspection(name: "Selected first", start: 10_000))
        let second = WAVSongImportRequest(inspection: inspection(name: "Selected second", start: 10_000))
        #expect(throws: WAVSongImportError.overlap("Selected second", "Selected first")) {
            _ = try WAVSongImport.prepare(requests: [first, second], project: .init())
        }
        #expect(throws: WAVSongImportError.overlap("Selected first", "Selected second")) {
            _ = try WAVSongImport.prepare(requests: [second, first], project: .init())
        }
    }

    @Test func namesBoundsRatesAndInvalidExistingProject() throws {
        let original = ShowProject()
        let inspected = inspection()
        #expect(throws: WAVSongImportError.emptyName) {
            _ = try WAVSongImport.prepare(requests: [.init(inspection: inspected, name: " \n ")], project: original)
        }
        #expect(throws: WAVSongImportError.nameTooLong) {
            _ = try WAVSongImport.prepare(requests: [.init(inspection: inspected, name: String(repeating: "x", count: 201))], project: original)
        }
        #expect(throws: WAVSongImportError.frameRateChanged) {
            _ = try WAVSongImport.prepare(requests: [.init(inspection: inspected)], project: .init(frameRate: .fps24))
        }
        for (start, duration) in [(Int64(-1), Int64(25)), (original.frameRate.framesPerDay, 25), (10_000, 0), (original.frameRate.framesPerDay - 5, 6), (Int64.max, Int64.max)] {
            #expect(throws: WAVSongImportError.invalidRange("Song")) {
                _ = try WAVSongImport.prepare(requests: [.init(inspection: inspected, startFrame: start, durationFrames: duration)], project: original)
            }
        }
        let exactDayEnd = try WAVSongImport.prepare(requests: [.init(inspection: inspected, startFrame: original.frameRate.framesPerDay - 250)], project: original)
        #expect(exactDayEnd[0].startFrame + exactDayEnd[0].durationFrames == original.frameRate.framesPerDay)
        var invalid = original
        invalid.settings.ltcTimeoutSeconds = 0
        do {
            _ = try WAVSongImport.prepare(requests: [.init(inspection: inspected)], project: invalid)
            Issue.record("Import into invalid project must be rejected atomically")
        } catch let error as WAVSongImportError {
            if case .invalidProject(let message) = error { #expect(message.contains("LTC timeout")) }
            else { Issue.record("Wrong invalid project error: \(error)") }
        }
    }

    @Test func corruptInspectionRejectedAndProvenanceCodable() throws {
        let good = inspection()
        let bytes = try JSONEncoder().encode(good.reference)
        #expect(try JSONDecoder().decode(WAVLTCReference.self, from: bytes) == good.reference)
        for variant in 0..<7 {
            var reference = good.reference
            switch variant {
            case 0: reference.path = " "
            case 1: reference.channel = -1
            case 2: reference.channel = 64
            case 3: reference.sampleRate = .nan
            case 4: reference.sampleCount = 0
            case 5: reference.firstSampleIndex = reference.sampleCount
            default: reference.detectedStartFrame = reference.frameRate.framesPerDay
            }
            let corrupt = WAVLTCInspection(reference: reference, suggestedName: good.suggestedName, channelCount: 2,
                durationSeconds: good.durationSeconds, durationFrames: good.durationFrames, decodedFrameCount: good.decodedFrameCount,
                lastDecodedFrame: good.lastDecodedFrame, lastSampleIndex: good.lastSampleIndex)
            #expect(!reference.isValid)
            #expect(throws: WAVSongImportError.invalidInspection) {
                _ = try WAVSongImport.prepare(requests: [.init(inspection: corrupt)], project: .init())
            }
        }
        let corruptCount = WAVLTCInspection(reference: good.reference, suggestedName: "Song", channelCount: 2,
            durationSeconds: 10, durationFrames: 250, decodedFrameCount: 2, lastDecodedFrame: 10_001, lastSampleIndex: 1_943)
        #expect(throws: WAVSongImportError.invalidInspection) {
            _ = try WAVSongImport.prepare(requests: [.init(inspection: corruptCount)], project: .init())
        }
    }

    @Test func legacySceneWithoutNewFieldsMigratesAndResaves() throws {
        // An actual pre-0.9.3 scene representation, not a new-model encoder
        // round-trip that could accidentally retain either optional key.
        let sceneID = UUID(uuidString: "3B012485-48BA-4C31-9F13-201FD7DC5F2C")!
        let legacy = Data("""
        {"id":"\(sceneID.uuidString)","name":"Legacy song","startFrame":10000,
         "durationFrames":250,"bpm":120,"shots":[],"markers":[],
         "audioPath":"/missing/music.wav","videoPath":"/missing/rehearsal.mov"}
        """.utf8)
        let scene = try JSONDecoder().decode(ShowScene.self, from: legacy)
        #expect(scene.id == sceneID)
        #expect(scene.audioPath == "/missing/music.wav")
        #expect(scene.videoPath == "/missing/rehearsal.mov")
        #expect(scene.audioPlaybackSource == nil)
        #expect(scene.ltcReference == nil)
        #expect(scene.effectiveVideoClip?.timelineStartFrame == 10_000)
        let reencoded = try JSONEncoder().encode(scene)
        #expect(try JSONDecoder().decode(ShowScene.self, from: reencoded) == scene)
    }

    @Test func projectFilePreservesLTCProvenanceAndIndependentMusicChoice() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-ltc-project-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let projectURL = folder.appendingPathComponent("LTC import.kosaedit")
        let provenance = inspection(name: "Original LTC").reference
        for source in ReferenceAudioSource.allCases {
            let scene = ShowScene(name: "Renamed song", startFrame: 12_000, durationFrames: 250,
                audioPath: "/missing/separate recorded music.wav", videoPath: "/missing/video.mov",
                audioPlaybackSource: source, ltcReference: provenance)
            let project = ShowProject(name: "Saved import", frameRate: .fps25, scenes: [scene])
            try ProjectIO.save(project, to: projectURL)
            let loaded = try ProjectIO.load(from: projectURL)
            #expect(loaded == project)
            #expect(loaded.schemaVersion == 1)
            #expect(loaded.scenes[0].ltcReference == provenance)
            #expect(loaded.scenes[0].ltcReference?.detectedStartFrame == 10_000,
                    "Edited song TC must not overwrite the original LTC address")
            #expect(loaded.scenes[0].audioPath == "/missing/separate recorded music.wav")
            #expect(loaded.scenes[0].audioPlaybackSource == source)
            #expect(loaded.scenes[0].audioPath != loaded.scenes[0].ltcReference?.path)
            let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: projectURL)) as? [String: Any])
            #expect(object["schemaVersion"] as? Int == 1)
        }
    }

    @Test func originalScanFrameRateRemainsProvenanceButCorruptionCannotValidate() throws {
        let reference = inspection().reference
        var project = ShowProject(frameRate: .fps25, scenes: [
            .init(name: "Imported song", startFrame: 10_000, durationFrames: 250, ltcReference: reference)
        ])
        project.frameRate = .fps24
        #expect(project.scenes[0].ltcReference?.frameRate == .fps25)
        #expect(ProjectIO.validate(project).filter { $0.severity == .error }.isEmpty,
                "Original file LTC frame rate is provenance; it does not invalidate a later project-rate change")
        let roundTrip = try JSONDecoder().decode(ShowProject.self, from: JSONEncoder().encode(project))
        #expect(roundTrip.frameRate == .fps24)
        #expect(roundTrip.scenes[0].ltcReference == reference)
        for variant in 0..<3 {
            var corrupt = project
            switch variant {
            case 0: corrupt.scenes[0].ltcReference?.channel = -1
            case 1: corrupt.scenes[0].ltcReference?.sampleCount = 0
            default: corrupt.scenes[0].ltcReference?.firstSampleIndex = reference.sampleCount
            }
            let errors = ProjectIO.validate(corrupt).filter { $0.severity == .error }
            #expect(errors.contains { $0.message == "Scene 'Imported song' has invalid LTC source metadata." })
            #expect(!ProjectIO.validate(project).contains { $0.severity == .error }, "Validation of the corrupt copy must leave the valid original untouched")
        }
    }
}
