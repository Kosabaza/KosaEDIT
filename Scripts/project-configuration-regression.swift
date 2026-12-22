import Foundation
import Darwin

private struct ProjectConfigurationTestFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
private func requireConfiguration(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
    if try !condition() { throw ProjectConfigurationTestFailure(message) }
}
private func configurationThrows(_ operation: () throws -> Void) -> Bool {
    do { try operation(); return false } catch { return true }
}

@main @MainActor enum ProjectConfigurationRegression {
    static func main() {
        setbuf(stdout, nil)
        guard let namespace = Bundle.main.bundleIdentifier, namespace.hasPrefix("pl.kosa.KosaEdit.tests.ProjectConfiguration."),
              let defaults = UserDefaults(suiteName: namespace + ".isolated") else { exit(1) }
        defaults.removePersistentDomain(forName: namespace + ".isolated")
        defer { defaults.removePersistentDomain(forName: namespace + ".isolated"); UserDefaults.standard.removePersistentDomain(forName: namespace) }
        var checks = 0, failures = 0
        func test(_ title: String, _ body: () throws -> Void) {
            checks += 1
            do { try body(); print("PASS " + title) }
            catch { failures += 1; print("FAIL \(title): \(error)") }
        }
        test("defaults contain every device and presentation field without touching preferences") {
            let before = defaults.dictionaryRepresentation(), value = ProjectApplicationConfiguration()
            try requireConfiguration(value.version == 1 && value.switcherHost == "192.168.10.240" && value.simulation, "Wrong safe switcher defaults")
            try requireConfiguration(value.httpPort == 8088 && value.oscPort == 9000 && value.audioDeviceID == 0 && value.audioDeviceUID.isEmpty && value.audioDeviceName.isEmpty && value.audioChannel == 0, "Wrong network or LTC defaults")
            try requireConfiguration(value.captureSourceID.isEmpty && value.captureSourceName.isEmpty && value.captureAudioDeviceID.isEmpty && value.captureDeviceIndex == 0 && value.captureConnection == "sdi" && value.captureMode == 0x48703235, "Wrong capture defaults")
            try requireConfiguration(value.mediaMuted && value.timelineLayout == "Camera lanes" && value.zoom == 65 && value.workspace == .standard && value.userPreferences == UserPreferences(), "Wrong presentation defaults")
            try requireConfiguration(value.mainWindowGeometry == nil && value.selectedSceneID == nil && value.selectedSourceID == 1 && value.playheadFrame == nil, "Unexpected saved selection defaults")
            try requireConfiguration(NSDictionary(dictionary: defaults.dictionaryRepresentation()).isEqual(to: before), "DTO construction wrote preferences")
        }
        test("missing configuration fields decode with a fresh per-project access token") {
            let first = try ProjectApplicationConfiguration.decode([:]), second = try ProjectApplicationConfiguration.decode([:])
            try requireConfiguration(first.accessToken.count == 32 && first.accessToken.allSatisfy { $0.isHexDigit } && first.accessToken == first.accessToken.lowercased(), "Missing token is invalid")
            try requireConfiguration(first.accessToken != second.accessToken && first.viewOptions == ProjectApplicationConfiguration.defaultViewOptions, "Defaults were shared between independent projects or view options were missing")
        }
        test("partial nested user preferences and workspace preserve omitted defaults") {
            let value = try ProjectApplicationConfiguration.decode([
                "switcherHost": .string("10.10.0.3"), "userPreferences": .object(["language": .string("pl")]),
                "workspace": .object(["rightWidth": .number(540)])])
            try requireConfiguration(value.switcherHost == "10.10.0.3" && value.userPreferences.language == "pl" && value.userPreferences.newShotSeconds == 5, "Partial preferences lost their defaults")
            try requireConfiguration(value.workspace.rightWidth == 540 && value.workspace.leftWidth == 240 && value.workspace.panels.count == WorkspacePanel.allCases.count, "Partial workspace lost known panels or default geometry")
            try requireConfiguration(value.httpPort == 8088 && value.selectedSceneID == nil, "Partial configuration cleared unrelated defaults")
        }
        func configured() -> ProjectApplicationConfiguration {
            var value = ProjectApplicationConfiguration()
            value.switcherHost = " 192.168.10. "; value.simulation = false; value.accessToken = " Space token / preserve exactly "
            value.httpPort = 18088; value.oscPort = 19000
            value.audioDeviceID = UInt32.max; value.audioDeviceUID = "LTC-device-uid"; value.audioDeviceName = "SSL 2+"; value.audioChannel = 1
            value.captureSourceID = "capture-uid"; value.captureSourceName = "Sony FX6"; value.captureAudioDeviceID = "capture-audio-uid"
            value.captureDeviceIndex = 3; value.captureConnection = "hdmi"; value.captureMode = 0x48703235
            value.ffmpegPath = "/fixture/tool A/ffmpeg"; value.ffprobePath = "/fixture/tool A/ffprobe"
            value.mediaMuted = false; value.timelineLayout = "Edit track"; value.zoom = 83.25
            value.userPreferences.language = "pl"; value.userPreferences.cueRowHeight = 50
            value.workspace.rightWidth = 540; value.workspace.panels[1].location = .floating
            value.workspace.panels[1].windowGeometry = .init(x: 1500, y: 300, width: 500, height: 650)
            value.mainWindowGeometry = .init(x: -1200, y: 30, width: 1200, height: 800)
            value.selectedSceneID = UUID(); value.selectedSourceID = 3; value.playheadFrame = 90_625
            value.viewOptions = ["timeline.magnet": .bool(false), "director.zoom": .number(65.5), "operator.cameraID": .number(3), "cue.search": .string("solo 🎸")]
            return value
        }
        test("all configured values survive the natural JSON dictionary bridge") {
            let value = configured(), fields = try value.encoded(), decoded = try ProjectApplicationConfiguration.decode(fields)
            try requireConfiguration(decoded == value.sanitized(), "Dictionary bridge lost configured fields")
            try requireConfiguration(fields["audioDeviceID"] == .number(Double(UInt32.max)) && fields["httpPort"] == .number(18088) && fields["simulation"] == .bool(false), "Bridge encoded typed scalars using incorrect JSON values")
            if case .object(let workspace)? = fields["workspace"] { try requireConfiguration(workspace["rightWidth"] == .number(540), "Workspace is not ordinary JSON") }
            else { throw ProjectConfigurationTestFailure("Missing natural workspace object") }
        }
        test("project save and load retain typed configuration together with exact routing") {
            let value = configured(), directory = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-dto-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }
            var project = ShowProject.demo(); project.sources[0].inputID = UInt64.max - 1
            let before = project; project.applicationSettings = try value.encoded()
            let file = directory.appendingPathComponent("show.kosaedit")
            try ProjectIO.save(project, to: file)
            let loaded = try ProjectIO.load(from: file)
            try requireConfiguration(loaded == project && loaded.sources == before.sources && loaded.scenes == before.scenes && loaded.settings == before.settings, "Saving app settings modified timeline or input IDs")
            try requireConfiguration(try ProjectApplicationConfiguration.decode(loaded.applicationSettings ?? [:]) == value.sanitized(), "Project file lost typed configuration")
        }
        test("reference audio output and gain survive the JSON bridge exactly") {
            var value = configured(); value.referenceAudioOutputUID = "output-fixture-uid"; value.referenceAudioVolume = 0.42
            let fields = try value.encoded(), decoded = try ProjectApplicationConfiguration.decode(fields)
            try requireConfiguration(decoded.referenceAudioOutputUID == value.referenceAudioOutputUID && decoded.referenceAudioVolume == 0.42, "Reference audio routing or gain lost")
            let legacy = try ProjectApplicationConfiguration.decode([:])
            try requireConfiguration(legacy.referenceAudioOutputUID.isEmpty && legacy.referenceAudioVolume == 1, "Legacy projects do not use system output with unity gain")
        }
        test("reference audio gain is finite and bounded without discarding output identity") {
            var value = configured(); value.referenceAudioOutputUID = "offline-output"
            for (gain, expected) in [(-1.0, 0.0), (4.0, 1.0), (Double.nan, 1.0)] {
                value.referenceAudioVolume = gain
                let safe = value.sanitized()
                try requireConfiguration(safe.referenceAudioVolume == expected && safe.referenceAudioOutputUID == "offline-output", "Invalid gain retained or output choice lost")
            }
        }
        test("selected external media tool paths remain portable project hints") {
            let value = configured(), fields = try value.encoded(), decoded = try ProjectApplicationConfiguration.decode(fields)
            try requireConfiguration(decoded.ffmpegPath == value.ffmpegPath && decoded.ffprobePath == value.ffprobePath, "External tool paths were lost")
            try requireConfiguration(fields["ffmpegPath"] == .string(value.ffmpegPath!) && fields["ffprobePath"] == .string(value.ffprobePath!), "Tool paths are not natural optional strings")
            let legacy = try ProjectApplicationConfiguration.decode([:])
            try requireConfiguration(legacy.ffmpegPath == nil && legacy.ffprobePath == nil, "Missing tool selections are not default lookups")
        }
        test("cleared external tool selections encode as fallback without executing tools") {
            var value = configured(); value.ffmpegPath = ""; value.ffprobePath = ""
            let fields = try value.encoded(), decoded = try ProjectApplicationConfiguration.decode(fields)
            try requireConfiguration(decoded.ffmpegPath == nil && decoded.ffprobePath == nil && fields["ffmpegPath"] == nil && fields["ffprobePath"] == nil, "Empty tool selection did not clear to default lookup")
        }
        test("future configuration versions are rejected without rewriting their fields") {
            let future: [String: ProjectConfigurationValue] = ["version": .number(2), "futureThing": .string("must survive")]
            do { _ = try ProjectApplicationConfiguration.decode(future); throw ProjectConfigurationTestFailure("Future version accepted") }
            catch let error as ProjectApplicationConfigurationError { try requireConfiguration(error.localizedDescription == "These project settings need a newer KosaEdit version.", "Future-version error is unclear") }
            try requireConfiguration(future["futureThing"] == .string("must survive"), "Failed decode modified the original configuration")
            var value = configured(); value.version = 2
            try requireConfiguration(configurationThrows { _ = try value.encoded() }, "Encoding silently downgraded future settings")
        }
        test("invalid zero version is rejected rather than silently treated as current") {
            try requireConfiguration(configurationThrows { _ = try ProjectApplicationConfiguration.decode(["version": .number(0)]) }, "Invalid schema version was accepted")
        }
        test("malformed typed ports and device IDs fail without replacing configuration") {
            let invalid: [[String: ProjectConfigurationValue]] = [["httpPort": .number(65536)], ["oscPort": .number(-1)], ["audioDeviceID": .number(Double(UInt32.max) + 1)], ["simulation": .number(1)]]
            for fields in invalid {
                try requireConfiguration(configurationThrows { _ = try ProjectApplicationConfiguration.decode(fields) }, "Invalid typed hardware field was silently replaced")
            }
        }
        test("zoom sanitization clamps finite values and restores nonfinite defaults") {
            var value = configured(); value.zoom = -12
            try requireConfiguration(value.sanitized().zoom == TimelineZoom.minimum, "Timeline zoom minimum not enforced")
            value.zoom = 400; try requireConfiguration(value.sanitized().zoom == 160, "Timeline zoom maximum not enforced")
            value.zoom = .nan; try requireConfiguration(value.sanitized().zoom == 65, "Nonfinite timeline zoom not restored")
        }
        test("audio channels and capture indices are normalized without changing device identity") {
            var value = configured(); value.audioChannel = -5; value.captureDeviceIndex = -8
            var sanitized = value.sanitized()
            try requireConfiguration(sanitized.audioChannel == 0 && sanitized.captureDeviceIndex == 0 && sanitized.audioDeviceUID == value.audioDeviceUID, "Invalid indices changed stable device identity")
            value.audioChannel = 900; sanitized = value.sanitized()
            try requireConfiguration(sanitized.audioChannel == 255 && sanitized.captureSourceID == value.captureSourceID, "Audio upper bound or capture identity changed")
        }
        test("timeline layouts preserve known views and reject unknown values") {
            var value = configured()
            for layout in ["Camera lanes", "Edit track", "Cue list"] { value.timelineLayout = layout; try requireConfiguration(value.sanitized().timelineLayout == layout, "Known timeline layout was lost") }
            value.timelineLayout = "Future lanes"
            try requireConfiguration(value.sanitized().timelineLayout == "Camera lanes", "Unknown layout was passed to the UI")
        }
        test("capture connection is constrained to supported SDI and HDMI names") {
            var value = configured(); value.captureConnection = "sdi"; try requireConfiguration(value.sanitized().captureConnection == "sdi", "SDI lost")
            value.captureConnection = "hdmi"; try requireConfiguration(value.sanitized().captureConnection == "hdmi", "HDMI lost")
            value.captureConnection = "future-port"; try requireConfiguration(value.sanitized().captureConnection == "sdi", "Invalid capture connection retained")
        }
        test("only allowlisted view options survive sanitization") {
            var value = configured(); value.viewOptions["unrelated.user.setting"] = .string("exclude")
            value.viewOptions["network.running"] = .bool(true)
            let options = value.sanitized().viewOptions
            try requireConfiguration(Set(options.keys) == Set(ProjectApplicationConfiguration.defaultViewOptions.keys) && options["timeline.magnet"] == .bool(false), "Unknown preferences were exported or known preference lost")
        }
        test("view booleans retain their defaults when numeric or text values are supplied") {
            var value = configured(); value.viewOptions = ["timeline.magnet": .number(0), "timeline.follow": .string("false"), "workspace.timelineFocus": .bool(true)]
            let options = value.sanitized().viewOptions
            try requireConfiguration(options["timeline.magnet"] == .bool(true) && options["timeline.follow"] == .bool(true) && options["workspace.timelineFocus"] == .bool(true), "View flags confused numeric/string values with Boolean")
        }
        test("director settings accept existing layouts and discrete track heights") {
            var value = configured(); value.viewOptions = ["director.layout": .string("Camera lanes"), "director.rowHeight": .number(82)]
            var options = value.sanitized().viewOptions
            try requireConfiguration(options["director.layout"] == .string("Camera lanes") && options["director.rowHeight"] == .number(82), "Valid director presentation lost")
            value.viewOptions = ["director.layout": .string("Cue list"), "director.rowHeight": .number(70)]; options = value.sanitized().viewOptions
            try requireConfiguration(options["director.layout"] == .string("Edit track") && options["director.rowHeight"] == .number(62), "Director picker received unavailable options")
        }
        test("director zoom uses finite supported bounds") {
            var value = configured(); value.viewOptions = ["director.zoom": .number(500)]
            try requireConfiguration(value.sanitized().viewOptions["director.zoom"] == .number(160), "Director zoom exceeds maximum")
            value.viewOptions["director.zoom"] = .number(.infinity)
            try requireConfiguration(value.sanitized().viewOptions["director.zoom"] == .number(45), "Nonfinite director zoom retained")
            value.viewOptions["director.zoom"] = .number(-12)
            try requireConfiguration(value.sanitized().viewOptions["director.zoom"] == .number(TimelineZoom.minimum), "Director overview minimum not enforced")
        }
        test("main timeline row height stays independent of director geometry") {
            var value = configured()
            value.viewOptions["timeline.rowHeight"] = .number(110)
            value.viewOptions["director.rowHeight"] = .number(82)
            let decoded = try ProjectApplicationConfiguration.decode(value.encoded())
            try requireConfiguration(decoded.viewOptions["timeline.rowHeight"] == .number(110) && decoded.viewOptions["director.rowHeight"] == .number(82), "One timeline's geometry overwrote the other")
        }
        test("main timeline row height normalizes corrupt or nonfinite settings") {
            for (height, expected) in [(-1.0, 36.0), (900.0, 120.0), (.nan, 62.0), (.infinity, 62.0)] {
                var value = configured(); value.viewOptions["timeline.rowHeight"] = .number(height)
                try requireConfiguration(value.sanitized().viewOptions["timeline.rowHeight"] == .number(expected), "Unsupported row height survived sanitization")
            }
        }
        test("editor and director overview zoom survive project save and load without changing timecodes") {
            var value = configured()
            value.zoom = TimelineZoom.fitted(durationFrames: 3 * 60 * 60 * 25, rate: .fps25, viewportWidth: 960)
            let directorZoom = TimelineZoom.fitted(durationFrames: FrameRate.fps25.framesPerDay, rate: .fps25, viewportWidth: 720)
            value.viewOptions["director.zoom"] = .number(directorZoom)
            try requireConfiguration(value.zoom < 1 && directorZoom < 0.01, "Fixtures do not exercise a multi-hour overview")
            let fields = try value.encoded(), decoded = try ProjectApplicationConfiguration.decode(fields)
            try requireConfiguration(decoded.zoom == value.zoom && decoded.viewOptions["director.zoom"] == .number(directorZoom), "Natural JSON replaced low overview zoom with legacy detail limits")
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-overview-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }
            var project = ShowProject.demo(); let before = project
            project.applicationSettings = fields
            let file = directory.appendingPathComponent("overview.kosaedit")
            try ProjectIO.save(project, to: file)
            let loaded = try ProjectIO.load(from: file)
            let restored = try ProjectApplicationConfiguration.decode(loaded.applicationSettings ?? [:])
            try requireConfiguration(restored.zoom == value.zoom && restored.viewOptions["director.zoom"] == .number(directorZoom), "Project file lost fitted editor/director zoom")
            try requireConfiguration(loaded.sources == before.sources && loaded.scenes == before.scenes && loaded.settings == before.settings && loaded.frameRate == before.frameRate, "Fit changed camera routing, song timecodes or frame rate")
            try requireConfiguration(restored.playheadFrame == value.playheadFrame && restored.selectedSceneID == value.selectedSceneID, "Fit changed the saved clock or song selection")
        }
        test("operator text scale is bounded for readable screens") {
            var value = configured(); value.viewOptions = ["operator.textScale": .number(0.01)]
            try requireConfiguration(value.sanitized().viewOptions["operator.textScale"] == .number(0.8), "Operator text minimum lost")
            value.viewOptions["operator.textScale"] = .number(50)
            try requireConfiguration(value.sanitized().viewOptions["operator.textScale"] == .number(1.5), "Operator text maximum lost")
        }
        test("operator camera selection accepts only nonnegative finite integer IDs") {
            var value = configured()
            for id in [-1.0, 1.5, Double.infinity, Double(Int32.max) + 1] {
                value.viewOptions = ["operator.cameraID": .number(id)]
                try requireConfiguration(value.sanitized().viewOptions["operator.cameraID"] == .number(0), "Invalid camera ID was passed to the UI")
            }
            value.viewOptions["operator.cameraID"] = .number(12)
            try requireConfiguration(value.sanitized().viewOptions["operator.cameraID"] == .number(12), "Valid operator camera ID lost")
        }
        test("cue query text survives while unsupported route filters fall back") {
            var value = configured(); value.viewOptions = ["cue.search": .string("Żółć • guitar 🎸"), "cue.route": .string("AUX")]
            var options = value.sanitized().viewOptions
            try requireConfiguration(options["cue.search"] == .string("Żółć • guitar 🎸") && options["cue.route"] == .string("AUX"), "Valid cue query lost")
            value.viewOptions["cue.route"] = .string("M/E 99"); options = value.sanitized().viewOptions
            try requireConfiguration(options["cue.route"] == .string("All outputs"), "Unknown cue route retained")
        }
        test("tokens and partially entered switcher addresses are preserved exactly") {
            var value = configured()
            let decoded = try ProjectApplicationConfiguration.decode(value.encoded())
            try requireConfiguration(decoded.switcherHost == value.switcherHost && decoded.accessToken == value.accessToken, "DTO rewrote project credentials or address")
            value.switcherHost = ""; value.accessToken = ""
            let blank = try ProjectApplicationConfiguration.decode(value.encoded())
            try requireConfiguration(blank.switcherHost.isEmpty && blank.accessToken.isEmpty, "Explicit empty text was replaced with a default")
        }
        test("user preferences and workspace are sanitized through their real implementations") {
            var value = configured(); value.userPreferences.cueRowHeight = .infinity; value.userPreferences.cueFontSize = 3
            value.workspace.leftWidth = .nan; value.workspace.panels.append(value.workspace.panels[0])
            let sanitized = value.sanitized()
            try requireConfiguration(sanitized.userPreferences.cueRowHeight == 38 && sanitized.userPreferences.cueFontSize == 10, "User preferences sanitization bypassed")
            try requireConfiguration(sanitized.workspace.leftWidth == 240 && Set(sanitized.workspace.panels.map(\.panel)).count == sanitized.workspace.panels.count, "Workspace sanitization bypassed")
            _ = try value.encoded()
        }
        test("window geometry sanitizes nonfinite dimensions and excessive positions") {
            var value = configured(); value.mainWindowGeometry = .init(x: .infinity, y: 200_000, width: -10, height: .nan)
            let geometry = value.sanitized().mainWindowGeometry
            try requireConfiguration(geometry == .init(x: 0, y: 100_000, width: 280, height: 500), "Window geometry normalization failed")
        }
        test("project configuration excludes all active transport and service flags") {
            let fields = try configured().encoded()
            for key in ["automationState", "isArmed", "playing", "recording", "ltcActive", "ltcMonitoring", "remoteEnabled", "captureActive"] {
                try requireConfiguration(fields[key] == nil, "A live activation state was persisted")
            }
        }
        test("real private preference and workspace stores remain independent from DTO conversion") {
            let preferences = UserPreferencesStore(defaults: defaults), workspace = WorkspaceLayoutStore(defaults: defaults)
            preferences.update { $0.language = "pl"; $0.cueFontSize = 18 }
            workspace.setDockSizes([.left: 350, .right: 450]); workspace.setCollapsed(.mixer, true)
            let before = defaults.dictionaryRepresentation()
            var value = configured(); value.userPreferences = preferences.configuration; value.workspace = workspace.configuration
            let decoded = try ProjectApplicationConfiguration.decode(value.encoded())
            try requireConfiguration(decoded.userPreferences == preferences.configuration && decoded.workspace == workspace.configuration, "Real store configuration did not round-trip")
            try requireConfiguration(NSDictionary(dictionary: defaults.dictionaryRepresentation()).isEqual(to: before), "DTO conversion changed local defaults")
            try requireConfiguration(preferences.recentProjects.isEmpty, "Project preferences included local recent-file history")
        }
        print("Project configuration regressions: \(checks) checks, \(failures) failures")
        if failures > 0 { exit(1) }
    }
}
