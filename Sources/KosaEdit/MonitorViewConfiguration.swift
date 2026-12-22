import Foundation

enum OperatorMonitorScope: String, Codable, CaseIterable, Identifiable {
    case selectedCamera, allCameras
    var id: String { rawValue }
    var titleKey: String { self == .selectedCamera ? "Selected camera" : "All upcoming cameras" }
}

enum OperatorMonitorSection: String, Codable, CaseIterable, Identifiable {
    case timecode, camera, song, outputs, cues, markers, technicalStatus
    var id: String { rawValue }
    var titleKey: String { switch self {
    case .timecode: return "Timecode"
    case .camera: return "Camera identity"
    case .song: return "Current song"
    case .outputs: return "Actual camera outputs"
    case .cues: return "Current and upcoming shots"
    case .markers: return "Song markers"
    case .technicalStatus: return "Technical status"
    } }
}

enum DirectorMonitorSection: String, Codable, CaseIterable, Identifiable {
    case timecode, controls, currentShot, nextShot, timeline, projectStatus
    var id: String { rawValue }
    var titleKey: String { switch self {
    case .timecode: return "Timecode and song"
    case .controls: return "Timeline view controls"
    case .currentShot: return "Current shot"
    case .nextShot: return "Next shot"
    case .timeline: return "Timeline"
    case .projectStatus: return "Project and automation status"
    } }
}

enum MonitorTimelineStyle: String, Codable, CaseIterable, Identifiable {
    case cameraLanes, outputLanes
    var id: String { rawValue }
    var titleKey: String { self == .cameraLanes ? "Camera lanes" : "Output lanes" }
}

/// A show's monitor presentation is independent of the editor layout and of
/// live ARM, playback and network state. Unknown future section names are
/// ignored when reading older/newer project files, while known sections remain
/// available in the configuration editor.
struct MonitorViewConfiguration: Codable, Equatable {
    var operatorScope = OperatorMonitorScope.selectedCamera
    var operatorSections: [OperatorMonitorSection] = [.timecode, .camera, .song, .cues, .outputs, .markers, .technicalStatus]
    var hiddenOperatorSections: Set<OperatorMonitorSection> = [.technicalStatus]
    var operatorTextScale = 1.0
    var cueLimit = 25
    var showCueTitle = true
    var showCueNotes = true
    var showCueRoute = true
    var showCueStartTimecode = true
    var showCueCountdown = true
    var showCueProgress = true
    var cueProgressWindowSeconds = 15.0
    var showSongDescription = true
    var directorSections = DirectorMonitorSection.allCases
    var hiddenDirectorSections = Set<DirectorMonitorSection>()
    var directorTimelineStyle = MonitorTimelineStyle.outputLanes
    var directorWholeSetlist = true
    var directorRowHeight = 62.0

    static let standard = Self()
    static var allCameras: Self { var value = standard; value.operatorScope = .allCameras; return value }
    static var minimalOperator: Self {
        var value = standard
        value.hiddenOperatorSections = [.song, .markers, .technicalStatus]
        return value
    }
    static var timelineDirector: Self {
        var value = standard
        value.hiddenDirectorSections = [.currentShot, .nextShot, .projectStatus]
        return value
    }

    var visibleOperatorSections: [OperatorMonitorSection] { operatorSections.filter { !hiddenOperatorSections.contains($0) } }
    var visibleDirectorSections: [DirectorMonitorSection] { directorSections.filter { !hiddenDirectorSections.contains($0) } }

    func sanitized() -> Self {
        var result = self
        func ordered<T: Hashable>(_ supplied: [T], all: [T]) -> [T] {
            var seen = Set<T>(); return (supplied + all).filter { seen.insert($0).inserted }
        }
        result.operatorSections = ordered(operatorSections, all: OperatorMonitorSection.allCases)
        result.directorSections = ordered(directorSections, all: DirectorMonitorSection.allCases)
        result.operatorTextScale = operatorTextScale.isFinite ? min(2, max(0.8, operatorTextScale)) : 1
        result.cueLimit = min(100, max(1, cueLimit))
        result.cueProgressWindowSeconds = cueProgressWindowSeconds.isFinite ? min(120, max(1, cueProgressWindowSeconds)) : 15
        result.directorRowHeight = directorRowHeight.isFinite ? min(120, max(36, directorRowHeight)) : 62
        return result
    }

    /// Immutable payload captured before remote JSON serialization. Native and
    /// tablet monitors use the same identifiers, order, visibility and defaults.
    var remotePayload: [String: Any] {
        let value = sanitized()
        return ["operatorScope": value.operatorScope.rawValue,
                "operatorSections": value.operatorSections.map(\.rawValue),
                "hiddenOperatorSections": value.hiddenOperatorSections.map(\.rawValue).sorted(),
                "operatorTextScale": value.operatorTextScale, "cueLimit": value.cueLimit,
                "showCueTitle": value.showCueTitle, "showCueNotes": value.showCueNotes,
                "showCueRoute": value.showCueRoute, "showCueStartTimecode": value.showCueStartTimecode,
                "showCueCountdown": value.showCueCountdown,
                "showCueProgress": value.showCueProgress, "cueProgressWindowSeconds": value.cueProgressWindowSeconds,
                "showSongDescription": value.showSongDescription,
                "directorSections": value.directorSections.map(\.rawValue),
                "hiddenDirectorSections": value.hiddenDirectorSections.map(\.rawValue).sorted(),
                "directorTimelineStyle": value.directorTimelineStyle.rawValue,
                "directorWholeSetlist": value.directorWholeSetlist, "directorRowHeight": value.directorRowHeight]
    }

    init() {}
    private enum CodingKeys: String, CodingKey {
        case operatorScope, operatorSections, hiddenOperatorSections, operatorTextScale, cueLimit
        case showCueTitle, showCueNotes, showCueRoute, showCueStartTimecode, showCueCountdown
        case showCueProgress, cueProgressWindowSeconds
        case showSongDescription
        case directorSections, hiddenDirectorSections, directorTimelineStyle, directorWholeSetlist, directorRowHeight
    }
    init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        if let name = try values.decodeIfPresent(String.self, forKey: .operatorScope), let scope = OperatorMonitorScope(rawValue: name) { operatorScope = scope }
        if let names = try values.decodeIfPresent([String].self, forKey: .operatorSections) { operatorSections = names.compactMap(OperatorMonitorSection.init(rawValue:)) }
        if let names = try values.decodeIfPresent([String].self, forKey: .hiddenOperatorSections) { hiddenOperatorSections = Set(names.compactMap(OperatorMonitorSection.init(rawValue:))) }
        operatorTextScale = try values.decodeIfPresent(Double.self, forKey: .operatorTextScale) ?? operatorTextScale
        cueLimit = try values.decodeIfPresent(Int.self, forKey: .cueLimit) ?? cueLimit
        showCueTitle = try values.decodeIfPresent(Bool.self, forKey: .showCueTitle) ?? showCueTitle
        showCueNotes = try values.decodeIfPresent(Bool.self, forKey: .showCueNotes) ?? showCueNotes
        showCueRoute = try values.decodeIfPresent(Bool.self, forKey: .showCueRoute) ?? showCueRoute
        showCueStartTimecode = try values.decodeIfPresent(Bool.self, forKey: .showCueStartTimecode) ?? showCueStartTimecode
        showCueCountdown = try values.decodeIfPresent(Bool.self, forKey: .showCueCountdown) ?? showCueCountdown
        showCueProgress = try values.decodeIfPresent(Bool.self, forKey: .showCueProgress) ?? showCueProgress
        cueProgressWindowSeconds = try values.decodeIfPresent(Double.self, forKey: .cueProgressWindowSeconds) ?? cueProgressWindowSeconds
        showSongDescription = try values.decodeIfPresent(Bool.self, forKey: .showSongDescription) ?? showSongDescription
        if let names = try values.decodeIfPresent([String].self, forKey: .directorSections) { directorSections = names.compactMap(DirectorMonitorSection.init(rawValue:)) }
        if let names = try values.decodeIfPresent([String].self, forKey: .hiddenDirectorSections) { hiddenDirectorSections = Set(names.compactMap(DirectorMonitorSection.init(rawValue:))) }
        if let name = try values.decodeIfPresent(String.self, forKey: .directorTimelineStyle), let style = MonitorTimelineStyle(rawValue: name) { directorTimelineStyle = style }
        directorWholeSetlist = try values.decodeIfPresent(Bool.self, forKey: .directorWholeSetlist) ?? directorWholeSetlist
        directorRowHeight = try values.decodeIfPresent(Double.self, forKey: .directorRowHeight) ?? directorRowHeight
        self = sanitized()
    }
}
