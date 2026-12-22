import Foundation

public enum FrameRate: String, Codable, CaseIterable, Identifiable, Sendable {
    case fps24 = "24", fps25 = "25", fps2997 = "29.97 NDF", fps2997DF = "29.97 DF", fps30 = "30"
    public var id: String { rawValue }
    public var nominal: Int { self == .fps24 ? 24 : self == .fps25 ? 25 : 30 }
    public var actual: Double { self == .fps2997 || self == .fps2997DF ? 30_000.0 / 1001 : Double(nominal) }
    public var dropFrame: Bool { self == .fps2997DF }
}

public struct CameraSource: Identifiable, Codable, Equatable, Sendable {
    public var id: Int
    public var inputID: UInt64
    public var name: String
    public var colorHex: String
    public var operatorName: String
    /// Per-project title used only for newly recorded mixer switches. Empty
    /// means the current camera display name, rather than a copied snapshot.
    public var defaultShotTitle: String
    public init(id: Int, inputID: UInt64, name: String, colorHex: String = "#4CA8F5", operatorName: String = "", defaultShotTitle: String = "") {
        self.id = id; self.inputID = inputID; self.name = name; self.colorHex = colorHex; self.operatorName = operatorName
        self.defaultShotTitle = defaultShotTitle
    }
    private enum CodingKeys: String, CodingKey {
        case id, inputID, name, colorHex, operatorName, defaultShotTitle
    }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int.self, forKey: .id)
        inputID = try values.decode(UInt64.self, forKey: .inputID)
        name = try values.decode(String.self, forKey: .name)
        colorHex = try values.decode(String.self, forKey: .colorHex)
        operatorName = try values.decode(String.self, forKey: .operatorName)
        defaultShotTitle = try SourceEditing.normalizedDefaultShotTitle(values.decodeIfPresent(String.self, forKey: .defaultShotTitle) ?? "")
    }
    public var effectiveRecordingShotTitle: String {
        if let custom = try? SourceEditing.normalizedDefaultShotTitle(defaultShotTitle), !custom.isEmpty { return custom }
        if let displayName = try? SourceEditing.normalizedDefaultShotTitle(name), !displayName.isEmpty { return displayName }
        return "Rehearsal take"
    }
}

public enum TransitionKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case cut = "CUT", mix = "MIX", dip = "DIP", wipe = "WIPE", dve = "DVE", stinger = "STINGER"
    public var id: String { rawValue }
}
public enum RouteKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case program = "Program", preview = "Preview", aux = "AUX"
    public var id: String { rawValue }
}
public struct SwitcherRoute: Codable, Hashable, Sendable {
    public var kind: RouteKind
    public var index: Int
    public init(kind: RouteKind = .program, index: Int = 0) { self.kind = kind; self.index = index }
    public var label: String {
        let ordinal = index == Int.max ? String(UInt64(Int.max) + 1) : String(index + 1)
        return kind == .aux ? "AUX \(ordinal)" : "M/E \(ordinal) · \(kind.rawValue)"
    }
}

public struct Shot: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var sourceID: Int
    /// Optional live choice for this Program cue. The stored source remains the
    /// fallback if the operator does not answer before the timeline boundary.
    public var alternativeSourceID: Int?
    public var cameraChoiceLeadSeconds: Double
    public var startFrame: Int64
    public var durationFrames: Int64
    public var transition: TransitionKind
    public var transitionFrames: Int
    public var route: SwitcherRoute
    public var title: String
    public var notes: String
    public var enabled: Bool
    public var macroIndex: Int?
    public init(id: UUID = UUID(), sourceID: Int, startFrame: Int64, durationFrames: Int64, transition: TransitionKind = .cut, transitionFrames: Int = 25, route: SwitcherRoute = .init(), title: String = "", notes: String = "", enabled: Bool = true, macroIndex: Int? = nil, alternativeSourceID: Int? = nil, cameraChoiceLeadSeconds: Double = 5) {
        self.id = id; self.sourceID = sourceID; self.startFrame = startFrame; self.durationFrames = durationFrames
        self.transition = transition; self.transitionFrames = transitionFrames; self.route = route; self.title = title; self.notes = notes; self.enabled = enabled; self.macroIndex = macroIndex
        self.alternativeSourceID = alternativeSourceID; self.cameraChoiceLeadSeconds = cameraChoiceLeadSeconds
    }
    private enum CodingKeys: String, CodingKey {
        case id, sourceID, alternativeSourceID, cameraChoiceLeadSeconds, startFrame, durationFrames, transition, transitionFrames, route, title, notes, enabled, macroIndex
    }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        sourceID = try values.decode(Int.self, forKey: .sourceID)
        alternativeSourceID = try values.decodeIfPresent(Int.self, forKey: .alternativeSourceID)
        cameraChoiceLeadSeconds = try values.decodeIfPresent(Double.self, forKey: .cameraChoiceLeadSeconds) ?? 5
        startFrame = try values.decode(Int64.self, forKey: .startFrame)
        durationFrames = try values.decode(Int64.self, forKey: .durationFrames)
        transition = try values.decode(TransitionKind.self, forKey: .transition)
        transitionFrames = try values.decode(Int.self, forKey: .transitionFrames)
        route = try values.decode(SwitcherRoute.self, forKey: .route)
        title = try values.decode(String.self, forKey: .title)
        notes = try values.decode(String.self, forKey: .notes)
        enabled = try values.decode(Bool.self, forKey: .enabled)
        macroIndex = try values.decodeIfPresent(Int.self, forKey: .macroIndex)
    }
    public var endFrame: Int64 { startFrame + durationFrames }
}
public struct TimelineMarker: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var frame: Int64
    public var title: String
    public init(frame: Int64, title: String) { self.frame = frame; self.title = title }
}
/// A linked reference file segment. Source times are seconds in the file;
/// timelineStartFrame is an absolute project timecode frame.
public struct ReferenceVideoClip: Codable, Equatable, Sendable {
    public var path: String
    public var sourceInSeconds: Double
    public var sourceOutSeconds: Double?
    public var timelineStartFrame: Int64
    public var metadata: ReferenceMediaMetadata?
    public var proxyPath: String?
    public var playbackPath: String { proxyPath ?? path }
    public init(path: String, sourceInSeconds: Double = 0, sourceOutSeconds: Double? = nil, timelineStartFrame: Int64, metadata: ReferenceMediaMetadata? = nil, proxyPath: String? = nil) {
        self.path = path; self.sourceInSeconds = sourceInSeconds; self.sourceOutSeconds = sourceOutSeconds; self.timelineStartFrame = timelineStartFrame
        self.metadata = metadata; self.proxyPath = proxyPath
    }
    public var validSourceRange: Bool {
        !path.isEmpty && timelineStartFrame >= 0 && sourceInSeconds.isFinite && sourceInSeconds >= 0 &&
        (sourceOutSeconds.map { $0.isFinite && $0 > sourceInSeconds } ?? true)
    }
    /// The visible segment is bounded by both the selected source range and song.
    public func timelineRange(in scene: ShowScene, rate: FrameRate, assetDurationSeconds: Double? = nil) -> Range<Int64>? {
        guard validSourceRange, scene.durationFrames > 0,
              scene.startFrame <= Int64.max - scene.durationFrames else { return nil }
        let sceneEnd = scene.startFrame + scene.durationFrames
        let start = max(scene.startFrame, timelineStartFrame)
        var end = sceneEnd
        let sourceEnd = [sourceOutSeconds, assetDurationSeconds].compactMap { $0 }.filter { $0.isFinite && $0 >= 0 }.min()
        if let sourceEnd {
            let availableFrames = (sourceEnd - sourceInSeconds) * rate.actual
            guard availableFrames > 0, availableFrames < Double(Int64.max) else { return nil }
            let count = Int64(availableFrames.rounded(.up))
            guard timelineStartFrame <= Int64.max - count else { return nil }
            end = min(end, timelineStartFrame + count)
        }
        return start < end ? start..<end : nil
    }
    public func sourceSeconds(at frame: Int64, in scene: ShowScene, rate: FrameRate, assetDurationSeconds: Double? = nil) -> Double? {
        sourceSeconds(atPosition: Double(frame), in: scene, rate: rate, assetDurationSeconds: assetDurationSeconds)
    }
    /// Continuous display-clock position keeps AVPlayer aligned between frames.
    public func sourceSeconds(atPosition position: Double, in scene: ShowScene, rate: FrameRate, assetDurationSeconds: Double? = nil) -> Double? {
        guard position.isFinite, let range = timelineRange(in: scene, rate: rate, assetDurationSeconds: assetDurationSeconds),
              position >= Double(range.lowerBound), position < Double(range.upperBound) else { return nil }
        let seconds = sourceInSeconds + (position - Double(timelineStartFrame)) / rate.actual
        if let sourceOutSeconds, seconds >= sourceOutSeconds { return nil }
        if let assetDurationSeconds, seconds >= assetDurationSeconds { return nil }
        return seconds
    }
}
public enum ReferenceAudioSource: String, Codable, CaseIterable, Sendable {
    case automatic, songAudio, videoAudio
}

public struct ShowScene: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var startFrame: Int64
    public var durationFrames: Int64
    public var bpm: Double
    /// Optional additions keep schema-1 shows readable without inventing notes.
    public var songDescription: String?
    public var colorLabel: SongColorLabel?
    public var shots: [Shot]
    public var markers: [TimelineMarker]
    public var audioPath: String?
    public var audioClip: ReferenceAudioClip?
    public var audioPlaybackSource: ReferenceAudioSource?
    /// Import provenance only. This LTC-only source is never a listening file.
    public var ltcReference: WAVLTCReference?
    public var videoPath: String?
    public var videoClip: ReferenceVideoClip?
    public init(id: UUID = UUID(), name: String, startFrame: Int64, durationFrames: Int64, bpm: Double = 120, shots: [Shot] = [], markers: [TimelineMarker] = [], audioPath: String? = nil, videoPath: String? = nil, videoClip: ReferenceVideoClip? = nil, audioPlaybackSource: ReferenceAudioSource? = nil, ltcReference: WAVLTCReference? = nil, songDescription: String? = nil, colorLabel: SongColorLabel? = nil, audioClip: ReferenceAudioClip? = nil) {
        self.id = id; self.name = name; self.startFrame = startFrame; self.durationFrames = durationFrames; self.bpm = bpm; self.shots = shots; self.markers = markers; self.audioPath = audioPath; self.videoPath = videoPath; self.videoClip = videoClip
        self.audioPlaybackSource = audioPlaybackSource; self.ltcReference = ltcReference
        self.songDescription = songDescription; self.colorLabel = colorLabel
        self.audioClip = audioClip
    }
    public var effectiveVideoClip: ReferenceVideoClip? { videoClip ?? videoPath.map { .init(path: $0, timelineStartFrame: startFrame) } }
    public var effectiveAudioClip: ReferenceAudioClip? { audioClip ?? audioPath.map { .init(path: $0, timelineStartFrame: startFrame) } }
}
public enum TakeoverPolicy: String, Codable, CaseIterable, Identifiable, Sendable {
    case pause = "Pause automation", nextCue = "Resume at next cue", ignore = "Follow timeline"
    public var id: String { rawValue }
}
public enum SeekPolicy: String, Codable, CaseIterable, Identifiable, Sendable {
    case ask = "Require operator", chase = "Chase timeline"
    public var id: String { rawValue }
}
public enum RelockPolicy: String, Codable, CaseIterable, Identifiable, Sendable {
    case ask = "Require operator", automatic = "Return to LTC", internalClock = "Keep internal clock"
    public var id: String { rawValue }
}
public enum GapPolicy: String, Codable, CaseIterable, Identifiable, Sendable {
    case hold = "Hold current source", black = "BLACK"
    public var id: String { rawValue }
}
public struct AutomationSettings: Codable, Equatable, Sendable {
    public var takeover: TakeoverPolicy = .pause
    public var seek: SeekPolicy = .ask
    public var relock: RelockPolicy = .ask
    public var gap: GapPolicy = .hold
    public var autoReconnect: Bool = false
    public var editWhileArmed: Bool = false
    public var autoScene: Bool = true
    public var offsetFrames: Int = 0
    public var ltcTimeoutSeconds: Double = 0.25
    public var holdoverLimitSeconds: Double = 0 // 0 = unlimited
    public var controlPermissions = SwitcherControlPermissions()
    public var rehearsalRoutes: [SwitcherRoute] = [.init()]
    public var virtualSwitcher = VirtualSwitcherConfiguration()
    public var switcherMonitor = SwitcherMonitorConfiguration()
    public var captureRecording = CaptureRecordingOptions()
    public init() {}
    private enum CodingKeys: String, CodingKey {
        case takeover, seek, relock, gap, autoReconnect, editWhileArmed, autoScene, offsetFrames, ltcTimeoutSeconds, holdoverLimitSeconds, controlPermissions, rehearsalRoutes, virtualSwitcher, switcherMonitor, captureRecording
    }
    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        takeover = try values.decodeIfPresent(TakeoverPolicy.self, forKey: .takeover) ?? takeover
        seek = try values.decodeIfPresent(SeekPolicy.self, forKey: .seek) ?? seek
        relock = try values.decodeIfPresent(RelockPolicy.self, forKey: .relock) ?? relock
        gap = try values.decodeIfPresent(GapPolicy.self, forKey: .gap) ?? gap
        autoReconnect = try values.decodeIfPresent(Bool.self, forKey: .autoReconnect) ?? autoReconnect
        editWhileArmed = try values.decodeIfPresent(Bool.self, forKey: .editWhileArmed) ?? editWhileArmed
        autoScene = try values.decodeIfPresent(Bool.self, forKey: .autoScene) ?? autoScene
        offsetFrames = try values.decodeIfPresent(Int.self, forKey: .offsetFrames) ?? offsetFrames
        ltcTimeoutSeconds = try values.decodeIfPresent(Double.self, forKey: .ltcTimeoutSeconds) ?? ltcTimeoutSeconds
        holdoverLimitSeconds = try values.decodeIfPresent(Double.self, forKey: .holdoverLimitSeconds) ?? holdoverLimitSeconds
        controlPermissions = try values.decodeIfPresent(SwitcherControlPermissions.self, forKey: .controlPermissions) ?? controlPermissions
        rehearsalRoutes = try values.decodeIfPresent([SwitcherRoute].self, forKey: .rehearsalRoutes) ?? rehearsalRoutes
        virtualSwitcher = try values.decodeIfPresent(VirtualSwitcherConfiguration.self, forKey: .virtualSwitcher) ?? virtualSwitcher
        switcherMonitor = try values.decodeIfPresent(SwitcherMonitorConfiguration.self, forKey: .switcherMonitor) ?? switcherMonitor
        captureRecording = try values.decodeIfPresent(CaptureRecordingOptions.self, forKey: .captureRecording) ?? captureRecording
    }
}
public struct ShowProject: Identifiable, Codable, Equatable, Sendable {
    public var schemaVersion: Int = 1
    public var id: UUID
    public var name: String
    public var frameRate: FrameRate
    public var sources: [CameraSource]
    public var scenes: [ShowScene]
    public var settings: AutomationSettings
    public var applicationSettings: [String: ProjectConfigurationValue]?
    public var shotNameLists: [ShotNameList]
    public var shotDescriptionLists: [ShotDescriptionList]
    public var shotDescriptionWorkspace: ShotDescriptionWorkspace
    public var editProtection: ProjectEditProtection?
    public var timelineLanes: TimelineLaneConfiguration
    public init(id: UUID = UUID(), name: String = "Untitled show", frameRate: FrameRate = .fps25, sources: [CameraSource] = [], scenes: [ShowScene] = [], settings: AutomationSettings = .init(), applicationSettings: [String: ProjectConfigurationValue]? = nil, shotNameLists: [ShotNameList] = [], shotDescriptionLists: [ShotDescriptionList] = [], shotDescriptionWorkspace: ShotDescriptionWorkspace = .init(), timelineLanes: TimelineLaneConfiguration = .init()) {
        self.id = id; self.name = name; self.frameRate = frameRate; self.sources = sources; self.scenes = scenes; self.settings = settings
        self.applicationSettings = applicationSettings
        self.shotNameLists = shotNameLists
        self.shotDescriptionLists = shotDescriptionLists
        self.shotDescriptionWorkspace = shotDescriptionWorkspace
        self.editProtection = nil
        self.timelineLanes = timelineLanes
    }
    private enum CodingKeys: String, CodingKey {
        case schemaVersion, id, name, frameRate, sources, scenes, settings, applicationSettings, shotNameLists, shotDescriptionLists, shotDescriptionWorkspace, editProtection, timelineLanes
    }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try values.decode(Int.self, forKey: .schemaVersion)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        frameRate = try values.decode(FrameRate.self, forKey: .frameRate)
        sources = try values.decode([CameraSource].self, forKey: .sources)
        scenes = try values.decode([ShowScene].self, forKey: .scenes)
        settings = try values.decode(AutomationSettings.self, forKey: .settings)
        applicationSettings = try values.decodeIfPresent([String: ProjectConfigurationValue].self, forKey: .applicationSettings)
        shotNameLists = try values.decodeIfPresent([ShotNameList].self, forKey: .shotNameLists) ?? []
        shotDescriptionLists = try values.decodeIfPresent([ShotDescriptionList].self, forKey: .shotDescriptionLists) ?? []
        shotDescriptionWorkspace = try values.decodeIfPresent(ShotDescriptionWorkspace.self, forKey: .shotDescriptionWorkspace) ?? .init()
        timelineLanes = try values.decodeIfPresent(TimelineLaneConfiguration.self, forKey: .timelineLanes) ?? .init()
        editProtection = try values.decodeIfPresent(ProjectEditProtection.self, forKey: .editProtection)
    }
    public static func demo() -> ShowProject {
        let colors = ["#52B7F3", "#BB8EF5", "#F4B95B", "#57D1A4", "#EF8399", "#67D4DF", "#ED9A67", "#939EF8", "#BAD76D", "#D894DD"]
        let names = ["Wide stage", "Lead vocal", "Stage left", "Stage right", "Drums", "Keys", "Guitar", "Bass", "Audience", "Roaming"]
        let cameras = (1...10).map { CameraSource(id: $0, inputID: UInt64($0), name: names[$0-1], colorHex: colors[$0-1], operatorName: "CAM \($0)") }
        let base: Int64 = 90_000
        let order = [1,2,3,2,5,7,1,4,2,9,10,1]
        let shots = order.enumerated().map { i, cam in Shot(sourceID: cam, startFrame: base + Int64(i * 250), durationFrames: 250, transition: i == 6 ? .mix : .cut, title: i % 3 == 0 ? "Establish the stage" : "Follow the performance", notes: i % 3 == 0 ? "Wide · hold steady" : "Medium close-up · follow artist") }
        let opening = ShowScene(name: "Opening · Live session", startFrame: base, durationFrames: 3000, bpm: 120, shots: shots, markers: [.init(frame: base, title: "INTRO"), .init(frame: base + 750, title: "VERSE"), .init(frame: base + 1500, title: "CHORUS"), .init(frame: base + 2250, title: "OUTRO")])
        return .init(name: "KosaEdit · Concert rehearsal", sources: cameras, scenes: [opening, .init(name: "Song 02", startFrame: base + 6000, durationFrames: 4500)])
    }
}

public enum SwitcherCommand: Equatable, Sendable {
    case source(inputID: UInt64, route: SwitcherRoute, transition: TransitionKind, frames: Int)
    case macro(index: Int)
}
public struct ATEMInput: Identifiable, Equatable, Sendable {
    public var id: UInt64
    public var name: String
    public var shortName: String
    public var type: String
    public var availabilityMask: UInt32
    public init(id: UInt64, name: String, shortName: String, type: String = "external", availabilityMask: UInt32 = 0) {
        self.id = id; self.name = name; self.shortName = shortName; self.type = type; self.availabilityMask = availabilityMask
    }
}
public struct ATEMMECapabilities: Equatable, Sendable {
    public var index: Int
    public var inputIDs: [UInt64]
    public var transitions: [TransitionKind]
    public var inTransition: Bool
    public init(index: Int, inputIDs: [UInt64], transitions: [TransitionKind], inTransition: Bool = false) {
        self.index = index; self.inputIDs = inputIDs; self.transitions = transitions; self.inTransition = inTransition
    }
}
public struct ATEMAuxCapabilities: Equatable, Sendable {
    public var index: Int
    public var sdkID: UInt64
    public var name: String
    public var inputIDs: [UInt64]
    public init(index: Int, sdkID: UInt64, name: String, inputIDs: [UInt64]) {
        self.index = index; self.sdkID = sdkID; self.name = name; self.inputIDs = inputIDs
    }
}
public struct ATEMMacro: Identifiable, Equatable, Sendable {
    public var index: Int
    public var name: String
    public var valid: Bool
    public var hasUnsupportedOps: Bool
    public var id: Int { index }
    public init(index: Int, name: String, valid: Bool = true, hasUnsupportedOps: Bool = false) {
        self.index = index; self.name = name; self.valid = valid; self.hasUnsupportedOps = hasUnsupportedOps
    }
}
public struct ATEMSnapshot: Equatable, Sendable {
    public var model: String
    public var inputs: [ATEMInput]
    public var program: [UInt64]
    public var preview: [UInt64]
    public var aux: [UInt64]
    public var connected: Bool
    public var meCapabilities: [ATEMMECapabilities]
    public var auxCapabilities: [ATEMAuxCapabilities]
    public var macros: [ATEMMacro]
    public var videoModeCode: UInt32
    public init(model: String, inputs: [ATEMInput], program: [UInt64], preview: [UInt64], aux: [UInt64], connected: Bool = true, meCapabilities: [ATEMMECapabilities] = [], auxCapabilities: [ATEMAuxCapabilities] = [], macros: [ATEMMacro] = [], videoModeCode: UInt32 = 0) {
        self.model = model; self.inputs = inputs; self.program = program; self.preview = preview; self.aux = aux; self.connected = connected
        self.meCapabilities = meCapabilities; self.auxCapabilities = auxCapabilities; self.macros = macros; self.videoModeCode = videoModeCode
    }
    public func availableInputIDs(for route: SwitcherRoute) -> [UInt64] {
        if route.kind == .aux { return auxCapabilities.first(where: { $0.index == route.index })?.inputIDs ?? [] }
        return meCapabilities.first(where: { $0.index == route.index })?.inputIDs ?? []
    }
}
