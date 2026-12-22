import Foundation
import KosaCore

enum ProjectApplicationConfigurationError: LocalizedError {
    case unsupportedVersion(Int)
    var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version):
            return version > 1 ? "These project settings need a newer KosaEdit version." : "The project settings version is invalid."
        }
    }
}

/// Project-owned preferences and device selections. This contains no live ARM,
/// Follow LTC, recording or network-running state: loading a show remains safe.
struct ProjectApplicationConfiguration: Codable, Equatable {
    var version = 1
    var switcherHost = "192.168.10.240"
    var simulation = true
    var accessToken = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    var networkAccess = NetworkAccessConfiguration()
    var httpPort: UInt16 = 8088
    var oscPort: UInt16 = 9000
    var audioDeviceID: UInt32 = 0
    var audioDeviceUID = ""
    var audioDeviceName = ""
    var audioChannel = 0
    var captureSourceID = ""
    var captureSourceName = ""
    var captureAudioDeviceID = ""
    var captureDeviceIndex = 0
    var captureConnection = "sdi"
    var captureMode: UInt32 = 0x48703235
    var referenceAudioOutputUID = ""
    var referenceAudioVolume = 1.0
    var ffmpegPath: String?
    var ffprobePath: String?
    var audioRecording: AudioRecordingOptions?
    var hyperDeck = HyperDeckConfiguration()
    var pendingAudioPlacements: [RecordedAudioPlacementArchive]?
    var lastRecordedAudioPlacement: RecordedAudioPlacementArchive?
    var mediaMuted = true
    var timelineLayout = "Camera lanes"
    var zoom = 65.0
    var userPreferences = UserPreferences()
    var workspace = WorkspaceConfiguration.standard
    var monitorViews = MonitorViewConfiguration.standard
    var viewOptions: [String: ProjectConfigurationValue] = [:]
    var mainWindowGeometry: WorkspaceWindowGeometry?
    var selectedSceneID: UUID?
    var selectedSourceID = 1
    var playheadFrame: Int64?

    init() {}

    private enum CodingKeys: String, CodingKey {
        case version, switcherHost, simulation, accessToken, httpPort, oscPort, networkAccess
        case audioDeviceID, audioDeviceUID, audioDeviceName, audioChannel
        case captureSourceID, captureSourceName, captureAudioDeviceID, captureDeviceIndex, captureConnection, captureMode
        case referenceAudioOutputUID, referenceAudioVolume, ffmpegPath, ffprobePath, audioRecording, mediaMuted, timelineLayout, zoom, userPreferences, workspace, monitorViews, viewOptions, mainWindowGeometry
        case pendingAudioPlacements, lastRecordedAudioPlacement
        case hyperDeck
        case selectedSceneID, selectedSourceID, playheadFrame
    }

    init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        version = try values.decodeIfPresent(Int.self, forKey: .version) ?? version
        guard version == 1 else { throw ProjectApplicationConfigurationError.unsupportedVersion(version) }
        switcherHost = try values.decodeIfPresent(String.self, forKey: .switcherHost) ?? switcherHost
        simulation = try values.decodeIfPresent(Bool.self, forKey: .simulation) ?? simulation
        accessToken = try values.decodeIfPresent(String.self, forKey: .accessToken) ?? accessToken
        networkAccess = try values.decodeIfPresent(NetworkAccessConfiguration.self, forKey: .networkAccess) ?? networkAccess
        httpPort = try values.decodeIfPresent(UInt16.self, forKey: .httpPort) ?? httpPort
        oscPort = try values.decodeIfPresent(UInt16.self, forKey: .oscPort) ?? oscPort
        audioDeviceID = try values.decodeIfPresent(UInt32.self, forKey: .audioDeviceID) ?? audioDeviceID
        audioDeviceUID = try values.decodeIfPresent(String.self, forKey: .audioDeviceUID) ?? audioDeviceUID
        audioDeviceName = try values.decodeIfPresent(String.self, forKey: .audioDeviceName) ?? audioDeviceName
        audioChannel = try values.decodeIfPresent(Int.self, forKey: .audioChannel) ?? audioChannel
        captureSourceID = try values.decodeIfPresent(String.self, forKey: .captureSourceID) ?? captureSourceID
        captureSourceName = try values.decodeIfPresent(String.self, forKey: .captureSourceName) ?? captureSourceName
        captureAudioDeviceID = try values.decodeIfPresent(String.self, forKey: .captureAudioDeviceID) ?? captureAudioDeviceID
        captureDeviceIndex = try values.decodeIfPresent(Int.self, forKey: .captureDeviceIndex) ?? captureDeviceIndex
        captureConnection = try values.decodeIfPresent(String.self, forKey: .captureConnection) ?? captureConnection
        captureMode = try values.decodeIfPresent(UInt32.self, forKey: .captureMode) ?? captureMode
        referenceAudioOutputUID = try values.decodeIfPresent(String.self, forKey: .referenceAudioOutputUID) ?? referenceAudioOutputUID
        referenceAudioVolume = try values.decodeIfPresent(Double.self, forKey: .referenceAudioVolume) ?? referenceAudioVolume
        ffmpegPath = try values.decodeIfPresent(String.self, forKey: .ffmpegPath)
        ffprobePath = try values.decodeIfPresent(String.self, forKey: .ffprobePath)
        audioRecording = try values.decodeIfPresent(AudioRecordingOptions.self, forKey: .audioRecording)
        hyperDeck = try values.decodeIfPresent(HyperDeckConfiguration.self, forKey: .hyperDeck) ?? hyperDeck
        pendingAudioPlacements = try values.decodeIfPresent([RecordedAudioPlacementArchive].self, forKey: .pendingAudioPlacements)
        lastRecordedAudioPlacement = try values.decodeIfPresent(RecordedAudioPlacementArchive.self, forKey: .lastRecordedAudioPlacement)
        mediaMuted = try values.decodeIfPresent(Bool.self, forKey: .mediaMuted) ?? mediaMuted
        timelineLayout = try values.decodeIfPresent(String.self, forKey: .timelineLayout) ?? timelineLayout
        zoom = try values.decodeIfPresent(Double.self, forKey: .zoom) ?? zoom
        userPreferences = try values.decodeIfPresent(UserPreferences.self, forKey: .userPreferences) ?? userPreferences
        workspace = try values.decodeIfPresent(WorkspaceConfiguration.self, forKey: .workspace) ?? workspace
        viewOptions = try values.decodeIfPresent([String: ProjectConfigurationValue].self, forKey: .viewOptions) ?? viewOptions
        if let stored = try values.decodeIfPresent(MonitorViewConfiguration.self, forKey: .monitorViews) { monitorViews = stored }
        else {
            if case .number(let scale) = viewOptions["operator.textScale"] { monitorViews.operatorTextScale = scale }
            if case .string(let layout) = viewOptions["director.layout"] { monitorViews.directorTimelineStyle = layout == "Camera lanes" ? .cameraLanes : .outputLanes }
            if case .bool(let whole) = viewOptions["director.wholeSetlist"] { monitorViews.directorWholeSetlist = whole }
            if case .number(let height) = viewOptions["director.rowHeight"] { monitorViews.directorRowHeight = height }
        }
        mainWindowGeometry = try values.decodeIfPresent(WorkspaceWindowGeometry.self, forKey: .mainWindowGeometry)
        selectedSceneID = try values.decodeIfPresent(UUID.self, forKey: .selectedSceneID)
        selectedSourceID = try values.decodeIfPresent(Int.self, forKey: .selectedSourceID) ?? selectedSourceID
        playheadFrame = try values.decodeIfPresent(Int64.self, forKey: .playheadFrame)
        self = sanitized()
    }

    static func decode(_ fields: [String: ProjectConfigurationValue]) throws -> Self {
        try JSONDecoder().decode(Self.self, from: JSONEncoder().encode(fields))
    }

    func encoded() throws -> [String: ProjectConfigurationValue] {
        guard version == 1 else { throw ProjectApplicationConfigurationError.unsupportedVersion(version) }
        return try JSONDecoder().decode([String: ProjectConfigurationValue].self, from: JSONEncoder().encode(sanitized()))
    }

    static let defaultViewOptions: [String: ProjectConfigurationValue] = [
        "timeline.wholeSetlist": .bool(false), "timeline.magnet": .bool(true),
        "timeline.beatGrid": .bool(false), "timeline.beatSnap": .bool(false), "timeline.follow": .bool(true),
        "timeline.playheadSnap": .bool(true), "timeline.rippleScope": .string("All outputs in this song"), "timeline.rowHeight": .number(62),
        "workspace.timelineFocus": .bool(false),
        "director.layout": .string("Edit track"), "director.wholeSetlist": .bool(true),
        "director.zoom": .number(45), "director.rowHeight": .number(62),
        "operator.textScale": .number(1), "operator.cameraID": .number(0),
        "cue.search": .string(""), "cue.route": .string("All outputs")
    ]

    func sanitized() -> Self {
        var value = self
        func finite(_ number: Double, fallback: Double, range: ClosedRange<Double>) -> Double {
            number.isFinite ? min(range.upperBound, max(range.lowerBound, number)) : fallback
        }
        value.referenceAudioVolume = finite(referenceAudioVolume, fallback: 1, range: 0...1)
        if ffmpegPath?.isEmpty == true { value.ffmpegPath = nil }
        if ffprobePath?.isEmpty == true { value.ffprobePath = nil }
        value.zoom = finite(zoom, fallback: 65, range: TimelineZoom.minimum...TimelineZoom.maximum)
        if !["Camera lanes", "Edit track", "Cue list"].contains(timelineLayout) { value.timelineLayout = "Camera lanes" }
        value.audioChannel = min(255, max(0, audioChannel))
        value.audioRecording = audioRecording?.normalized
        value.hyperDeck = hyperDeck.normalized
        let pending = pendingAudioPlacements?.filter(\.isValid) ?? []
        value.pendingAudioPlacements = pending.isEmpty ? nil : pending
        value.lastRecordedAudioPlacement = lastRecordedAudioPlacement?.isValid == true ? lastRecordedAudioPlacement : nil
        value.captureDeviceIndex = max(0, captureDeviceIndex)
        if !["sdi", "hdmi"].contains(captureConnection) { value.captureConnection = "sdi" }
        value.userPreferences = userPreferences.sanitized()
        value.workspace = workspace.sanitized()
        value.monitorViews = monitorViews.sanitized()
        value.mainWindowGeometry = mainWindowGeometry?.sanitized()
        value.viewOptions = Self.defaultViewOptions
        for (key, option) in viewOptions where Self.defaultViewOptions[key] != nil {
            switch key {
            case "timeline.wholeSetlist", "timeline.magnet", "timeline.beatGrid", "timeline.beatSnap", "timeline.follow", "timeline.playheadSnap", "workspace.timelineFocus", "director.wholeSetlist":
                if case .bool = option { value.viewOptions[key] = option }
            case "director.layout":
                if case .string(let layout) = option, ["Camera lanes", "Edit track"].contains(layout) { value.viewOptions[key] = option }
            case "timeline.rippleScope":
                if case .string(let scope) = option, ["All outputs in this song", "Selected output only"].contains(scope) { value.viewOptions[key] = option }
            case "director.zoom":
                if case .number(let number) = option { value.viewOptions[key] = .number(finite(number, fallback: 45, range: TimelineZoom.minimum...TimelineZoom.maximum)) }
            case "director.rowHeight":
                if case .number(let number) = option, [44.0, 62.0, 82.0].contains(number) { value.viewOptions[key] = option }
            case "timeline.rowHeight":
                if case .number(let number) = option { value.viewOptions[key] = .number(finite(number, fallback: 62, range: 36...120)) }
            case "operator.textScale":
                if case .number(let number) = option { value.viewOptions[key] = .number(finite(number, fallback: 1, range: 0.8...1.5)) }
            case "operator.cameraID":
                if case .number(let number) = option, number.isFinite, number >= 0, number <= Double(Int32.max), number.rounded(.towardZero) == number { value.viewOptions[key] = option }
            case "cue.search":
                if case .string = option { value.viewOptions[key] = option }
            case "cue.route":
                if case .string(let route) = option, ["All outputs", "Program", "Preview", "AUX"].contains(route) { value.viewOptions[key] = option }
            default: break
            }
        }
        return value
    }
}
