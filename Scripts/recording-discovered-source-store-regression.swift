// Real AppStore recording and queued callback paths. The harness supplies inert
// hardware, media, and network adapters; no GUI or physical switcher is used.
@MainActor func runRecordingDiscoveredSourceStoreRegressions(
    test: (String, @MainActor () throws -> Void) -> Void,
    testAsync: (String, @MainActor () async throws -> Void) async -> Void
) async {
    func descriptor(_ id: UInt64 = 6000, _ name: String = "SuperSource 1", type: String = "SuperSource") -> ATEMInput {
        .init(id: id, name: name, shortName: "SS1", type: type)
    }
    func clips(_ store: AppStore) -> [Shot] {
        store.project.scenes.flatMap(\.shots).filter { $0.notes == "Recorded manual switch" }
    }
    func drainRecordingQueue() async {
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
    }

    test("REC creates an SDK-discovered SuperSource mapping and routed tile atomically") {
        let store = recordingStore(), before = store.project
        let clock = store.playback.sample, seeks = store.fake.seekRequests, disarms = store.fake.disarmRequests
        let mediaIdentity = store.referenceMediaLoadIdentity, route = SwitcherRoute(kind: .program, index: 1)
        store.recorded(projectID: before.id, sceneID: store.sceneID, route: route, input: 6000,
                       start: 120, duration: 20, inputDescriptor: descriptor())
        let cameras = store.project.sources.filter { $0.inputID == 6000 }, recorded = clips(store)
        try require(cameras.count == 1 && cameras[0].id == 3 && cameras[0].name == "SuperSource 1", "SuperSource mapping was not created with the next free camera ID")
        try require(recorded.count == 1 && recorded[0].sourceID == cameras[0].id && recorded[0].route == route,
                    "Recorded tile did not reference its new source or route")
        try require(recorded[0].startFrame == 120 && recorded[0].durationFrames == 20 && recorded[0].title == "SuperSource 1",
                    "Discovered source changed recording timing or default title")
        try require(store.editorUndoCount == 1 && store.dirty && store.fake.updates == 1, "Source and tile were not one synchronized project mutation")
        try require(store.playback.sample == clock && store.fake.seekRequests == seeks && store.fake.disarmRequests == disarms && store.referenceMediaLoadIdentity == mediaIdentity,
                    "Source discovery changed playback, output arming or reference media")
        store.undo(); try require(store.project == before && store.project.sources.count == 2, "One Undo left the automatic source or its tile behind")
        store.redo(); try require(store.project.sources.filter { $0.inputID == 6000 }.count == 1 && clips(store).count == 1,
                                  "Redo failed to restore the source and recording together")
        store.flushRecovery()
    }
    test("REC shares one automatic SuperSource camera across Program Preview and AUX") {
        let store = recordingStore(), projectID = store.project.id
        let routes: [SwitcherRoute] = [.init(), .init(kind: .program, index: 1), .init(kind: .preview, index: 1), .init(kind: .aux, index: 5)]
        for (offset, route) in routes.enumerated() {
            store.recorded(projectID: projectID, sceneID: store.sceneID, route: route, input: 6000,
                           start: 110 + Int64(offset * 10), duration: 10, inputDescriptor: descriptor())
        }
        let recorded = clips(store), source = store.project.sources.first { $0.inputID == 6000 }
        try require(store.project.sources.count == 3 && source != nil && recorded.count == 4, "Routes or repeated takes created duplicate cameras")
        try require(recorded.allSatisfy { $0.sourceID == source!.id } && Set(recorded.map(\.route)) == Set(routes),
                    "Shared source mapping lost independent output routes")
        try require(store.editorUndoCount == 4 && store.fake.updates == 4, "Each retained recording was not a single mutation")
        store.flushRecovery()
    }
    test("REC mapped sources retain custom labels and recording defaults despite SDK names") {
        let store = recordingStore()
        store.project.sources[1].inputID = 6000; store.project.sources[1].name = "Director composition"
        store.project.sources[1].defaultShotTitle = "Vocal and audience"
        let sources = store.project.sources
        store.recorded(projectID: store.project.id, sceneID: store.sceneID, input: 6000,
                       start: 120, duration: 20, inputDescriptor: descriptor(6000, "SDK new name"))
        try require(store.project.sources == sources && clips(store).count == 1, "An existing mapping was renamed or duplicated")
        try require(clips(store)[0].sourceID == 2 && clips(store)[0].title == "Vocal and audience", "REC overwrote the per-camera default title")
        store.flushRecovery()
    }
    test("REC later takes use renamed automatic source and its explicit default without duplication") {
        let store = recordingStore(), id = store.project.id
        store.recorded(projectID: id, sceneID: store.sceneID, input: 6000, start: 110, duration: 10, inputDescriptor: descriptor())
        let sourceID = try requireValue(store.project.sources.first { $0.inputID == 6000 }?.id, "No discovered camera")
        try require(store.renameSource(sourceID, to: "Composition camera"), "Rename failed")
        try require(store.updateSourceDefaultShotTitle(sourceID, to: "Singer plus band", projectID: id), "Default title failed")
        store.recorded(projectID: id, sceneID: store.sceneID, route: .init(kind: .preview), input: 6000,
                       start: 130, duration: 10, inputDescriptor: descriptor(6000, "New SDK label"))
        let recorded = clips(store)
        try require(store.project.sources.count == 3 && store.source(sourceID)?.name == "Composition camera", "Later recording replaced the customized source")
        try require(recorded.contains { $0.startFrame == 110 && $0.title == "SuperSource 1" } && recorded.contains { $0.startFrame == 130 && $0.title == "Singer plus band" },
                    "Later recording lost the new default or rewrote an earlier tile")
        store.flushRecovery()
    }
    test("REC discovers Black Media Player M/E and external inputs from descriptors without hardcoded IDs") {
        for (input, name, type) in [(UInt64(0), "Black", "black"), (4321, "Playback alpha", "Media Player Fill"),
                                    (98765, "M/E 2 Program", "M/E Output"), (999, "Remote camera", "external")] {
            let store = recordingStore()
            store.recorded(projectID: store.project.id, sceneID: store.sceneID, route: .init(kind: .aux, index: 1),
                           input: input, start: 120, duration: 10, inputDescriptor: descriptor(input, name, type: type))
            let source = store.project.sources.first { $0.inputID == input }
            try require(source?.name == name && clips(store).count == 1 && clips(store)[0].sourceID == source?.id,
                        "SDK-advertised source \(name) was rejected or assigned to the wrong camera")
            store.flushRecovery()
        }
    }
    test("REC preserves UInt64 input IDs without signed narrowing") {
        let store = recordingStore(), input = UInt64.max
        store.recorded(projectID: store.project.id, sceneID: store.sceneID, input: input, start: 120, duration: 10,
                       inputDescriptor: descriptor(input, "Future SDK source"))
        let source = store.project.sources.first { $0.inputID == input }
        try require(source != nil && clips(store).count == 1 && clips(store)[0].sourceID == source?.id,
                    "Large SDK input ID overflowed or mapped to an unrelated physical source")
        store.flushRecovery()
    }
    test("REC camera IDs fill positive holes without renumbering existing sources") {
        let store = recordingStore()
        store.project.sources = [.init(id: 1, inputID: 1, name: "One"), .init(id: 4, inputID: 2, name: "Four")]
        for scene in store.project.scenes.indices {
            for shot in store.project.scenes[scene].shots.indices { store.project.scenes[scene].shots[shot].sourceID = 1 }
        }
        let before = store.project.sources
        store.recorded(projectID: store.project.id, sceneID: store.sceneID, input: 6000, start: 120, duration: 10, inputDescriptor: descriptor())
        try require(store.project.sources.prefix(2) == before[...], "Discovery renumbered existing camera IDs")
        try require(store.project.sources.last?.id == 2 && clips(store).first?.sourceID == 2, "Discovery did not fill the lowest positive ID hole")
        store.flushRecovery()
    }
    test("REC can add internal sources after forty existing camera mappings") {
        let store = recordingStore()
        store.project.sources = (1...40).map { .init(id: $0, inputID: UInt64($0), name: "CAM \($0)") }
        store.recorded(projectID: store.project.id, sceneID: store.sceneID, input: 6000, start: 120, duration: 10, inputDescriptor: descriptor())
        try require(store.project.sources.count == 41 && store.project.sources.last?.id == 41 && clips(store).first?.sourceID == 41,
                    "Forty-camera UI assumptions prevented an SDK source from being retained")
        store.flushRecovery()
    }
    test("REC snapshot discovery adds only the source actually used by the recording") {
        let store = recordingStore()
        store.snapshot = .init(model: "Inert switcher", inputs: [descriptor(), descriptor(6001, "SuperSource 2"), descriptor(7000, "Unused player")], program: [6000], preview: [6001], aux: [7000])
        store.recorded(projectID: store.project.id, sceneID: store.sceneID, input: 6000, start: 120, duration: 10)
        try require(store.project.sources.count == 3 && store.project.sources.last?.inputID == 6000 && clips(store).count == 1,
                    "Recording did not use SDK metadata or imported unused inputs")
        store.flushRecovery()
    }
    test("REC captured descriptor survives a lagging or replaced display snapshot") {
        let store = recordingStore()
        store.snapshot = .init(model: "Inert switcher", inputs: [descriptor(7000, "Different input")], program: [7000], preview: [], aux: [])
        store.recorded(projectID: store.project.id, sceneID: store.sceneID, input: 6000, start: 120, duration: 10,
                       inputDescriptor: descriptor(6000, "Captured SuperSource"))
        try require(store.project.sources.last?.inputID == 6000 && store.project.sources.last?.name == "Captured SuperSource" && clips(store).count == 1,
                    "A later UI snapshot discarded the source metadata attached to the retained recording event")
        store.flushRecovery()
    }
    test("REC captured matching descriptor takes precedence over stale display name") {
        let store = recordingStore()
        store.snapshot = .init(model: "Inert switcher", inputs: [descriptor(6000, "Old display label")], program: [6000], preview: [], aux: [])
        store.recorded(projectID: store.project.id, sceneID: store.sceneID, input: 6000, start: 120, duration: 10,
                       inputDescriptor: descriptor(6000, "Current captured label"))
        try require(store.project.sources.last?.name == "Current captured label" && clips(store).first?.title == "Current captured label",
                    "Delayed display metadata replaced the source label captured at the switch")
        store.flushRecovery()
    }
    test("REC rejects an unadvertised input and a descriptor for a different input atomically") {
        let store = recordingStore(), before = store.project
        store.recorded(projectID: before.id, sceneID: store.sceneID, input: 6000, start: 120, duration: 10)
        store.recorded(projectID: before.id, sceneID: store.sceneID, input: 6000, start: 120, duration: 10,
                       inputDescriptor: descriptor(6001, "Wrong source"))
        try require(store.project == before && !store.dirty && store.editorUndoCount == 0 && store.fake.updates == 0,
                    "An unmapped number or mismatched descriptor created a guessed camera or cue")
        try require(store.logs.contains { $0.text.contains("unmapped") }, "Unknown-source recording lost its diagnostic")
    }
    test("REC can use matching snapshot metadata when captured descriptor mismatches") {
        let store = recordingStore()
        store.snapshot = .init(model: "Inert switcher", inputs: [descriptor(6000, "Actual source")], program: [6000], preview: [], aux: [])
        store.recorded(projectID: store.project.id, sceneID: store.sceneID, input: 6000, start: 120, duration: 10,
                       inputDescriptor: descriptor(6001, "Wrong source"))
        try require(store.project.sources.last?.inputID == 6000 && store.project.sources.last?.name == "Actual source" && clips(store).count == 1,
                    "Mismatched event descriptor overrode the actual SDK source mapping")
        store.flushRecovery()
    }
    test("REC disconnected display metadata cannot invent an automatic mapping") {
        let store = recordingStore(), before = store.project
        store.snapshot = .init(model: "Disconnected stale snapshot", inputs: [descriptor()], program: [6000], preview: [], aux: [], connected: false)
        store.recorded(projectID: before.id, sceneID: store.sceneID, input: 6000, start: 120, duration: 10)
        try require(store.project == before && !store.dirty && store.editorUndoCount == 0 && store.fake.updates == 0,
                    "A disconnected stale snapshot created a new source")
    }
    test("REC SDK names are normalized with a safe short-name or input fallback") {
        let names = ["  SuperSource 1  ", "Bad\nlabel", String(repeating: "a", count: 257), ""]
        for proposed in names {
            let store = recordingStore()
            store.recorded(projectID: store.project.id, sceneID: store.sceneID, input: 6000, start: 120, duration: 10,
                           inputDescriptor: descriptor(6000, proposed))
            let expected = proposed == names[0] ? "SuperSource 1" : proposed.count > 256 ? String(proposed.prefix(256)) : "SS1"
            try require(store.project.sources.last?.name == expected && clips(store).first?.title == expected,
                        "Invalid or whitespace-padded SDK long name did not use a valid label")
            try require(!ProjectIO.validate(store.project).contains { $0.severity == .error }, "Discovered label made the project invalid")
            store.flushRecovery()
        }
        let store = recordingStore()
        let unnamed = ATEMInput(id: 6000, name: "Bad\nlabel", shortName: "Bad\tshort", type: "SuperSource")
        store.recorded(projectID: store.project.id, sceneID: store.sceneID, input: 6000, start: 120, duration: 10, inputDescriptor: unnamed)
        try require(store.project.sources.last?.name == "Input 6000" && clips(store).first?.title == "Input 6000",
                    "An SDK input without a safe label was dropped or created invalid text")
        store.flushRecovery()
    }
    test("REC does not create an orphan source for an interval outside the song") {
        let store = recordingStore(), before = store.project
        for (start, duration) in [(Int64(0), Int64(50)), (200, 20), (500, 10), (100, 0), (120, -10), (-1, 151)] {
            store.recorded(projectID: before.id, sceneID: store.sceneID, input: 6000, start: start, duration: duration, inputDescriptor: descriptor())
            try require(store.project == before && store.editorUndoCount == 0 && !store.dirty && store.fake.updates == 0,
                        "A rejected or nonintersecting interval retained a source without a tile")
        }
    }
    test("REC rejects stale project and missing selected song without source history") {
        let store = recordingStore(); store.project.settings.autoScene = false
        let before = store.project
        store.recorded(projectID: UUID(), sceneID: store.sceneID, input: 6000, start: 120, duration: 10, inputDescriptor: descriptor())
        store.recorded(projectID: before.id, sceneID: UUID(), input: 6000, start: 120, duration: 10, inputDescriptor: descriptor())
        store.recorded(projectID: before.id, sceneID: nil, input: 6000, start: 120, duration: 10, inputDescriptor: descriptor())
        try require(store.project == before && !store.dirty && store.editorUndoCount == 0 && store.fake.updates == 0,
                    "Stale project or unavailable target song created an orphan mapping")
    }
    test("REC with no songs cannot populate the camera list") {
        let store = recordingStore(); store.project.scenes = []; store.sceneID = nil
        let before = store.project
        store.recorded(projectID: before.id, sceneID: nil, input: 6000, start: 120, duration: 10, inputDescriptor: descriptor())
        try require(store.project == before && !store.dirty && store.editorUndoCount == 0, "Empty setlist created a source without a recorded cue")
    }
    test("REC interval overflow cannot trap or retain a camera without a usable clip") {
        let store = recordingStore(), before = store.project
        store.recorded(projectID: before.id, sceneID: store.sceneID, input: 6000, start: Int64.max - 2, duration: 10, inputDescriptor: descriptor())
        try require(store.project == before && !store.dirty && store.editorUndoCount == 0 && store.fake.updates == 0,
                    "Overflowing interval changed source or project history")
    }
    test("REC invalid route indexes cannot create a source or an unreachable cue") {
        let store = recordingStore(), before = store.project
        for index in [-1, 64, Int.max] {
            store.recorded(projectID: before.id, sceneID: store.sceneID, route: .init(kind: .aux, index: index),
                           input: 6000, start: 120, duration: 10, inputDescriptor: descriptor())
            try require(store.project == before && !store.dirty && store.editorUndoCount == 0 && store.fake.updates == 0,
                        "Invalid output index created a source or malformed recorded route")
        }
    }
    test("REC invalid song interval cannot overflow or leave an automatic source") {
        let store = recordingStore()
        store.project.scenes[0].startFrame = Int64.max - 2; store.project.scenes[0].durationFrames = 10
        let before = store.project
        store.recorded(projectID: before.id, sceneID: store.sceneID, input: 6000, start: 120, duration: 10, inputDescriptor: descriptor())
        try require(store.project == before && !store.dirty && store.editorUndoCount == 0 && store.fake.updates == 0,
                    "Invalid song interval created a mapping or history")
    }
    test("REC locked armed and opening states reject new sources with their tiles") {
        for mode in 0..<3 {
            let store = recordingStore()
            if mode == 0 { store.isProjectLocked = true }
            if mode == 1 { store.automationState = "Armed"; store.project.settings.editWhileArmed = false }
            if mode == 2 { store.projectDocumentActivity = .opening }
            let before = store.project
            store.recorded(projectID: before.id, sceneID: store.sceneID, input: 6000, start: 120, duration: 10, inputDescriptor: descriptor())
            try require(store.project == before && !store.dirty && store.editorUndoCount == 0 && store.fake.updates == 0,
                        "Editing guard \(mode) admitted an automatic source or tile")
        }
    }
    test("REC authorized armed live editing adds source without seeking or disarming") {
        let store = recordingStore()
        store.project.settings.editWhileArmed = true; store.automationState = "Armed"; store.recording = true; store.playing = true; store.ltcActive = true
        var clock = store.playback.sample; clock.visualPosition = 120.75; store.playback.apply(clock)
        let seeks = store.fake.seekRequests, disarms = store.fake.disarmRequests, routes = store.fake.manualRoutes, media = store.referenceMediaLoadIdentity
        store.recorded(projectID: store.project.id, sceneID: store.sceneID, input: 6000, start: 120, duration: 10, inputDescriptor: descriptor())
        try require(store.project.sources.count == 3 && clips(store).count == 1 && store.fake.updates == 1, "Permitted live recording failed")
        try require(store.isArmed && store.recording && store.playing && store.ltcActive && store.playback.sample == clock,
                    "Discovery changed live transport, LTC, or fractional playhead")
        try require(store.fake.seekRequests == seeks && store.fake.disarmRequests == disarms && store.fake.manualRoutes == routes && store.referenceMediaLoadIdentity == media,
                    "Source discovery issued a transport/output command or rebuilt reference media")
        store.flushRecovery()
    }
    test("REC auto-setlist interval clips into songs while creating just one source and one Undo") {
        let store = recordingStore()
        store.project.settings.autoScene = true
        store.project.scenes.append(.init(name: "Next", startFrame: 200, durationFrames: 100))
        let before = store.project, route = SwitcherRoute(kind: .aux, index: 2)
        store.recorded(projectID: before.id, sceneID: nil, route: route, input: 6000, start: 190, duration: 30, inputDescriptor: descriptor())
        let recorded = clips(store)
        try require(store.project.sources.count == 3 && recorded.count == 2 && Set(recorded.map(\.sourceID)).count == 1,
                    "Song split duplicated or lost the discovered source")
        try require(recorded.map(\.startFrame) == [190, 200] && recorded.map(\.durationFrames) == [10, 20] && recorded.allSatisfy { $0.route == route && $0.title == "SuperSource 1" },
                    "Discovered source changed split timing, route, or title")
        try require(store.editorUndoCount == 1 && store.fake.updates == 1, "Song split created multiple mutations")
        store.undo(); try require(store.project == before, "Single Undo failed to remove both split clips and their camera")
        store.flushRecovery()
    }
    test("REC unknown input remains unknown without metadata on later takes") {
        let store = recordingStore()
        store.recorded(projectID: store.project.id, sceneID: store.sceneID, input: 6000, start: 110, duration: 10, inputDescriptor: descriptor())
        let afterKnown = store.project, history = store.editorUndoCount, updates = store.fake.updates
        store.recorded(projectID: store.project.id, sceneID: store.sceneID, input: 7000, start: 130, duration: 10)
        try require(store.project == afterKnown && store.editorUndoCount == history && store.fake.updates == updates,
                    "An earlier automatic camera caused a different unknown input to be guessed")
        store.flushRecovery()
    }
    test("REC automatically created source and referenced tiles survive project save and reopen") {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-discovered-recording-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = recordingStore()
        store.recorded(projectID: store.project.id, sceneID: store.sceneID, route: .init(kind: .preview, index: 1), input: 6000,
                       start: 120, duration: 10, inputDescriptor: descriptor())
        let saved = store.project, url = directory.appendingPathComponent("Discovered.kosaedit")
        try ProjectIO.save(saved, to: url)
        let decoded = try ProjectIO.load(from: url)
        try require(decoded == saved && !ProjectIO.validate(decoded).contains { $0.severity == .error }, "Saved source/tile failed project round trip or validation")
        store.project = ShowProject.blank(name: "Other show"); store.dirty = false; store.testLoadAndWait(url)
        try require(store.project.sources == saved.sources && store.project.scenes == saved.scenes && store.project.id == saved.id,
                    "Reopening lost automatic sources or their timeline references")
        try require(!store.recording && !store.playing && !store.ltcActive && store.simulation,
                    "Reopening automatically started live recording or transport")
        store.flushRecovery()
    }
    await testAsync("REC queued source callback retains its descriptor after REC stops") {
        let store = recordingStore(), id = store.project.id
        store.recording = true
        store.fake.onSessionSourceRecord?(store.documentSessionID, id, store.sceneID, .init(kind: .preview), 6000, descriptor(), 150, 20)
        store.recording = false
        await drainRecordingQueue()
        try require(store.project.sources.count == 3 && clips(store).count == 1 && clips(store)[0].title == "SuperSource 1" && clips(store)[0].route.kind == .preview,
                    "Final event lost its source descriptor or recording clip")
        try require(!store.recording && store.editorUndoCount == 1, "Final event restarted REC or split the mutation")
        store.flushRecovery()
    }
    await testAsync("REC queued source callback cannot affect a reopened document session") {
        let store = recordingStore(), id = store.project.id, oldSession = store.documentSessionID
        store.fake.onSessionSourceRecord?(oldSession, id, store.sceneID, .init(), 6000, descriptor(), 120, 20)
        store.documentSessionID = UUID()
        let before = store.project
        await drainRecordingQueue()
        try require(store.project == before && !store.dirty && store.editorUndoCount == 0 && store.fake.updates == 0,
                    "Old document session added a camera and tile to the reopened project")
    }
    await testAsync("REC queued source callbacks remain lossless while display updates coalesce") {
        let store = recordingStore(), id = store.project.id, scene = store.sceneID
        for offset in 0..<12 {
            var reading = store.reading; reading.frame = 120 + Int64(offset)
            store.fake.onUpdate?(reading)
            store.fake.onSessionSourceRecord?(store.documentSessionID, id, scene, .init(kind: .aux, index: offset), 6000,
                                             descriptor(), 120, 10)
        }
        await drainRecordingQueue()
        try require(store.project.sources.count == 3 && clips(store).count == 12 && Set(clips(store).map(\.route)).count == 12,
                    "Display coalescing discarded recording events or duplicated their source")
        try require(store.editorUndoCount == 12 && store.fake.updates == 12, "Lossless callbacks did not retain one mutation per interval")
        store.flushRecovery()
    }
}
