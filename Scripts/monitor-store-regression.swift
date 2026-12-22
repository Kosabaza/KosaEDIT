@MainActor func runMonitorStoreRegressions(test: (String, @MainActor () throws -> Void) -> Void) {
    test("monitor settings are sanitized and captured in the project before Save") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            var configuration = MonitorViewConfiguration.allCameras
            configuration.operatorSections.reverse(); configuration.hiddenOperatorSections = [.outputs]
            configuration.cueLimit = 150; configuration.operatorTextScale = .nan
            configuration.showCueNotes = false; configuration.directorTimelineStyle = .cameraLanes
            store.updateMonitorConfiguration(configuration)
            store.persistProjectConfiguration(markDirty: false)
            let captured = try ProjectApplicationConfiguration.decode(try requireValue(store.project.applicationSettings, "Missing project settings"))
            try require(captured.monitorViews == configuration.sanitized() && captured.monitorViews.cueLimit == 100, "Monitor layout was lost or unbounded")
            try require(!store.remoteEnabled && !store.playing && !store.isArmed, "Changing a monitor layout activated show control")
        }
    }
    test("opening projects restores independent operator and director layouts") {
        try withPreferencesFixture { preferences, _, directory in
            let store = AppStore(preferences: preferences, initialProject: .demo())
            var urls: [URL] = []
            for index in 0...1 {
                var project = preferencesProject(), configuration = ProjectApplicationConfiguration()
                project.id = UUID(); configuration.monitorViews = index == 0 ? .allCameras : .minimalOperator
                configuration.monitorViews.directorWholeSetlist = index == 0
                configuration.monitorViews.directorSections.reverse()
                project.applicationSettings = try configuration.encoded()
                let url = directory.appendingPathComponent("Monitor\(index).kosaedit")
                try ProjectIO.save(project, to: url); urls.append(url)
            }
            store.testLoadAndWait(urls[0]); try require(store.monitorConfiguration.operatorScope == .allCameras, "Broad operator queue was lost")
            store.testLoadAndWait(urls[1]); try require(store.monitorConfiguration.operatorScope == .selectedCamera && !store.monitorConfiguration.directorWholeSetlist && store.monitorConfiguration.hiddenOperatorSections.contains(.markers), "Second show inherited first monitor settings")
            store.testLoadAndWait(urls[0]); try require(store.monitorConfiguration.operatorScope == .allCameras && store.monitorConfiguration.directorWholeSetlist && store.monitorConfiguration.directorSections.first == .projectStatus, "First show presentation did not return")
        }
    }
    test("legacy saved operator and director options migrate into monitor configuration") {
        try withPreferencesFixture { preferences, _, directory in
            var project = preferencesProject(), configuration = ProjectApplicationConfiguration()
            configuration.viewOptions = ["operator.textScale": .number(1.4), "director.layout": .string("Camera lanes"), "director.wholeSetlist": .bool(false), "director.rowHeight": .number(82)]
            var fields = try configuration.encoded(); fields.removeValue(forKey: "monitorViews")
            project.applicationSettings = fields
            let url = directory.appendingPathComponent("Legacy-monitor.kosaedit"); try ProjectIO.save(project, to: url)
            let store = AppStore(preferences: preferences, initialProject: .demo()); store.testLoadAndWait(url)
            try require(store.monitorConfiguration.operatorTextScale == 1.4 && store.monitorConfiguration.directorTimelineStyle == .cameraLanes && !store.monitorConfiguration.directorWholeSetlist && store.monitorConfiguration.directorRowHeight == 82, "Legacy display settings were reset")
        }
    }
    test("legacy project without application settings gets safe monitor defaults") {
        try withPreferencesFixture { preferences, _, directory in
            var project = preferencesProject(); project.applicationSettings = nil
            let url = directory.appendingPathComponent("Legacy-no-settings.kosaedit"); try ProjectIO.save(project, to: url)
            let store = AppStore(preferences: preferences, initialProject: .demo()); store.monitorConfiguration = .allCameras
            store.testLoadAndWait(url)
            try require(store.monitorConfiguration == .standard, "A legacy show inherited another show's broad feed")
        }
    }
    test("new project resets monitor presentation independently of the previous show") {
        try withPreferencesFixture { preferences, _, _ in
            let store = AppStore(preferences: preferences, initialProject: .demo()); store.monitorConfiguration = .allCameras
            store.persistProjectConfiguration(markDirty: false)
            store.dirty = false
            store.newProject()
            try require(store.monitorConfiguration == .standard && !store.isArmed && !store.remoteEnabled, "New show kept previous layout or active outputs")
        }
    }
}
