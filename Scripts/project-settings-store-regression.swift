@MainActor func runProjectSettingsStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    test("project restores IP token ports device choices views and workspace without starting outputs") {
        try withPreferencesFixture { preferences, _, folder in
            var config = ProjectApplicationConfiguration()
            config.switcherHost = "10.10.20.30"; config.accessToken = "fixture-project-token-123456789"
            config.httpPort = 8109; config.oscPort = 9109; config.simulation = false
            config.audioDeviceID = 17; config.audioDeviceUID = "ltc-ssl-fixture"; config.audioDeviceName = "SSL fixture"; config.audioChannel = 1
            config.captureSourceID = "camera-fixture"; config.captureSourceName = "Capture fixture"; config.captureAudioDeviceID = "capture-sound"
            config.captureConnection = "hdmi"; config.captureMode = 1234
            config.referenceAudioOutputUID = "output-fixture"; config.referenceAudioVolume = 0.42; config.mediaMuted = false
            config.timelineLayout = "Edit track"; config.zoom = 87; config.userPreferences.language = "pl"
            config.workspace.leftWidth = 377; config.workspace.panels[0].collapsed = true
            config.viewOptions = ["timeline.magnet": .bool(false), "operator.cameraID": .number(2), "director.zoom": .number(77)]
            var project = preferencesProject(); config.selectedSceneID = project.scenes[1].id; config.playheadFrame = 350
            project.applicationSettings = try config.encoded()
            let url = folder.appendingPathComponent("Configured.kosaedit"); try ProjectIO.save(project, to: url)
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.audioDevices = [.init(id: 92, name: "SSL fixture", channels: 2, uid: "ltc-ssl-fixture")]
            store.playing = true; store.automationState = "Armed"
            // Document entry points now share the ordinary Open recording gate.
            // Startup separately verifies resetting a synthetic initial REC state.
            store.testLoadAndWait(url)
            try require(store.host == config.switcherHost && store.remoteToken == config.accessToken && store.remotePort == 8109 && store.oscPort == 9109, "Network configuration was lost")
            try require(store.audioDeviceID == 92 && store.audioChannel == 1 && store.captureSourceID == "camera-fixture" && store.captureConnection == .hdmi && store.captureMode == 1234, "Stable device selection or capture mode was lost")
            try require(store.referenceAudioOutputUID == "output-fixture" && store.referenceAudioVolume == 0.42 && !store.mediaMuted, "Reference audio configuration was lost")
            try require(store.layout == .sequential && store.zoom == 87 && store.language == "pl" && store.workspace.configuration.leftWidth == 377, "Editor preferences or layout were lost")
            try require(!UserDefaults.standard.bool(forKey: "timeline.magnet") && UserDefaults.standard.integer(forKey: "operator.cameraID") == 2, "Per-project view options were lost")
            try require(!store.playing && !store.isArmed && !store.recording && !store.remoteEnabled && !store.midiEnabled && !store.captureActive && !store.ltcActive && !store.dirty, "Opening the configuration restarted live control or dirtied it")
            try require(store.frame == 350 && store.sceneID == project.scenes[1].id, "Saved song/playhead was not restored")
        }
    }
    test("switching projects restores independent tokens IP and layout settings") {
        try withPreferencesFixture { preferences, _, folder in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            var urls: [URL] = []
            for index in 0...1 {
                var project = preferencesProject(), config = ProjectApplicationConfiguration()
                project.id = UUID(); config.switcherHost = "10.0.0.\(index + 1)"; config.accessToken = "fixture-independent-project-\(index)"
                config.workspace.leftWidth = Double(250 + index * 100); config.viewOptions = ["timeline.magnet": .bool(index == 0)]
                project.applicationSettings = try config.encoded()
                let url = folder.appendingPathComponent("Show\(index).kosaedit"); try ProjectIO.save(project, to: url); urls.append(url)
            }
            store.testLoadAndWait(urls[0]); let firstToken = store.remoteToken
            store.testLoadAndWait(urls[1]); try require(store.remoteToken != firstToken && store.host == "10.0.0.2" && store.workspace.configuration.leftWidth == 350, "Second show inherited first show's settings")
            store.testLoadAndWait(urls[0]); try require(store.remoteToken == firstToken && store.host == "10.0.0.1" && store.workspace.configuration.leftWidth == 250 && UserDefaults.standard.bool(forKey: "timeline.magnet"), "First show settings did not return")
        }
    }
    test("Save flush captures the last token character ports audio and view changes before debounce") {
        try withPreferencesFixture { preferences, _, folder in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.host = "192.0.2.44"; store.remoteToken = "fixture-last-character-Z"; store.remotePort = 8234; store.oscPort = 9234
            store.referenceAudioOutputUID = "missing-output"; store.referenceAudioVolume = 0.23; store.mediaMuted = false
            UserDefaults.standard.set(false, forKey: "timeline.follow")
            store.workspace.setDockSizes([.left: 345])
            store.persistProjectConfiguration(markDirty: false)
            let url = folder.appendingPathComponent("Saved.kosaedit"); try ProjectIO.save(store.project, to: url)
            let saved = try ProjectIO.load(from: url), config = try ProjectApplicationConfiguration.decode(try requireValue(saved.applicationSettings, "Missing saved configuration"))
            try require(config.switcherHost == store.host && config.accessToken.hasSuffix("Z") && config.httpPort == 8234 && config.oscPort == 9234, "Last in-progress network edits were omitted")
            try require(config.referenceAudioOutputUID == "missing-output" && config.referenceAudioVolume == 0.23 && !config.mediaMuted && config.viewOptions["timeline.follow"] == .bool(false) && config.workspace.leftWidth == 345, "Audio, follow or last layout change was omitted")
            store.flushRecovery()
        }
    }
    test("project loading restores its trusted media tools and preserves inert portable tool hints") {
        try withPreferencesFixture { preferences, _, folder in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            var urls: [URL] = [], paths: [String] = []
            for name in ["A", "B"] {
                let directory = folder.appendingPathComponent(name, isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                for tool in ["ffmpeg", "ffprobe"] {
                    let file = directory.appendingPathComponent(tool)
                    try Data("#!/bin/sh\nexit 0\n".utf8).write(to: file)
                    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
                }
                let path = directory.appendingPathComponent("ffmpeg").resolvingSymlinksInPath().path
                paths.append(path); MediaToolLocator.configure(ffmpeg: URL(fileURLWithPath: path))
                store.persistProjectConfiguration(markDirty: false)
                var project = store.project; project.id = UUID()
                let url = folder.appendingPathComponent(name + ".kosaedit")
                try ProjectIO.save(project, to: url); urls.append(url)
            }
            for index in [0, 1, 0] {
                store.testLoadAndWait(urls[index])
                try require(MediaToolLocator.url("ffmpeg")?.path == paths[index] && MediaToolLocator.projectSelection().ffmpegPath == paths[index], "Project did not restore its own approved tools")
            }
            var portable = store.project
            var config = try ProjectApplicationConfiguration.decode(try requireValue(portable.applicationSettings, "Missing settings"))
            let hint = folder.appendingPathComponent("other-Mac/ffmpeg").path
            config.ffmpegPath = hint; config.ffprobePath = nil
            portable.applicationSettings = try config.encoded()
            let url = folder.appendingPathComponent("Portable.kosaedit"); try ProjectIO.save(portable, to: url)
            store.testLoadAndWait(url); store.persistProjectConfiguration(markDirty: false)
            let saved = try ProjectApplicationConfiguration.decode(try requireValue(store.project.applicationSettings, "Missing portable settings"))
            try require(saved.ffmpegPath == hint && MediaToolLocator.url("ffmpeg")?.path != hint && MediaToolLocator.projectSelection().ffprobePath == nil, "Portable tool hint was lost or used as an executable")
            store.flushRecovery()
        }
    }
    test("missing saved LTC UID cannot select a different device with the same transient ID or name") {
        try withPreferencesFixture { preferences, _, folder in
            var project = preferencesProject(), config = ProjectApplicationConfiguration()
            config.audioDeviceID = 17; config.audioDeviceName = "Same interface"; config.audioDeviceUID = "offline-uid"; config.audioChannel = 3
            config.captureSourceID = "offline-camera"
            project.applicationSettings = try config.encoded()
            let url = folder.appendingPathComponent("Missing.kosaedit"); try ProjectIO.save(project, to: url)
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.audioDevices = [.init(id: 17, name: "Same interface", channels: 4, uid: "different-uid")]
            store.testLoadAndWait(url)
            try require(store.audioDeviceID == 0 && store.audioChannel == 3 && store.captureSourceID == "offline-camera", "Missing UID fell back to a different input")
            store.persistProjectConfiguration(markDirty: false)
            let retained = try ProjectApplicationConfiguration.decode(try requireValue(store.project.applicationSettings, "Missing retained config"))
            try require(retained.audioDeviceUID == "offline-uid", "Unavailable persistent UID was discarded")
        }
    }
    test("configuration persistence preserves ARM exact phase and camera-name Undo") {
        let store = recordingStore(); store.automationState = "Armed"; store.playing = true
        var sample = store.playback.sample; sample.visualPosition = 120.75; store.playback.apply(sample)
        let phase = store.playback.sample, updates = store.fake.updates
        try require(store.renameSource(1, to: "Live name"), "Rename failed")
        store.host = "192.0.2.75"; store.remoteToken = "fixture-live-config-token"; store.persistProjectConfiguration(markDirty: false)
        let config = store.project.applicationSettings
        store.undo(); try require(store.source(1)?.name == "CAM 1" && store.project.applicationSettings == config, "Name Undo rolled back configuration or was blocked")
        store.redo(); try require(store.source(1)?.name == "Live name" && store.isArmed && store.playback.sample == phase && store.fake.updates == updates, "Metadata persistence disrupted live clock/output configuration")
        store.flushRecovery()
    }
    test("unsupported project setting version rejects replacement atomically") {
        try withPreferencesFixture { preferences, _, folder in
            let store = recordingStore(), original = store.project, host = store.host
            var future = preferencesProject(); future.applicationSettings = ["version": .number(2)]
            let url = folder.appendingPathComponent("Future.kosaedit"); try ProjectIO.save(future, to: url)
            store.testLoadAndWait(url)
            try require(store.project == original && store.host == host && store.errorMessage != nil, "Future settings partially replaced a valid open show")
        }
    }
    test("missing reference output stays selected and muted until an available output is chosen") {
        let store = recordingStore(), player = AVPlayer()
        store.mediaPlayer = player; store.mediaMuted = false; store.referenceAudioOutputUID = "offline-output"
        try require(player.isMuted && store.referenceAudioOutputUnavailable && store.referenceAudioOutputUID == "offline-output", "Missing output used an audible system fallback")
        store.referenceAudioOutputUID = ""; store.referenceAudioVolume = 0.37
        try require(!player.isMuted && player.audioOutputDeviceUniqueID == nil && abs(player.volume - 0.37) < 0.0001, "System-default output or volume was not applied")
        store.mediaPlayer = nil
    }
}
