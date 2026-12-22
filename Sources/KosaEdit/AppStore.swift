import SwiftUI
import AppKit
import AVFoundation
import Combine
import UniformTypeIdentifiers
import KosaCore
import KosaHardware

enum TimelineLayout: String, CaseIterable, Identifiable { case cameras = "Camera lanes", sequential = "Edit track", cues = "Cue list"; var id: String { rawValue } }
struct EventLog: Identifiable { let id = UUID(); let date = Date(); let text: String }

/// Path-only history action. Identity and expected old path prevent Undo from
/// replacing a newer finished recording or a path changed outside this action.
struct RecordedAudioPathRelink: Hashable {
    let recordingID: UUID
    let fromPath: String
    let toPath: String
    var reversed: Self { .init(recordingID: recordingID, fromPath: toPath, toPath: fromPath) }
}
private struct ProjectUndoEntry {
    let project: ShowProject
    var recordedAudioRelinks: [RecordedAudioPathRelink] = []
}

@MainActor final class AppStore: ObservableObject {
    let workspace = WorkspaceLayoutStore()
    let interfacePerformance = InterfacePerformanceMonitor()
    let preferences: UserPreferencesStore
    @Published var documentSessionID = UUID() { didSet {
        guard documentSessionID != oldValue else { return }
        showShotDescriptionWorkspace = false
        clearTimelineShotSelection()
        hyperDeck.reset(configuration: hyperDeck.configuration, documentSessionID: documentSessionID)
        audioReferenceMatch.invalidate()
        referenceInspectionTask?.cancel(); referenceInspectionTask = nil
        referenceProxyInspectionTask?.cancel(); referenceProxyInspectionTask = nil
        proxyConversion?.cancel(); proxyConversion = nil; proxyCreating = false
    } }
    let setlistWaveforms = SetlistWaveformCache()
    let audioRecording = AudioRecordingState()
    let hyperDeck = HyperDeckStore()
    let audioReferenceMatch = AudioReferenceMatchState()
    @Published var project = ShowProject.blank() { didSet {
        if storingProjectConfiguration { return }
        if oldValue.id != project.id || oldValue.frameRate != project.frameRate { cameraChoices = []; cameraChoiceSelections = [:]; requestedShuttle = nil; requestedTimelineSeek = nil; if requestedRecording != nil { requestedRecording = nil }; latestRecordingCommandID = nil }
        if oldValue.id != project.id { documentSessionID = UUID() }
        if oldValue.id != project.id { selectedShotID = nil; requestedShuttle = nil; requestedTimelineSeek = nil }
        if oldValue.id != project.id { resetProjectProtectionSession() }
        presentationCache = nil; projectRevision &+= 1; pruneTimelineShotSelection(); playback.setRate(project.frameRate); cueSummary.setNext(nextShot); updateDocumentWindow()
    } }
    private(set) var projectRevision: UInt64 = 0
    private var presentationCache: ProjectPresentationCache?
    private var presentation: ProjectPresentationCache {
        if let presentationCache { return presentationCache }
        let cache = ProjectPresentationCache(project); presentationCache = cache; return cache
    }
    @Published var sceneID: UUID? { didSet { cueSummary.setNext(nextShot) } }
    /// Legacy inspectors edit one primary shot; timeline selection can contain
    /// several. Assigning the primary directly deliberately returns to a single
    /// selection, keeping older cue/source/project paths coherent.
    @Published var selectedShotID: UUID? { didSet {
        guard !updatingTimelineSelection else { return }
        preserveCueSelection = false
        let ids = selectedShotID.map { Set([$0]) } ?? []
        if selectedShotIDs != ids { selectedShotIDs = ids }
    } }
    @Published private(set) var selectedShotIDs: Set<UUID> = []
    private var updatingTimelineSelection = false
    private var preserveCueSelection = false
    @Published var selectedSourceID = 1
    let playback = PlaybackState()
    let cueSummary = CueSummaryState()
    var frame: Int64 { get { playback.sample.frame } set { requestedTimelineSeek = nil; playback.setFrame(newValue) } }
    @Published var automationState = "Disarmed"
    @Published var clockState = "Internal clock"
    @Published var switcherConnectedSince: Date?
    // Read by the status panel at 1 Hz; polling must not invalidate every view.
    var switcherLastUpdated: Date?
    @Published var switcherError: String?
    @Published var showSwitcherControl = false
    @Published var snapshot: ATEMSnapshot?
    @Published var activeShotIDs: Set<UUID> = []
    @Published var cameraChoices: [CameraChoiceRequest] = []
    @Published var cameraChoiceSelections: [UUID: Int] = [:]
    @Published var logs: [EventLog] = []
    @Published var layout = TimelineLayout.cameras { didSet { if layout != oldValue { projectConfigurationDidChange() } } }
    @Published var zoom = 65.0 { didSet { if zoom != oldValue { projectConfigurationDidChange() } } }
    @Published var showSettings = false
    @Published var monitorConfiguration = MonitorViewConfiguration.standard
    @Published var isProjectLocked = false
    @Published var showProjectProtection = false
    @Published var projectPasswordBusy = false
    @Published var projectProtectionMessage = ""
    var projectProtectionSession = UUID()
    @Published var settingsSection = SettingsSection.project
    @Published var showWorkspaceSettings = false
    @Published var showMarkerEditor = false
    @Published var showShotNameLists = false
    @Published var showShotDescriptionLists = false
    @Published var showShotDescriptionWorkspace = false
    @Published var descriptionWorkspaceMode: ShotDescriptionWorkspaceMode = .queue
    @Published var shotEditorRequest: ShotEditorRequest?
    @Published var showSetlistEditor = false
    @Published var setlistEditingSceneID: UUID?
    @Published var showUserPreferences = false
    @Published var editingMarkerID: UUID?
    @Published var editingMarkerSceneID: UUID?
    @Published var simulation = true { didSet { if simulation != oldValue { projectConfigurationDidChange() } } }
    @Published var playing = false
    @Published private(set) var playbackSpeed = 1.0
    @Published private(set) var basePlaybackSpeed = 1.0
    private var requestedShuttle: (id: UUID, rate: Double)?
    private var requestedTimelineSeek: (id: UUID, frame: Int64)?
    var timelineSeekPending: Bool { requestedTimelineSeek != nil }
    @Published var recording = false
    @Published private var requestedRecording: (id: UUID, confirmedState: Bool)?
    private var latestRecordingCommandID: UUID?
    /// REC reflects the engine's confirmed state; pending clicks are shown separately.
    var switcherRecordingActive: Bool { requestedRecording?.confirmedState ?? recording }
    var switcherRecordingPending: Bool { requestedRecording != nil }
    @Published var ltcActive = false
    @Published var ltcMonitoring = false
    @Published var ltcSignalPresent = false
    var receivedLTCFrame: Int64? { get { playback.sample.receivedLTCFrame } set { playback.setReceivedFrame(newValue) } }
    let audioMeter = AudioLevelState()
    var level: Float { get { audioMeter.level } set { if audioMeter.level != newValue { audioMeter.level = newValue } } }
    @Published var audioDevices: [AudioInputDevice] = []
    @Published var audioDeviceID: UInt32 = 0 { didSet { if audioDeviceID != oldValue { projectConfigurationDidChange() } } }
    @Published var audioChannel = 0 { didSet { if audioChannel != oldValue { projectConfigurationDidChange() } } }
    @Published var host = "192.168.10.240" { didSet { if host != oldValue { projectConfigurationDidChange() } } }
    @Published var busy = false
    @Published var errorMessage: String?
    @Published var documentURL: URL? { didSet { updateDocumentWindow() } }
    @Published var dirty = false { didSet { updateDocumentWindow() } }
    @Published var projectDocumentActivity: ProjectDocumentActivity = .idle
    @Published var projectDocumentMessage = ""
    @Published var projectDocumentBannerVisible = true
    private var documentOperationID = UUID()
    private var projectOpeningTask: Task<Void, Never>?
    @Published var language = "en" { didSet { if language != oldValue { projectConfigurationDidChange() } } }
    @Published var waveform: [Float] = []
    @Published var waveformDuration = 0.0
    @Published var mediaPlayer: AVPlayer? { didSet { if mediaPlayer !== oldValue { observeReferenceMediaPlayer() } } }
    let songAudioPlayback = SongAudioPlayback()
    @Published private(set) var songAudioImportingID: UUID?
    @Published private(set) var songAudioImportMessage = ""
    private var songAudioImportToken = UUID()
    private var songAudioInspector: (URL) async throws -> SongAudioFileInspection = { try await SongAudioFileInspection.inspect($0) }
    @Published var mediaDuration = 0.0
    @Published var mediaMessage = ""
    @Published var mediaInRange = false
    @Published var audioOutputs: [AudioOutputDevice] = []
    @Published var referenceAudioOutputUID = "" { didSet { if referenceAudioOutputUID != oldValue { applyReferenceAudioOutput(); projectConfigurationDidChange() } } }
    @Published var referenceAudioVolume = 1.0 { didSet { if referenceAudioVolume != oldValue { applyReferenceAudioOutput(); projectConfigurationDidChange() } } }
    @Published var mediaHasAudio: Bool?
    @Published var mediaAudioMessage = ""
    @Published var mediaMuted = true { didSet { if mediaMuted != oldValue { applyReferenceAudioOutput(); projectConfigurationDidChange() } } }
    @Published var mediaMetadata: ReferenceMediaMetadata?
    @Published var mediaNativePlayable = false
    @Published var mediaInspecting = false
    @Published var proxyCreating = false
    var proxyConversion: ReferenceProxyConverter?
    private var mediaPath: String?
    private var mediaSceneID: UUID?
    var referenceInspectionTask: Task<Void, Never>?
    var referenceProxyInspectionTask: Task<Void, Never>?
    private var mediaLoadToken = UUID() { didSet {
        referenceInspectionTask?.cancel(); referenceInspectionTask = nil
        referenceProxyInspectionTask?.cancel(); referenceProxyInspectionTask = nil
    } }
    var referenceMediaLoadIdentity: UUID { mediaLoadToken }
    private let waveformLoader = ReferenceWaveformLoader()
    private var waveformLoadToken = UUID()
    private var waveformPath: String?
    private var mediaItemObservation: ReferenceAudioPlayback.ReadinessObserver?
    let referenceAudioSynchronization = ReferenceAudioSynchronizationState()
    private var mediaSeekPending = false
    private var mediaDecoderSeekActive = false
    private var pendingMediaSeek: Double?
    private var pendingMediaSeekTimestamp = 0.0
    private var lastMediaCheck: Double = 0
    private var mediaUptime: () -> Double = { ProcessInfo.processInfo.systemUptime }
    private var mediaSynchronization = ReferenceMediaSynchronization()
    private var mediaLastPlaybackRate: Double?
    private var mediaLastRunning: Bool?
    private var mediaCommandedRate: Float?
    @Published var recoveryStatus: RecoverySaveStatus?
    @Published var networkAccess = NetworkAccessConfiguration() { didSet {
        guard networkAccess != oldValue else { return }; projectConfigurationDidChange(); remote?.updateAccess(networkAccess); osc?.updateAccess(networkAccess); refreshDirectorURL()
    } }
    @Published var remoteEnabled = false
    @Published var remoteStatus = "Stopped"
    @Published var httpReady = false
    @Published var oscReady = false
    @Published var remotePort: UInt16 = 8088 { didSet { if remotePort != oldValue { projectConfigurationDidChange() } } }
    @Published var oscPort: UInt16 = 9000 { didSet { if oscPort != oldValue { projectConfigurationDidChange() } } }
    @Published var midiEnabled = false
    @Published var remoteURL = ""
    @Published var remoteToken = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased() { didSet { if remoteToken != oldValue { projectConfigurationDidChange() } } }
    let capturePreview = CapturePreviewState()
    var captureImage: CGImage? { get { capturePreview.image } set { capturePreview.image = newValue } }
    @Published var captureActive = false
    @Published var captureDevices: [CaptureDevice] = []
    @Published var captureDeviceIndex = 0 { didSet { if captureDeviceIndex != oldValue { projectConfigurationDidChange() } } }
    @Published var captureConnection = CaptureConnection.sdi { didSet { if captureConnection != oldValue { projectConfigurationDidChange() } } }
    @Published var captureMode: UInt32 = 0x48703235 { didSet { if captureMode != oldValue { projectConfigurationDidChange() } } }
    @Published var captureSourceID = "" { didSet { if captureSourceID != oldValue { projectConfigurationDidChange() } } }
    @Published var captureSources: [CaptureSourceDevice] = []
    @Published var captureBusy = false
    @Published var captureAudioDevices: [CaptureAudioDevice] = []
    @Published var captureAudioDeviceID = "" { didSet { if captureAudioDeviceID != oldValue { projectConfigurationDidChange() } } }
    @Published var captureRecordingStatus = CaptureRecordingStatus()
    @Published var captureRecordingBusy = false
    @Published var mainWindowMaximized = false
    private var windowFrameBeforeMaximize: NSRect?
    private var captureGeneration = UUID()
    private var recordingGeneration = UUID()
    var captureRecordingNeedsFinish: Bool { capture.recordingStatus.isActive }
    var captureHasAudio: Bool { captureSources.first(where: { $0.id == captureSourceID })?.backend == .deckLink || !captureAudioDeviceID.isEmpty }
    var captureRecordingIncludesAudio: Bool { captureHasAudio && captureRecordingOptions.audioChannels != .none }
    var canStartCaptureRecording: Bool { captureActive && !captureBusy && !captureRecordingBusy && !captureRecordingStatus.isActive }

    var translations: [String: String] = [:] { didSet { if translations != oldValue { translationRevision &+= 1 } } }
    private(set) var translationRevision: UInt64 = 0
    weak var mainWindow: NSWindow?
    func minimizeWindow() {
        guard let window = mainWindow ?? NSApplication.shared.windows.first(where: { $0.title == "KosaEdit" && $0.isVisible }) ?? NSApplication.shared.keyWindow ?? NSApplication.shared.mainWindow else { errorMessage = tr("Main window is unavailable."); return }
        window.styleMask.insert(.miniaturizable)
        window.miniaturize(nil)
    }
    func maximizeWindow() {
        guard let window = mainWindow ?? NSApplication.shared.keyWindow, let screen = window.screen else { return }
        if mainWindowMaximized, let previous = windowFrameBeforeMaximize {
            window.setFrame(previous, display: true); mainWindowMaximized = false
        } else {
            windowFrameBeforeMaximize = window.frame
            window.setFrame(screen.visibleFrame, display: true); mainWindowMaximized = true
        }
    }
    func openManual(_ code: String) {
        guard let url = Bundle.main.url(forResource: "KosaEdit-Manual-\(code)", withExtension: "pdf", subdirectory: "Manuals") else { errorMessage = tr("The manual is not included in this build."); return }
        NSWorkspace.shared.open(url)
    }
    func openChangelog(_ code: String) {
        guard let url = Bundle.main.url(forResource: "KosaEdit-Changelog-\(code)", withExtension: "pdf", subdirectory: "Manuals") else { errorMessage = tr("The changelog is not included in this build."); return }
        NSWorkspace.shared.open(url)
    }
    func shutdown() {
        interfacePerformance.stop(); hyperDeck.disconnect(); audioReferenceMatch.invalidate()
        projectOpeningTask?.cancel(); referenceInspectionTask?.cancel(); referenceProxyInspectionTask?.cancel()
        stopAudioFileRecordings(); setlistWaveforms.cancel()
        persistProjectConfiguration(markDirty: false)
        rememberSession()
        conductor.disarm(); conductor.stop(); conductor.stopLTCMonitor()
        flushRecovery(); sessionJournal.flush()
        waveformLoadToken = UUID(); waveformLoader.cancel()
        proxyConversion?.cancel()
        remote?.stop(); osc?.stop(); midi?.stop()
        let controller = capture; captureQueue.async { controller.stop() }
    }
    func openCompanionGuide(_ code: String) {
        guard let url = Bundle.main.url(forResource: "KosaEdit-Companion-\(code)", withExtension: "pdf", subdirectory: "Manuals") else { errorMessage = tr("The guide is not included in this build."); return }
        NSWorkspace.shared.open(url)
    }
    func revealCompanionModule() {
        guard let root = Bundle.main.resourceURL else { return }
        let url = root.appendingPathComponent("Companion/companion-module-kosaedit-control-0.4.0.tgz")
        guard FileManager.default.fileExists(atPath: url.path) else { errorMessage = tr("The Companion module is not included in this build."); return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
    private lazy var conductorUpdates = LatestValueDelivery<ConductorUpdate> { [weak self] in self?.receive($0) }
    private lazy var meterUpdates = LatestValueDelivery<Float>(minimumInterval: 1.0 / 30) { [weak self] value in
        guard let self, abs(self.level - value) > 0.002 else { return }; self.level = value
    }
    private lazy var captureUpdates = LatestValueDelivery<(UUID, CGImage)>(minimumInterval: 1.0 / 25) { [weak self] token, image in
        guard let self, self.captureGeneration == token, self.captureActive || self.captureBusy else { return }
        self.captureImage = image
    }
    var conductor: Conductor!
    private var undoHistory: [ProjectUndoEntry] = []
    private var redoHistory: [ProjectUndoEntry] = []
    private var remote: RemoteServer?
    private var osc: OSCReceiver?
    private var midi: MIDIController?
    private let capture = UnifiedCaptureController()
    private let captureQueue = DispatchQueue(label: "pl.kosa.capture.control")
    private var networkGeneration = UUID()
    private var lastRemotePublish = -Double.infinity
    private let remoteStateEncoder = RemoteStateEncoder()
    private let companionDescriptionProjection = CompanionDescriptionProjection()
    private let recoveryURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(Bundle.main.bundleIdentifier ?? "KosaEdit-local")-recovery.kosaedit")
    var projectHistoryDirectory: URL {
        if Bundle.main.bundleIdentifier?.contains(".tests.") == true {
            return Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("ProjectHistory", isDirectory: true)
        }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "KosaEdit-local", isDirectory: true)
            .appendingPathComponent("ProjectHistory", isDirectory: true)
    }
    private lazy var recoveryWriter = ProjectRecoveryWriter(url: recoveryURL, historyDirectory: projectHistoryDirectory) { [weak self] status in
        DispatchQueue.main.async {
            guard let self, self.project.id == status.projectID else { return }
            self.recoveryStatus = status
            if let error = status.error { self.log("Recovery save failed: " + error) }
        }
    }
    private var recoverableURL: URL {
        if FileManager.default.fileExists(atPath: recoveryURL.path) { return recoveryURL }
        if Bundle.main.bundleIdentifier == "pl.kosa.KosaEdit" { return FileManager.default.temporaryDirectory.appendingPathComponent("KosaEdit-recovery.kosaedit") }
        return recoveryURL
    }

    private var restoringProjectConfiguration = true
    private var storingProjectConfiguration = false
    private var projectConfigurationWork: DispatchWorkItem?
    private var configurationSubscriptions: Set<AnyCancellable> = []
    private var viewOptionsObserver: NSObjectProtocol?
    private var windowGeometryObservers: [NSObjectProtocol] = []
    private var rememberedAudioUID = ""
    private var rememberedAudioName = ""
    private var rememberedCaptureName = ""
    private var restoredWindowProjectID: UUID?
    private var lastKnownProjectConfiguration: ProjectApplicationConfiguration?
    private var startupHandled = false
    init(preferences: UserPreferencesStore? = nil, initialProject: ShowProject? = nil) {
        self.preferences = preferences ?? UserPreferencesStore()
        if let initialProject { project = initialProject }
        language = self.preferences.configuration.language
        sceneID = project.scenes.first?.id
        frame = project.scenes.first?.startFrame ?? 0
        cueSummary.setNext(nextShot)
        conductor = Conductor(project: project, documentSessionID: documentSessionID)
        conductor.setSimulation(simulation)
        let updates = conductorUpdates, levels = meterUpdates
        conductor.onUpdate = { updates.submit($0) }
        conductor.onLog = { [weak self] text in DispatchQueue.main.async { self?.log(text) } }
        conductor.onLevel = { levels.submit($0) }
        let receiveRecording: (UUID?, UUID, UUID?, SwitcherRoute, UInt64, ATEMInput?, Int64, Int64) -> Void = { [weak self] sessionID, projectID, sceneID, route, input, descriptor, start, duration in
            DispatchQueue.main.async {
                guard let self, sessionID == nil || sessionID == self.documentSessionID else { return }
                self.recordShot(projectID: projectID, sceneID: sceneID, route: route, input: input, start: start, duration: duration, inputDescriptor: descriptor)
            }
        }
        conductor.onSessionSourceRecord = receiveRecording
        conductor.onSessionRecord = { sessionID, projectID, sceneID, route, input, start, duration in
            receiveRecording(sessionID, projectID, sceneID, route, input, nil, start, duration)
        }
        configureAudioRecording()
        MediaToolLocator.initializeTrustedPaths()
        refreshAudio(); refreshAudioOutputs(); loadTranslations()
        if AVCaptureDevice.authorizationStatus(for: .audio) == .authorized, !audioDevices.isEmpty { startLTCMonitoring() }
        songAudioPlayback.onPrepared = { [weak self] in self?.applyReferenceAudioOutput(); self?.syncMedia() }
        songAudioPlayback.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &configurationSubscriptions)
        installProjectConfigurationObservers()
        hyperDeck.reset(configuration: hyperDeck.configuration, documentSessionID: documentSessionID)
        hyperDeck.onConfigurationChanged = { [weak self] in self?.projectConfigurationDidChange() }
        playback.$sample.sink { [weak self] sample in
            guard let self else { return }
            self.hyperDeck.updateTimeline(.init(frame: sample.frame, rate: sample.rate, running: sample.running,
                speed: sample.playbackSpeed, sampledAt: sample.sampledAt, documentSessionID: self.documentSessionID))
        }.store(in: &configurationSubscriptions)
        restoringProjectConfiguration = false
        lastKnownProjectConfiguration = currentProjectConfiguration()
        log("Welcome to KosaEdit · 10 cameras · empty setlist · rehearsal outputs.")
    }
    deinit {
        projectOpeningTask?.cancel()
        referenceInspectionTask?.cancel(); referenceProxyInspectionTask?.cancel()
        projectConfigurationWork?.cancel()
        if let viewOptionsObserver { NotificationCenter.default.removeObserver(viewOptionsObserver) }
        for observer in windowGeometryObservers { NotificationCenter.default.removeObserver(observer) }
    }
    func tr(_ key: String) -> String { translations[key] ?? key }
    func loadTranslations() {
        preferences.update { $0.language = language }
        if let url = AppResources.url(language, extension: "json"), let data = try? Data(contentsOf: url), let map = try? JSONDecoder().decode([String: String].self, from: data) { translations = map }
        objectWillChange.send()
    }
    var scene: ShowScene? { sceneID.flatMap { presentation.scenes[$0] } }
    var shots: [Shot] { sceneID.map { presentation.shots(in: $0) } ?? [] }
    var allShots: [Shot] { presentation.allShots }
    var sortedMarkers: [TimelineMarker] { sceneID.map { presentation.markers(in: $0) } ?? [] }
    var selectedShot: Shot? {
        guard let selectedShotID else { return nil }
        if let current = presentation.shot(id: selectedShotID, sceneID: sceneID) { return current }
        return preserveCueSelection ? presentation.shot(id: selectedShotID) : nil
    }
    var selectedSource: CameraSource? { source(selectedSourceID) }
    var onAirSource: CameraSource? { guard let input = snapshot?.program.first else { return nil }; return presentation.sourcesByInput[input] }
    var nextShot: Shot? { presentation.nextProgramShot(sceneID: sceneID, after: frame).map(displayedShot) }
    var currentProgramShot: Shot? { activeShotIDs.lazy.compactMap { self.presentation.shot(id: $0, sceneID: self.sceneID) }.first { $0.route == .init() } }
    func upcomingShots(sourceID: Int? = nil, limit: Int = 25) -> [Shot] {
        guard limit > 0 else { return [] }
        // The scene index contains both possible cameras. Overfetch only the
        // bounded number that live choices/tallies can exclude, then apply the
        // result limit after filtering. Ordinary queries retain the cached
        // binary-search path instead of scanning the song to fill a short list.
        let extra = cameraChoiceSelections.count + activeShotIDs.count
        let expandedLimit = limit.addingReportingOverflow(extra)
        let candidateLimit = sourceID == nil ? limit : (expandedLimit.overflow ? Int.max : expandedLimit.partialValue)
        let displayed = presentation.upcomingShots(sceneID: sceneID, sourceID: sourceID, after: frame, activeIDs: activeShotIDs, limit: candidateLimit).compactMap { shot -> Shot? in
            let displayed = displayedShot(shot)
            if let sourceID, displayed.sourceID != sourceID, (activeShotIDs.contains(shot.id) || cameraChoiceSelections[shot.id] != nil) { return nil }
            return displayed
        }
        return Array(displayed.prefix(limit))
    }
    func displayedShot(_ shot: Shot) -> Shot {
        var displayed = shot
        if let selected = cameraChoiceSelections[shot.id], selected == shot.sourceID || selected == shot.alternativeSourceID,
                source(selected) != nil { displayed.sourceID = selected }
        else if activeShotIDs.contains(shot.id), let alternative = shot.alternativeSourceID,
                let input = snapshot?.input(on: shot.route), let source = source(alternative),
                simulation || snapshot?.connected == true, input == source.inputID {
            displayed.sourceID = alternative
        }
        return displayed
    }
    var currentMarker: TimelineMarker? { presentation.currentMarker(sceneID: sceneID, at: frame) }
    var nextMarker: TimelineMarker? { presentation.nextMarker(sceneID: sceneID, after: frame) }
    var validation: [ProjectValidationIssue] { presentation.validation }
    var isArmed: Bool { automationState == "Armed" }
    var canEdit: Bool { !isProjectLocked && projectDocumentActivity != .opening && (!isArmed || project.settings.editWhileArmed) }
    func source(_ id: Int) -> CameraSource? { presentation.sources[id] }
    func scheduledShot(_ id: UUID, sceneID: UUID?) -> Shot? { presentation.shot(id: id, sceneID: sceneID) }
    func ownerSceneID(forShotID id: UUID) -> UUID? { presentation.sceneID(forShotID: id, hint: sceneID) }
    func tc(_ frame: Int64) -> String { Timecode.format(frame, rate: project.frameRate) }
    lazy var sessionJournal = SessionJournal(directory: projectHistoryDirectory.deletingLastPathComponent().appendingPathComponent("SessionLogs", isDirectory: true))
    func log(_ message: String) {
        sessionJournal.record(message, secrets: [remoteToken, networkAccess.directorToken, networkAccess.companionToken] + networkAccess.operatorGrants.map(\.token))
        logs.insert(.init(text: message), at: 0); if logs.count > 150 { logs.removeLast(logs.count - 150) } }

    func mutate(recordedAudioRelinks: [RecordedAudioPathRelink] = [], _ body: (inout ShowProject) -> Void) {
        guard canEdit else { errorMessage = isProjectLocked ? tr("Unlock the project before editing.") : "Editing is locked while automation is armed. Disarm or allow live editing in Settings."; return }
        var candidate = project
        body(&candidate)
        let writing = candidate.shotDescriptionWorkspace
        if !writing.favorites.isEmpty || !writing.recents.isEmpty || !writing.reviewShotIDs.isEmpty {
            // A drag/trim usually has no review flags to prune. Avoid building
            // another complete timeline ID set for that common case.
            let shotIDs: Set<UUID> = writing.reviewShotIDs.isEmpty ? [] : Set(candidate.scenes.lazy.flatMap(\.shots).map(\.id))
            candidate.shotDescriptionWorkspace = ShotDescriptionWorkspaceCatalog.pruningReferences(writing,
                cameraIDs: Set(candidate.sources.map(\.id)), shotIDs: shotIDs)
        }
        guard candidate != project else { return }
        undoHistory.append(.init(project: project, recordedAudioRelinks: recordedAudioRelinks)); if undoHistory.count > 80 { undoHistory.removeFirst() }; redoHistory.removeAll()
        project = candidate; changed()
    }
    func changed() { if !dirty { dirty = true }; conductor.update(project, sceneID: sceneID, documentSessionID: documentSessionID); recoveryWriter.submit(project) }
    private func metadataChanged() { if !dirty { dirty = true }; recoveryWriter.submit(project) }
    private func commitMetadata(_ candidate: ShowProject) {
        guard candidate != project else { return }
        undoHistory.append(.init(project: project)); if undoHistory.count > 80 { undoHistory.removeFirst() }; redoHistory.removeAll()
        project = candidate; metadataChanged()
    }
    /// Workflow callers pass an immutable draft and its document identity. This
    /// gateway deliberately accepts presentation changes only: a text operation
    /// cannot accidentally send output commands or reload reference media.
    @discardableResult func commitShotDescriptionMetadata(_ candidate: ShowProject, expectedProjectID: UUID,
                                                         expectedDocumentSessionID: UUID) -> Bool {
        guard canEdit, !projectDocumentActivity.isBusy, project.id == expectedProjectID,
              documentSessionID == expectedDocumentSessionID,
              candidate.id == project.id, presentationMetadataOnlyChange(candidate) else { return false }
        for scene in candidate.scenes {
            for shot in scene.shots where !canEditTimelineShot(shot) {
                guard scheduledShot(shot.id, sceneID: scene.id) == shot else { return false }
            }
        }
        commitMetadata(candidate)
        return true
    }
    func commitTimelineLaneConfiguration(_ value: TimelineLaneConfiguration) {
        guard canEdit else { return }
        var candidate = project; candidate.timelineLanes = value; commitMetadata(candidate)
    }
    /// Camera labels are metadata; committing them never reconfigures live outputs.
    @discardableResult func mutateSourceName(_ id: Int, to proposed: String) -> Bool {
        guard !isProjectLocked else { errorMessage = tr("Unlock the project before editing."); return false }
        do {
            let candidate = try SourceEditing.renaming(id, to: proposed, in: project)
            commitMetadata(candidate)
            return true
        } catch { errorMessage = tr(error.localizedDescription); return false }
    }
    /// REC cue labels are safe metadata, including while outputs are armed.
    /// Validate the originating project and optionally the draft's old value
    /// before committing one Undo entry without touching live show control.
    @discardableResult func updateSourceDefaultShotTitle(_ id: Int, to proposed: String, projectID: UUID, expectedTitle: String? = nil) -> Bool {
        guard project.id == projectID, !projectDocumentActivity.isBusy else {
            errorMessage = tr("The project changed or is busy. Reopen the default shot name editor."); return false
        }
        guard !isProjectLocked else { errorMessage = tr("Unlock the project before editing."); return false }
        guard let current = source(id) else { errorMessage = tr(SourceEditingError.missingSource.localizedDescription); return false }
        guard expectedTitle == nil || current.defaultShotTitle == expectedTitle else {
            errorMessage = tr("The camera's default shot name changed. Reopen the editor."); return false
        }
        do {
            let candidate = try SourceEditing.settingDefaultShotTitle(id, to: proposed, in: project)
            commitMetadata(candidate)
            return true
        } catch { errorMessage = tr(error.localizedDescription); return false }
    }
    private func sourceNamesOnlyChange(_ candidate: ShowProject) -> Bool {
        guard candidate.sources.count == project.sources.count else { return false }
        var normalized = candidate
        normalized.applicationSettings = project.applicationSettings
        for index in normalized.sources.indices {
            guard normalized.sources[index].id == project.sources[index].id else { return false }
            normalized.sources[index].name = project.sources[index].name
            normalized.sources[index].defaultShotTitle = project.sources[index].defaultShotTitle
        }
        return normalized == project
    }
    /// Display labels and palettes do not change the conductor's timing or
    /// reference media. Only camera-label history bypasses the armed edit lock.
    private func presentationMetadataOnlyChange(_ candidate: ShowProject) -> Bool {
        guard candidate.sources.count == project.sources.count,
              candidate.scenes.count == project.scenes.count else { return false }
        var normalized = candidate
        normalized.applicationSettings = project.applicationSettings
        normalized.timelineLanes = project.timelineLanes
        // History keeps current protection; password changes must not cause
        // metadata Undo/Redo to reconfigure timing or reload reference media.
        normalized.editProtection = project.editProtection
        normalized.shotNameLists = project.shotNameLists
        normalized.shotDescriptionLists = project.shotDescriptionLists
        normalized.shotDescriptionWorkspace = project.shotDescriptionWorkspace
        for index in normalized.sources.indices {
            guard normalized.sources[index].id == project.sources[index].id else { return false }
            normalized.sources[index].name = project.sources[index].name
            normalized.sources[index].defaultShotTitle = project.sources[index].defaultShotTitle
        }
        for sceneIndex in normalized.scenes.indices {
            guard normalized.scenes[sceneIndex].id == project.scenes[sceneIndex].id,
                  normalized.scenes[sceneIndex].shots.count == project.scenes[sceneIndex].shots.count else { return false }
            for shotIndex in normalized.scenes[sceneIndex].shots.indices {
                guard normalized.scenes[sceneIndex].shots[shotIndex].id == project.scenes[sceneIndex].shots[shotIndex].id else { return false }
                normalized.scenes[sceneIndex].shots[shotIndex].title = project.scenes[sceneIndex].shots[shotIndex].title
                normalized.scenes[sceneIndex].shots[shotIndex].notes = project.scenes[sceneIndex].shots[shotIndex].notes
            }
        }
        return normalized == project
    }
    func flushRecovery() { recoveryWriter.flush() }
    func restoreSelectionAfterHistoryChange() {
        if !project.scenes.contains(where: { $0.id == sceneID }) { sceneID = project.scenes.first?.id }
        pruneTimelineShotSelection()
        if let selectedShotID, let shot = presentation.shot(id: selectedShotID) { selectedSourceID = shot.sourceID }
        if source(selectedSourceID) == nil { selectedSourceID = project.sources.first?.id ?? 0 }
    }
    func undo() {
        guard !isProjectLocked, let entry = undoHistory.last else { return }
        let previous = entry.project
        guard canEdit || sourceNamesOnlyChange(previous) else { return }
        guard entry.recordedAudioRelinks.isEmpty || !audioRecording.placementBusy else { return }
        let metadata = presentationMetadataOnlyChange(previous)
        undoHistory.removeLast()
        let current = project
        var restored = previous; restored.applicationSettings = project.applicationSettings; restored.editProtection = project.editProtection
        project = restored; restoreSelectionAfterHistoryChange()
        let applied = audioRecording.relinkArchivedPaths(entry.recordedAudioRelinks)
        redoHistory.append(.init(project: current, recordedAudioRelinks: applied.map(\.reversed)))
        if metadata { metadataChanged() }
        else { changed(); loadMedia() }
        if !applied.isEmpty { persistProjectConfiguration(markDirty: false) }
    }
    func redo() {
        guard !isProjectLocked, let entry = redoHistory.last else { return }
        let next = entry.project
        guard canEdit || sourceNamesOnlyChange(next) else { return }
        guard entry.recordedAudioRelinks.isEmpty || !audioRecording.placementBusy else { return }
        let metadata = presentationMetadataOnlyChange(next)
        redoHistory.removeLast()
        let current = project
        var restored = next; restored.applicationSettings = project.applicationSettings; restored.editProtection = project.editProtection
        project = restored; restoreSelectionAfterHistoryChange()
        let applied = audioRecording.relinkArchivedPaths(entry.recordedAudioRelinks)
        undoHistory.append(.init(project: current, recordedAudioRelinks: applied.map(\.reversed)))
        if metadata { metadataChanged() }
        else { changed(); loadMedia() }
        if !applied.isEmpty { persistProjectConfiguration(markDirty: false) }
    }
    func updateShot(_ shot: Shot) {
        guard canEdit, let ownerID = presentation.sceneID(forShotID: shot.id, hint: sceneID),
              let scene = presentation.scenes[ownerID], let previous = presentation.shot(id: shot.id, sceneID: ownerID) else { return }
        guard canEditTimelineShot(previous), canEditTimelineShot(shot) else { return }
        var sameDuration = shot; sameDuration.durationFrames = previous.durationFrames
        if shot.durationFrames != previous.durationFrames, sameDuration == previous {
            updateShotDuration(shot.durationFrames, shotID: shot.id, sceneID: ownerID, projectID: project.id)
            return
        }
        var changed = shot
        if changed.route.kind != .program { changed.transition = .cut; changed.alternativeSourceID = nil }
        if changed.alternativeSourceID == changed.sourceID { changed.alternativeSourceID = nil }
        if previous.startFrame != changed.startFrame || previous.durationFrames != changed.durationFrames || previous.route != changed.route {
            let bounds = scene.startFrame..<(scene.startFrame + scene.durationFrames)
            changed.durationFrames = max(1, min(scene.durationFrames, changed.durationFrames))
            changed.startFrame = max(bounds.lowerBound, min(bounds.upperBound - changed.durationFrames, changed.startFrame))
            let neighbours = project.settings.autoScene ? project.scenes.flatMap(\.shots) : scene.shots
            let fitted: Shot?
            if previous.startFrame == changed.startFrame && previous.route == changed.route {
                fitted = TimelineEditing.resizeEnd(changed, to: changed.endFrame, within: bounds, neighbours: neighbours)
            } else { fitted = TimelineEditing.move(changed, to: changed.startFrame, within: bounds, neighbours: neighbours) }
            guard let fitted else { errorMessage = tr("There is no free space for this shot on the selected output."); return }
            changed = fitted
        }
        mutate { p in guard let i = p.scenes.firstIndex(where: { $0.id == ownerID }), let j = p.scenes[i].shots.firstIndex(where: { $0.id == shot.id }) else { return }; p.scenes[i].shots[j] = changed }
    }
    func deleteShot() { deleteTimelineSelection() }
    /// Selection never changes playback, the current song, or document history.
    func setTimelineShotSelection(_ ids: Set<UUID>, primaryID: UUID? = nil) {
        let valid = Set(ids.filter { selectedTimelineShot($0) != nil })
        let primary = primaryID.flatMap { valid.contains($0) ? $0 : nil }
            ?? selectedShotID.flatMap { valid.contains($0) ? $0 : nil }
            ?? valid.min { lhs, rhs in
                guard let left = selectedTimelineShot(lhs), let right = selectedTimelineShot(rhs) else { return lhs.uuidString < rhs.uuidString }
                if left.startFrame != right.startFrame { return left.startFrame < right.startFrame }
                return lhs.uuidString < rhs.uuidString
            }
        updatingTimelineSelection = true
        defer { updatingTimelineSelection = false }
        if selectedShotIDs != valid { selectedShotIDs = valid }
        if selectedShotID != primary { selectedShotID = primary }
        preserveCueSelection = primary != nil
        if let primary, let shot = selectedTimelineShot(primary) { selectedSourceID = shot.sourceID }
    }
    func clearTimelineShotSelection() { setTimelineShotSelection([]) }
    private func selectedTimelineShot(_ id: UUID) -> Shot? {
        // Keep ordinary edits on the existing song index; the complete-show
        // dictionary is needed only for an explicit selection in other songs.
        presentation.shot(id: id, sceneID: sceneID) ?? presentation.shot(id: id)
    }
    private func pruneTimelineShotSelection() {
        guard !selectedShotIDs.isEmpty || selectedShotID != nil else { return }
        var ids = selectedShotIDs
        if let selectedShotID { ids.insert(selectedShotID) }
        let valid = Set(ids.filter { selectedTimelineShot($0) != nil })
        guard valid != selectedShotIDs || selectedShotID.map({ !valid.contains($0) }) == true else { return }
        setTimelineShotSelection(valid)
    }
    /// One project mutation means one Undo, independent of route, camera, song,
    /// or the live cursor changing after a multi-selection was made.
    @discardableResult func deleteTimelineSelection() -> Bool {
        guard canEdit else { return false }
        var ids = selectedShotIDs
        if let selectedShotID { ids.insert(selectedShotID) }
        ids = Set(ids.filter { selectedTimelineShot($0) != nil })
        guard !ids.isEmpty, ids.compactMap({ selectedTimelineShot($0) }).allSatisfy(canEditTimelineShot) else { return false }
        mutate { p in
            for i in p.scenes.indices { p.scenes[i].shots.removeAll { ids.contains($0.id) } }
        }
        clearTimelineShotSelection()
        return true
    }
    func openShotNameLists() { showShotNameLists = true }
    func saveShotNameLists(_ lists: [ShotNameList], expectedProjectID: UUID, expectedLists: [ShotNameList]) throws {
        guard canEdit, project.id == expectedProjectID, project.shotNameLists == expectedLists else {
            throw ProjectIOError.invalid("The project changed or editing is locked. Reopen the shot-name lists.")
        }
        let normalized = try ShotNameCatalog.validated(lists, cameraIDs: Set(project.sources.map(\.id)))
        guard normalized != project.shotNameLists else { return }
        var candidate = project; candidate.shotNameLists = normalized; commitMetadata(candidate)
    }
    func openShotDescriptionLists() { showShotDescriptionLists = true }
    func saveShotDescriptionLists(_ lists: [ShotDescriptionList], expectedProjectID: UUID,
                                  expectedLists: [ShotDescriptionList], expectedDocumentSessionID: UUID? = nil) throws {
        guard canEdit, project.id == expectedProjectID, project.shotDescriptionLists == expectedLists,
              expectedDocumentSessionID.map({ $0 == documentSessionID }) ?? true else {
            throw ProjectIOError.invalid("The project changed or editing is locked. Reopen the shot-description lists.")
        }
        let normalized = try ShotDescriptionCatalog.validated(lists, cameraIDs: Set(project.sources.map(\.id)))
        guard normalized != project.shotDescriptionLists else { return }
        var candidate = project; candidate.shotDescriptionLists = normalized; commitMetadata(candidate)
    }
    @discardableResult func updateShotTitle(_ title: String, shotID: UUID, sceneID: UUID, projectID: UUID,
                                           expectedTitle: String? = nil, expectedSourceID: Int? = nil) -> Bool {
        guard canEdit, project.id == projectID,
              let sceneIndex = project.scenes.firstIndex(where: { $0.id == sceneID }),
              let shotIndex = project.scenes[sceneIndex].shots.firstIndex(where: { $0.id == shotID }) else { return false }
        let shot = project.scenes[sceneIndex].shots[shotIndex]
        guard canEditTimelineShot(shot) else { return false }
        guard expectedTitle.map({ $0 == shot.title }) ?? true,
              expectedSourceID.map({ $0 == shot.sourceID }) ?? true else { return false }
        guard shot.title != title else { return true }
        var candidate = project; candidate.scenes[sceneIndex].shots[shotIndex].title = title; commitMetadata(candidate)
        return true
    }
    /// A name/description pair is a single presentation edit. Remote commands
    /// and clipboard actions share permission, document and compare-and-set
    /// checks without resetting the conductor or reference playback.
    @discardableResult func updateShotText(_ title: String?, notes: String?, shotID: UUID,
                                          sceneID: UUID, projectID: UUID,
                                          expectedTitle: String? = nil, expectedNotes: String? = nil,
                                          expectedDocumentSessionID: UUID? = nil) -> Bool {
        guard title != nil || notes != nil, canEdit, project.id == projectID,
              expectedDocumentSessionID.map({ $0 == documentSessionID }) ?? true,
              let sceneIndex = project.scenes.firstIndex(where: { $0.id == sceneID }),
              let shotIndex = project.scenes[sceneIndex].shots.firstIndex(where: { $0.id == shotID }) else { return false }
        let shot = project.scenes[sceneIndex].shots[shotIndex]
        guard canEditTimelineShot(shot) else { return false }
        guard expectedTitle.map({ $0 == shot.title }) ?? true,
              expectedNotes.map({ $0 == shot.notes }) ?? true,
              title.map({ $0.utf8.count <= 65_536 }) ?? true,
              notes.map({ $0.utf8.count <= 65_536 }) ?? true else { return false }
        var candidate = project
        if let title { candidate.scenes[sceneIndex].shots[shotIndex].title = title }
        if let notes { candidate.scenes[sceneIndex].shots[shotIndex].notes = notes }
        commitMetadata(candidate)
        return true
    }
    func duplicateShot() {
        guard var shot = selectedShot, let ownerID = presentation.sceneID(forShotID: shot.id, hint: sceneID) else { return }
        shot.id = UUID(); shot.startFrame = shot.endFrame; addShot(shot, sceneID: ownerID)
    }
    @discardableResult func updateShotNotes(_ notes: String, shotID: UUID, sceneID: UUID, projectID: UUID,
                                           expectedNotes: String? = nil, expectedSourceID: Int? = nil,
                                           expectedDocumentSessionID: UUID? = nil) -> Bool {
        guard canEdit, project.id == projectID,
              expectedDocumentSessionID.map({ $0 == documentSessionID }) ?? true,
              let sceneIndex = project.scenes.firstIndex(where: { $0.id == sceneID }),
              let shotIndex = project.scenes[sceneIndex].shots.firstIndex(where: { $0.id == shotID }) else { return false }
        let shot = project.scenes[sceneIndex].shots[shotIndex]
        guard canEditTimelineShot(shot) else { return false }
        guard expectedNotes.map({ $0 == shot.notes }) ?? true,
              expectedSourceID.map({ $0 == shot.sourceID }) ?? true else { return false }
        guard notes.utf8.count <= 65_536 else { errorMessage = tr("Shot notes are too long."); return false }
        guard shot.notes != notes else { return true }
        var candidate = project; candidate.scenes[sceneIndex].shots[shotIndex].notes = notes
        commitMetadata(candidate); return true
    }
    func addShot(_ supplied: Shot? = nil, sceneID targetSceneID: UUID? = nil) {
        guard canEdit else { return }
        guard let ownerID = targetSceneID ?? sceneID, let scene = presentation.scenes[ownerID] else { return }
        let proposed: Shot
        if let supplied { proposed = supplied }
        else {
            let start = max(scene.startFrame, frame), dayEnd = project.frameRate.framesPerDay
            guard start < dayEnd else { errorMessage = tr("Use a start time inside the song and a positive duration."); return }
            let duration = min(dayEnd - start, max(1, Int64((project.frameRate.actual * preferences.configuration.newShotSeconds).rounded())))
            proposed = Shot(sourceID: selectedSourceID, startFrame: start, durationFrames: duration, transitionFrames: project.frameRate.nominal, title: "New shot", notes: "")
        }
        guard canEditTimelineShot(proposed) else { errorMessage = tr("Timeline lane locked"); return }
        guard source(proposed.sourceID) != nil else { errorMessage = tr("Add a camera before adding a shot."); return }
        let neighbours = project.settings.autoScene ? project.scenes.flatMap(\.shots) : scene.shots
        guard let shot = TimelineEditing.move(proposed, to: proposed.startFrame, within: scene.startFrame..<project.frameRate.framesPerDay, neighbours: neighbours) else { errorMessage = tr("There is no free space for this shot on the selected output."); return }
        let keepCueSelection = preserveCueSelection || ownerID != sceneID
        mutate { p in guard let i = p.scenes.firstIndex(where: { $0.id == ownerID }) else { return }; p.scenes[i].shots.append(shot); p.scenes[i].durationFrames = max(p.scenes[i].durationFrames, shot.endFrame - p.scenes[i].startFrame) }
        if keepCueSelection { selectCue(shot.id) } else { selectedShotID = shot.id }
    }
    func shiftShot(_ id: UUID, by delta: Int64, resize: Bool = false) {
        guard var shot = shots.first(where: { $0.id == id }), let scene = scene else { return }
        if resize { shot.durationFrames = max(1, shot.durationFrames + delta) }
        else { shot.startFrame = max(scene.startFrame, shot.startFrame + delta) }
        updateShot(shot)
    }
    func addMarker() {
        guard canEdit, let scene else { return }
        let marker = TimelineMarker(frame: max(scene.startFrame, min(scene.startFrame + scene.durationFrames - 1, frame)), title: "Marker \(scene.markers.count + 1)")
        mutate { p in guard let i = p.scenes.firstIndex(where: { $0.id == scene.id }) else { return }; p.scenes[i].markers.append(marker) }
        editMarker(marker.id, sceneID: scene.id)
    }
    func addScene() {
        let start = (project.scenes.last.map { $0.startFrame + $0.durationFrames } ?? 90_000) + Int64(project.frameRate.nominal * 30)
        let scene = ShowScene(name: "Song \(project.scenes.count + 1)", startFrame: start, durationFrames: Int64(project.frameRate.nominal * 180))
        mutate { $0.scenes.append(scene) }; selectScene(scene.id)
    }
    func selectScene(_ id: UUID, seekToStart: Bool = true) {
        sceneID = id; selectedShotID = nil; waveform = []; conductor.update(project, sceneID: id, documentSessionID: documentSessionID)
        if seekToStart && !ltcActive && !playing, let scene = scene { seek(scene.startFrame) }
        loadMedia()
    }
    /// Cue-list selection is an editing context, independent of the live song.
    /// Only explicit Go to cue navigates the clock or updates its scene scope.
    func selectCue(_ id: UUID) {
        guard presentation.shot(id: id, sceneID: sceneID) != nil || presentation.shot(id: id) != nil else { return }
        selectedShotID = id; preserveCueSelection = true
    }
    func manualCamera(_ source: CameraSource) { guard project.settings.controlPermissions.permits(.init()) else { errorMessage = tr("This output is monitor-only. Enable it in Output control."); return }; selectedSourceID = source.id; conductor.manualSource(source) }
    func toggleArm() {
        if isArmed { conductor.disarm(); return }
        let errors = validation.filter { $0.severity == .error }
        guard errors.isEmpty else { errorMessage = "Resolve project errors before arming:\n" + errors.prefix(6).map(\.message).joined(separator: "\n"); return }
        if recording { requestRecording(false) }
        conductor.arm()
    }
    func disarm() { conductor.disarm() }
    func resume() { conductor.resume() }
    func keepInternal() { conductor.keepInternalClock() }
    var canAdjustPlaybackSpeed: Bool { !ltcActive && !recording }
    func setPlaybackSpeed(_ speed: Double) {
        guard canAdjustPlaybackSpeed, speed.isFinite else { return }
        requestedShuttle = nil; requestedTimelineSeek = nil
        conductor.setPlaybackSpeed(speed == 0 ? TimelinePlaybackSpeed.minimum : TimelinePlaybackSpeed.validSignedOrNormal(speed))
    }
    func shuttleTimeline(_ command: TimelineShuttleCommand) {
        guard canAdjustPlaybackSpeed else { return }
        requestedTimelineSeek = nil
        let current = requestedShuttle?.rate ?? basePlaybackSpeed
        let running = requestedShuttle.map { $0.rate != 0 } ?? playing
        let rate = TimelineShuttle.nextRate(command, currentRate: current, running: running)
        let id = UUID(); requestedShuttle = (id, rate)
        let timestamp = ProcessInfo.processInfo.systemUptime
        var sample = playback.sample
        let position = sample.visualFrame(at: timestamp)
        sample.frame = Int64(position.rounded(.down)); sample.visualPosition = position
        sample.sampledAt = timestamp; sample.running = rate != 0
        if rate != 0 { sample.playbackSpeed = rate; playbackSpeed = rate; basePlaybackSpeed = rate }
        playback.apply(sample); playing = rate != 0
        if command == .pause { conductor.pausePlayback(projectID: project.id, commandID: id) }
        else { conductor.shuttlePlayback(rate: rate, projectID: project.id, commandID: id) }
        syncMedia()
    }
    func beginSpeedNudge(faster: Bool, token: UUID) {
        guard canAdjustPlaybackSpeed else { return }
        let factor = 1 + (faster ? 1 : -1) * preferences.configuration.speedNudgePercent / 100
        requestedShuttle = nil; requestedTimelineSeek = nil
        conductor.beginTemporaryPlaybackSpeed(TimelinePlaybackSpeed.validSignedOrNormal(basePlaybackSpeed * factor), token: token, projectID: project.id)
    }
    func endSpeedNudge(token: UUID) { conductor.endTemporaryPlaybackSpeed(token: token) }
    func goToSelectedCue() {
        guard !ltcActive, !recording, let id = selectedShotID,
              let ownerID = presentation.sceneID(forShotID: id, hint: sceneID),
              let shot = presentation.shot(id: id, sceneID: ownerID) else { return }
        if ownerID != sceneID { selectScene(ownerID, seekToStart: false) }
        selectCue(id)
        seek(shot.startFrame)
    }
    func togglePlay() { if playing { stop(); return }; requestedShuttle = nil; requestedTimelineSeek = nil; conductor.play(); playing = true; playback.setRunning(true); syncMedia() }
    func stop() {
        requestedShuttle = nil; requestedTimelineSeek = nil; playing = false; playback.setRunning(false)
        let commandID: UUID?
        if recording || requestedRecording != nil {
            let id = UUID(); requestedRecording = (id, switcherRecordingActive); latestRecordingCommandID = id; recording = false; commandID = id
        } else { commandID = nil }
        conductor.stop(recordingCommandID: commandID)
        mediaPlayer?.pause(); mediaCommandedRate = 0; songAudioPlayback.stop()
    }
    func seek(_ value: Int64) {
        guard !ltcActive, !recording else { return }
        requestedShuttle = nil
        let frame = max(0, min(project.frameRate.framesPerDay - 1, value)), id = UUID()
        requestedTimelineSeek = (id, frame)
        var sample = playback.sample
        sample.frame = frame; sample.visualPosition = Double(frame); sample.sampledAt = ProcessInfo.processInfo.systemUptime
        playback.apply(sample)
        conductor.seek(frame, projectID: project.id, commandID: id)
        syncMedia(frame: frame, forceSeek: true)
    }
    func seekText(_ text: String) { do { seek(try Timecode.parse(text, rate: project.frameRate)) } catch { errorMessage = error.localizedDescription } }
    func toggleRecording() {
        guard recording || !isProjectLocked else { errorMessage = tr("Unlock the project before recording cue changes."); return }
        guard recording || !project.settings.rehearsalRoutes.isEmpty else { errorMessage = tr("Choose at least one output to record."); return }
        guard recording || !project.scenes.isEmpty else { errorMessage = tr("Add a song before recording switcher changes."); return }
        requestRecording(!recording)
        if recording && !playing && !ltcActive { playing = true; conductor.play() }
    }
    private func requestRecording(_ enabled: Bool) {
        let confirmed = switcherRecordingActive, id = UUID()
        requestedRecording = (id, confirmed); latestRecordingCommandID = id; recording = enabled
        conductor.setRecording(enabled, projectID: project.id, commandID: id)
    }
    private func recordShot(projectID: UUID, sceneID: UUID?, route: SwitcherRoute = .init(), input: UInt64, start: Int64, duration: Int64, inputDescriptor: ATEMInput? = nil) {
        guard project.id == projectID, canEdit, start >= 0, duration > 0,
              start <= Int64.max - duration, route.index >= 0, route.index < 64 else { return }
        let end = start + duration
        let targets = project.scenes.indices.filter { index in
            let scene = project.scenes[index]
            guard project.settings.autoScene || scene.id == sceneID,
                  scene.startFrame >= 0, scene.durationFrames > 0,
                  scene.startFrame <= Int64.max - scene.durationFrames else { return false }
            return max(start, scene.startFrame) < min(end, scene.startFrame + scene.durationFrames)
        }
        guard !targets.isEmpty else { return }
        // The interval carries its descriptor from the clock queue. A UI
        // snapshot can be coalesced or cleared before the final REC callback.
        let descriptor = inputDescriptor.flatMap { $0.id == input ? $0 : nil }
            ?? (snapshot?.connected == true ? snapshot?.inputs.first(where: { $0.id == input }) : nil)
        guard let resolution = RehearsalRecordingSource.resolve(inputID: input, descriptor: descriptor, sources: project.sources) else {
            log("Recorded input \(input) is unmapped. Add a source mapping."); return
        }
        let source = resolution.source
        let shot = Shot(sourceID: source.id, startFrame: start, durationFrames: duration, route: route, title: source.effectiveRecordingShotTitle, notes: "Recorded manual switch")
        var insertedID: UUID?
        mutate { project in
            if resolution.isNew { project.sources.append(source) }
            for index in targets {
                let scene = project.scenes[index], clipStart = max(start, scene.startFrame), clipEnd = min(end, scene.startFrame + scene.durationFrames)
                var clip = shot; clip.id = UUID(); clip.startFrame = clipStart; clip.durationFrames = clipEnd - clipStart
                project.scenes[index] = RehearsalRecording.inserting(clip, into: scene)
                if scene.id == self.sceneID { insertedID = clip.id }
            }
        }
        if let insertedID { selectedShotID = insertedID }
        if resolution.isNew {
            log(String(format: tr("Added camera %d from recorded switcher input %@: %@"), source.id, String(input), source.name))
        }
    }
    private func receive(_ update: ConductorUpdate) {
        guard update.documentSessionID == nil || update.documentSessionID == documentSessionID else { return }
        guard update.projectID == nil || update.projectID == project.id else { return }
        guard update.frameRate == nil || update.frameRate == project.frameRate else { return }
        if update.ltcActive || update.recording || update.transportCommandID == requestedShuttle?.id { requestedShuttle = nil }
        if update.ltcActive || update.recording || update.transportCommandID == requestedTimelineSeek?.id { requestedTimelineSeek = nil }
        let staleTransport = requestedShuttle != nil || requestedTimelineSeek != nil
        if !staleTransport {
            playback.apply(.init(frame: update.frame, receivedLTCFrame: update.receivedLTCFrame, sampledAt: update.sampledAt,
                receivedLTCSampledAt: update.receivedLTCSampledAt, running: update.running, rate: project.frameRate,
                playbackSpeed: update.playbackSpeed, visualPosition: update.visualPosition))
            if playbackSpeed != update.playbackSpeed { playbackSpeed = update.playbackSpeed }
            if basePlaybackSpeed != update.basePlaybackSpeed { basePlaybackSpeed = update.basePlaybackSpeed }
        }
        if automationState != update.state { automationState = update.state }
        if clockState != update.clock { clockState = update.clock }
        if snapshot != update.snapshot { snapshot = update.snapshot }
        if busy != update.connecting { busy = update.connecting }
        if switcherConnectedSince != update.connectedAt { switcherConnectedSince = update.connectedAt }
        if switcherLastUpdated != update.lastSuccessfulPollAt { switcherLastUpdated = update.lastSuccessfulPollAt }
        if switcherError != update.lastConnectionError { switcherError = update.lastConnectionError }
        if activeShotIDs != update.activeShotIDs { activeShotIDs = update.activeShotIDs }
        if cameraChoices != update.cameraChoices { cameraChoices = update.cameraChoices }
        if cameraChoiceSelections != update.cameraChoiceSelections { cameraChoiceSelections = update.cameraChoiceSelections }
        if ltcActive != update.ltcActive { ltcActive = update.ltcActive }
        if ltcMonitoring != update.ltcMonitoring { ltcMonitoring = update.ltcMonitoring }
        if ltcSignalPresent != update.ltcSignalPresent { ltcSignalPresent = update.ltcSignalPresent }
        if !staleTransport, playing != update.running { playing = update.running }
        // Display samples queued before the latest REC click cannot undo that
        // click or make its next toggle send the same operation again.
        let recordingAcknowledgementCurrent = requestedRecording.map { update.recordingCommandID == $0.id }
            ?? (update.recordingCommandID == nil || latestRecordingCommandID == nil || update.recordingCommandID == latestRecordingCommandID)
        if recordingAcknowledgementCurrent {
            if requestedRecording != nil { requestedRecording = nil }
            if recording != update.recording { recording = update.recording }
        }
        if project.settings.autoScene, let current = project.scenes.first(where: { frame >= $0.startFrame && frame < $0.startFrame + $0.durationFrames }), current.id != sceneID {
            sceneID = current.id
            if !preserveCueSelection { selectedShotID = nil }
            loadMedia()
        }
        cueSummary.setNext(nextShot)
        syncMedia()
        if remoteEnabled {
            let timestamp = ProcessInfo.processInfo.systemUptime
            if timestamp - lastRemotePublish >= 0.2 { lastRemotePublish = timestamp; publishRemote() }
        }
    }
    func setSimulation(_ value: Bool) { simulation = value; conductor.setSimulation(value) }
    func connect() { busy = true; setSimulation(false); conductor.connect(host) }
    func disconnect() { conductor.disconnect() }
    func refreshSwitcher() { conductor.refreshSnapshot() }
    func chooseCamera(_ request: CameraChoiceRequest, sourceID: Int) {
        guard request.projectID == project.id, cameraChoices.contains(where: { $0.id == request.id }), isArmed else { return }
        conductor.chooseCamera(requestID: request.id, sourceID: sourceID, projectID: project.id)
    }
    func setManagedRoute(_ route: SwitcherRoute, enabled: Bool) {
        guard !isProjectLocked else { errorMessage = tr("Unlock the project before editing."); return }
        conductor.disarm()
        mutate { project in
            project.settings.controlPermissions.managedRoutes.removeAll { $0 == route }
            if enabled { project.settings.controlPermissions.managedRoutes.append(route) }
        }
    }
    func setRehearsalRoute(_ route: SwitcherRoute, enabled: Bool) {
        mutate { project in
            project.settings.rehearsalRoutes.removeAll { $0 == route }
            if enabled { project.settings.rehearsalRoutes.append(route) }
        }
    }
    func setAllowMacros(_ enabled: Bool) {
        guard !isProjectLocked else { errorMessage = tr("Unlock the project before editing."); return }
        conductor.disarm(); mutate { $0.settings.controlPermissions.allowMacros = enabled }
    }
    var switcherRoutes: [SwitcherRoute] {
        let available = simulation ? project.settings.virtualSwitcher.routes : snapshot?.outputRoutes ?? []
        return Array(Set(available + project.settings.controlPermissions.managedRoutes + project.settings.rehearsalRoutes + Array(presentation.shotRoutes))).sorted {
            if $0.kind == .aux && $1.kind != .aux { return false }
            if $1.kind == .aux && $0.kind != .aux { return true }
            if $0.index != $1.index { return $0.index < $1.index }
            return $0.kind == .program && $1.kind == .preview
        }
    }
    var unmanagedShotCount: Int { presentation.unmanagedShotCount }

    func refreshAudio() {
        do {
            audioDevices = try LTCAudioReceiver.devices()
            if !rememberedAudioUID.isEmpty { audioDeviceID = audioDevices.first(where: { $0.uid == rememberedAudioUID })?.id ?? 0 }
            else if !rememberedAudioName.isEmpty { audioDeviceID = audioDevices.first(where: { $0.name == rememberedAudioName })?.id ?? audioDeviceID }
            else if !audioDevices.contains(where: { $0.id == audioDeviceID }) { audioDeviceID = audioDevices.first(where: { $0.name.localizedCaseInsensitiveContains("SSL") })?.id ?? audioDevices.first?.id ?? 0 }
        }
        catch { log(error.localizedDescription) }
        clampAudioChannel()
    }
    func clampAudioChannel() {
        guard let count = audioDevices.first(where: { $0.id == audioDeviceID })?.channels else { return }
        audioChannel = max(0, min(audioChannel, max(0, count - 1)))
    }
    var ltcStatusText: String { tr(ltcActive ? clockState : ltcMonitoring ? (ltcSignalPresent ? "LTC received · monitor only" : "Monitoring · waiting for LTC") : clockState == "Audio input failed" ? "Audio input failed" : "LTC monitor stopped") }
    var receivedLTCTimecode: String { receivedLTCFrame.map(tc) ?? "--:--:--:--" }
    func audioInputChanged() { rememberedAudioUID = audioDevices.first { $0.id == audioDeviceID }?.uid ?? ""; rememberedAudioName = audioDevices.first { $0.id == audioDeviceID }?.name ?? ""; clampAudioChannel(); if ltcMonitoring && !ltcActive { startLTCMonitoring() } }
    func startLTCMonitoring() { authorizeLTC(follow: false) }
    func toggleLTCMonitoring() { if ltcMonitoring { conductor.stopLTCMonitor() } else { startLTCMonitoring() } }
    func toggleLTC() {
        if ltcActive { conductor.stopLTC(); ltcActive = false; playing = false; playback.setRunning(false); return }
        authorizeLTC(follow: true)
    }
    private func authorizeLTC(follow: Bool) {
        guard let device = audioDevices.first(where: { $0.id == audioDeviceID }), audioChannel >= 0, audioChannel < device.channels else { errorMessage = tr("Choose an available audio input and channel before starting LTC."); return }
        let launch = { [weak self] in guard let self else { return }; if follow { self.conductor.startLTC(device: self.audioDeviceID, channel: self.audioChannel) } else { self.conductor.startLTCMonitor(device: self.audioDeviceID, channel: self.audioChannel) } }
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            let projectID = project.id, sessionID = documentSessionID, frameRate = project.frameRate, deviceID = audioDeviceID, channel = audioChannel
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in DispatchQueue.main.async { [weak self] in
                self?.completeLTCAuthorization(granted: granted, follow: follow, projectID: projectID, frameRate: frameRate, deviceID: deviceID, channel: channel, documentSessionID: sessionID)
            } }
        }
        else if AVCaptureDevice.authorizationStatus(for: .audio) == .authorized { launch() }
        else { errorMessage = "Allow KosaEdit microphone access in System Settings → Privacy & Security → Microphone." }
    }
    /// A permission response belongs to the project and input that requested it.
    @discardableResult func completeLTCAuthorization(granted: Bool, follow: Bool, projectID: UUID, frameRate: FrameRate, deviceID: UInt32, channel: Int, documentSessionID expectedSession: UUID? = nil) -> Bool {
        guard project.id == projectID, project.frameRate == frameRate,
              expectedSession == nil || expectedSession == documentSessionID,
              audioDeviceID == deviceID, audioChannel == channel,
              let device = audioDevices.first(where: { $0.id == deviceID }),
              channel >= 0, channel < device.channels else { return false }
        guard granted else {
            errorMessage = "Microphone permission is required to receive LTC. Enable KosaEdit in System Settings → Privacy & Security → Microphone."
            return false
        }
        if follow { conductor.startLTC(device: deviceID, channel: channel) }
        else { conductor.startLTCMonitor(device: deviceID, channel: channel) }
        return true
    }
    func mapDetectedInputs() {
        guard let detected = snapshot, detected.model != "Rehearsal outputs" else { return }
        mutate { p in
            for i in p.sources.indices { if let input = detected.inputs.first(where: { $0.id == UInt64(p.sources[i].id) }) { p.sources[i].inputID = input.id; p.sources[i].name = input.name } }
        }
    }
    func addSource() {
        guard project.sources.count < 40 else { errorMessage = tr("A project supports up to 40 cameras."); return }
        let id = (1...40).first { candidate in !project.sources.contains { $0.id == candidate } } ?? (project.sources.map(\.id).max() ?? 0) + 1
        mutate { $0.sources.append(.init(id: id, inputID: UInt64(id), name: "Camera \(id)")) }
        selectedSourceID = id; selectedShotID = nil
    }
    func runMacro(_ index: Int) { guard project.settings.controlPermissions.allowMacros else { errorMessage = tr("Enable macro control in Output control first."); return }; conductor.macro(index) }
    func refreshCapture() {
        captureQueue.async {
            let devices = self.capture.devices()
            let soundDevices = self.capture.audioDevices()
            DispatchQueue.main.async {
                self.captureSources = devices; self.captureAudioDevices = soundDevices
                if self.captureSourceID.isEmpty { self.captureSourceID = devices.first?.id ?? "" }
            }
        }
    }
    func toggleCapture() {
        guard !captureBusy else { return }
        if captureActive {
            let token = UUID(), sessionID = documentSessionID
            captureGeneration = token; captureBusy = true
            captureQueue.async { self.capture.stop(); DispatchQueue.main.async {
                guard self.captureGeneration == token, self.documentSessionID == sessionID else { return }
                self.captureActive = false; self.captureBusy = false; self.captureImage = nil
            } }
            return
        }
        guard captureSources.contains(where: { $0.id == captureSourceID }) else { errorMessage = tr("Choose an available capture device."); return }
        let sourceID = captureSourceID, connection = captureConnection, mode = captureMode, audioID = captureAudioDeviceID.isEmpty ? nil : captureAudioDeviceID
        let resolution = project.settings.captureRecording.normalized.captureResolution
        let token = UUID(); captureGeneration = token; captureBusy = true
        let previews = captureUpdates
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.capture.start(sourceID: sourceID, connection: connection, initialMode: mode, audioDeviceID: audioID, resolution: resolution,
                    onFrame: { image in previews.submit((token, image)) },
                    onError: { [weak self] text in DispatchQueue.main.async {
                        guard let self, self.captureGeneration == token else { return }
                        self.captureGeneration = UUID(); self.captureBusy = false
                        self.log("Capture: " + text); self.captureActive = false; self.captureImage = nil
                        self.captureQueue.async { self.capture.stop() }
                    } })
                guard self.captureGeneration == token else { return }
                self.captureActive = true; self.captureBusy = false; self.log("Capture started: " + sourceID)
            } catch { guard self.captureGeneration == token else { return }; self.errorMessage = error.localizedDescription; self.captureActive = false; self.captureBusy = false; self.captureImage = nil }
        }
    }
    func toggleCaptureRecording() {
        guard !captureRecordingBusy, captureRecordingStatus.phase != .finishing else { return }
        if captureRecordingStatus.isActive {
            let token = recordingGeneration, sessionID = documentSessionID
            captureRecordingBusy = true
            Task { [weak self] in
                guard let self else { return }
                do { _ = try await capture.stopRecording() }
                catch { if recordingGeneration == token, documentSessionID == sessionID { errorMessage = error.localizedDescription } }
                guard recordingGeneration == token, documentSessionID == sessionID else { return }
                captureRecordingBusy = false
            }
            return
        }
        guard canStartCaptureRecording else { errorMessage = tr("Start capture before recording."); return }
        let requestedProjectID = project.id, requestedSessionID = documentSessionID, requestedCapture = captureGeneration
        let recordingOptions = project.settings.captureRecording.normalized
        let panel = NSSavePanel(); panel.allowedContentTypes = [.quickTimeMovie]
        let formatter = DateFormatter(); formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        panel.nameFieldStringValue = "KosaEdit-" + formatter.string(from: Date()) + ".mov"
        panel.message = tr(captureRecordingIncludesAudio ? "Record the selected capture source and its audio to a new MOV file." : "Record the selected capture source to a new MOV file without audio.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard project.id == requestedProjectID, documentSessionID == requestedSessionID, captureGeneration == requestedCapture, canStartCaptureRecording,
              project.settings.captureRecording.normalized == recordingOptions else {
            errorMessage = tr("Capture or recording settings changed. Start recording again."); return
        }
        _ = startCaptureRecording(to: url)
    }
    /// The save panel and this entry point share the same gate. Keeping the
    /// launch separate also lets regression fixtures exercise it without UI.
    @discardableResult func startCaptureRecording(to url: URL) -> Bool {
        guard canStartCaptureRecording else { errorMessage = tr("Start capture before recording."); return false }
        guard !FileManager.default.fileExists(atPath: url.path) else { errorMessage = tr("Choose a new recording filename. Existing files are not overwritten."); return false }
        let recordingOptions = captureRecordingOptions, sessionID = documentSessionID
        let token = UUID(); recordingGeneration = token; captureRecordingBusy = true
        captureQueue.async { [weak self] in
            guard let self else { return }
            do {
                try self.capture.startRecording(to: url, options: recordingOptions, onStatus: { [weak self] status in DispatchQueue.main.async {
                    guard let self, self.recordingGeneration == token, self.documentSessionID == sessionID else { return }
                    self.captureRecordingStatus = status
                    if status.phase == .completed { self.log("Capture recording saved: " + (status.url?.path ?? "")) }
                } }, onError: { [weak self] text in DispatchQueue.main.async { guard let self, self.recordingGeneration == token, self.documentSessionID == sessionID else { return }; self.errorMessage = text; self.log("Recording: " + text) } })
                DispatchQueue.main.async { guard self.recordingGeneration == token, self.documentSessionID == sessionID else { return }; self.captureRecordingBusy = false }
            } catch { DispatchQueue.main.async { guard self.recordingGeneration == token, self.documentSessionID == sessionID else { return }; self.captureRecordingBusy = false; self.errorMessage = error.localizedDescription } }
        }
        return true
    }
    func finishCaptureBeforeQuit(_ completion: @escaping (Bool) -> Void) {
        conductor.disarm(); conductor.stop(); conductor.stopLTCMonitor()
        captureQueue.async {
            self.capture.stop()
            self.capture.finishRecording { result in DispatchQueue.main.async {
                switch result {
                case .success: self.shutdown(); completion(true)
                case .failure(let error): self.errorMessage = error.localizedDescription; self.log("Recording: " + error.localizedDescription); completion(false)
                }
            } }
        }
    }

    func newProject() {
        guard confirmReplacement() else { return }
        startupHandled = true; rememberSession(); flushRecovery()
        var configuration = ProjectApplicationConfiguration()
        configuration.userPreferences = preferences.configuration; configuration.workspace = workspace.configuration
        configuration.viewOptions = currentProjectConfiguration().viewOptions
        restoringProjectConfiguration = true; projectConfigurationWork?.cancel(); projectConfigurationWork = nil
        defer { restoringProjectConfiguration = false; lastKnownProjectConfiguration = currentProjectConfiguration() }
        stopProjectServices(); resetProjectTransport()
        documentSessionID = UUID()
        project = ShowProject.blank()
        frame = 0; documentURL = nil; sceneID = nil; selectedShotID = nil
        undoHistory = []; redoHistory = []; restoredWindowProjectID = nil
        applyProjectConfiguration(configuration); conductor.update(project, sceneID: sceneID, documentSessionID: documentSessionID); seek(frame); loadMedia(); dirty = false
        shotEditorRequest = nil; showShotNameLists = false; showShotDescriptionLists = false; showShotDescriptionWorkspace = false; documentOperationID = UUID(); projectDocumentActivity = .idle
        projectDocumentBannerVisible = true; projectDocumentMessage = tr("New project") + " · " + documentSummary
    }
    func save(as: Bool = false, synchronously: Bool = false) {
        guard !projectDocumentActivity.isBusy else { return }
        let chooserProjectID = project.id
        persistProjectConfiguration(markDirty: false)
        var target = documentURL
        if target == nil || `as` {
            let panel = NSSavePanel(); panel.nameFieldStringValue = project.name + ".kosaedit"
            panel.allowedContentTypes = [UTType(importedAs: "pl.kosa.kosaedit", conformingTo: .json)]; panel.canCreateDirectories = true
            guard panel.runModal() == .OK else { return }; target = panel.url
        }
        guard let target else { return }
        guard project.id == chooserProjectID else { errorMessage = tr("The project changed while choosing a filename. Save it again."); return }
        persistProjectConfiguration(markDirty: false)
        let snapshot = project, revision = projectRevision, configuration = currentProjectConfiguration(), token = UUID()
        documentOperationID = token; projectDocumentActivity = .saving; projectDocumentBannerVisible = true
        projectDocumentMessage = tr("Saving project…") + " " + target.lastPathComponent
        let complete: (Result<Void, Error>) -> Void = { [weak self] result in
            guard let self, self.documentOperationID == token, self.project.id == snapshot.id else { return }
            switch result {
            case .success:
                self.documentURL = target
                if self.projectRevision == revision && self.configurationSettingsEqual(configuration, self.currentProjectConfiguration()) { self.dirty = false }
                self.projectDocumentActivity = .saved
                self.projectDocumentMessage = self.dirty ? self.tr("Snapshot saved. Newer changes still need saving.") : self.tr("Project saved") + " · " + self.documentSummary
                self.rememberSession(); self.log("Saved \(target.lastPathComponent)")
            case .failure(let error):
                self.projectDocumentActivity = .failed; self.projectDocumentMessage = self.tr("Project save failed. Your changes are still in memory.")
                self.errorMessage = error.localizedDescription
            }
        }
        if synchronously { complete(Result { try ProjectIO.save(snapshot, to: target) }) }
        else { Task { let result = await Task.detached(priority: .userInitiated) { Result { try ProjectIO.save(snapshot, to: target) } }.value; complete(result) } }
    }
    func open() {
        guard confirmReplacement() else { return }
        let chooserRevision = projectRevision, chooserProjectID = project.id, chooserConfiguration = currentProjectConfiguration()
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [UTType(importedAs: "pl.kosa.kosaedit", conformingTo: .json), .json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if projectRevision != chooserRevision || project.id != chooserProjectID || !configurationSettingsEqual(chooserConfiguration, currentProjectConfiguration()) {
            guard confirmReplacement() else { return }
        }
        openProjectFile(url)
    }
    func cancelProjectOpening() {
        guard projectDocumentActivity == .opening else { return }
        documentOperationID = UUID(); projectOpeningTask?.cancel(); projectOpeningTask = nil; projectDocumentActivity = .idle
        projectDocumentMessage = tr("Opening cancelled. The current project is unchanged.")
    }
    func openProjectFile(_ url: URL) { load(url) }
    /// Open, recent files, startup and recovery all validate on a background
    /// worker and publish only into the exact document session that requested it.
    func load(_ url: URL, recordRecent: Bool = true) {
        beginProjectOpening(url, recordRecent: recordRecent)
    }
    private func beginProjectOpening(_ url: URL, recordRecent: Bool, startupRecent: RecentProject? = nil, recovery: Bool = false) {
        guard !projectDocumentActivity.isBusy, startupRecent != nil || !recording else { return }
        startupHandled = true
        let token = UUID(), originalID = project.id, session = documentSessionID, revision = projectRevision
        let configuration = currentProjectConfiguration(), initialRecording = recording
        documentOperationID = token; projectDocumentActivity = .opening; projectDocumentBannerVisible = true
        projectDocumentMessage = tr(recovery ? "Reading recovery…" : "Opening project…") + " " + url.lastPathComponent
        readProjectDocument(url) { [weak self] result in
            guard let self, self.documentOperationID == token else { return }
            self.projectOpeningTask = nil
            guard self.documentSessionID == session, self.project.id == originalID, self.projectRevision == revision,
                  self.recording == initialRecording, self.configurationSettingsEqual(configuration, self.currentProjectConfiguration()) else {
                self.projectDocumentActivity = .failed
                self.projectDocumentMessage = self.tr("The current project changed while opening. Open the file again."); return
            }
            switch result {
            case .success(let (loaded, saved)):
                if recovery {
                    // Validate before a confirmation Save/flush can replace the
                    // recovery snapshot. Never read the file again after Save.
                    self.projectDocumentActivity = .idle
                    guard self.confirmReplacement(), self.documentSessionID == session, self.project.id == originalID else { return }
                }
                self.installLoadedProject(loaded, configuration: saved, url: recovery ? nil : url, recordRecent: recordRecent)
                if let recent = startupRecent { self.restoreRememberedPosition(recent) }
                if recovery { self.dirty = true; self.recoveryWriter.submit(self.project) }
                self.projectDocumentActivity = .opened
                self.projectDocumentMessage = self.tr(recovery ? "Recovery restored" : "Project loaded") + " · " + self.documentSummary
                self.log("Opened \(url.lastPathComponent)")
            case .failure(let error):
                self.projectDocumentActivity = .failed
                self.projectDocumentMessage = self.tr("Could not open the file. The current project is unchanged.")
                if startupRecent != nil, !FileManager.default.fileExists(atPath: url.path) {
                    self.log(self.tr("Last project is unavailable. Use Open to locate it."))
                } else { self.errorMessage = self.tr(error.localizedDescription) }
            }
        }
    }
    nonisolated private static func decodeProjectDocument(_ url: URL) throws -> (ShowProject, ProjectApplicationConfiguration?) {
        try Task.checkCancellation()
        let loaded = try ProjectIO.load(from: url)
        try Task.checkCancellation()
        let saved = try loaded.applicationSettings.map { try ProjectApplicationConfiguration.decode($0) }
        try Task.checkCancellation()
        return (loaded, saved)
    }
    private func readProjectDocument(_ url: URL, completion: @escaping (Result<(ShowProject, ProjectApplicationConfiguration?), Error>) -> Void) {
        let worker = Task.detached(priority: .userInitiated) { Result { try Self.decodeProjectDocument(url) } }
        projectOpeningTask = Task {
            let result = await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
            guard !Task.isCancelled else { return }
            completion(result)
        }
    }
    private func installLoadedProject(_ loaded: ShowProject, configuration saved: ProjectApplicationConfiguration?, url: URL?, recordRecent: Bool) {
        rememberSession(); flushRecovery()
        restoringProjectConfiguration = true; projectConfigurationWork?.cancel(); projectConfigurationWork = nil
        defer { restoringProjectConfiguration = false; lastKnownProjectConfiguration = currentProjectConfiguration() }
        stopProjectServices(); resetProjectTransport()
        shotEditorRequest = nil; showShotNameLists = false; showShotDescriptionLists = false; showShotDescriptionWorkspace = false
        showMarkerEditor = false; showSetlistEditor = false; showSwitcherControl = false
        editingMarkerID = nil; editingMarkerSceneID = nil; setlistEditingSceneID = nil
        documentSessionID = UUID(); recoveryStatus = nil
        project = loaded; documentURL = url; sceneID = loaded.scenes.first?.id
        resetProjectProtectionSession()
        selectedSourceID = loaded.sources.first?.id ?? 0; frame = loaded.scenes.first?.startFrame ?? 0
        selectedShotID = nil; undoHistory = []; redoHistory = []; restoredWindowProjectID = nil
        if let saved { applyProjectConfiguration(saved) }
        else {
            // Legacy shows inherit their operator workspace; connection
            // parameters get independent defaults until their first Save.
            networkAccess = .init(); host = "192.168.10.240"; remoteToken = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
            remotePort = 8088; oscPort = 9000; simulation = true; conductor.setSimulation(true)
            hyperDeck.reset(configuration: .init(), documentSessionID: documentSessionID)
            MediaToolLocator.restoreProjectSelection(ffmpegPath: nil, ffprobePath: nil)
            monitorConfiguration = .standard
        }
        conductor.update(project, sceneID: sceneID, documentSessionID: documentSessionID); seek(frame); loadMedia()
        if AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
           let input = audioDevices.first(where: { $0.id == audioDeviceID }), audioChannel < input.channels {
            conductor.startLTCMonitor(device: audioDeviceID, channel: audioChannel)
        }
        dirty = false
        if recordRecent { rememberSession() }
    }
    private func resetProjectTransport() {
        stop(); conductor.stopLTC(); conductor.disarm(); conductor.setPlaybackSpeed(1)
        ltcActive = false; automationState = "Disarmed"; playbackSpeed = 1; basePlaybackSpeed = 1
        activeShotIDs = []; cameraChoices = []; cameraChoiceSelections = [:]
    }
    func rememberSession() {
        guard let url = documentURL, url.standardizedFileURL != recoveryURL.standardizedFileURL,
              url.standardizedFileURL != recoverableURL.standardizedFileURL else { return }
        persistProjectConfiguration(markDirty: false)
        preferences.remember(url, sceneID: sceneID, frame: playback.sample.displayFrame(at: ProcessInfo.processInfo.systemUptime))
    }
    func restoreLastSessionIfNeeded() {
        guard !startupHandled else { return }
        startupHandled = true
        guard documentURL == nil, !dirty else { return }
        guard preferences.configuration.reopenLastProject, let recent = preferences.recentProjects.first else { return }
        beginProjectOpening(recent.resolvedURL, recordRecent: true, startupRecent: recent)
    }
    private func restoreRememberedPosition(_ recent: RecentProject) {
        let rememberedSceneExists = recent.sceneID.map { id in project.scenes.contains(where: { $0.id == id }) } ?? true
        if preferences.configuration.restorePlayhead, let id = recent.sceneID, rememberedSceneExists { selectScene(id, seekToStart: false) }
        let savedFrame = preferences.configuration.restorePlayhead && rememberedSceneExists ? recent.frame : nil
        let target = savedFrame.flatMap { (0..<project.frameRate.framesPerDay).contains($0) ? $0 : nil } ?? scene?.startFrame ?? 0
        frame = target; seek(target)
        rememberSession()
    }
    func openRecentProject(_ recent: RecentProject) { guard confirmReplacement() else { return }; openProjectFile(recent.resolvedURL) }
    func confirmReplacement(allowUnplacedRecordedAudio: Bool = false) -> Bool {
        guard !projectDocumentActivity.isBusy else { errorMessage = tr("Wait for the project operation to finish, or cancel opening."); return false }
        guard !hasActiveAudioFileRecording, !audioRecording.placementBusy,
              allowUnplacedRecordedAudio || audioRecording.pendingPlacement == nil else {
            errorMessage = tr("Stop audio/LTC recording and finish placing audio before replacing the project."); return false
        }
        persistProjectConfiguration(markDirty: true)
        guard !recording else { errorMessage = tr("Stop rehearsal REC before replacing or closing the project."); return false }
        guard dirty else { return true }
        let alert = NSAlert(); alert.messageText = "Save changes to \(project.name)?"; alert.informativeText = "Save the current show before replacing it."; alert.addButton(withTitle: "Save"); alert.addButton(withTitle: "Discard"); alert.addButton(withTitle: "Cancel")
        switch alert.runModal() { case .alertFirstButtonReturn: save(synchronously: true); return !dirty; case .alertSecondButtonReturn: return true; default: return false }
    }
    var hasRecovery: Bool { FileManager.default.fileExists(atPath: recoverableURL.path) }
    func restoreRecovery() {
        beginProjectOpening(recoverableURL, recordRecent: false, recovery: true)
    }
    func importTimeline(edl: Bool) {
        guard let id = sceneID else { return }
        let panel = NSOpenPanel(); guard panel.runModal() == .OK, let url = panel.url else { return }
        do { let text = try String(contentsOf: url, encoding: .utf8); let imported = try edl ? ProjectIO.importEDL(text, into: project, sceneID: id) : ProjectIO.importCSV(text, into: project, sceneID: id); try validateTimelineChanges(in: imported); mutate { $0 = imported }; log("Imported \(url.lastPathComponent)") } catch { errorMessage = error.localizedDescription }
    }
    func exportTimeline(edl: Bool) {
        guard let scene else { return }
        do { let text = try edl ? ProjectIO.exportEDL(scene: scene, project: project) : ProjectIO.exportCSV(scene: scene, project: project); let panel = NSSavePanel(); panel.nameFieldStringValue = scene.name + (edl ? ".edl" : ".csv"); guard panel.runModal() == .OK, let url = panel.url else { return }; try text.write(to: url, atomically: true, encoding: .utf8); log("Exported \(url.lastPathComponent)") } catch { errorMessage = error.localizedDescription }
    }
    func importMedia(video: Bool) {
        guard video else { if let sceneID { importSongAudio(sceneID: sceneID) }; return }
        guard canEdit, !recording, scene != nil else { return }
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.movie, .video, UTType(filenameExtension: "mxf") ?? .data]
        let expectedProject = project.id, expectedScene = sceneID
        guard panel.runModal() == .OK, let url = panel.url, canEdit, !recording,
              project.id == expectedProject, sceneID == expectedScene else { return }
        mutate { p in
            guard let i = p.scenes.firstIndex(where: { $0.id == expectedScene }) else { return }
            p.scenes[i].videoPath = url.path; p.scenes[i].videoClip = .init(path: url.path, timelineStartFrame: p.scenes[i].startFrame)
        }
        mediaPath = nil
        loadMedia()
    }
    func importSongAudio(sceneID: UUID) {
        guard canEdit, !recording, !projectDocumentActivity.isBusy,
              project.scenes.contains(where: { $0.id == sceneID }) else { return }
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = false; panel.allowedContentTypes = [.audio]
        let expectedProject = project.id
        guard panel.runModal() == .OK, let url = panel.url, project.id == expectedProject else { return }
        Task { [weak self] in
            guard let self, self.project.id == expectedProject else { return }
            _ = await self.attachSongAudio(url: url, sceneID: sceneID)
        }
    }
    /// Inspection never changes the song's clock or loads an unvalidated item.
    /// A project/song edit during inspection discards the result atomically.
    @discardableResult func attachSongAudio(url: URL, sceneID: UUID) async -> Bool {
        guard canEdit, !recording, !projectDocumentActivity.isBusy,
              let original = project.scenes.first(where: { $0.id == sceneID }) else { return false }
        if let ltcPath = original.ltcReference?.path,
           URL(fileURLWithPath: ltcPath).standardizedFileURL == url.standardizedFileURL {
            errorMessage = tr("This WAV is the song's LTC-only source. Choose a separate audio recording."); return false
        }
        let expectedProject = project.id, token = UUID(); songAudioImportToken = token
        songAudioImportingID = sceneID; songAudioImportMessage = "Checking song audio…"
        defer { if songAudioImportToken == token { songAudioImportingID = nil; songAudioImportMessage = "" } }
        do {
            let inspection = try await songAudioInspector(url)
            guard songAudioImportToken == token, project.id == expectedProject, canEdit, !recording,
                  !projectDocumentActivity.isBusy,
                  let index = project.scenes.firstIndex(where: { $0.id == sceneID }), project.scenes[index] == original else { return false }
            guard inspection.playable, inspection.duration.isFinite, inspection.duration > 0, inspection.audioTrackCount > 0 else {
                errorMessage = tr("The selected file has no playable audio recording."); return false
            }
            var candidate = project; candidate.scenes[index].audioPath = url.path
            if var clip = original.audioClip {
                guard clip.sourceInSeconds < inspection.duration,
                      clip.sourceOutSeconds.map({ $0 <= inspection.duration + 0.001 }) ?? true else {
                    errorMessage = tr("The replacement audio is too short for the saved source segment."); return false
                }
                clip.path = url.path; candidate.scenes[index].audioClip = clip
            }
            let issues = ProjectIO.validate(candidate).filter { $0.severity == .error }
            guard issues.isEmpty else { errorMessage = issues.map(\.message).joined(separator: "\n"); return false }
            let relinkingSamePath = candidate == project
            if !relinkingSamePath { mutate { $0 = candidate } }
            if self.sceneID == sceneID {
                if scene?.effectiveVideoClip != nil { loadSongAudio(force: relinkingSamePath); loadWaveform(); syncMedia(forceSeek: false) }
                else { if relinkingSamePath { mediaPath = nil }; loadMedia() }
            }
            log(tr("Song audio attached") + ": " + url.lastPathComponent)
            return true
        } catch {
            guard songAudioImportToken == token, project.id == expectedProject, canEdit, !recording,
                  project.scenes.first(where: { $0.id == sceneID }) == original else { return false }
            errorMessage = tr("The selected audio recording could not be read."); return false
        }
    }
    func removeSongAudio(sceneID: UUID) {
        guard canEdit, !recording, !projectDocumentActivity.isBusy,
              project.scenes.contains(where: { $0.id == sceneID && $0.effectiveAudioClip != nil }) else { return }
        songAudioImportToken = UUID(); songAudioImportingID = nil; songAudioImportMessage = ""
        mutate { p in
            guard let i = p.scenes.firstIndex(where: { $0.id == sceneID }) else { return }
            p.scenes[i].audioPath = nil; p.scenes[i].audioClip = nil
            if p.scenes[i].audioPlaybackSource == .songAudio { p.scenes[i].audioPlaybackSource = .automatic }
        }
        if self.sceneID == sceneID { loadMedia() }
    }
    func setSongAudioSource(_ source: ReferenceAudioSource, sceneID: UUID) {
        guard canEdit, !recording, !projectDocumentActivity.isBusy else { return }
        mutate { p in guard let i = p.scenes.firstIndex(where: { $0.id == sceneID }) else { return }; p.scenes[i].audioPlaybackSource = source }
        if self.sceneID == sceneID { applyReferenceAudioOutput(); syncMedia(forceSeek: true) }
    }
    func updateReferenceVideo(_ clip: ReferenceVideoClip) {
        guard clip.validSourceRange else { errorMessage = tr("Video source Out must be later than In."); return }
        if clip.playbackPath == mediaPath, mediaDuration > 0, clip.sourceInSeconds >= mediaDuration || (clip.sourceOutSeconds.map { $0 > mediaDuration + 0.001 } ?? false) {
            errorMessage = tr("Video segment exceeds the source file duration."); return
        }
        mutate { p in guard let i = p.scenes.firstIndex(where: { $0.id == sceneID }) else { return }; p.scenes[i].videoClip = clip; p.scenes[i].videoPath = clip.path }
        loadMedia()
    }
    func removeReferenceVideo() {
        mutate { p in guard let i = p.scenes.firstIndex(where: { $0.id == sceneID }) else { return }; p.scenes[i].videoClip = nil; p.scenes[i].videoPath = nil }
        loadMedia()
    }
    func assignReferenceVideo(to sceneID: UUID) {
        guard let clip = scene?.effectiveVideoClip, let target = project.scenes.first(where: { $0.id == sceneID }) else { return }
        var assigned = clip; assigned.timelineStartFrame = target.startFrame
        mutate { p in guard let i = p.scenes.firstIndex(where: { $0.id == sceneID }) else { return }; p.scenes[i].videoClip = assigned; p.scenes[i].videoPath = assigned.path }
        log(tr("Reference video assigned to song") + ": " + target.name)
    }
    func loadMedia() {
        loadSongAudio()
        let video = scene?.effectiveVideoClip
        let path = video?.playbackPath ?? scene?.effectiveAudioClip?.path
        let replacingPlayer = path != mediaPath || (sceneID != mediaSceneID && mediaPlayer == nil)
        if replacingPlayer {
            mediaItemObservation?.cancel(); mediaItemObservation = nil; mediaPlayer?.pause(); mediaPlayer = nil; mediaDuration = 0; mediaInRange = false
            mediaHasAudio = nil; mediaAudioMessage = ""
            mediaMetadata = video?.metadata; mediaNativePlayable = false; mediaInspecting = false
            mediaPath = path; mediaSceneID = sceneID; mediaSeekPending = false; mediaDecoderSeekActive = false; pendingMediaSeek = nil; mediaLoadToken = UUID(); mediaMessage = ""
            mediaSynchronization.reset(); lastMediaCheck = 0
            mediaLastPlaybackRate = nil; mediaLastRunning = nil
            if let path {
                guard FileManager.default.fileExists(atPath: path) else { mediaMessage = "Reference file is missing. Relink with Import video or Import audio."; syncMedia(forceSeek: true); loadWaveform(); return }
                mediaMessage = "Loading reference media…"
                let token = mediaLoadToken
                if let video {
                    inspectReferenceMedia(video.path) { [weak self] inspection in
                        guard let self, self.mediaLoadToken == token else { return }
                        if inspection.nativePlayable || video.proxyPath != nil { self.installMediaPlayer(path: path, token: token, sourceAudioTrackCount: inspection.audioTrackCount) }
                    }
                } else { installMediaPlayer(path: path, token: token) }
            }
        }
        // Inspect the new song/clip immediately. A continuous recording shared
        // by adjacent songs retains the same player and does not force a seek.
        mediaSceneID = sceneID; lastMediaCheck = -.infinity
        syncMedia(forceSeek: replacingPlayer)
        loadWaveform()
    }
    private func loadSongAudio(force: Bool = false) {
        songAudioPlayback.load(path: scene?.effectiveVideoClip != nil ? scene?.effectiveAudioClip?.path : nil, force: force)
        applyReferenceAudioOutput()
    }
    private func installMediaPlayer(path: String, token: UUID, sourceAudioTrackCount: Int? = nil) {
        Task { [weak self] in
            let asset = AVURLAsset(url: URL(fileURLWithPath: path))
            do {
                let playable = try await asset.load(.isPlayable)
                let duration = try await asset.load(.duration).seconds
                let audioTracks = try await asset.loadTracks(withMediaType: .audio)
                guard let self, self.mediaLoadToken == token else { return }
                guard playable, duration.isFinite, duration > 0 else { self.mediaMessage = "Reference media is not playable. Create a playback proxy."; return }
                let item = AVPlayerItem(asset: asset)
                ReferenceAudioPlayback.configure(item, tracks: audioTracks)
                let player = AVPlayer(playerItem: item); player.isMuted = self.mediaMuted
                self.mediaPlayer = player; self.mediaDuration = duration; self.mediaMessage = ""
                self.mediaHasAudio = !audioTracks.isEmpty
                if self.scene?.effectiveVideoClip?.proxyPath != nil, let sourceAudioTrackCount, sourceAudioTrackCount > audioTracks.count {
                    self.mediaAudioMessage = audioTracks.isEmpty ? "Playback proxy has no audio. Recreate the proxy to include sound." : "Playback proxy has fewer audio tracks than the source. Recreate the proxy if audio is missing."
                } else { self.mediaAudioMessage = audioTracks.isEmpty ? "Reference media has no audio track." : "" }
                self.applyReferenceAudioOutput()
                self.syncMedia(forceSeek: true)
            } catch {
                guard let self, self.mediaLoadToken == token else { return }
                self.mediaMessage = "Reference media could not be read."; self.log("Reference media: " + error.localizedDescription)
            }
        }
    }
    private func observeReferenceMediaPlayer() {
        mediaItemObservation?.cancel(); mediaItemObservation = nil
        mediaSeekPending = false; mediaDecoderSeekActive = false; pendingMediaSeek = nil
        mediaSynchronization.reset(); lastMediaCheck = 0
        mediaLastPlaybackRate = nil; mediaLastRunning = nil
        mediaCommandedRate = nil
        referenceAudioSynchronization.reset()
        guard let player = mediaPlayer, let item = player.currentItem else { return }
        let token = mediaLoadToken
        mediaItemObservation = ReferenceAudioPlayback.ReadinessObserver(item: item) { [weak self, weak player, weak item] in
            guard let self, let player, let item, self.mediaLoadToken == token,
                  self.mediaPlayer === player, player.currentItem === item else { return }
            self.syncMedia()
        }
    }
    func resynchronizeReferenceMedia() { syncMedia(forceSeek: true) }
    /// The show clock owns playback, including LTC, holdover, scrubbing and song changes.
    /// Video audio is muted initially so a reference LTC channel cannot reach speakers.
    func syncMedia(frame requestedFrame: Int64? = nil, forceSeek: Bool = false) {
        guard let scene else { songAudioPlayback.stop(); return }
        let now = mediaUptime()
        let position = requestedFrame.map(Double.init) ?? playback.sample.visualFrame(at: now)
        applyReferenceAudioOutput()
        songAudioPlayback.synchronize(position: position, scene: scene, frameRate: project.frameRate, running: playing,
            speed: playbackSpeed, selected: usesAttachedSongAudio, forceSeek: forceSeek, now: now)
        guard let player = mediaPlayer else { return }
        let reverse = playbackSpeed < 0, magnitude = abs(playbackSpeed), item = player.currentItem
        let nativePlayback = reverse
            ? (magnitude < 1 ? item?.canPlaySlowReverse == true : magnitude == 1 ? item?.canPlayReverse == true : item?.canPlayFastReverse == true)
            : (magnitude <= 2 || item?.canPlayFastForward == true)
        let muted = mediaMuted || referenceSelectedAudioPlayer !== player || reverse || (playing && !nativePlayback) || referenceAudioOutputUnavailable
        if player.isMuted != muted { player.isMuted = muted }
        let ready = item == nil || item?.status == .readyToPlay
        let buffering = item != nil && item?.status != .failed && playing && player.timeControlStatus == .waitingToPlayAtSpecifiedRate
        let interval = playing && !nativePlayback ? 1.0 / 30 : 0.1
        let transportChanged = mediaLastPlaybackRate != playbackSpeed || mediaLastRunning != playing
        let preparedTarget = ready && !mediaDecoderSeekActive && pendingMediaSeek != nil
        if requestedFrame == nil && !forceSeek && !preparedTarget && !transportChanged && now - lastMediaCheck < interval { return }
        lastMediaCheck = now; mediaLastPlaybackRate = playbackSpeed; mediaLastRunning = playing
        var desired: Double?
        if let clip = scene.effectiveVideoClip {
            desired = clip.sourceSeconds(atPosition: position, in: scene, rate: project.frameRate, assetDurationSeconds: mediaDuration > 0 ? mediaDuration : nil)
        } else if let clip = scene.effectiveAudioClip {
            desired = clip.sourceSeconds(atPosition: position, in: scene, rate: project.frameRate,
                assetDurationSeconds: mediaDuration > 0 ? mediaDuration : nil)
        } else {
            // Legacy/in-flight reference players without an explicit clip keep
            // the original song-relative mapping and readiness/rate contract.
            let seconds = (position - Double(scene.startFrame)) / project.frameRate.actual
            desired = position >= Double(scene.startFrame) && position < Double(scene.startFrame + scene.durationFrames)
                && seconds >= 0 && (mediaDuration <= 0 || seconds < mediaDuration) ? seconds : nil
        }
        if mediaInRange != (desired != nil) { mediaInRange = desired != nil }
        let current = player.currentTime().seconds
        referenceAudioSynchronization.update(buffering: buffering, desired: desired, current: current,
            canResync: ready && desired != nil && item?.status != .failed)
        guard let target = desired else {
            pendingMediaSeek = nil
            if !mediaDecoderSeekActive { mediaSeekPending = false }
            _ = mediaSynchronization.plan(desired: nil, current: current, running: playing, rate: playbackSpeed,
                nativePlayback: nativePlayback, frameRate: project.frameRate.actual, ready: ready,
                seekPending: mediaDecoderSeekActive, forceSeek: false, now: now)
            applyMediaRate(0, to: player)
            return
        }
        guard ready else {
            // Preparation is part of the pending operation, but no decoder
            // seek or playback starts before readyToPlay. Keep only its latest
            // explicit destination so a readiness notification cannot revive
            // the frame selected when loading began.
            if item?.status == .failed {
                pendingMediaSeek = nil; mediaSeekPending = false
                let message = "Reference media is not playable. Create a playback proxy."
                if mediaMessage != message { mediaMessage = message }
                applyMediaRate(0, to: player)
            }
            else if forceSeek { pendingMediaSeek = target; pendingMediaSeekTimestamp = now; mediaSeekPending = true }
            return
        }
        var explicitSeek = forceSeek
        if !mediaDecoderSeekActive, let queued = pendingMediaSeek {
            pendingMediaSeek = nil; mediaSeekPending = false
            if !forceSeek {
                if !playing || playback.sample.sampledAt < pendingMediaSeekTimestamp { desired = queued }
                explicitSeek = true
            }
        }
        if mediaDecoderSeekActive, pendingMediaSeek != nil, playing, playback.sample.sampledAt >= pendingMediaSeekTimestamp {
            pendingMediaSeek = desired
        }
        let decision = mediaSynchronization.plan(desired: desired, current: current,
            running: playing, rate: playbackSpeed, nativePlayback: nativePlayback, frameRate: project.frameRate.actual,
            ready: true, seekPending: mediaDecoderSeekActive, forceSeek: explicitSeek, now: now,
            decoderPlaying: item == nil || player.timeControlStatus == .playing)
        if let seconds = decision.seek {
            if mediaDecoderSeekActive { pendingMediaSeek = seconds; pendingMediaSeekTimestamp = now; mediaSeekPending = true }
            else { seekMedia(to: seconds, player: player, token: mediaLoadToken) }
        }
        if let rate = decision.rate {
            applyMediaRate(rate, to: player, force: transportChanged || decision.seek != nil)
        }
    }
    /// A decoder's effective rate may fall to zero while it buffers. Reissuing
    /// its already requested rate interrupts automatic recovery and audio
    /// processing; only a new transport command may change this request.
    private func applyMediaRate(_ rate: Double, to player: AVPlayer, force: Bool = false) {
        let requested = Float(rate)
        guard force || mediaCommandedRate != requested else { return }
        mediaCommandedRate = requested
        if requested == 0 {
            if player.rate != 0 || player.timeControlStatus != .paused { player.pause() }
        } else if player.rate != requested { player.rate = requested }
    }
    private func seekMedia(to seconds: Double, player: AVPlayer, token: UUID) {
        mediaSeekPending = true; mediaDecoderSeekActive = true
        mediaSynchronization.seekStarted(at: mediaUptime())
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 60_000), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self, weak player] finished in
            DispatchQueue.main.async {
                guard let self, let player, self.mediaLoadToken == token, self.mediaPlayer === player else { return }
                self.mediaSeekPending = false; self.mediaDecoderSeekActive = false
                self.mediaSynchronization.seekFinished(at: self.mediaUptime())
                if self.pendingMediaSeek != nil {
                    // Resume through the same readiness/range gate; only the
                    // latest requested target survives a slow decoder seek.
                    self.lastMediaCheck = 0; self.syncMedia()
                } else if finished && self.playing { self.syncMedia() }
            }
        }
    }
    private func loadWaveform() {
        let path = scene?.effectiveAudioClip?.path, token = UUID(); waveformLoadToken = token
        if waveformPath != path {
            waveformPath = path
            if !waveform.isEmpty { waveform = [] }
            if waveformDuration != 0 { waveformDuration = 0 }
        }
        waveformLoader.load(path: path) { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.waveformLoadToken == token, self.scene?.effectiveAudioClip?.path == path else { return }
                switch result {
                case .success(let value):
                    if self.waveform != value.peaks { self.waveform = value.peaks }
                    if self.waveformDuration != value.duration { self.waveformDuration = value.duration }
                case .failure(let error):
                    if !self.waveform.isEmpty { self.waveform = [] }
                    if self.waveformDuration != 0 { self.waveformDuration = 0 }
                    self.log("Reference audio: \(error.localizedDescription)")
                }
            }
        }
    }

    func toggleRemote() {
        if remoteEnabled {
            networkGeneration = UUID(); remote?.stop(); osc?.stop(); remoteEnabled = false
            httpReady = false; oscReady = false; remoteStatus = "Stopped"; remoteURL = ""; log("Network control stopped"); return
        }
        let attempt = UUID(); networkGeneration = attempt
        do {
            guard remotePort > 0, oscPort > 0, remoteToken.count >= 16 else { throw NSError(domain: "KosaEdit", code: 1, userInfo: [NSLocalizedDescriptionKey: "Choose ports above 0 and an access token of at least 16 characters."]) }
            remoteEnabled = true; httpReady = false; oscReady = false; remoteStatus = "Starting…"
            let server = RemoteServer()
            server.onCommand = { [weak self] command, reply in DispatchQueue.main.async {
                guard let self, self.networkGeneration == attempt, self.remoteEnabled else { reply(.conflict("Network control was stopped.")); return }
                reply(self.performRemoteCommand(command))
            } }
            server.onError = { [weak self] text in DispatchQueue.main.async { guard self?.networkGeneration == attempt else { return }; self?.networkFailed(text) } }
            server.onReady = { [weak self] in DispatchQueue.main.async { guard let self, self.networkGeneration == attempt, self.remoteEnabled else { return }; self.httpReady = true; self.updateNetworkStatus() } }
            remote = server; try server.start(port: remotePort, token: remoteToken, access: networkAccess)
            let receiver = OSCReceiver()
            receiver.onControl = { [weak self] action, argument in DispatchQueue.main.async { guard self?.networkGeneration == attempt else { return }; self?.remoteAction(action, argument: argument) } }
            receiver.onError = { [weak self] text in DispatchQueue.main.async { guard self?.networkGeneration == attempt else { return }; self?.networkFailed(text) } }
            receiver.onReady = { [weak self] in DispatchQueue.main.async { guard let self, self.networkGeneration == attempt, self.remoteEnabled else { return }; self.oscReady = true; self.updateNetworkStatus() } }
            osc = receiver; try receiver.start(port: oscPort, token: remoteToken, access: networkAccess)
            var components = URLComponents(); components.scheme = "http"; components.host = RemoteServer.localIPv4(); components.port = Int(remotePort); components.path = "/"; components.queryItems = [.init(name: "token", value: networkAccess.directorToken)]
            remoteURL = components.url?.absoluteString ?? ""; publishRemote()
        } catch { networkFailed(error.localizedDescription) }
    }
    private func refreshDirectorURL() {
        guard remoteEnabled else { return }
        var components = URLComponents(); components.scheme = "http"; components.host = RemoteServer.localIPv4(); components.port = Int(remotePort)
        components.path = "/"; components.queryItems = [.init(name: "token", value: networkAccess.directorToken)]
        remoteURL = components.url?.absoluteString ?? ""
    }
    private func updateNetworkStatus() {
        remoteStatus = httpReady && oscReady ? "Running" : "Starting…"
        if httpReady && oscReady { log("HTTP server ready on port \(remotePort); OSC ready on \(oscPort)") }
    }
    private func networkFailed(_ message: String) {
        networkGeneration = UUID(); remote?.stop(); osc?.stop(); remoteEnabled = false; httpReady = false; oscReady = false
        remoteURL = ""; remoteStatus = "Failed"; errorMessage = message; log(message)
    }
    func toggleMIDI() {
        if midiEnabled { midi?.stop(); midiEnabled = false; return }
        do { let controller = MIDIController(); controller.onControl = { [weak self] action, argument in DispatchQueue.main.async { self?.remoteAction(action, argument: argument) } }; try controller.start(); midi = controller; midiEnabled = true; log("MIDI enabled: notes 0–39 select cameras 1–40; 60 ARM, 61 DISARM, 62 PLAY, 63 STOP") } catch { errorMessage = error.localizedDescription }
    }
    private func remoteAction(_ action: String, argument: Int?) {
        var query = ["action": action]
        if let argument { query["argument"] = String(argument) }
        do {
            let command = try RemoteCommandParser.parseQuery(query)
            let result = performRemoteCommand(command)
            if case let .rejected(message) = result { log("Remote control: " + message) }
            if case let .conflict(message) = result { log("Remote control: " + message) }
        } catch { log("Remote control: " + error.localizedDescription) }
    }
    func performRemoteCommand(_ command: RemoteCommand) -> RemoteCommandResult {
        guard projectDocumentActivity != .opening else { return .conflict("Wait for the project to finish opening before sending controls.") }
        func select(_ id: UUID) -> RemoteCommandResult {
            guard project.scenes.contains(where: { $0.id == id }) else { return .rejected("Song does not exist.") }
            guard !recording else { return .conflict("Stop REC before changing songs.") }
            selectScene(id); return .accepted
        }
        switch command {
        case .arm:
            guard !recording else { return .conflict("Stop REC before arming automation.") }
            guard !validation.contains(where: { $0.severity == .error }) else { return .conflict("Resolve project validation errors before arming.") }
            guard simulation || snapshot?.connected == true else { return .conflict("Connect the switcher before arming.") }
            if !isArmed { conductor.arm() }; return .accepted
        case .disarm: disarm()
        case .resume:
            guard simulation || snapshot?.connected == true || (clockState == "Relock pending" && automationState == "Disarmed") else { return .conflict("Connect the switcher before resuming.") }
            resume()
        case .play:
            guard !ltcActive else { return .conflict("Stop following LTC before starting the internal clock.") }
            if !playing { togglePlay() }
        case .stop: stop()
        case let .camera(sourceID, route):
            guard let source = source(sourceID) else { return .rejected("Camera does not exist.") }
            guard simulation || snapshot?.connected == true else { return .conflict("Switcher is disconnected.") }
            let topology = project.settings.virtualSwitcher.normalized
            let count = simulation ? (route.kind == .aux ? topology.auxCount : topology.meCount) : route.kind == .program ? snapshot?.program.count ?? 0 : route.kind == .preview ? snapshot?.preview.count ?? 0 : snapshot?.aux.count ?? 0
            guard route.index >= 0, route.index < count else { return .rejected("Output does not exist on this switcher.") }
            guard project.settings.controlPermissions.permits(route) else { return .conflict("This output is monitor-only. Enable it locally in Output control.") }
            if !simulation, let snapshot, !snapshot.availableInputIDs(for: route).contains(source.inputID) { return .rejected("Camera input is unavailable on the requested output.") }
            selectedSourceID = sourceID; conductor.manualSource(source, route: route)
        case .macro(let index):
            guard project.settings.controlPermissions.allowMacros else { return .conflict("Macro control is disabled in this project.") }
            guard simulation || snapshot?.connected == true else { return .conflict("Switcher is disconnected.") }
            guard simulation ? (0..<100).contains(index) : snapshot?.macros.contains(where: { $0.index == index && $0.valid }) == true else { return .rejected("Macro does not exist.") }
            runMacro(index)
        case .selectSong(let id): return select(id)
        case .selectSongIndex(let index):
            guard index > 0, project.scenes.indices.contains(index - 1) else { return .rejected("Setlist position does not exist.") }
            return select(project.scenes[index - 1].id)
        case .next, .previous:
            guard let i = project.scenes.firstIndex(where: { $0.id == sceneID }) else { return .conflict("Select a song first.") }
            let next = i + (command == .next ? 1 : -1)
            guard project.scenes.indices.contains(next) else { return .conflict("End of setlist.") }
            return select(project.scenes[next].id)
        case .seekFrame(let value):
            guard value >= 0, value < project.frameRate.framesPerDay else { return .rejected("Frame is outside the project timecode day.") }
            guard !ltcActive, !recording else { return .conflict("Stop LTC clock and REC before seeking.") }
            seek(value)
        case .seekTimecode(let value):
            guard let parsed = try? Timecode.parse(value, rate: project.frameRate) else { return .rejected("Timecode is invalid for the project frame rate.") }
            return performRemoteCommand(.seekFrame(frame: parsed))
        case .nextMarker, .previousMarker:
            guard !ltcActive, !recording else { return .conflict("Stop LTC clock and REC before seeking.") }
            let forward = command == .nextMarker
            guard let marker = sortedMarkers.first(where: { forward ? $0.frame > frame : false }) ?? (forward ? nil : sortedMarkers.last(where: { $0.frame < frame })) else { return .conflict("No marker in this direction.") }
            seek(marker.frame)
        case .recordStart:
            guard !isProjectLocked else { return .conflict("Unlock the project before recording cue changes.") }
            guard !project.settings.rehearsalRoutes.isEmpty else { return .conflict("Choose outputs to record locally first.") }
            guard !project.scenes.isEmpty else { return .conflict("Add a song before recording switcher changes.") }
            if !recording { toggleRecording() }
        case .recordStop: if recording { toggleRecording() }
        case .ltcStart:
            guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { return .conflict("Enable LTC monitoring locally and grant microphone access first.") }
            guard let input = audioDevices.first(where: { $0.id == audioDeviceID }), audioChannel >= 0, audioChannel < input.channels else { return .conflict("Select an available LTC input and channel locally.") }
            conductor.startLTC(device: audioDeviceID, channel: audioChannel)
        case .ltcStop: conductor.stopLTC()
        case .shuttle(let key):
            guard canAdjustPlaybackSpeed else { return .conflict("Stop following LTC and switch recording before using J/K/L.") }
            shuttleTimeline(key)
        case .playbackSpeed(let value):
            guard value.isFinite, (0.25...8).contains(abs(value)) else { return .rejected("Playback speed magnitude must be between 0.25 and 8. Use K to pause.") }
            guard canAdjustPlaybackSpeed else { return .conflict("Stop following LTC and switch recording before changing playback speed.") }
            setPlaybackSpeed(value)
        case .seekCue(let id):
            guard let ownerID = presentation.sceneID(forShotID: id, hint: sceneID),
                  let shot = presentation.shot(id: id, sceneID: ownerID) else { return .rejected("Cue does not exist.") }
            guard !ltcActive, !recording else { return .conflict("Stop LTC clock and REC before seeking.") }
            if ownerID != sceneID { selectScene(ownerID, seekToStart: false) }
            selectCue(id); seek(shot.startFrame)
        case .seekMarker(let id):
            guard let owner = project.scenes.first(where: { $0.markers.contains { $0.id == id } }),
                  let marker = owner.markers.first(where: { $0.id == id }) else { return .rejected("Marker does not exist.") }
            guard !ltcActive, !recording else { return .conflict("Stop LTC clock and REC before seeking.") }
            if owner.id != sceneID { selectScene(owner.id, seekToStart: false) }
            seek(marker.frame)
        case .renameCamera(let id, let proposed):
            return performRemoteCommand(.syncCameraNames([.init(sourceID: id, name: proposed)]))
        case .syncCameraNames(let names):
            guard !isProjectLocked else { return .conflict("Unlock the project before editing.") }
            guard (1...40).contains(names.count), Set(names.map(\.sourceID)).count == names.count else { return .rejected("Provide 1–40 unique camera IDs.") }
            var candidate = project
            do {
                for value in names {
                    guard value.name.count <= 256 else { return .rejected("Camera names may contain at most 256 characters.") }
                    candidate = try SourceEditing.renaming(value.sourceID, to: value.name, in: candidate)
                }
            } catch { return .rejected(error.localizedDescription) }
            if candidate != project {
                undoHistory.append(.init(project: project)); if undoHistory.count > 80 { undoHistory.removeFirst() }; redoHistory.removeAll()
                project = candidate; if !dirty { dirty = true }; recoveryWriter.submit(project)
                log("Camera names synchronized from Companion (\(names.count))")
            }
        case let .chooseCamera(requestID, sourceID):
            guard isArmed, let request = cameraChoices.first(where: { $0.id == requestID && $0.projectID == project.id }) else { return .conflict("The camera decision is no longer active.") }
            guard sourceID == request.primarySourceID || sourceID == request.alternativeSourceID else { return .rejected("Choose the scheduled or alternative camera for this decision.") }
            guard project.settings.controlPermissions.permits(request.route) else { return .conflict("This output is monitor-only.") }
            chooseCamera(request, sourceID: sourceID)
        case .audioMute(let value): mediaMuted = value
        case .audioVolume(let value):
            guard value.isFinite, (0...1).contains(value) else { return .rejected("Audio volume must be between 0 and 1.") }
            referenceAudioVolume = value
        case .audioOutput(let uid):
            guard uid.isEmpty || audioOutputs.contains(where: { $0.id == uid }) else { return .conflict("The requested audio output is unavailable. Refresh audio outputs locally first.") }
            referenceAudioOutputUID = uid
        case .captureRecordStop:
            guard !captureRecordingBusy, captureRecordingStatus.phase != .finishing else { return .conflict("Video recording is already finishing.") }
            if captureRecordingStatus.isActive { toggleCaptureRecording() }
        case .navigateTimeline, .editCue, .cameraDefaultTitle, .applyDescriptionFavorite,
             .copyPreviousDescription, .descriptionReview, .descriptionQueue:
            return performTimelineCompanionCommand(command)
        }
        publishRemote(); return .accepted
    }
    var referenceAudioOutputUnavailable: Bool { !referenceAudioOutputUID.isEmpty && !audioOutputs.contains { $0.id == referenceAudioOutputUID } }
    var referenceUsesFramePreview: Bool {
        guard playing else { return false }
        let magnitude = abs(playbackSpeed), item = mediaPlayer?.currentItem
        if playbackSpeed < 0 { return !(magnitude < 1 ? item?.canPlaySlowReverse == true : magnitude == 1 ? item?.canPlayReverse == true : item?.canPlayFastReverse == true) }
        return magnitude > 2 && item?.canPlayFastForward != true
    }
    var songAudioSource: ReferenceAudioSource { scene?.audioPlaybackSource ?? .automatic }
    var usesAttachedSongAudio: Bool {
        scene?.effectiveVideoClip != nil && scene?.effectiveAudioClip != nil && songAudioSource != .videoAudio
    }
    var referenceSelectedAudioPlayer: AVPlayer? {
        switch songAudioSource {
        case .automatic: return usesAttachedSongAudio ? songAudioPlayback.player : mediaPlayer
        case .songAudio: return scene?.effectiveAudioClip == nil ? nil : (usesAttachedSongAudio ? songAudioPlayback.player : mediaPlayer)
        case .videoAudio: return scene?.effectiveVideoClip == nil ? nil : mediaPlayer
        }
    }
    var referenceSelectedAudioHasTrack: Bool? {
        if usesAttachedSongAudio { return songAudioPlayback.hasAudio }
        if referenceSelectedAudioPlayer == nil && songAudioSource != .automatic { return false }
        return mediaHasAudio
    }
    var referenceSelectedAudioMessage: String {
        if usesAttachedSongAudio { return songAudioPlayback.message }
        if scene?.effectiveVideoClip == nil, scene?.effectiveAudioClip != nil, !mediaMessage.isEmpty {
            if mediaMessage == "Loading reference media…" { return "Loading song audio…" }
            if mediaMessage == "Reference file is missing. Relink with Import video or Import audio." { return "Song audio file is missing. Relink the recording." }
            return "Song audio file is not playable. Relink the recording."
        }
        return mediaAudioMessage
    }
    var referenceSelectedAudioSynchronization: ReferenceAudioSynchronizationState {
        usesAttachedSongAudio ? songAudioPlayback.synchronization : referenceAudioSynchronization
    }
    var referenceAudioUsesFramePreview: Bool {
        playing && playbackSpeed > 2 && referenceSelectedAudioPlayer?.currentItem?.canPlayFastForward != true
    }
    var referenceAudioEffectiveMuted: Bool { mediaMuted || playbackSpeed < 0 || referenceAudioUsesFramePreview || referenceAudioOutputUnavailable || referenceSelectedAudioPlayer == nil }
    func refreshAudioOutputs() {
        do { audioOutputs = try AudioOutputDevices.devices(); applyReferenceAudioOutput() }
        catch { mediaAudioMessage = error.localizedDescription }
    }
    func applyReferenceAudioOutput() {
        let output = referenceAudioOutputUnavailable || referenceAudioOutputUID.isEmpty ? nil : referenceAudioOutputUID
        songAudioPlayback.applyOutput(uid: output, unavailable: referenceAudioOutputUnavailable, volume: referenceAudioVolume,
            muted: mediaMuted, selected: usesAttachedSongAudio, speed: playbackSpeed, running: playing)
        guard let player = mediaPlayer else { return }
        if player.audioOutputDeviceUniqueID != output {
            player.audioOutputDeviceUniqueID = output; mediaCommandedRate = nil
        }
        let volume = Float(referenceAudioVolume.isFinite ? min(1, max(0, referenceAudioVolume)) : 1)
        if player.volume != volume { player.volume = volume }
        let muted = referenceAudioEffectiveMuted || referenceSelectedAudioPlayer !== player
        if player.isMuted != muted { player.isMuted = muted }
    }
    private func currentProjectConfiguration() -> ProjectApplicationConfiguration {
        var value = ProjectApplicationConfiguration()
        value.switcherHost = host; value.simulation = simulation
        value.networkAccess = networkAccess; value.accessToken = remoteToken; value.httpPort = remotePort; value.oscPort = oscPort
        value.audioDeviceID = audioDeviceID; value.audioChannel = audioChannel
        let input = audioDevices.first { $0.id == audioDeviceID }
        value.audioDeviceUID = input?.uid ?? rememberedAudioUID
        value.audioDeviceName = input?.name ?? rememberedAudioName
        value.captureSourceID = captureSourceID
        value.captureSourceName = captureSources.first { $0.id == captureSourceID }?.name ?? rememberedCaptureName
        value.captureAudioDeviceID = captureAudioDeviceID; value.captureDeviceIndex = captureDeviceIndex
        value.captureConnection = captureConnection == .hdmi ? "hdmi" : "sdi"; value.captureMode = captureMode
        value.referenceAudioOutputUID = referenceAudioOutputUID; value.referenceAudioVolume = referenceAudioVolume
        let tools = MediaToolLocator.projectSelection()
        value.ffmpegPath = tools.ffmpegPath; value.ffprobePath = tools.ffprobePath
        value.audioRecording = audioRecording.configuration
        value.hyperDeck = hyperDeck.configuration
        let pending = audioRecording.archivedPendingPlacements
        value.pendingAudioPlacements = pending.isEmpty ? nil : pending
        value.lastRecordedAudioPlacement = audioRecording.archivedLastPlacement
        value.mediaMuted = mediaMuted; value.timelineLayout = layout.rawValue; value.zoom = zoom
        value.userPreferences = preferences.configuration; value.workspace = workspace.configuration
        value.monitorViews = monitorConfiguration
        value.userPreferences.language = language
        for (key, fallback) in ProjectApplicationConfiguration.defaultViewOptions {
            guard UserDefaults.standard.object(forKey: key) != nil else { value.viewOptions[key] = fallback; continue }
            switch fallback {
            case .bool: value.viewOptions[key] = .bool(UserDefaults.standard.bool(forKey: key))
            case .number: value.viewOptions[key] = .number(UserDefaults.standard.double(forKey: key))
            case .string(let text): value.viewOptions[key] = .string(UserDefaults.standard.string(forKey: key) ?? text)
            default: value.viewOptions[key] = fallback
            }
        }
        if let frame = mainWindow?.frame {
            value.mainWindowGeometry = .init(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height)
        }
        value.selectedSceneID = sceneID; value.selectedSourceID = selectedSourceID
        value.playheadFrame = playback.sample.displayFrame(at: ProcessInfo.processInfo.systemUptime)
        return value.sanitized()
    }
    private func configurationSettingsEqual(_ lhs: ProjectApplicationConfiguration, _ rhs: ProjectApplicationConfiguration) -> Bool {
        var a = lhs, b = rhs
        a.playheadFrame = nil; b.playheadFrame = nil
        a.selectedSceneID = nil; b.selectedSceneID = nil
        a.selectedSourceID = 0; b.selectedSourceID = 0
        return a == b
    }
    private func installProjectConfigurationObservers() {
        workspace.$configuration.dropFirst().sink { [weak self] _ in self?.projectConfigurationDidChange() }.store(in: &configurationSubscriptions)
        preferences.$configuration.dropFirst().sink { [weak self] _ in self?.projectConfigurationDidChange() }.store(in: &configurationSubscriptions)
        viewOptionsObserver = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: UserDefaults.standard, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleProjectConfigurationCapture() }
        }
    }
    func projectConfigurationDidChange() {
        guard !restoringProjectConfiguration else { return }
        if !dirty { dirty = true }
        scheduleProjectConfigurationCapture()
    }
    func updateMonitorConfiguration(_ value: MonitorViewConfiguration) {
        let next = value.sanitized()
        guard next != monitorConfiguration else { return }
        monitorConfiguration = next
        projectConfigurationDidChange()
        publishRemote()
    }
    private func scheduleProjectConfigurationCapture() {
        guard !restoringProjectConfiguration else { return }
        projectConfigurationWork?.cancel()
        let projectID = project.id
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.project.id == projectID, !self.restoringProjectConfiguration else { return }
            self.persistProjectConfiguration(markDirty: true)
        }
        projectConfigurationWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }
    /// Used synchronously before Save, replacement and shutdown so debouncing
    /// cannot omit the last IP/token character or final panel position.
    func persistProjectConfiguration(markDirty: Bool) {
        guard !restoringProjectConfiguration else { return }
        workspace.flushWindowGeometry()
        projectConfigurationWork?.cancel(); projectConfigurationWork = nil
        let value = currentProjectConfiguration()
        let changed = lastKnownProjectConfiguration.map { !configurationSettingsEqual($0, value) } ?? false
        if markDirty && !changed { return }
        do {
            let fields = try value.encoded()
            lastKnownProjectConfiguration = value
            guard project.applicationSettings != fields else { return }
            storingProjectConfiguration = true
            project.applicationSettings = fields
            storingProjectConfiguration = false
            if markDirty && changed && !dirty { dirty = true }
            recoveryWriter.submit(project)
        } catch { errorMessage = tr(error.localizedDescription) }
    }
    private func stopProjectServices() {
        stopAudioFileRecordings(); resetAudioRecordingDocumentContext(); setlistWaveforms.cancel()
        networkGeneration = UUID(); remote?.stop(); osc?.stop(); midi?.stop()
        remote = nil; osc = nil; midi = nil
        remoteEnabled = false; midiEnabled = false; httpReady = false; oscReady = false
        remoteStatus = "Stopped"; remoteURL = ""; lastRemotePublish = -Double.infinity
        conductor.stopLTCMonitor(); ltcMonitoring = false; ltcSignalPresent = false; receivedLTCFrame = nil
        conductor.disconnect(); snapshot = nil; busy = false
        switcherConnectedSince = nil; switcherLastUpdated = nil; switcherError = nil; clockState = "Internal clock"
        captureGeneration = UUID()
        recordingGeneration = UUID(); captureRecordingBusy = false
        captureActive = false; captureBusy = false; captureImage = nil; captureRecordingStatus = .init()
        let controller = capture; captureQueue.async { controller.stop() }
    }
    private func applyProjectConfiguration(_ value: ProjectApplicationConfiguration) {
        let value = value.sanitized()
        networkAccess = value.networkAccess; host = value.switcherHost; remoteToken = value.accessToken; remotePort = value.httpPort; oscPort = value.oscPort
        rememberedAudioUID = value.audioDeviceUID; rememberedAudioName = value.audioDeviceName
        let device: AudioInputDevice?
        if !value.audioDeviceUID.isEmpty { device = audioDevices.first { $0.uid == value.audioDeviceUID } }
        else if !value.audioDeviceName.isEmpty { device = audioDevices.first { $0.name == value.audioDeviceName } }
        else { device = audioDevices.first { $0.id == value.audioDeviceID } }
        audioDeviceID = device?.id ?? (value.audioDeviceUID.isEmpty ? value.audioDeviceID : 0)
        audioChannel = device.map { max(0, min(value.audioChannel, max(0, $0.channels - 1))) } ?? value.audioChannel
        rememberedCaptureName = value.captureSourceName
        captureSourceID = value.captureSourceID; captureAudioDeviceID = value.captureAudioDeviceID
        captureDeviceIndex = value.captureDeviceIndex; captureConnection = value.captureConnection == "hdmi" ? .hdmi : .sdi; captureMode = value.captureMode
        MediaToolLocator.restoreProjectSelection(ffmpegPath: value.ffmpegPath, ffprobePath: value.ffprobePath)
        referenceAudioOutputUID = value.referenceAudioOutputUID; referenceAudioVolume = value.referenceAudioVolume
        audioRecording.configuration = value.audioRecording ?? AudioRecordingOptions()
        hyperDeck.reset(configuration: value.hyperDeck, documentSessionID: documentSessionID)
        audioReferenceMatch.invalidate()
        audioRecording.restorePlacements(pending: value.pendingAudioPlacements ?? [], last: value.lastRecordedAudioPlacement,
                                         projectID: project.id, documentSessionID: documentSessionID)
        mediaMuted = value.mediaMuted; layout = TimelineLayout(rawValue: value.timelineLayout) ?? .cameras; zoom = value.zoom
        monitorConfiguration = value.monitorViews
        preferences.update { $0 = value.userPreferences }; language = value.userPreferences.language; loadTranslations()
        workspace.restoreProjectConfiguration(value.workspace)
        for (key, option) in value.viewOptions {
            switch option {
            case .bool(let flag): UserDefaults.standard.set(flag, forKey: key)
            case .number(let number): UserDefaults.standard.set(number, forKey: key)
            case .string(let text): UserDefaults.standard.set(text, forKey: key)
            default: break
            }
        }
        simulation = value.simulation; conductor.setSimulation(value.simulation)
        if value.userPreferences.restorePlayhead {
            sceneID = value.selectedSceneID.flatMap { id in project.scenes.contains { $0.id == id } ? id : nil } ?? project.scenes.first?.id
            if let saved = value.playheadFrame, (0..<project.frameRate.framesPerDay).contains(saved) { frame = saved }
        }
        selectedSourceID = project.sources.contains { $0.id == value.selectedSourceID } ? value.selectedSourceID : project.sources.first?.id ?? 0
        restoreMainWindowGeometry(value.mainWindowGeometry)
    }
    func resolveMainWindow(_ window: NSWindow) {
        guard mainWindow !== window else { return }
        mainWindow = window; interfacePerformance.start()
        updateDocumentWindow()
        for observer in windowGeometryObservers { NotificationCenter.default.removeObserver(observer) }
        windowGeometryObservers = [NSWindow.didMoveNotification, NSWindow.didResizeNotification].map { name in
            NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleProjectConfigurationCapture() }
            }
        }
        if let fields = project.applicationSettings, let value = try? ProjectApplicationConfiguration.decode(fields) {
            restoreMainWindowGeometry(value.mainWindowGeometry)
        } else { lastKnownProjectConfiguration?.mainWindowGeometry = currentProjectConfiguration().mainWindowGeometry }
    }
    private func restoreMainWindowGeometry(_ geometry: WorkspaceWindowGeometry?) {
        guard let geometry, let window = mainWindow, restoredWindowProjectID != project.id else { return }
        let screens = NSScreen.screens.map(\.visibleFrame)
        guard let screen = screens.max(by: { a, b in
            let frame = NSRect(x: geometry.x, y: geometry.y, width: geometry.width, height: geometry.height)
            let ia = a.intersection(frame), ib = b.intersection(frame)
            return ia.width * ia.height < ib.width * ib.height
        }) ?? window.screen?.visibleFrame else { return }
        let width = min(screen.width, max(window.minSize.width, geometry.width))
        let height = min(screen.height, max(window.minSize.height, geometry.height))
        let x = max(screen.minX, min(screen.maxX - width, geometry.x))
        let y = max(screen.minY, min(screen.maxY - height, geometry.y))
        restoredWindowProjectID = project.id
        window.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }
    func publishRemote() {
        guard remoteEnabled, let remote else { return }
        // Capture immutable values on the main actor. Formatting markers,
        // expanding dictionaries and JSON serialization share one bounded
        // worker, so tablet feedback cannot stall the display run loop.
        let project = project, frame = frame, activeIDs = activeShotIDs
        let cueShots = upcomingShots(limit: max(50, monitorConfiguration.cueLimit)), markerValues = sortedMarkers
        let monitorViews = monitorConfiguration.remotePayload
        let projectLocked = isProjectLocked
        let documentIdentifier = documentSessionID.uuidString, editingAllowed = canEdit && !projectDocumentActivity.isBusy
        let selectedCueIdentifier = selectedShotID?.uuidString ?? "", selectedCueCount = selectedShotIDs.count
        let descriptions = companionDescriptionProjection.snapshot(project: project, revision: projectRevision,
                                                                   selectedCueID: selectedShotID)
        let reviewIDs = descriptions.reviewIDs
        let currentMarkerID = currentMarker?.id, sourceMap = presentation.sources
        let sceneName = scene?.name ?? "", sceneIdentifier = sceneID?.uuidString ?? ""
        let plannedRoutes = Dictionary(grouping: activeIDs.compactMap { presentation.shot(id: $0, sceneID: sceneID) }, by: \.sourceID).mapValues { $0.map { $0.route.label } }
        let usedRoutes = Dictionary(project.sources.map { ($0.id, cameraRoutesUsed($0.id)) }, uniquingKeysWith: { first, _ in first })
        let routes = switcherRoutes, outputSnapshot = snapshot
        let rehearsal = simulation, connected = simulation || snapshot?.connected == true
        let status = simulation ? "Rehearsal outputs" : busy ? "Connecting…" : snapshot?.connected == true ? "Connected" : "Disconnected"
        let sceneDescription = scene?.songDescription ?? "", sceneColor = scene?.colorLabel?.colorHex ?? ""
        let automation = automationState, clock = clockState, running = playing, recording = recording
        let ltcActive = ltcActive, ltcMonitoring = ltcMonitoring, ltcSignalPresent = ltcSignalPresent
        let receivedFrame = receivedLTCFrame, onAir = onAirSource?.id ?? 0
        let captureStatus = captureRecordingStatus, publishedAt = Date().timeIntervalSince1970
        let speed = playbackSpeed, baseSpeed = basePlaybackSpeed
        let decisions = cameraChoices.map { request in
            // The conductor keeps its schedule during label-only edits. Capture
            // the current display title before encoding feedback off the actor.
            let title = request.projectID == project.id
                ? scheduledShot(request.shotID, sceneID: request.sceneID)?.title ?? request.title
                : request.title
            return (request: request, title: title)
        }
        let audioOutputs = audioOutputs, audioOutputUID = referenceAudioOutputUID, audioVolume = referenceAudioVolume
        let audioMuted = mediaMuted, outputUnavailable = referenceAudioOutputUnavailable, hasAudio = referenceSelectedAudioHasTrack, effectiveAudioMuted = referenceAudioEffectiveMuted
        let mediaReady = mediaPlayer?.currentItem?.status == .readyToPlay, mediaLoaded = mediaPlayer != nil
        let mediaStatus = mediaMessage, audioStatus = referenceSelectedAudioMessage
        let audioSource = songAudioSource.rawValue, audioReady = referenceSelectedAudioPlayer?.currentItem?.status == .readyToPlay
        remoteStateEncoder.submit(build: {
            let rate = project.frameRate
            let cues = cueShots.map { shot -> [String: Any] in
                ["id": shot.id.uuidString, "camera": shot.sourceID, "alternativeCamera": shot.alternativeSourceID ?? 0,
                 "source": sourceMap[shot.sourceID]?.name ?? "Unmapped", "start": Timecode.format(shot.startFrame, rate: rate),
                 "frame": shot.startFrame, "remaining": Double(shot.startFrame - frame) / rate.actual,
                 "title": shot.title, "notes": shot.notes, "active": activeIDs.contains(shot.id), "route": shot.route.label,
                 "needsReview": reviewIDs.contains(shot.id)]
            }
            let markers = markerValues.map { marker -> [String: Any] in
                ["id": marker.id.uuidString, "title": marker.title, "timecode": Timecode.format(marker.frame, rate: rate),
                 "frame": marker.frame, "remaining": Double(marker.frame - frame) / rate.actual, "active": marker.id == currentMarkerID]
            }
            let sources = project.sources.map { source -> [String: Any] in
                ["id": source.id, "inputID": String(source.inputID), "name": source.name, "operator": source.operatorName,
                 "defaultShotTitle": source.defaultShotTitle,
                 "routesUsed": usedRoutes[source.id] ?? [], "plannedRoutes": plannedRoutes[source.id] ?? []]
            }
            return ["apiVersion": "0.7", "switcherConnected": connected, "switcherStatus": status,
                "projectID": project.id.uuidString, "documentSessionID": documentIdentifier, "editingAllowed": editingAllowed,
                "selectedCueID": selectedCueIdentifier, "selectedCueCount": selectedCueCount,
                "selectedCue": descriptions.selectedCue, "descriptionFavorites": descriptions.favorites,
                "descriptionQueue": descriptions.queue,
                "show": project.name, "scene": sceneName, "sceneDescription": sceneDescription, "sceneColor": sceneColor, "sceneID": sceneIdentifier,
                "setlist": project.scenes.enumerated().map { ["index": $0.offset + 1, "id": $0.element.id.uuidString, "name": $0.element.name] as [String: Any] },
                "timecode": Timecode.format(frame, rate: rate), "frame": frame, "fps": rate.actual,
                "automation": automation, "clock": clock, "running": running, "recording": recording,
                "playbackSpeed": speed, "basePlaybackSpeed": baseSpeed,
                "ltcActive": ltcActive, "ltcMonitoring": ltcMonitoring, "ltcSignalPresent": ltcSignalPresent,
                "receivedTimecode": receivedFrame.map { Timecode.format($0, rate: rate) } ?? "--:--:--:--",
                "rehearsal": rehearsal, "onAir": onAir, "sources": sources, "cues": cues, "markers": markers,
                "cameraChoices": decisions.map { value in
                    let request = value.request
                    return ["requestID": request.id.uuidString, "cueID": request.shotID.uuidString,
                        "primaryCamera": request.primarySourceID, "alternativeCamera": request.alternativeSourceID,
                        "frame": request.startFrame, "title": value.title, "route": request.route.label] as [String: Any]
                },
                "referenceMedia": ["loaded": mediaLoaded, "ready": mediaReady, "hasAudio": hasAudio as Any? ?? NSNull(),
                    "status": mediaStatus, "audioStatus": audioStatus, "muted": audioMuted,
                    "effectiveMuted": effectiveAudioMuted, "audioSource": audioSource, "audioReady": audioReady,
                    "volume": audioVolume, "outputUID": audioOutputUID, "outputUnavailable": outputUnavailable],
                "audioOutputs": audioOutputs.map { ["uid": $0.id, "name": $0.name] },
                "publishedAt": publishedAt,
                "monitorViews": monitorViews,
                "projectLocked": project.editProtection != nil && projectLocked,
                "outputs": routes.map { route in ["kind": route.kind.rawValue, "index": route.index + 1, "label": route.label,
                    "inputID": connected ? outputSnapshot?.input(on: route).map(String.init) ?? "" : "",
                    "managed": project.settings.controlPermissions.permits(route), "record": project.settings.rehearsalRoutes.contains(route)] as [String: Any] },
                "allowMacros": project.settings.controlPermissions.allowMacros,
                "captureRecording": ["phase": captureStatus.phase.rawValue, "seconds": captureStatus.elapsedSeconds,
                    "videoFrames": captureStatus.videoFrames, "audioFrames": captureStatus.audioFrames]]
        }) { [weak remote] data in remote?.updateState(data) }
    }
}
