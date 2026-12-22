// Appended to the inert AppStore harness. No connections, file decoding,
// playback, permission prompts, visible windows or user preferences are used.
import Foundation

private func integrationV097Project() -> ShowProject {
    .init(name: "Integration 097", sources: [.init(id: 1, inputID: 1, name: "Private wide")],
          scenes: [.init(name: "Integration song", startFrame: 100, durationFrames: 500,
                         shots: [.init(sourceID: 1, startFrame: 120, durationFrames: 75)])])
}
private func integrationV097Deck(_ suffix: Int = 1) -> HyperDeckConfiguration {
    .init(host: "192.0.2.\(suffix)", port: 10000 + suffix, pollInterval: 0.75, loop: true, singleClip: false,
          playbackSpeed: -400, recordingName: "Private show \(suffix)",
          chase: .init(target: .clip, clipID: 7 + suffix, projectAnchorFrame: 100, deckAnchorFrame: 25,
                       offsetFrames: -3, toleranceFrames: 12, correctionInterval: 3.5))
}
@MainActor private func integrationV097SeedMatch(_ store: AppStore) {
    let song = store.project.scenes[0]
    let query = ReferenceAudioClip(path: "/offline/private-audio.wav", sourceInSeconds: 2, sourceOutSeconds: 8, timelineStartFrame: 100)
    let context = AudioReferenceMatchContext(projectID: store.project.id, documentSessionID: store.documentSessionID,
        songID: song.id, frameRate: store.project.frameRate, expectedAudio: song.effectiveAudioClip,
        expectedVideo: song.effectiveVideoClip, expectedSongStart: song.startFrame, expectedSongDuration: song.durationFrames,
        query: query, queryAnalysisInSeconds: 2, sourcePath: "/offline/private-video.mov", playbackPath: "/offline/private-video.mov")
    let state = store.audioReferenceMatch
    state.audioPath = query.path; state.videoPath = context.sourcePath; state.queryInSeconds = 2
    state.showReview(.init(candidates: [.init(offsetFrames: 1000, similarity: 0.95, matchingAnchors: 50, coverage: 0.9)],
                           ambiguous: false, queryDuration: 6, sourceDuration: 100), context: context, sourceDuration: 100)
}

@MainActor func runIntegrationV097StoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    test("097 startup aligns the deck document epoch without connecting recording or following") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: integrationV097Project())
            try require(store.hyperDeck.documentSessionID == store.documentSessionID, "Deck initialized with an unrelated document epoch")
            try require(store.hyperDeck.configuration == .init() && !store.hyperDeck.connected && !store.hyperDeck.connecting && !store.hyperDeck.isRecording && !store.hyperDeck.state.chaseEnabled,
                        "Startup installed live deck state or inherited another project")
            try require(!store.audioReferenceMatch.busy && store.audioReferenceMatch.result == nil && store.audioReferenceMatch.previewPlayer == nil,
                        "Startup initiated audio matching or playback")
        }
    }
    test("097 project persistence captures complete HyperDeck settings through the file dictionary bridge") {
        try withPreferencesFixture { preferences, _, folder in
            let store = AppStore(preferences: preferences, initialProject: integrationV097Project())
            let configuration = integrationV097Deck()
            store.hyperDeck.setConfiguration(configuration)
            try require(store.dirty, "Changing deck preferences did not mark the owning project edited")
            store.persistProjectConfiguration(markDirty: false)
            let url = folder.appendingPathComponent("HyperDeck-roundtrip.kosaedit")
            try ProjectIO.save(store.project, to: url)
            let loaded = try ProjectIO.load(from: url)
            guard let fields = loaded.applicationSettings else { throw AppStoreTestFailure("Missing saved application settings") }
            let decoded = try ProjectApplicationConfiguration.decode(fields)
            try require(decoded.hyperDeck == configuration, "Host port options recording name or clip chase mapping was lost by save")
            let wire = String(data: try JSONEncoder().encode(fields), encoding: .utf8) ?? ""
            try require(!wire.contains("chaseEnabled") && !wire.contains("recordRequested") && !wire.contains("connectionToken"),
                        "Transient equipment state was persisted")
            store.shutdown()
        }
    }
    test("097 equal UUID project reopen refreshes deck epoch settings and clears the actual matcher state") {
        try withPreferencesFixture { preferences, _, folder in
            var a = integrationV097Project(), b = a
            var ca = ProjectApplicationConfiguration(), cb = ca
            ca.hyperDeck = integrationV097Deck(1); cb.hyperDeck = integrationV097Deck(2)
            a.applicationSettings = try ca.encoded(); b.applicationSettings = try cb.encoded(); b.name = "Same identity new document"
            let pathA = folder.appendingPathComponent("Same-A.kosaedit"), pathB = folder.appendingPathComponent("Same-B.kosaedit")
            try ProjectIO.save(a, to: pathA); try ProjectIO.save(b, to: pathB)
            let store = AppStore(preferences: preferences)
            store.testLoadAndWait(pathA); let epochA = store.documentSessionID
            integrationV097SeedMatch(store)
            try require(store.audioReferenceMatch.result != nil, "Matcher fixture not installed")
            store.testLoadAndWait(pathB)
            try require(store.project.id == a.id && store.documentSessionID != epochA && store.hyperDeck.documentSessionID == store.documentSessionID,
                        "Same-UUID reopen retained the previous deck epoch")
            try require(store.hyperDeck.configuration == cb.hyperDeck && !store.hyperDeck.connected && !store.hyperDeck.state.chaseEnabled && !store.hyperDeck.isRecording,
                        "Reopen lost project preferences or restored live device state")
            try require(store.audioReferenceMatch.context == nil && store.audioReferenceMatch.result == nil && store.audioReferenceMatch.audioPath.isEmpty && store.audioReferenceMatch.videoPath.isEmpty && store.audioReferenceMatch.previewPlayer == nil,
                        "Actual AppStore matcher state crossed a document replacement")
            try require(!store.dirty, "Opening project preferences unexpectedly marks the new project dirty")
        }
    }
    test("097 explicit epoch changes preserve preferences but invalidate matcher results and deck runtime") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: integrationV097Project())
            let configuration = integrationV097Deck(); store.hyperDeck.setConfiguration(configuration)
            integrationV097SeedMatch(store); store.documentSessionID = UUID()
            try require(store.hyperDeck.documentSessionID == store.documentSessionID && store.hyperDeck.configuration == configuration && !store.hyperDeck.state.chaseEnabled,
                        "Document epoch reset lost preferences or left runtime following")
            try require(store.audioReferenceMatch.result == nil && store.audioReferenceMatch.context == nil && store.audioReferenceMatch.selectedCandidateID == nil,
                        "Epoch observer failed to invalidate the store-owned matcher")
            store.shutdown()
        }
    }
    test("097 new project resets HyperDeck preferences and matching along with the timeline") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: integrationV097Project())
            store.hyperDeck.setConfiguration(integrationV097Deck()); integrationV097SeedMatch(store)
            store.persistProjectConfiguration(markDirty: false); store.dirty = false
            let epoch = store.documentSessionID; store.newProject()
            try require(store.documentSessionID != epoch && store.hyperDeck.documentSessionID == store.documentSessionID && store.hyperDeck.configuration == .init(),
                        "New project inherited the old HyperDeck address or mapping")
            try require(!store.hyperDeck.connected && !store.hyperDeck.isRecording && !store.hyperDeck.state.chaseEnabled && store.audioReferenceMatch.context == nil && store.audioReferenceMatch.result == nil,
                        "New project kept runtime state or a match result")
            try require(store.project.scenes.isEmpty && store.project.sources.count == 10 && !store.dirty, "New project fixture contract changed")
            store.shutdown()
        }
    }
    test("097 legacy files without application settings get independent safe HyperDeck defaults") {
        try withPreferencesFixture { preferences, _, folder in
            let legacy = integrationV097Project(), url = folder.appendingPathComponent("Legacy-no-app-settings.kosaedit")
            try ProjectIO.save(legacy, to: url)
            let store = AppStore(preferences: preferences, initialProject: integrationV097Project())
            store.hyperDeck.setConfiguration(integrationV097Deck()); integrationV097SeedMatch(store)
            store.testLoadAndWait(url)
            try require(store.hyperDeck.configuration == .init(), "Legacy project inherited the preceding HyperDeck host clip mapping or recording name")
            try require(store.hyperDeck.documentSessionID == store.documentSessionID && !store.hyperDeck.connected && !store.hyperDeck.state.chaseEnabled,
                        "Legacy project did not reset the deck epoch/runtime")
            try require(store.audioReferenceMatch.result == nil && store.audioReferenceMatch.context == nil, "Legacy reopen retained matcher context")
        }
    }
    test("097 failed project load leaves current deck preferences matcher proposal and document epoch intact") {
        try withPreferencesFixture { preferences, _, folder in
            let store = AppStore(preferences: preferences, initialProject: integrationV097Project())
            let config = integrationV097Deck(); store.hyperDeck.setConfiguration(config); integrationV097SeedMatch(store)
            let epoch = store.documentSessionID, context = store.audioReferenceMatch.context
            let url = folder.appendingPathComponent("Malformed.kosaedit"); try Data("not JSON".utf8).write(to: url)
            store.testLoadAndWait(url)
            try require(store.documentSessionID == epoch && store.hyperDeck.configuration == config && store.audioReferenceMatch.context == context && store.audioReferenceMatch.result != nil,
                        "Failed load destroyed valid current-project state")
            store.shutdown()
        }
    }
    test("097 shutdown cancels store matcher and deck runtime while preserving saved preferences") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: integrationV097Project())
            let config = integrationV097Deck(); store.hyperDeck.setConfiguration(config); integrationV097SeedMatch(store)
            store.shutdown()
            guard let fields = store.project.applicationSettings else { throw AppStoreTestFailure("Shutdown did not capture project configuration") }
            let captured = try ProjectApplicationConfiguration.decode(fields)
            try require(captured.hyperDeck == config, "Shutdown discarded saved deck preferences")
            try require(!store.hyperDeck.connected && !store.hyperDeck.connecting && !store.hyperDeck.isRecording && !store.hyperDeck.state.chaseEnabled,
                        "Shutdown retained live equipment state")
            try require(!store.audioReferenceMatch.busy && store.audioReferenceMatch.result == nil && store.audioReferenceMatch.context == nil && store.audioReferenceMatch.previewPlayer == nil,
                        "Shutdown retained matching work or a preview")
        }
    }
    test("097 progress options survive real project save and reopen with all-camera operator scope") {
        try withPreferencesFixture { preferences, _, folder in
            let store = AppStore(preferences: preferences, initialProject: integrationV097Project())
            var view = store.monitorConfiguration
            view.operatorScope = .allCameras; view.showCueProgress = false; view.cueProgressWindowSeconds = 37
            view.hiddenOperatorSections.insert(.outputs)
            store.updateMonitorConfiguration(view); store.persistProjectConfiguration(markDirty: false)
            let url = folder.appendingPathComponent("Operator-progress.kosaedit"); try ProjectIO.save(store.project, to: url)
            store.updateMonitorConfiguration(.standard); store.testLoadAndWait(url)
            try require(store.monitorConfiguration == view.sanitized(), "Operator progress scope visibility or timing was lost by reopen")
            let monitor = store.monitorConfiguration.remotePayload
            try require(monitor["showCueProgress"] as? Bool == false && monitor["cueProgressWindowSeconds"] as? Double == 37 && monitor["operatorScope"] as? String == "allCameras",
                        "Tablet/native operator progress options disagree")
        }
    }
    test("097 matcher file guard follows symbolic media targets when checking a reviewed proposal") {
        try withPreferencesFixture { _, _, folder in
            let target = folder.appendingPathComponent("Actual-video.mov"), link = folder.appendingPathComponent("Symbolic-reference.mov")
            try Data("original media content".utf8).write(to: target)
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
            guard let before = AudioReferenceMatchFileIdentity.read(link.path) else { throw AppStoreTestFailure("Could not read private media identity") }
            try Data("atomic replacement with different media content and size".utf8).write(to: target, options: .atomic)
            guard let after = AudioReferenceMatchFileIdentity.read(link.path) else { throw AppStoreTestFailure("Could not read replaced private media identity") }
            try require(before != after, "Apply identity checks still inspect the symlink rather than its changed media target")
        }
    }
    test("097 ordinary playback samples do not edit project preferences or enable the HyperDeck") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: integrationV097Project())
            store.hyperDeck.setConfiguration(integrationV097Deck()); store.persistProjectConfiguration(markDirty: false); store.dirty = false
            let epoch = store.documentSessionID, before = store.project.applicationSettings, revision = store.projectRevision
            let now = ProcessInfo.processInfo.systemUptime
            for frame in 100..<200 {
                store.playback.apply(.init(frame: Int64(frame), receivedLTCFrame: nil, sampledAt: now + Double(frame - 100) / 25,
                    receivedLTCSampledAt: nil, running: true, rate: .fps25, playbackSpeed: 1))
            }
            try require(!store.dirty && store.projectRevision == revision && store.project.applicationSettings == before,
                        "Clock subscription dirties or serializes project configuration per frame")
            try require(store.documentSessionID == epoch && !store.hyperDeck.connected && !store.hyperDeck.state.chaseEnabled && !store.hyperDeck.isRecording,
                        "Clock subscription started unrequested equipment control")
            store.shutdown()
        }
    }
}
