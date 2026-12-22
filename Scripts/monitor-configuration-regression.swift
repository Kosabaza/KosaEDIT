import Foundation

@main enum MonitorConfigurationRegression {
    static func main() throws {
        var checks = 0, failures = 0
        func check(_ name: String, _ passed: Bool) { checks += 1; if passed { print("PASS " + name) } else { failures += 1; print("FAIL " + name) } }
        let standard = MonitorViewConfiguration.standard
        check("operator defaults remain camera specific", standard.operatorScope == .selectedCamera)
        check("technical status remains optional and hidden by default", !standard.visibleOperatorSections.contains(.technicalStatus))
        check("operator keeps every known section available", Set(standard.operatorSections) == Set(OperatorMonitorSection.allCases))
        check("all cameras is an explicit retained monitor preset", MonitorViewConfiguration.allCameras.operatorScope == .allCameras)
        check("minimal preset retains the clock cues and own outputs", Set(MonitorViewConfiguration.minimalOperator.visibleOperatorSections) == [.timecode, .camera, .outputs, .cues])
        check("director focus preset retains timeline clock and controls", Set(MonitorViewConfiguration.timelineDirector.visibleDirectorSections) == [.timecode, .controls, .timeline])
        var configured = standard
        configured.operatorScope = .allCameras; configured.operatorSections.reverse(); configured.hiddenOperatorSections = [.camera, .outputs]
        configured.cueLimit = 80; configured.operatorTextScale = 1.7; configured.showCueNotes = false; configured.showCueCountdown = false
        configured.showSongDescription = false
        configured.showCueProgress = false; configured.cueProgressWindowSeconds = 38
        configured.directorSections.reverse(); configured.hiddenDirectorSections = [.nextShot]; configured.directorTimelineStyle = .cameraLanes
        configured.directorWholeSetlist = false; configured.directorRowHeight = 104
        let restored = try JSONDecoder().decode(MonitorViewConfiguration.self, from: JSONEncoder().encode(configured))
        check("all monitor preferences survive natural JSON roundtrip", restored == configured)
        check("remote monitor payload preserves native section ordering", (restored.remotePayload["operatorSections"] as? [String]) == configured.operatorSections.map(\.rawValue))
        check("remote monitor payload preserves all-camera scope and card fields", (restored.remotePayload["operatorScope"] as? String) == "allCameras" && (restored.remotePayload["showCueNotes"] as? Bool) == false && (restored.remotePayload["showCueCountdown"] as? Bool) == false)
        check("song-description visibility survives native and tablet configuration", !restored.showSongDescription && (restored.remotePayload["showSongDescription"] as? Bool) == false)
        check("progress visibility and preparation window persist in project and tablet", !restored.showCueProgress && restored.cueProgressWindowSeconds == 38 && restored.remotePayload["showCueProgress"] as? Bool == false && restored.remotePayload["cueProgressWindowSeconds"] as? Double == 38)
        let unknown = Data(#"{"operatorSections":["cues","futurePane","cues","timecode"],"hiddenOperatorSections":["futurePane","timecode"],"operatorScope":"futureScope","directorSections":["timeline","timeline","futurePane"]}"#.utf8)
        let compatible = try JSONDecoder().decode(MonitorViewConfiguration.self, from: unknown)
        check("future operator section names do not prevent opening", compatible.operatorSections.prefix(2) == [.cues, .timecode])
        check("duplicate sections are removed without disturbing supplied order", Set(compatible.operatorSections).count == OperatorMonitorSection.allCases.count && compatible.operatorSections.count == OperatorMonitorSection.allCases.count)
        check("omitted known sections are appended for future customization", compatible.operatorSections.contains(.markers) && compatible.directorSections.first == .timeline)
        check("future hidden section names are ignored", compatible.hiddenOperatorSections == [.timecode])
        check("future scopes fall back to camera-specific presentation", compatible.operatorScope == .selectedCamera)
        let legacy = try JSONDecoder().decode(MonitorViewConfiguration.self, from: Data("{}".utf8))
        check("legacy projects get safe complete monitor defaults", legacy == standard)
        var invalid = configured; invalid.operatorSections = [.cues, .cues]; invalid.directorSections = [.timeline, .timeline]
        invalid.cueLimit = -9; invalid.operatorTextScale = .nan; invalid.directorRowHeight = .infinity
        invalid.cueProgressWindowSeconds = .infinity
        let clamped = invalid.sanitized()
        check("invalid layout numbers never enter native geometry", clamped.cueLimit == 1 && clamped.operatorTextScale == 1 && clamped.directorRowHeight == 62)
        check("invalid preparation window recovers to fifteen seconds", clamped.cueProgressWindowSeconds == 15)
        invalid.cueLimit = Int.max; invalid.operatorTextScale = 100; invalid.directorRowHeight = -100
        let bounded = invalid.sanitized()
        check("monitor layout controls have bounded rendering costs", bounded.cueLimit == 100 && bounded.operatorTextScale == 2 && bounded.directorRowHeight == 36)
        var hidden = standard; hidden.hiddenOperatorSections = Set(OperatorMonitorSection.allCases); hidden.hiddenDirectorSections = Set(DirectorMonitorSection.allCases)
        check("visibility can be configured for every section independently", hidden.visibleOperatorSections.isEmpty && hidden.visibleDirectorSections.isEmpty)
        check("hiding sections preserves order for restoring them", hidden.sanitized().operatorSections == standard.operatorSections)
        print("Monitor configuration regressions: \(checks - failures) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }
}
