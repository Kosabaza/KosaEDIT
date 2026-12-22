// Appended to the isolated AppStore harness; all defaults and project files
// created here have test-only names. No dialogs, devices or sockets are opened.
@MainActor private extension AppStore {
    var descriptionPreferencesTestConfiguration: ProjectApplicationConfiguration { currentProjectConfiguration() }
}
@MainActor func runPreferencesStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    test("startup restores last project song frame and language with transport stopped disarmed at 1x") {
        try withPreferencesFixture { preferences, _, directory in
            let project = preferencesProject(), url = directory.appendingPathComponent("Last.kosaedit")
            try ProjectIO.save(project, to: url)
            preferences.update { $0.language = "pl" }
            preferences.remember(url, sceneID: project.scenes[1].id, frame: 350)
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.automationState = "Armed"; store.playing = true; store.recording = true; store.ltcActive = true
            var reading = store.reading; reading.playbackSpeed = 1.5; reading.basePlaybackSpeed = 1.5; store.apply(reading)
            store.testRestoreLastSessionAndWait()
            var restoredContents = store.project; restoredContents.applicationSettings = project.applicationSettings
            try require(restoredContents == project && store.documentURL?.resolvingSymlinksInPath() == url.resolvingSymlinksInPath(), "Last project was not restored")
            try require(store.sceneID == project.scenes[1].id && store.frame == 350, "Last song or frame was not restored")
            try require(store.language == "pl" && preferences.configuration.language == "pl", "Operator language was not restored")
            try require(!store.playing && !store.recording && !store.ltcActive && !store.isArmed, "Restored session resumed live transport or automation")
            try require(store.playbackSpeed == 1 && store.basePlaybackSpeed == 1 && store.fake.speedRequests.last == 1, "Restored session retained accelerated playback")
            try require(!store.dirty && preferences.recentProjects.first?.frame == 350, "Opening changed project dirty state or lost remembered frame")
        }
    }
    test("startup is handled only once and never overwrites an explicit file load") {
        try withPreferencesFixture { preferences, _, directory in
            let a = preferencesProject(), urlA = directory.appendingPathComponent("A.kosaedit")
            var b = preferencesProject(); b.name = "Explicit file"
            let urlB = directory.appendingPathComponent("B.kosaedit")
            try ProjectIO.save(a, to: urlA); try ProjectIO.save(b, to: urlB)
            preferences.remember(urlA, sceneID: a.scenes[1].id, frame: 350)
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.testLoadAndWait(urlB); store.testRestoreLastSessionAndWait()
            try require(store.project == b && store.documentURL == urlB, "Startup overwrote explicitly opened project")
            let other = ShowProject.demo(); store.project = other; store.frame = 123
            store.testRestoreLastSessionAndWait()
            try require(store.project == other && store.frame == 123, "Repeated startup restoration changed the current show")
        }
    }
    test("startup does not replace a new show or edits made before its first appearance") {
        try withPreferencesFixture { preferences, _, directory in
            let project = preferencesProject(), url = directory.appendingPathComponent("Last.kosaedit")
            try ProjectIO.save(project, to: url); preferences.remember(url, sceneID: project.scenes[0].id, frame: 120)
            let newStore = AppStore(preferences: preferences, initialProject: .demo())
            newStore.newProject(); let new = newStore.project
            newStore.testRestoreLastSessionAndWait()
            try require(newStore.project == new && newStore.documentURL == nil, "Startup overwrote New project command")
            let editedStore = AppStore(preferences: preferences, initialProject: .demo())
            editedStore.mutate { $0.name = "Before appearance" }; let edited = editedStore.project
            editedStore.testRestoreLastSessionAndWait()
            try require(editedStore.project == edited && editedStore.dirty, "Startup discarded edits before appearance")
            editedStore.flushRecovery()
        }
    }
    test("missing last project and disabled reopening leave the demo intact without repeated retries") {
        try withPreferencesFixture { preferences, _, directory in
            let missing = directory.appendingPathComponent("Missing.kosaedit"), project = preferencesProject()
            preferences.remember(missing, sceneID: project.scenes[0].id, frame: 120)
            let store = AppStore(preferences: preferences, initialProject: .demo())
            // UUIDs in a fresh demo differ, so capture this instance explicitly.
            let before = store.project
            store.testRestoreLastSessionAndWait()
            try require(store.project == before && store.documentURL == nil && store.errorMessage == nil, "Missing recent project disturbed startup")
            try require(!store.logs.isEmpty && !before.scenes.isEmpty, "Missing project did not retain a usable fallback")
            try ProjectIO.save(project, to: missing); store.testRestoreLastSessionAndWait()
            try require(store.documentURL == nil, "Startup retried and overwrote the fallback after a later file appeared")
            preferences.update { $0.reopenLastProject = false }
            let disabled = AppStore(preferences: preferences, initialProject: .demo()), disabledProject = disabled.project
            disabled.testRestoreLastSessionAndWait()
            try require(disabled.project == disabledProject && disabled.documentURL == nil, "Disabled last-project restore still opened a file")
        }
    }
    test("disabled position restore uses the first song while invalid remembered frames fall back to song start") {
        try withPreferencesFixture { preferences, _, directory in
            let project = preferencesProject(), url = directory.appendingPathComponent("Last.kosaedit")
            try ProjectIO.save(project, to: url)
            preferences.remember(url, sceneID: project.scenes[1].id, frame: 350)
            preferences.update { $0.restorePlayhead = false }
            let disabled = AppStore(preferences: preferences, initialProject: .demo()); disabled.testRestoreLastSessionAndWait()
            try require(disabled.sceneID == project.scenes[0].id && disabled.frame == project.scenes[0].startFrame, "Disabled song/playhead restoration still restored a previous position")
            preferences.update { $0.restorePlayhead = true }
            preferences.remember(url, sceneID: project.scenes[1].id, frame: Int64.max)
            let invalid = AppStore(preferences: preferences, initialProject: .demo()); invalid.testRestoreLastSessionAndWait()
            try require(invalid.sceneID == project.scenes[1].id && invalid.frame == project.scenes[1].startFrame, "Invalid remembered frame was used or failed to fall back")
            preferences.remember(url, sceneID: UUID(), frame: 350)
            let removed = AppStore(preferences: preferences, initialProject: .demo()); removed.testRestoreLastSessionAndWait()
            try require(removed.sceneID == project.scenes[0].id && removed.frame == project.scenes[0].startFrame, "Removed remembered song left a stale scene or playhead")
        }
    }
    test("recovery restores unsaved content without entering recent projects") {
        try withPreferencesFixture { preferences, _, directory in
            let saved = preferencesProject(), savedURL = directory.appendingPathComponent("Saved.kosaedit")
            try ProjectIO.save(saved, to: savedURL); preferences.remember(savedURL, sceneID: saved.scenes[0].id, frame: 120)
            let store = AppStore(preferences: preferences, initialProject: .demo()), recent = preferences.recentProjects
            var recovered = preferencesProject(); recovered.name = "Recovered rehearsal"
            let recoveryURL = store.testRecoveryURL
            try ProjectIO.save(recovered, to: recoveryURL)
            defer { try? FileManager.default.removeItem(at: recoveryURL) }
            store.documentURL = recoveryURL; store.rememberSession()
            try require(preferences.recentProjects == recent, "Recovery path was recorded as an ordinary saved project")
            store.documentURL = nil; store.dirty = false; store.testRestoreRecoveryAndWait()
            var restoredContents = store.project; restoredContents.applicationSettings = recovered.applicationSettings
            try require(restoredContents == recovered && store.documentURL == nil && store.dirty, "Recovery was not restored as an unsaved show")
            try require(preferences.recentProjects == recent, "Recovery load changed or replaced recent saved projects")
        }
    }
    test("recovery snapshot survives a queued current-project save and is resubmitted intact") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.mutate { $0.name = "Queued current show" }; store.dirty = false
            var recovered = preferencesProject(); recovered.name = "Snapshot to preserve"
            let url = store.testRecoveryURL
            try ProjectIO.save(recovered, to: url)
            defer { try? FileManager.default.removeItem(at: url) }
            store.testRestoreRecoveryAndWait(); store.flushRecovery()
            try require(store.project.name == recovered.name && store.project.scenes == recovered.scenes && store.documentURL == nil && store.dirty, "Queued save replaced recovery snapshot")
            let onDisk = try ProjectIO.load(from: url)
            try require(onDisk.name == recovered.name && onDisk.scenes == recovered.scenes, "Recovered show was not resubmitted to recovery storage")
        }
    }
    test("invalid recovery configuration preserves the current project and document") {
        try withPreferencesFixture { preferences, _, directory in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            store.documentURL = directory.appendingPathComponent("Open.kosaedit")
            let original = store.project, document = store.documentURL
            var recovered = preferencesProject(); recovered.applicationSettings = ["version": .number(2)]
            let url = store.testRecoveryURL
            try ProjectIO.save(recovered, to: url)
            defer { try? FileManager.default.removeItem(at: url) }
            store.testRestoreRecoveryAndWait()
            try require(store.project == original && store.documentURL == document && !store.dirty && store.errorMessage != nil, "Failed recovery partially replaced the current show")
        }
    }
    test("recent projects are bounded deduplicated and bookmark resolution follows a renamed file") {
        try withPreferencesFixture { preferences, _, directory in
            let project = preferencesProject()
            var urls: [URL] = []
            for i in 0..<14 {
                let url = directory.appendingPathComponent("Show-\(i).kosaedit"); urls.append(url)
                try ProjectIO.save(project, to: url); preferences.remember(url, sceneID: project.scenes[0].id, frame: Int64(i))
            }
            try require(preferences.recentProjects.count == 12 && preferences.recentProjects.first?.path == urls[13].path, "Recent list was unbounded or not most-recent first")
            preferences.remember(directory.appendingPathComponent("./Show-5.kosaedit"), sceneID: project.scenes[1].id, frame: 350)
            try require(preferences.recentProjects.count == 12 && preferences.recentProjects.filter { $0.path == urls[5].path }.count == 1, "Canonical equivalent path produced duplicate recents")
            let old = preferences.recentProjects[0], moved = directory.appendingPathComponent("Renamed.kosaedit")
            try FileManager.default.moveItem(at: urls[5], to: moved)
            try require(old.resolvedURL.standardizedFileURL == moved.standardizedFileURL, "Bookmark did not locate a renamed show")
            preferences.remember(moved, sceneID: project.scenes[1].id, frame: 360)
            try require(preferences.recentProjects.filter { $0.resolvedURL.standardizedFileURL == moved.standardizedFileURL }.count == 1, "Renamed bookmark created two recent entries")
        }
    }
    test("malformed defaults recover safe values and preference updates persist sanitized limits") {
        try withPreferencesFixture { _, defaults, _ in
            defaults.set(Data("not-json".utf8), forKey: "operator.preferences.v1")
            defaults.set(Data("not-json".utf8), forKey: "operator.recentProjects.v1")
            let preferences = UserPreferencesStore(defaults: defaults)
            try require(preferences.configuration == UserPreferences() && preferences.recentProjects.isEmpty, "Malformed defaults failed to recover usable settings")
            preferences.update { p in
                p.language = "unsupported"; p.newShotSeconds = .infinity; p.speedNudgePercent = -10
                p.cueFontSize = 100; p.cueRowHeight = 1
                p.cueVisibleColumns = ["notes", "notes", "unknown"]
                p.cueColumnWidths = ["notes": .nan, "camera": -10, "title": 10_000, "unknown": 400]
            }
            let value = preferences.configuration
            try require(value.language == "en" && value.newShotSeconds == 5 && value.speedNudgePercent == 1, "Unsafe language or numeric settings were retained")
            try require(value.cueFontSize == 24 && value.cueRowHeight == 36 && value.cueVisibleColumns == ["status", "notes", "timecode"], "Cue readability or mandatory columns were not preserved")
            try require(value.cueColumnWidths == ["notes": 140, "camera": 60, "title": 900], "Column widths were not finite, bounded and restricted to known columns")
            let reloaded = UserPreferencesStore(defaults: defaults)
            try require(reloaded.configuration == value, "Sanitized preferences did not persist")
        }
    }
    test("partially malformed preference fields and seeded recents are sanitized independently") {
        try withPreferencesFixture { _, defaults, directory in
            let data = Data("{\"language\":17,\"newShotSeconds\":300,\"cueFontSize\":24,\"cueRowHeight\":24,\"cueVisibleColumns\":[\"camera\",\"camera\",\"unknown\"]}".utf8)
            defaults.set(data, forKey: "operator.preferences.v1")
            let valid = RecentProject(path: directory.appendingPathComponent("Valid.kosaedit").path, bookmark: nil, lastOpened: Date(), sceneID: nil, frame: nil)
            let invalid = RecentProject(path: "relative.kosaedit", bookmark: nil, lastOpened: Date(), sceneID: nil, frame: nil)
            let entries = [invalid, valid, valid] + (0..<20).map { RecentProject(path: directory.appendingPathComponent("\($0).kosaedit").path, bookmark: nil, lastOpened: Date(), sceneID: nil, frame: nil) }
            defaults.set(try JSONEncoder().encode(entries), forKey: "operator.recentProjects.v1")
            let preferences = UserPreferencesStore(defaults: defaults)
            try require(preferences.configuration.language == "en" && preferences.configuration.newShotSeconds == 300 && preferences.configuration.cueRowHeight == 36, "One malformed field discarded valid neighboring fields or bypassed limits")
            try require(preferences.configuration.cueVisibleColumns == ["status", "camera", "timecode"], "Duplicate or unknown columns survived decode")
            try require(preferences.recentProjects.count == 12 && preferences.recentProjects.first?.path == valid.path && Set(preferences.recentProjects.map(\.path)).count == 12, "Invalid, duplicate or excessive stored recents survived initialization")
        }
    }
    test("long default shot durations persist up to one full day with finite safe bounds") {
        try withPreferencesFixture { preferences, defaults, _ in
            for seconds in [300.0, 600, 3600, 86_400] {
                preferences.update { $0.newShotSeconds = seconds }
                let reloaded = UserPreferencesStore(defaults: defaults)
                try require(reloaded.configuration.newShotSeconds == seconds, "A long shot duration was silently limited to two minutes")
            }
            preferences.update { $0.newShotSeconds = Double.greatestFiniteMagnitude }
            try require(preferences.configuration.newShotSeconds == UserPreferences.maximumNewShotSeconds, "Oversized default duration was not bounded to a day")
            preferences.update { $0.newShotSeconds = .nan }
            try require(preferences.configuration.newShotSeconds == 5, "Non-finite duration survived preferences")
        }
    }
    test("description shortcut settings survive preferences export and project configuration") {
        try withPreferencesFixture { preferences, defaults, directory in
            preferences.update {
                $0.descriptionShortcutsEnabled = false
                $0.descriptionShortcutModifiers = .controlOption
                $0.favoriteShortcutModifiers = .commandOption
            }
            let expected = preferences.configuration
            try require(UserPreferencesStore(defaults: defaults).configuration == expected, "Description shortcuts were not persisted")
            let url = directory.appendingPathComponent("Writing-shortcuts.json")
            try preferences.export(to: url); preferences.reset(); try preferences.importConfiguration(from: url)
            try require(preferences.configuration == expected, "Portable description shortcuts changed")
            let legacy = try JSONDecoder().decode(UserPreferences.self, from: Data("{}".utf8))
            try require(legacy.descriptionShortcutsEnabled && legacy.descriptionShortcutModifiers == .commandShift && legacy.favoriteShortcutModifiers == .commandControl, "Legacy preferences lost safe default shortcuts")
            let invalid = try JSONDecoder().decode(UserPreferences.self, from: Data("{\"descriptionShortcutModifiers\":\"invalid\",\"favoriteShortcutModifiers\":null}".utf8))
            try require(invalid.descriptionShortcutModifiers == .commandShift && invalid.favoriteShortcutModifiers == .commandControl, "Invalid shortcut modifiers were not defaulted")
            let store = AppStore(preferences: preferences, initialProject: .demo())
            let config = store.descriptionPreferencesTestConfiguration
            try require(config.userPreferences.descriptionShortcutModifiers == .controlOption && !config.userPreferences.descriptionShortcutsEnabled, "Project settings omitted description shortcuts")
        }
    }
    test("portable preferences round trip only configuration and preserve private recent-project history") {
        try withPreferencesFixture { preferences, _, directory in
            let project = preferencesProject(), projectURL = directory.appendingPathComponent("Private.kosaedit")
            try ProjectIO.save(project, to: projectURL); preferences.remember(projectURL, sceneID: project.scenes[1].id, frame: 350)
            preferences.update { $0.language = "pl"; $0.shiftSongContents = false; $0.newShotSeconds = 8; $0.videoFill = true }
            let expected = preferences.configuration, recent = preferences.recentProjects, url = directory.appendingPathComponent("Operator.kosa-preferences.json")
            try preferences.export(to: url)
            let exportData = try Data(contentsOf: url)
            let json = try requireValue(JSONSerialization.jsonObject(with: exportData) as? [String: Any], "Export was not JSON")
            try require(Set(json.keys) == Set(["kind", "version", "configuration"]) && json["kind"] as? String == "kosaedit-user-preferences", "Export included unrelated data or omitted format identity")
            try require(!String(decoding: exportData, as: UTF8.self).contains(projectURL.path), "Portable configuration exposed recent project paths")
            preferences.reset(); try preferences.importConfiguration(from: url)
            try require(preferences.configuration == expected && preferences.recentProjects == recent, "Configuration round trip replaced recent project history")
            let store = AppStore(preferences: preferences, initialProject: .demo())
            try require(store.language == "pl", "Imported language did not apply to a new app session")
        }
    }
    test("editing shortcuts persist export import reset and project configuration with legacy defaults") {
        try withPreferencesFixture { preferences, defaults, directory in
            try require(preferences.setTimelineShortcut(.init(16), for: .reverse) == nil &&
                preferences.setTimelineShortcut(.init(11,5), for: .split) == nil &&
                preferences.setTimelineShortcut(.init(2,6), for: .descriptionPalette) == nil,
                "Valid editing shortcuts were rejected")
            try require(preferences.setTimelineShortcut(.init(3), for: .nextFrame) == nil &&
                preferences.setTimelineShortcut(.init(124), for: .previousFrame) == nil &&
                preferences.configuration.timelineShortcut(.previousFrame) == .init(124),
                "A valid shortcut chain lost the key released by a later action")
            preferences.update { $0.newShotSeconds = 9 }
            let expected = preferences.configuration
            try require(expected.timelineShortcut(.nextFrame) == .init(3) && expected.timelineShortcut(.previousFrame) == .init(124),
                "Sanitization discarded a valid reassigned-key chain")
            try require(UserPreferencesStore(defaults: defaults).configuration == expected, "Editing shortcuts did not persist")
            let file = directory.appendingPathComponent("Timeline-shortcuts.json")
            try preferences.export(to: file)
            preferences.resetTimelineShortcuts()
            try require(preferences.configuration.timelineShortcuts.isEmpty && preferences.configuration.newShotSeconds == 9,
                "Reset shortcuts changed other preferences")
            try preferences.importConfiguration(from: file)
            try require(preferences.configuration == expected, "Editing shortcuts did not survive portable import")
            let store = AppStore(preferences: preferences, initialProject: .demo())
            let projectConfiguration = try ProjectApplicationConfiguration.decode(store.descriptionPreferencesTestConfiguration.encoded())
            try require(projectConfiguration.userPreferences == expected, "Project configuration lost editing shortcuts")
            let legacy = try JSONDecoder().decode(UserPreferences.self, from: Data("{}".utf8))
            try require(legacy.timelineShortcuts.isEmpty && legacy.timelineShortcut(.reverse) == .init(38) && legacy.timelineShortcut(.split) == .init(11,8),
                "Legacy preferences changed the default timeline keys")
        }
    }
    test("editing shortcut conflicts and reserved imports never replace a valid configuration") {
        try withPreferencesFixture { preferences, _, _ in
            let original = preferences.configuration
            try require(preferences.setTimelineShortcut(.init(37), for: .reverse) == .conflict(.forward), "Another action's key was accepted")
            try require(preferences.setTimelineShortcut(.init(117), for: .reverse) == .conflict(.deleteSelection), "Default forward delete alias was not protected")
            try require(preferences.setTimelineShortcut(.init(69), for: .reverse) == .conflict(.zoomIn), "Default keypad zoom alias was not protected")
            for reserved in [TimelineShortcutBinding(12,8), .init(13,8), .init(49), .init(49,8), .init(123,2), .init(20,9)] {
                try require(preferences.setTimelineShortcut(reserved, for: .reverse) == .reserved, "Reserved macOS/app chord was accepted")
            }
            try require(preferences.configuration == original, "Rejected shortcuts partially modified preferences")
            var invalid = original
            invalid.timelineShortcuts = ["reverse": .init(37), "pause": .init(12,8), "split": .init(65535), "futureAction": .init(5)]
            let imported = try JSONDecoder().decode(UserPreferences.self, from: JSONEncoder().encode(invalid))
            try require(imported.timelineShortcuts.isEmpty, "Malformed reserved unknown or conflicting imported shortcuts were retained")
        }
    }
    test("legacy favorite modifiers preserve available keys and migrate reserved screenshot slots") {
        let legacy = try JSONDecoder().decode(UserPreferences.self, from: Data("{\"favoriteShortcutModifiers\":\"commandShift\"}".utf8))
        try require(legacy.timelineShortcut(.favorite1) == .init(18,9) && legacy.timelineShortcut(.favorite2) == .init(19,9), "Available legacy favorite keys changed")
        for action in TimelineShortcutAction.allCases {
            try require(!TimelineShortcutBinding.isReserved(legacy.timelineShortcut(action)), "A declared legacy shortcut still uses a reserved combination")
        }
        for (action, key) in [(TimelineShortcutAction.favorite3, UInt16(20)), (.favorite4,21), (.favorite5,23), (.favorite6,22)] {
            try require(legacy.timelineShortcut(action) == .init(key,10), "Reserved screenshot favorite did not use the Command-Control fallback")
            try require(legacy.validateTimelineShortcut(.init(key,10), for: .reverse) == .conflict(action), "Custom shortcut conflicts ignored a migrated fallback")
            try require(legacy.validateTimelineShortcut(.init(key,9), for: action) == .reserved, "A custom screenshot shortcut was accepted")
        }
    }
    test("wrong project files unsupported preference versions and oversized imports are rejected atomically") {
        try withPreferencesFixture { preferences, _, directory in
            let project = preferencesProject(), projectURL = directory.appendingPathComponent("Wrong.kosaedit")
            try ProjectIO.save(project, to: projectURL); preferences.remember(projectURL, sceneID: project.scenes[0].id, frame: 120)
            preferences.update { $0.language = "pl"; $0.newShotSeconds = 9 }
            let before = preferences.configuration, recent = preferences.recentProjects
            let versionURL = directory.appendingPathComponent("Future.json")
            try Data("{\"kind\":\"kosaedit-user-preferences\",\"version\":2,\"configuration\":{}}".utf8).write(to: versionURL)
            let largeURL = directory.appendingPathComponent("Large.json")
            try Data(repeating: 32, count: 1_048_577).write(to: largeURL)
            for (url, expected) in [(projectURL, UserPreferencesFileError.invalid), (versionURL, .version), (largeURL, .tooLarge)] {
                do { try preferences.importConfiguration(from: url); throw AppStoreTestFailure("Invalid preferences file was imported") }
                catch let error as UserPreferencesFileError { try require(error == expected, "Wrong preferences validation error") }
                try require(preferences.configuration == before && preferences.recentProjects == recent, "Rejected import partially changed settings or private history")
            }
        }
    }
    test("remember session never records unsaved projects and Clear recents leaves operator settings intact") {
        try withPreferencesFixture { preferences, _, directory in
            preferences.update { $0.language = "pl"; $0.videoFill = true }
            let store = AppStore(preferences: preferences, initialProject: .demo()); store.rememberSession()
            try require(preferences.recentProjects.isEmpty, "Unsaved demo was recorded as a saved file")
            let project = preferencesProject(), url = directory.appendingPathComponent("Last.kosaedit")
            try ProjectIO.save(project, to: url); store.testLoadAndWait(url)
            try require(preferences.recentProjects.count == 1, "Saved project did not enter recent history")
            let before = preferences.configuration; preferences.clearRecentProjects()
            try require(preferences.recentProjects.isEmpty && preferences.configuration == before, "Clear recents reset operator settings")
            store.documentURL = nil; store.rememberSession()
            try require(preferences.recentProjects.isEmpty, "Unsaved show repopulated cleared recent history")
        }
    }
}

@MainActor private func withPreferencesFixture(_ body: (UserPreferencesStore, UserDefaults, URL) throws -> Void) throws {
    let suite = "pl.kosa.KosaEdit.tests.Preferences." + UUID().uuidString
    guard let defaults = UserDefaults(suiteName: suite) else { throw AppStoreTestFailure("Cannot create isolated test defaults") }
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: directory) }
    try body(UserPreferencesStore(defaults: defaults), defaults, directory)
}

private func preferencesProject() -> ShowProject {
    .init(name: "Session restore fixture", sources: [.init(id: 1, inputID: 1, name: "Camera")], scenes: [
        .init(name: "First", startFrame: 100, durationFrames: 100, shots: [.init(sourceID: 1, startFrame: 100, durationFrames: 100)]),
        .init(name: "Second", startFrame: 300, durationFrames: 100, shots: [.init(sourceID: 1, startFrame: 300, durationFrames: 100)])
    ])
}
