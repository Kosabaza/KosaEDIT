// Appended to the real AppStore regression harness. Preferences, files and
// adapters are private/inert. These edits never inspect MXF files, open devices,
// connect to a switcher or create an audible AVPlayer item.
@MainActor func runReferenceRippleStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    for direction in [TimelineRippleDirection.previous, .next] {
        test("reference-video \(direction == .previous ? "Q" : "W") ripples camera cues and markers while preserving the whole media mapping") {
            try withPreferencesFixture { preferences, _, directory in
                let store = referenceRippleStore(preferences: preferences, directory: directory)
                let original = store.project, scene = original.scenes[0]
                let removed: Int64 = direction == .previous ? 40 : 10
                let loadIdentity = store.referenceMediaLoadIdentity
                let fixedFrames: [Int64] = [125, 240, 350, 599]
                let sourcePositions = fixedFrames.map { scene.effectiveVideoClip?.sourceSeconds(at: $0, in: scene, rate: original.frameRate, assetDurationSeconds: 30) }

                try require(store.rippleTrimTimeline(direction, scope: .song), "An interior reference-video edit was refused: \(store.errorMessage ?? "no explanation")")
                let edited = try requireValue(store.scene, "Ripple removed its song")
                try require(edited.startFrame == scene.startFrame && edited.durationFrames == scene.durationFrames, "Reference playback lost the original song boundary")
                try require(edited.videoClip == scene.videoClip && edited.videoPath == scene.videoPath && edited.audioPath == scene.audioPath, "Reference paths, metadata, source In/Out, proxy or timeline placement changed")
                try require(edited.shots.map(\.id) == scene.shots.map(\.id), "Partial cue trimming replaced cue identities")
                try require(edited.shots[0] == scene.shots[0] && edited.shots[1].startFrame == 200 && edited.shots[1].durationFrames == 100 - removed, "The cue spanning the removed range was not shortened precisely")
                try require(edited.shots[2].startFrame == 300 - removed && edited.shots[3].startFrame == 400 - removed, "Later Program cues did not close the removed gap")
                try require(edited.shots[4].durationFrames == 150 - removed && edited.shots[5].startFrame == 250 - removed && edited.shots[7].durationFrames == 250 - removed && edited.shots[8].startFrame == 350 - removed, "Preview/AUX cues did not receive the same edit")
                let markerFrames: [Int64] = direction == .previous ? [110, 200, 310, 559] : [110, 230, 340, 589]
                try require(edited.markers.map(\.frame) == markerFrames, "Marker placement did not follow the camera cue ripple")
                try require(store.project.scenes[1] == original.scenes[1], "A later song changed its absolute timecode or contents")
                try require(fixedFrames.map { edited.effectiveVideoClip?.sourceSeconds(at: $0, in: edited, rate: original.frameRate, assetDurationSeconds: 30) } == sourcePositions && sourcePositions.last! != nil, "Fixed timecode now selects different media, or the final frame was lost")
                try require(store.referenceMediaLoadIdentity == loadIdentity && !store.mediaInspecting && store.mediaPlayer == nil, "Cue editing started media inspection or installed a player")
                try require(ProjectIO.validate(store.project).allSatisfy { $0.severity != .error }, "The resulting cue project is invalid")
                try require(!store.playing && !store.isArmed && !store.recording && !store.ltcActive && store.fake.shuttleRequests.isEmpty && store.fake.disarmRequests == 0, "Ripple automatically started transport or changed ARM/LTC/REC")
                try require(store.fake.pauseRequests.count == 1 && store.fake.seekRequests == [direction == .previous ? 200 : 240], "The edit did not pause and seek exactly once to its beginning")
            }
        }
    }
    test("reference-video Q/W do not require existing original or proxy files") {
        try withPreferencesFixture { preferences, _, directory in
            let store = referenceRippleStore(preferences: preferences, directory: directory)
            let original = try requireValue(store.scene?.videoClip, "Fixture lacks a reference clip")
            try require(!FileManager.default.fileExists(atPath: original.path) && !FileManager.default.fileExists(atPath: original.playbackPath), "Missing-media fixture unexpectedly exists")
            try require(store.rippleTrimTimeline(.previous, scope: .song), "Missing video/proxy blocked Q")
            store.frame = 240
            try require(store.rippleTrimTimeline(.next, scope: .song), "Missing video/proxy blocked W")
            try require(store.scene?.videoClip == original && store.scene?.durationFrames == 500 && !store.mediaInspecting && store.mediaMessage.isEmpty, "Missing media was inspected, mutated, or reported as an editing failure")
        }
    }
    test("legacy videoPath permits Q without upgrading or unlinking the reference") {
        try withPreferencesFixture { preferences, _, directory in
            let store = referenceRippleStore(preferences: preferences, directory: directory)
            store.project.scenes[0].videoClip = nil
            let original = store.project, scene = original.scenes[0]
            let before = scene.effectiveVideoClip?.sourceSeconds(at: 599, in: scene, rate: original.frameRate)
            try require(store.rippleTrimTimeline(.previous, scope: .song), "Legacy videoPath blocked Q")
            let edited = try requireValue(store.scene, "Missing legacy song")
            try require(edited.videoClip == nil && edited.videoPath == scene.videoPath && edited.durationFrames == 500, "Legacy reference fields or song duration changed")
            try require(edited.effectiveVideoClip?.sourceSeconds(at: 599, in: edited, rate: original.frameRate) == before && before != nil, "Legacy reference no longer plays its final frame")
        }
    }
    test("MXF reference without inspection metadata permits cue ripple and retains an open source Out") {
        try withPreferencesFixture { preferences, _, directory in
            let store = referenceRippleStore(preferences: preferences, directory: directory)
            store.project.scenes[0].videoClip?.metadata = nil
            store.project.scenes[0].videoClip?.sourceOutSeconds = nil
            let original = store.project.scenes[0]
            try require(store.rippleTrimTimeline(.next, scope: .song), "Uninspected MXF blocked W")
            try require(store.scene?.videoClip == original.videoClip && store.scene?.durationFrames == original.durationFrames && !store.mediaInspecting, "Q/W inferred or changed media metadata")
        }
    }
    test("video plus a separate reference audio path leaves both files and playback boundary intact") {
        try withPreferencesFixture { preferences, _, directory in
            let store = referenceRippleStore(preferences: preferences, directory: directory)
            store.project.scenes[0].audioPath = directory.appendingPathComponent("unchanged-reference.wav").path
            let original = store.project.scenes[0]
            try require(store.rippleTrimTimeline(.previous, scope: .song), "Separate audio incorrectly blocked camera editing when video is linked")
            try require(store.scene?.videoClip == original.videoClip && store.scene?.videoPath == original.videoPath && store.scene?.audioPath == original.audioPath && store.scene?.durationFrames == original.durationFrames, "Cue ripple moved, edited or removed reference media")
        }
    }
    test("reference cue ripple is one exact Undo/Redo transaction independent of earlier edits") {
        try withPreferencesFixture { preferences, _, directory in
            let store = referenceRippleStore(preferences: preferences, directory: directory), original = store.project
            store.mutate { $0.name = "Earlier unrelated change" }
            let beforeRipple = store.project
            try require(store.rippleTrimTimeline(.previous, scope: .song), "Fixture Q failed")
            let afterRipple = store.project
            store.undo(); try require(store.project == beforeRipple, "A single Undo did not restore every cue, marker and media field")
            store.undo(); try require(store.project == original, "Ripple created multiple Undo entries")
            store.redo(); try require(store.project == beforeRipple, "Redo failed to restore the earlier unrelated edit")
            store.redo(); try require(store.project == afterRipple, "Redo failed to restore the complete ripple transaction")
            try require(store.project.scenes[1] == original.scenes[1], "Undo/Redo changed another song")
        }
    }
    test("selected-output Q trims only that output and keeps all reference and song data") {
        try withPreferencesFixture { preferences, _, directory in
            let store = referenceRippleStore(preferences: preferences, directory: directory), original = store.project
            store.selectCue(original.scenes[0].shots[1].id)
            try require(store.rippleTrimTimeline(.previous, scope: .route), "Selected Program output blocked Q with video")
            let edited = try requireValue(store.scene, "Missing edited song")
            try require(edited.shots[1].durationFrames == 60 && edited.shots[2].startFrame == 260, "Program ripple used another output's boundaries")
            try require(Array(edited.shots.dropFirst(4)) == Array(original.scenes[0].shots.dropFirst(4)) && edited.markers == original.scenes[0].markers, "Selected-output ripple moved Preview, AUX or song markers")
            try require(edited.durationFrames == 500 && edited.videoClip == original.scenes[0].videoClip && edited.videoPath == original.scenes[0].videoPath, "Selected-output ripple altered media or song boundaries")
        }
    }
    test("Q without reference video retains the established song-shortening behavior") {
        try withPreferencesFixture { preferences, _, directory in
            let store = referenceRippleStore(preferences: preferences, directory: directory)
            store.project.scenes[0].videoClip = nil; store.project.scenes[0].videoPath = nil
            let later = store.project.scenes[1]
            try require(store.rippleTrimTimeline(.previous, scope: .song), "A song without media stopped supporting Q")
            try require(store.scene?.durationFrames == 460 && store.scene?.markers.last?.frame == 559 && store.project.scenes[1] == later, "No-video ripple no longer shortens just its own song")
        }
    }
    test("standalone audio-only ripple remains guarded and consumes no edit or transport command") {
        try withPreferencesFixture { preferences, _, directory in
            let store = referenceRippleStore(preferences: preferences, directory: directory)
            store.project.scenes[0].videoClip = nil; store.project.scenes[0].videoPath = nil
            store.project.scenes[0].audioPath = directory.appendingPathComponent("audio-only.wav").path
            let before = store.project
            try require(!store.rippleTrimTimeline(.previous, scope: .song) && store.project == before && store.errorMessage != nil, "Audio-only ripple silently changed a source that cannot represent ripple edits")
            try require(store.fake.pauseRequests.isEmpty && store.fake.seekRequests.isEmpty && !store.dirty, "Rejected audio-only edit changed transport or dirty state")
        }
    }
    for guardKind in ["project lock", "ARM", "LTC", "cue REC", "opening project"] {
        test("reference-video Q/W respect the \(guardKind) guard without changing project, transport or history") {
            try withPreferencesFixture { preferences, _, directory in
                let store = referenceRippleStore(preferences: preferences, directory: directory)
                switch guardKind {
                case "project lock": store.isProjectLocked = true
                case "ARM": store.automationState = "Armed"
                case "LTC": store.ltcActive = true
                case "cue REC": store.recording = true
                default: store.projectDocumentActivity = .opening
                }
                let before = store.project, sample = store.playback.sample, state = store.automationState
                for direction in [TimelineRippleDirection.previous, .next] {
                    try require(!store.rippleTrimTimeline(direction, scope: .song), "Guarded ripple was accepted")
                }
                try require(store.project == before && store.playback.sample == sample && store.automationState == state && !store.dirty, "Rejected ripple changed project, display clock or ARM state")
                try require(store.fake.pauseRequests.isEmpty && store.fake.seekRequests.isEmpty && store.fake.shuttleRequests.isEmpty && store.fake.disarmRequests == 0, "Rejected ripple sent a transport/control command")
                store.isProjectLocked = false; store.automationState = "Disarmed"; store.ltcActive = false; store.recording = false; store.projectDocumentActivity = .idle
                store.undo(); try require(store.project == before, "A rejected edit consumed history")
            }
        }
    }
    test("monitor-only LTC and permitted live editing allow Q without disarming or starting playback") {
        try withPreferencesFixture { preferences, _, directory in
            let store = referenceRippleStore(preferences: preferences, directory: directory)
            store.project.settings.editWhileArmed = true; store.automationState = "Armed"
            store.ltcMonitoring = true; store.ltcSignalPresent = true
            try require(store.rippleTrimTimeline(.previous, scope: .song), "Live editing or passive LTC monitoring blocked Q")
            try require(store.isArmed && !store.playing && store.ltcMonitoring && store.ltcSignalPresent && !store.ltcActive && !store.recording && store.fake.disarmRequests == 0, "Q changed the independent ARM/LTC-monitor/recording state")
        }
    }
    test("a stale selected cue cannot pick a fallback output for route-only Q/W") {
        try withPreferencesFixture { preferences, _, directory in
            let store = referenceRippleStore(preferences: preferences, directory: directory)
            store.selectedShotID = UUID()
            let original = store.project
            for direction in [TimelineRippleDirection.previous, .next] {
                try require(!store.rippleTrimTimeline(direction, scope: .route), "A stale cue silently selected Program for a route-only edit")
            }
            try require(store.project == original && store.fake.pauseRequests.isEmpty && store.fake.seekRequests.isEmpty && !store.dirty, "Stale route selection edited a different output")
        }
    }
    test("existing invalid reference segment fields still fail project validation atomically") {
        try withPreferencesFixture { preferences, _, directory in
            let store = referenceRippleStore(preferences: preferences, directory: directory)
            store.project.scenes[0].videoClip?.sourceOutSeconds = 1
            let before = store.project
            try require(!store.rippleTrimTimeline(.previous, scope: .song), "A pre-existing corrupt reference segment was accepted as a valid saved project")
            try require(store.project == before && store.fake.pauseRequests.isEmpty && store.fake.seekRequests.isEmpty && !store.dirty && store.errorMessage != nil, "Validation failure partially committed a cue edit")
        }
    }
}

@MainActor private func referenceRippleStore(preferences: UserPreferencesStore, directory: URL) -> AppStore {
    let program = SwitcherRoute(), preview = SwitcherRoute(kind: .preview), aux = SwitcherRoute(kind: .aux, index: 1)
    let metadata = ReferenceMediaMetadata(durationSeconds: 30, videoFrameRate: 25, codec: "XAVC-I", container: "mxf",
        embeddedTimecode: .init(startFrame: 90_000, nominalFrameRate: 25, dropFrame: false, source: "Sony FX6 LTC"), inspectionSource: "Previously inspected reference")
    let clip = ReferenceVideoClip(path: directory.appendingPathComponent("missing-camera-original.MXF").path,
        sourceInSeconds: 3.2, sourceOutSeconds: 27.2, timelineStartFrame: 125, metadata: metadata,
        proxyPath: directory.appendingPathComponent("missing-reference-proxy.mov").path)
    let first = ShowScene(name: "Video-backed rehearsal", startFrame: 100, durationFrames: 500, shots: [
        .init(sourceID: 1, startFrame: 100, durationFrames: 100, route: program, title: "Establish", notes: "Opening"),
        .init(sourceID: 2, startFrame: 200, durationFrames: 100, transition: .mix, transitionFrames: 12, route: program, title: "Vocal", notes: "Detailed cue", macroIndex: 8, alternativeSourceID: 1, cameraChoiceLeadSeconds: 4),
        .init(sourceID: 1, startFrame: 300, durationFrames: 100, route: program, title: "Guitar"),
        .init(sourceID: 2, startFrame: 400, durationFrames: 200, route: program, title: "Finale"),
        .init(sourceID: 2, startFrame: 100, durationFrames: 150, route: preview, title: "Preview first"),
        .init(sourceID: 1, startFrame: 250, durationFrames: 150, route: preview, title: "Preview next"),
        .init(sourceID: 2, startFrame: 400, durationFrames: 200, route: preview, title: "Preview finale"),
        .init(sourceID: 1, startFrame: 100, durationFrames: 250, route: aux, title: "Aux first"),
        .init(sourceID: 2, startFrame: 350, durationFrames: 250, route: aux, title: "Aux next")
    ], markers: [.init(frame: 110, title: "Intro"), .init(frame: 230, title: "Verse"), .init(frame: 350, title: "Chorus"), .init(frame: 599, title: "Final reference frame")], videoPath: clip.path, videoClip: clip)
    let later = ShowScene(name: "Absolute next-song TC", startFrame: 700, durationFrames: 100,
        shots: [.init(sourceID: 1, startFrame: 700, durationFrames: 100, title: "Later show")], markers: [.init(frame: 720, title: "Next-song marker")])
    let store = AppStore(preferences: preferences, initialProject: .demo())
    store.project = .init(name: "Reference ripple regression", sources: [.init(id: 1, inputID: 1, name: "Camera 1"), .init(id: 2, inputID: 2, name: "Camera 2")], scenes: [first, later])
    store.sceneID = first.id; store.frame = 240
    return store
}
