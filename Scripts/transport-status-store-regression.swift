// Confirmed transport indicators and queued cue REC commands. The production
// AppStore runs with inert adapters and without an application/window/device.
@MainActor func runTransportStatusStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    test("empty project refuses local and network cue REC before switch spans can be lost") {
        let store = AppStore()
        store.toggleRecording()
        try require(!store.recording && !store.playing && store.fake.recordingRequests.isEmpty && store.errorMessage == store.tr("Add a song before recording switcher changes."), "Empty project started REC without a song to retain its shots")
        guard case .conflict = store.performRemoteCommand(.recordStart) else { throw AppStoreTestFailure("Network REC silently accepted an empty setlist") }
        try require(store.fake.recordingRequests.isEmpty, "Rejected empty-project network REC still reached the switcher")
    }
    test("REC start is pending until the show engine confirms its command") {
        let store = recordingStore(), before = store.project
        store.ltcMonitoring = true; store.ltcSignalPresent = true
        store.toggleRecording()
        guard let request = store.fake.recordingRequests.last, let id = request.2 else { throw AppStoreTestFailure("REC request has no identity") }
        try require(request.0 && request.1 == before.id && store.recording && store.switcherRecordingPending && !store.switcherRecordingActive, "REC showed active before confirmation or omitted its project gate")
        var ack = store.reading; ack.recording = true; ack.recordingCommandID = id; ack.ltcMonitoring = true; ack.ltcSignalPresent = true
        store.apply(ack)
        try require(store.switcherRecordingActive && !store.switcherRecordingPending && store.ltcMonitoring && store.ltcSignalPresent && !store.ltcActive, "Confirmed REC changed independent monitor/follow state")
        try require(store.project == before && store.captureRecordingStatus.phase == .idle, "Cue REC changed the project or started capture recording")
    }
    test("a queued pre-REC sample cannot reverse a start or duplicate the next click") {
        let store = recordingStore(), old = store.reading
        store.toggleRecording(); store.apply(old)
        try require(store.recording && store.switcherRecordingPending && !store.switcherRecordingActive, "Old display sample cancelled a pending start")
        store.toggleRecording()
        try require(store.fake.recordingRequests.map { $0.0 } == [true, false] && !store.recording, "Second click repeated START instead of requesting STOP")
    }
    test("a delayed REC start acknowledgement cannot overwrite a newer stop") {
        let store = recordingStore()
        store.toggleRecording(); let start = store.fake.recordingRequests.last!.2
        store.toggleRecording(); let stop = store.fake.recordingRequests.last!.2
        var sample = store.reading; sample.recording = true; sample.recordingCommandID = start
        store.apply(sample)
        try require(!store.recording && !store.switcherRecordingActive && store.switcherRecordingPending, "Old START acknowledgement revived a cancelled recording")
        sample.recording = false; sample.recordingCommandID = stop; store.apply(sample)
        try require(!store.recording && !store.switcherRecordingActive && !store.switcherRecordingPending, "Latest STOP failed to clear pending state")
        sample.recording = true; sample.recordingCommandID = start; store.apply(sample)
        try require(!store.recording && !store.switcherRecordingActive && !store.switcherRecordingPending, "Retired START revived REC after STOP was already confirmed")
    }
    test("rapid REC start stop start accepts only the newest command") {
        let store = recordingStore()
        store.toggleRecording(); let first = store.fake.recordingRequests.last!.2
        store.toggleRecording(); let second = store.fake.recordingRequests.last!.2
        store.toggleRecording(); let third = store.fake.recordingRequests.last!.2
        for (id, enabled) in [(first, true), (second, false)] {
            var sample = store.reading; sample.recordingCommandID = id; sample.recording = enabled; store.apply(sample)
            try require(store.recording && store.switcherRecordingPending && !store.switcherRecordingActive, "Intermediate acknowledgement changed the latest intent")
        }
        var sample = store.reading; sample.recordingCommandID = third; sample.recording = true; store.apply(sample)
        try require(store.switcherRecordingActive && !store.switcherRecordingPending, "Newest START was not confirmed")
    }
    test("transport STOP supersedes a pending REC start") {
        let store = recordingStore()
        store.toggleRecording(); let start = store.fake.recordingRequests.last!.2
        store.stop(); let stop = store.fake.stopRecordingCommands.last!
        try require(stop != nil && stop != start && !store.playing && !store.recording, "STOP did not establish a new recording command")
        var sample = store.reading; sample.recordingCommandID = start; sample.recording = true; store.apply(sample)
        try require(!store.recording && store.switcherRecordingPending, "Delayed START revived REC after transport STOP")
        sample.recordingCommandID = stop; sample.recording = false; sample.running = false; store.apply(sample)
        try require(!store.switcherRecordingPending && !store.switcherRecordingActive && !store.playing, "STOP confirmation left a live indicator")
        sample.recordingCommandID = start; sample.recording = true; store.apply(sample)
        try require(!store.recording && !store.switcherRecordingActive, "Old START revived REC after a settled transport STOP")
    }
    test("play pause terminates confirmed cue REC with a matching stop acknowledgement") {
        let store = recordingStore()
        store.toggleRecording()
        var sample = store.reading; sample.recordingCommandID = store.fake.recordingRequests.last!.2; sample.recording = true; store.apply(sample)
        store.togglePlay(); let stop = store.fake.stopRecordingCommands.last!
        try require(!store.playing && !store.recording && store.switcherRecordingActive && store.switcherRecordingPending, "Pause failed to request termination or falsely indicated confirmed stop")
        sample.recordingCommandID = stop; sample.recording = false; sample.running = false; store.apply(sample)
        try require(!store.switcherRecordingActive && !store.switcherRecordingPending, "Pause recording indicator did not settle")
    }
    test("arming stops confirmed REC without accepting its older active sample") {
        let store = recordingStore()
        store.toggleRecording()
        var sample = store.reading; sample.recordingCommandID = store.fake.recordingRequests.last!.2; sample.recording = true; store.apply(sample)
        store.toggleArm(); let stop = store.fake.recordingRequests.last!
        try require(!stop.0 && stop.1 == store.project.id && store.switcherRecordingPending && !store.recording, "ARM omitted the recording stop request")
        store.apply(sample)
        try require(!store.recording && store.switcherRecordingPending, "Older REC sample undid the ARM stop")
        sample.recordingCommandID = stop.2; sample.recording = false; sample.state = "Armed"; store.apply(sample)
        try require(store.isArmed && !store.switcherRecordingActive && !store.switcherRecordingPending, "ARM confirmation retained REC")
    }
    test("REC input guards and rejected engine starts keep a truthful inactive indicator") {
        let store = recordingStore(); store.project.settings.rehearsalRoutes = []
        store.toggleRecording()
        try require(store.fake.recordingRequests.isEmpty && !store.recording && !store.switcherRecordingPending, "No-route REC started or showed a pending command")
        store.project.settings.rehearsalRoutes = [.init()]; store.isProjectLocked = true; store.toggleRecording()
        try require(store.fake.recordingRequests.isEmpty && !store.switcherRecordingActive, "Locked REC changed its indicator")
        store.isProjectLocked = false; store.toggleRecording()
        var sample = store.reading; sample.recordingCommandID = store.fake.recordingRequests.last!.2; sample.recording = false; store.apply(sample)
        try require(!store.recording && !store.switcherRecordingActive && !store.switcherRecordingPending, "Rejected engine start remained displayed as active")
    }
    test("confirmed engine recording completion remains authoritative after scene changes") {
        let store = recordingStore()
        store.project.settings.autoScene = false
        store.toggleRecording()
        var sample = store.reading; sample.recordingCommandID = store.fake.recordingRequests.last!.2; sample.recording = true; store.apply(sample)
        let next = ShowScene(name: "Next", startFrame: 300, durationFrames: 100); store.project.scenes.append(next)
        store.selectScene(next.id, seekToStart: false)
        sample.recording = false; sample.running = false; store.apply(sample)
        try require(store.sceneID == next.id && !store.recording && !store.switcherRecordingActive && !store.switcherRecordingPending, "Scene-end completion left REC active")
    }
    test("project replacement discards pending REC and ignores foreign acknowledgements") {
        try withPreferencesFixture { preferences, _, directory in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.project = preferencesProject(); store.sceneID = store.project.scenes.first!.id
            store.toggleRecording(); var old = store.reading
            old.projectID = store.project.id; old.recording = true; old.recordingCommandID = store.fake.recordingRequests.last!.2
            store.stop()
            let replacement = preferencesProject(), url = directory.appendingPathComponent("NewRecordingContext.kosaedit")
            try ProjectIO.save(replacement, to: url); store.testLoadAndWait(url)
            store.apply(old)
            try require(store.project.id == replacement.id && !store.recording && !store.switcherRecordingPending && !store.switcherRecordingActive, "Foreign REC acknowledged or dirtied the new project")
        }
    }
    test("equal confirmed REC samples do not repeatedly invalidate the workspace") {
        let store = recordingStore()
        store.toggleRecording()
        var sample = store.reading; sample.recordingCommandID = store.fake.recordingRequests.last!.2; sample.recording = true; store.apply(sample)
        var changes = 0; let subscription = store.objectWillChange.sink { changes += 1 }
        for _ in 0..<120 { store.apply(sample) }
        try require(changes == 0, "Confirmed REC sample published \(changes) redundant workspace changes")
        withExtendedLifetime(subscription) {}
    }
    test("LTC follow can be stopped with a missing audio device while monitoring stays independent") {
        let store = recordingStore(); store.ltcActive = true; store.ltcMonitoring = true; store.ltcSignalPresent = true; store.audioDevices = []
        store.toggleLTC()
        try require(store.fake.ltcStops == 1 && !store.ltcActive && store.ltcMonitoring && store.ltcSignalPresent && !store.playing, "LTC LOCK stop required a device or stopped passive input monitoring")
        store.ltcActive = false; store.toggleLTC()
        try require(store.errorMessage == store.tr("Choose an available audio input and channel before starting LTC.") && !store.ltcActive, "Missing-input follow request claimed an active lock")
    }
    test("a current LTC permission grant accepts following and passive monitoring without claiming engine confirmation") {
        for follow in [true, false] {
            let store = ltcPermissionStore(), before = store.project, frame = store.frame
            let accepted = store.completeLTCAuthorization(granted: true, follow: follow, projectID: before.id, frameRate: before.frameRate, deviceID: 71, channel: 1)
            try require(accepted && store.errorMessage == "Existing operation message", "A current valid permission grant was rejected or cleared an unrelated message")
            try require(store.project == before && store.frame == frame && !store.ltcActive && !store.ltcMonitoring, "Permission response edited the show or falsely claimed an active engine")
        }
    }
    test("LTC permission replies belonging to another project cannot launch or replace its error") {
        for granted in [true, false] {
            let store = ltcPermissionStore(), requestedID = store.project.id, requestedRate = store.project.frameRate
            store.project.id = UUID(); let before = store.project, frame = store.frame
            let accepted = store.completeLTCAuthorization(granted: granted, follow: true, projectID: requestedID, frameRate: requestedRate, deviceID: 71, channel: 1)
            try require(!accepted && store.project == before && store.frame == frame && store.errorMessage == "Existing operation message", "A stale permission reply affected a replacement project")
        }
    }
    test("LTC permission replies from an earlier frame rate leave the current project untouched") {
        for granted in [true, false] {
            let store = ltcPermissionStore(), requestedID = store.project.id, requestedRate = store.project.frameRate
            store.project.frameRate = .fps30; let before = store.project, frame = store.frame
            let accepted = store.completeLTCAuthorization(granted: granted, follow: false, projectID: requestedID, frameRate: requestedRate, deviceID: 71, channel: 1)
            try require(!accepted && store.project == before && store.frame == frame && store.errorMessage == "Existing operation message", "Permission reply ignored a frame-rate change")
        }
    }
    test("LTC permission replies cannot follow a newly selected device or channel") {
        for changeDevice in [true, false] {
            for granted in [true, false] {
                let store = ltcPermissionStore(), requestedID = store.project.id, requestedRate = store.project.frameRate
                if changeDevice { store.audioDeviceID = 72 } else { store.audioChannel = 0 }
                let before = store.project, frame = store.frame
                let accepted = store.completeLTCAuthorization(granted: granted, follow: true, projectID: requestedID, frameRate: requestedRate, deviceID: 71, channel: 1)
                try require(!accepted && store.project == before && store.frame == frame && store.errorMessage == "Existing operation message", "A stale permission reply followed a different input or overwrote its message")
            }
        }
    }
    test("LTC permission completion rechecks whether the requested device is still available") {
        for granted in [true, false] {
            let store = ltcPermissionStore(), requestedID = store.project.id, requestedRate = store.project.frameRate
            store.audioDevices = []; let before = store.project, frame = store.frame
            let accepted = store.completeLTCAuthorization(granted: granted, follow: true, projectID: requestedID, frameRate: requestedRate, deviceID: 71, channel: 1)
            try require(!accepted && store.project == before && store.frame == frame && store.errorMessage == "Existing operation message", "Permission completion launched an unplugged device or replaced a current message")
        }
    }
    test("LTC permission completion rechecks channel availability after device reconfiguration") {
        for granted in [true, false] {
            let store = ltcPermissionStore(), requestedID = store.project.id, requestedRate = store.project.frameRate
            store.audioDevices = [.init(id: 71, name: "Reconfigured input", channels: 1)]; let before = store.project, frame = store.frame
            let accepted = store.completeLTCAuthorization(granted: granted, follow: false, projectID: requestedID, frameRate: requestedRate, deviceID: 71, channel: 1)
            try require(!accepted && store.project == before && store.frame == frame && store.errorMessage == "Existing operation message", "Permission completion launched an unavailable channel or replaced a current message")
        }
    }
    test("a current LTC permission denial reports the existing permission instruction without changing the show") {
        let store = ltcPermissionStore(), before = store.project, frame = store.frame
        let accepted = store.completeLTCAuthorization(granted: false, follow: true, projectID: before.id, frameRate: before.frameRate, deviceID: 71, channel: 1)
        try require(!accepted && store.errorMessage == "Microphone permission is required to receive LTC. Enable KosaEdit in System Settings → Privacy & Security → Microphone.", "A current denial lost its permission instruction")
        try require(store.project == before && store.frame == frame && !store.ltcActive && !store.ltcMonitoring, "A denied permission reply changed the show or claimed an active input")
    }
}

@MainActor private func ltcPermissionStore() -> AppStore {
    let store = recordingStore()
    store.audioDevices = [.init(id: 71, name: "Requested input", channels: 2), .init(id: 72, name: "Other input", channels: 2)]
    store.audioDeviceID = 71; store.audioChannel = 1
    store.errorMessage = "Existing operation message"
    return store
}
