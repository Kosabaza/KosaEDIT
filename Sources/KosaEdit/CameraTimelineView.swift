import SwiftUI
import AppKit
import KosaCore

private struct TimelineContentRevision: Hashable {
    let projectID: UUID
    let project: UInt64
    let sceneID: UUID?
    let wholeSetlist: Bool
    let layout: String
    let zoom: Double
    let rowHeight: CGFloat
    let beatGrid: Bool
    let snapToBeat: Bool
    let magnet: Bool
    let playheadSnap: Bool
    let selectedShotID: UUID?
    let selectedShotIDs: Set<UUID>
    let canEdit: Bool
    let language: String
    let translations: UInt64
    let setlistWaveformRevision: UInt64
    let mediaDuration: Double
    var selectionRevealID: UUID? = nil
    var shortcuts: [String: TimelineShortcutBinding] = [:]
}

private struct TimelineLabelContentRevision: Hashable {
    let projectID: UUID
    let project: UInt64
    let sceneID: UUID?
    let wholeSetlist: Bool
    let layout: String
    let rowHeight: CGFloat
    let language: String
    let titles: [String]
}

private struct TimelineSurfaceRevision: Equatable {
    let content: TimelineContentRevision
    let labels: TimelineLabelContentRevision
    let viewportWidth: Double
    let follow: Bool
    let focused: Bool
    let keyboardActive: Bool
    let canNavigate: Bool
    let projectLocked: Bool
    let rippleScope: String
    let showsFocusControls: Bool
    let allowsKeyboardNavigation: Bool
}

/// AppStore publishes switcher status independently of timeline structure. The
/// clock and activity subscribers update their own leaves; unchanged status
/// must not reconstruct the toolbar, AppKit bridge or keyboard/focus overlays.
private struct TimelineSurfaceBoundary<Content: View>: View, Equatable {
    let revision: TimelineSurfaceRevision
    let content: () -> Content
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.revision == rhs.revision }
    var body: some View { content() }
}

/// Cuts change only the previous/new shot decorations. They must not replace
/// the prefetched NSHostingView or recreate its native drag handles.
final class TimelineShotActivity: ObservableObject {
    @Published private(set) var active: Bool
    init(active: Bool) { self.active = active }
    func update(_ value: Bool) { if active != value { active = value } }
}

final class TimelineActivityState: ObservableObject {
    @Published private(set) var activeIDs: Set<UUID> = []
    private final class WeakFlag { weak var value: TimelineShotActivity?; init(_ value: TimelineShotActivity) { self.value = value } }
    private var flags: [UUID: WeakFlag] = [:]
    func flag(for id: UUID) -> TimelineShotActivity {
        if let value = flags[id]?.value { return value }
        if flags.count > 512 { flags = flags.filter { $0.value.value != nil } }
        let value = TimelineShotActivity(active: activeIDs.contains(id)); flags[id] = WeakFlag(value); return value
    }
    func update(_ values: Set<UUID>) {
        guard values != activeIDs else { return }
        let changed = values.symmetricDifference(activeIDs)
        activeIDs = values
        for id in changed { flags[id]?.value?.update(values.contains(id)) }
    }
    func reset(_ values: Set<UUID>) { flags = flags.filter { $0.value.value != nil }; update(values) }
}

struct CameraTimelineView: View {
    @EnvironmentObject var store: AppStore
    @AppStorage("timeline.wholeSetlist") private var storedWholeSetlist = false
    @AppStorage("timeline.magnet") private var magnet = true
    @AppStorage("timeline.playheadSnap") private var playheadSnap = true
    @AppStorage("workspace.timelineFocus") private var timelineFocus = false
    @AppStorage("timeline.beatGrid") private var beatGrid = false
    @AppStorage("timeline.beatSnap") private var snapToBeat = false
    @AppStorage("timeline.follow") private var follow = true
    @AppStorage("timeline.rowHeight") private var storedRowHeight = 62.0
    @State private var keyboardActive = false
    @State private var trackViewportWidth = 750.0
    @State private var renderCache = TimelineRenderCache()
    @State private var overviewCache = TimelineOverviewDrawingCache()
    @State private var waveformRevision: UInt64 = 0
    @State private var activity = TimelineActivityState()
    @State private var groupDragPreview = TimelineGroupDragPreview()
    @State private var selectionReveal: TimelineSelectionReveal?
    private let layoutOverride: TimelineLayout?
    private let scopeOverride: Binding<Bool>?
    private let zoomOverride: Binding<Double>?
    private let rowHeightOverride: CGFloat?
    private var rowHeight: CGFloat { rowHeightOverride ?? (storedRowHeight.isFinite ? min(120, max(36, storedRowHeight)) : 62) }
    private let showsFocusControls: Bool
    private let allowsKeyboardNavigation: Bool

    init(layout: TimelineLayout? = nil, scope: Binding<Bool>? = nil, zoom: Binding<Double>? = nil,
         rowHeight: CGFloat? = nil, showsFocusControls: Bool = true, allowsKeyboardNavigation: Bool = false) {
        layoutOverride = layout; scopeOverride = scope; zoomOverride = zoom
        self.rowHeightOverride = rowHeight; self.showsFocusControls = showsFocusControls
        self.allowsKeyboardNavigation = allowsKeyboardNavigation
    }
    private var wholeSetlist: Bool { scopeOverride?.wrappedValue ?? storedWholeSetlist }
    private var scopeBinding: Binding<Bool> { scopeOverride ?? $storedWholeSetlist }
    private var zoomBinding: Binding<Double> { zoomOverride ?? $store.zoom }
    private var pixelsPerSecond: Double { TimelineZoom.clamped(zoomBinding.wrappedValue) }
    private var layout: TimelineLayout { layoutOverride ?? store.layout }
    private var renderData: TimelineRenderData { renderCache.resolve(project: store.project, revision: store.projectRevision, sceneID: store.sceneID, wholeSetlist: wholeSetlist, cameras: layout == .cameras) }
    private var scenes: [ShowScene] { renderData.scenes }
    private var projection: TimelineProjection { renderData.projection }
    private var width: CGFloat { max(trackViewportWidth, Double(projection.duration) / store.project.frameRate.actual * pixelsPerSecond) }
    private var lanes: [TimelineLane] { renderData.lanes.filter { !store.project.timelineLanes.isHidden(sourceID: $0.source?.id, route: $0.route) } }
    private var contentRevision: TimelineContentRevision {
        .init(projectID: store.project.id, project: store.projectRevision, sceneID: store.sceneID, wholeSetlist: wholeSetlist,
              layout: layout.rawValue, zoom: pixelsPerSecond, rowHeight: rowHeight,
              beatGrid: beatGrid, snapToBeat: snapToBeat, magnet: magnet, playheadSnap: playheadSnap,
              selectedShotID: store.selectedShotID, selectedShotIDs: store.selectedShotIDs,
              canEdit: store.canEdit, language: store.language, translations: store.translationRevision,
              setlistWaveformRevision: waveformRevision, mediaDuration: store.mediaDuration, selectionRevealID: selectionReveal?.id,
              shortcuts: store.preferences.configuration.timelineShortcuts)
    }
    private var contentHeight: CGFloat { 188 + CGFloat(lanes.count) * rowHeight }
    private var labelContentRevision: TimelineLabelContentRevision {
        .init(projectID: store.project.id, project: store.projectRevision, sceneID: wholeSetlist ? nil : store.sceneID,
              wholeSetlist: wholeSetlist, layout: layout.rawValue, rowHeight: rowHeight, language: store.language,
              titles: ["TIMECODE", wholeSetlist ? "SETLIST" : "SONG", "MARKERS", "REFERENCE", "VIDEO"].map(store.tr))
    }
    var body: some View {
        TimelineSurfaceBoundary(revision: .init(content: contentRevision, labels: labelContentRevision,
            viewportWidth: trackViewportWidth, follow: follow, focused: timelineFocus, keyboardActive: keyboardActive,
            canNavigate: store.canNavigateTimeline, projectLocked: store.isProjectLocked, rippleScope: store.timelineRippleScope.rawValue,
            showsFocusControls: showsFocusControls, allowsKeyboardNavigation: allowsKeyboardNavigation), content: { surface })
            .equatable()
            .onAppear { store.setlistWaveforms.sync(project: store.project) }
            .onChange(of: store.projectRevision) { _, _ in store.setlistWaveforms.sync(project: store.project, checkFiles: false) }
            .onChange(of: store.project.id) { _, _ in store.setlistWaveforms.sync(project: store.project); activity.reset(store.activeShotIDs) }
            .onReceive(store.setlistWaveforms.$revision) { waveformRevision = $0 }
            .onReceive(store.$activeShotIDs) { activity.update($0) }
    }
    private var surface: some View {
        VStack(spacing: 0) {
            controls
            selectionControls
            SmoothTimelineScrollView(contentWidth: width, contentHeight: contentHeight,
                                     pixelsPerSecond: pixelsPerSecond, playback: store.playback,
                                     projection: projection, preferredSceneID: store.sceneID, follow: follow,
                                     contentRevision: AnyHashable(contentRevision),
                                     labelContentRevision: AnyHashable(labelContentRevision),
                                     canScrub: store.canNavigateTimeline,
                                     onScrub: { location in
                                         if store.sceneID != location.sceneID { store.selectScene(location.sceneID, seekToStart: false) }
                                         store.seek(location.frame)
                                     },
                                     onViewportWidthChange: { trackViewportWidth = $0 },
                                     selectionReveal: selectionReveal,
                                     content: { viewport in tracks(viewport).environmentObject(store) }, labels: { viewport in labels(viewport).environmentObject(store) })
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.inset)
                .background {
                    if allowsKeyboardNavigation {
                        TimelineKeyboardNavigation(store: store, wholeSetlist: wholeSetlist, layout: layout,
                            onZoom: { command in zoomBinding.wrappedValue = TimelineZoom.adjusted(pixelsPerSecond, command: command) }) { keyboardActive = $0 }
                    }
                }
                .overlay {
                    if keyboardActive && allowsKeyboardNavigation {
                        Rectangle().stroke(Theme.accent.opacity(0.85), lineWidth: 2).allowsHitTesting(false)
                    }
                }
                .help(allowsKeyboardNavigation ? store.tr("Click timeline to use J K L and arrow keys") : "")
        }
    }
    private var selectionControls: some View {
        let visibility = store.timelineSelectionVisibility(wholeSetlist: wholeSetlist, cameras: layout == .cameras)
        return HStack(spacing: 10) {
            Text(String(format: store.tr("%d selected · %d hidden · %d songs"), visibility.selected.count, visibility.hiddenIDs.count, visibility.songCount))
                .monospacedDigit().lineLimit(1).layoutPriority(1)
                .accessibilityIdentifier("timeline-selection-summary")
                .help(store.tr("Hidden selection includes hidden lanes, other songs and shots outside the displayed song segment."))
            Spacer(minLength: 0)
            Menu {
                Button(store.tr("Show selected")) { showSelected() }.disabled(visibility.selected.isEmpty)
                Button(store.tr("Remove hidden from selection")) {
                    store.removeHiddenTimelineSelection(wholeSetlist: wholeSetlist, cameras: layout == .cameras)
                }.disabled(visibility.hiddenIDs.isEmpty)
            } label: { Label(store.tr("Selection"), systemImage: "checkmark.circle") }
                .accessibilityIdentifier("timeline-selection-actions")
        }.font(.system(size: 10)).foregroundStyle(Theme.muted).controlSize(.small)
            .padding(.horizontal, 10).padding(.bottom, 6)
    }
    private func showSelected() {
        let visibility = store.timelineSelectionVisibility(wholeSetlist: wholeSetlist, cameras: layout == .cameras)
        let selected = visibility.selected
        guard !selected.isEmpty else { return }
        if visibility.requiresWholeSetlist { scopeBinding.wrappedValue = true }
        store.revealSelectedTimelineLanes(cameras: layout == .cameras)
        let data = renderData
        let segments = Dictionary(uniqueKeysWithValues: data.projection.segments.map { ($0.sceneID, $0) })
        let intervals = selected.compactMap { item -> (TimelineSelectedShot, Int64, Int64)? in
            guard let segment = segments[item.sceneID] else { return nil }
            let first = max(segment.sourceStart, item.shot.startFrame)
            let end = min(segment.sourceStart + segment.duration, item.shot.endFrame)
            guard first < end else { return nil }
            return (item, segment.visualFrame(for: first), segment.visualFrame(for: end))
        }
        guard let start = intervals.map(\.1).min(), let end = intervals.map(\.2).max() else { return }
        let fitted = TimelineZoom.fitted(durationFrames: max(1, end - start), rate: store.project.frameRate, viewportWidth: max(1, trackViewportWidth - 32))
        zoomBinding.wrappedValue = min(pixelsPerSecond, fitted)
        let anchor = intervals.first { $0.0.shot.id == store.selectedShotID }?.0 ?? intervals[0].0
        let laneID = TimelineLane.key(sourceID: layout == .cameras ? anchor.shot.sourceID : nil, route: anchor.shot.route)
        let row = lanes.firstIndex { $0.id == laneID } ?? 0
        selectionReveal = .init(rect: CGRect(x: Double(start) / store.project.frameRate.actual * pixelsPerSecond,
            y: 188 + Double(row) * rowHeight, width: max(1, Double(end - start) / store.project.frameRate.actual * pixelsPerSecond), height: rowHeight))
    }
    private var controls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { scopePicker(showsKeyboardHint: true); followControl; Spacer(minLength: 0); optionsMenu; focusButtons }.fixedSize(horizontal: true, vertical: false)
            HStack(spacing: 6) {
                scopePicker(showsKeyboardHint: false)
                followControl
                Spacer(minLength: 0)
                optionsMenu
                focusButtons
            }
            HStack(spacing: 6) {
                followControl
                Spacer(minLength: 0)
                Menu {
                    Picker(store.tr("Timeline scope"), selection: scopeBinding) { Text(store.tr("Selected song")).tag(false); Text(store.tr("Whole setlist")).tag(true) }
                    options
                    Divider()
                    Button(store.tr("Zoom out timeline")) { zoomBinding.wrappedValue = TimelineZoom.adjusted(pixelsPerSecond, command: .zoomOut) }
                    Button(store.tr("Fit timeline")) { fitTimeline() }.disabled(projection.duration <= 0)
                    Button(store.tr("Zoom in timeline")) { zoomBinding.wrappedValue = TimelineZoom.adjusted(pixelsPerSecond, command: .zoomIn) }
                    if showsFocusControls {
                        Divider()
                        Button(store.tr(timelineFocus ? "Restore workspace" : "Focus timeline")) { timelineFocus.toggle() }
                        Button(store.tr("Full screen timeline")) { timelineFocus = true; store.mainWindow?.toggleFullScreen(nil) }
                    }
                } label: { Image(systemName: "ellipsis.circle") }.help(store.tr("Timeline options"))
            }
        }.font(.system(size: 10)).foregroundStyle(Theme.muted).toggleStyle(.checkbox).controlSize(.small).padding(.horizontal, 10).padding(.vertical, 8)
    }
    private var followControl: some View {
        Button { follow.toggle() } label: {
            Label(store.tr("Follow"), systemImage: "scope")
                .foregroundStyle(follow ? Theme.accent : Theme.muted)
                .padding(.horizontal, 7).padding(.vertical, 4)
                .background((follow ? Theme.accent : Theme.border).opacity(follow ? 0.15 : 0.25), in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(follow ? Theme.accent.opacity(0.6) : Theme.border))
        }.buttonStyle(.plain).fixedSize()
            .accessibilityIdentifier("timeline-follow")
            .accessibilityValue(follow ? "1" : "0")
            .help(store.tr("Follow"))
    }
    private var optionsMenu: some View {
        Menu { options } label: { Image(systemName: "line.3.horizontal.decrease.circle") }
            .help(store.tr("Timeline options")).accessibilityIdentifier("timeline-options")
    }
    private func scopePicker(showsKeyboardHint: Bool) -> some View {
        HStack(spacing: 6) {
            Picker(store.tr("Timeline scope"), selection: scopeBinding) { Text(store.tr("Selected song")).tag(false); Text(store.tr("Whole setlist")).tag(true) }.labelsHidden().frame(width: 145)
            if allowsKeyboardNavigation && showsKeyboardHint {
                Text([TimelineShortcutAction.reverse, .pause, .forward, .previousFrame, .nextFrame, .previousCut, .nextCut, .zoomIn, .zoomOut]
                    .map { store.preferences.configuration.timelineShortcut($0).display }.joined(separator: " "))
                    .font(.system(size: 9, weight: keyboardActive ? .bold : .regular, design: .monospaced))
                    .foregroundStyle(keyboardActive ? Theme.accent : Theme.muted)
                    .help(store.tr(keyboardActive ? "Timeline keyboard controls active" : "Click timeline to use J K L and arrow keys"))
                    .accessibilityLabel(store.tr(keyboardActive ? "Timeline keyboard controls active" : "Click timeline to use J K L and arrow keys"))
            }
        }
    }
    private var options: some View {
        Group {
            Toggle(store.tr("Beat grid"), isOn: $beatGrid)
            Toggle(store.tr("Beat snap"), isOn: $snapToBeat)
            Toggle(store.tr("Playhead snap"), isOn: $playheadSnap)
            Picker(store.tr("Ripple trim scope"), selection: Binding(get: { store.timelineRippleScope }, set: { store.timelineRippleScope = $0 })) {
                ForEach(TimelineRippleScope.allCases, id: \.self) { Text(store.tr($0.rawValue)).tag($0) }
            }
            Button(store.tr("Ripple previous edit to playhead") + " · " + store.preferences.configuration.timelineShortcut(.ripplePrevious).display) { _ = store.rippleTrimTimeline(.previous) }.disabled(!store.canEdit || !store.canNavigateTimeline)
            Button(store.tr("Ripple next edit to playhead") + " · " + store.preferences.configuration.timelineShortcut(.rippleNext).display) { _ = store.rippleTrimTimeline(.next) }.disabled(!store.canEdit || !store.canNavigateTimeline)
            Button(store.tr("Split selected shot at playhead") + " · " + store.preferences.configuration.timelineShortcut(.split).display) { _ = store.splitTimelineShotAtPlayhead() }.disabled(store.selectedShot == nil || !store.canEdit || !store.canNavigateTimeline)
            Menu(store.tr("Move shared cut")) {
                ForEach([-5, -1, 1, 5], id: \.self) { amount in
                    Button("\(amount > 0 ? "+" : "")\(amount) " + store.tr("frames")) { _ = store.nudgeTimelineBoundary(Int64(amount)) }
                }
            }.disabled(store.selectedShot == nil || !store.canEdit)
            Menu(store.tr("Timeline lanes")) {
                Button(store.tr("Configure visibility and editing locks…")) { store.settingsSection = .timeline; store.showSettings = true }
                Button(store.tr("Show all lanes")) { var value = store.project.timelineLanes; value.hiddenLaneIDs.removeAll(); store.commitTimelineLaneConfiguration(value) }.disabled(!store.canEdit)
                if layout == .cameras {
                    ForEach(Array(Set(renderData.lanes.map(\.route))).sorted { $0.label < $1.label }, id: \.self) { route in
                        Toggle(route.label, isOn: Binding(get: { !store.project.timelineLanes.isHidden(sourceID: nil, route: route) },
                            set: { store.setTimelineLaneHidden(!$0, sourceID: nil, route: route) }))
                    }
                    Divider()
                }
                ForEach(renderData.lanes) { lane in
                    let label = lane.source.map { "CAM \($0.id) · \($0.name) · \(lane.route.label)" } ?? lane.route.label
                    Toggle(label, isOn: Binding(get: { !store.project.timelineLanes.isHidden(sourceID: lane.source?.id, route: lane.route) },
                        set: { store.setTimelineLaneHidden(!$0, sourceID: lane.source?.id, route: lane.route) }))
                        .disabled(!store.canEdit || (lane.source != nil && store.project.timelineLanes.isHidden(sourceID: nil, route: lane.route)))
                }
            }
            Toggle(store.tr("Magnet"), isOn: $magnet)
            Toggle(store.tr("Follow"), isOn: $follow)
        }
    }
    @ViewBuilder private var focusButtons: some View {
        Button { zoomBinding.wrappedValue = TimelineZoom.adjusted(pixelsPerSecond, command: .zoomOut) } label: { Image(systemName: "minus.magnifyingglass") }
            .help(store.tr("Zoom out timeline") + " (−)").accessibilityLabel(store.tr("Zoom out timeline"))
        Button { fitTimeline() } label: { Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right") }
            .help(store.tr("Fit timeline")).accessibilityLabel(store.tr("Fit timeline"))
            .disabled(projection.duration <= 0)
        Button { zoomBinding.wrappedValue = TimelineZoom.adjusted(pixelsPerSecond, command: .zoomIn) } label: { Image(systemName: "plus.magnifyingglass") }
            .help(store.tr("Zoom in timeline") + " (+)").accessibilityLabel(store.tr("Zoom in timeline"))
        if showsFocusControls {
            Button { timelineFocus.toggle() } label: { Image(systemName: timelineFocus ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }
                .help(store.tr(timelineFocus ? "Restore workspace" : "Focus timeline"))
            Button { timelineFocus = true; store.mainWindow?.toggleFullScreen(nil) } label: { Image(systemName: "rectangle.expand.vertical") }
                .help(store.tr("Full screen timeline"))
        }
    }
    private func fitTimeline() {
        zoomBinding.wrappedValue = TimelineZoom.fitted(durationFrames: projection.duration,
            rate: store.project.frameRate, viewportWidth: max(1, trackViewportWidth - 12))
    }
    private func labels(_ viewport: TimelineViewport) -> some View {
        let headers: [(String, Double, Double)] = [("TIMECODE", 0, 44), (wholeSetlist ? "SETLIST" : "SONG", 44, 28), ("MARKERS", 72, 28), ("REFERENCE", 100, 44), ("VIDEO", 144, 44)]
        let rows = Array(viewport.laneRange(count: lanes.count, rowHeight: rowHeight))
        return ZStack(alignment: .topLeading) {
            ForEach(headers.indices.filter { viewport.intersectsRow(top: headers[$0].1, height: headers[$0].2) }, id: \.self) { index in
                Text(store.tr(headers[index].0)).frame(width: 150, height: headers[index].2)
                    .offset(y: headers[index].1 - viewport.rect.minY)
            }
            ForEach(rows, id: \.self) { index in
                let lane = lanes[index]
                VStack(alignment: .leading, spacing: 3) {
                    if let source = lane.source {
                        HStack(spacing: 4) {
                            Text("CAM \(source.id)").fixedSize()
                            SourceNameLabel(sourceID: source.id, fontSize: 9)
                        }.foregroundStyle(Color(hex: source.colorHex))
                            .contextMenu { Button(store.tr("Rename camera…")) { store.requestRenameSource(source.id) } }
                    } else { Text(lane.route.label).lineLimit(1).foregroundStyle(Theme.muted) }
                    if lane.source != nil { Text(lane.route.label).lineLimit(1) }
                }.padding(.horizontal, 8).frame(width: 150, alignment: .leading).frame(height: rowHeight)
                    .background(Theme.panel).overlay(alignment: .bottom) { Divider() }
                    .overlay(alignment: .trailing) {
                        if store.project.timelineLanes.isLocked(sourceID: lane.source?.id, route: lane.route) {
                            Image(systemName: "lock.fill").padding(5).help(store.tr("Timeline lane locked"))
                        }
                    }
                    .contextMenu {
                        let locked = store.project.timelineLanes.isLocked(sourceID: lane.source?.id, route: lane.route)
                        let inherited = lane.source != nil && store.project.timelineLanes.isLocked(sourceID: nil, route: lane.route)
                        Button(store.tr(inherited ? "Unlock entire output" : locked ? "Unlock timeline lane" : "Lock timeline lane")) { store.setTimelineLaneLocked(!locked, sourceID: inherited ? nil : lane.source?.id, route: lane.route) }.disabled(!store.canEdit)
                        Button(store.tr("Hide timeline lane")) { store.setTimelineLaneHidden(true, sourceID: lane.source?.id, route: lane.route) }.disabled(!store.canEdit)
                        Button(store.tr("Configure visibility and editing locks…")) { store.settingsSection = .timeline; store.showSettings = true }
                    }
                    .offset(y: 188 + Double(index) * rowHeight - viewport.rect.minY)
            }
        }.frame(width: 150, height: viewport.rect.height, alignment: .topLeading).font(.system(size: 9)).foregroundStyle(Theme.muted).clipped()
    }
    private func tracks(_ viewport: TimelineViewport) -> some View {
        let data = renderData
        let contextProjectID = store.project.id
        let contextDocumentSessionID = store.documentSessionID
        let rate = store.project.frameRate.actual
        let frames = Int64(floor(viewport.rect.minX / pixelsPerSecond * rate))..<Int64(ceil(viewport.rect.maxX / pixelsPerSecond * rate) + 1)
        let segments = data.visibleSegments(frames: frames)
        let nativeBudget = TimelineInteractiveShotPlan.budget(lanes: viewport.laneRange(count: lanes.count, rowHeight: rowHeight).count, segments: segments.count)
        return ZStack(alignment: .topLeading) {
            ForEach(segments) { segment in
                if let scene = data.sceneLookup[segment.sceneID] {
                    let startX = Double(segment.visualStart) / rate * pixelsPerSecond
                    let endX = Double(segment.visualEnd) / rate * pixelsPerSecond
                    let left = max(startX, viewport.rect.minX)
                    let right = min(endX, viewport.rect.maxX)
                    if right > left {
                        sceneTracks(scene, xRange: (left - startX)..<(right - startX), viewport: viewport, data: data, nativeBudget: nativeBudget)
                            .offset(x: left - viewport.rect.minX)
                    }
                }
            }
        }.frame(width: viewport.rect.width, height: viewport.rect.height, alignment: .topLeading)
            .overlay {
                TimelineMarqueeSelection(plan: marqueePlan(viewport, data: data, nativeBudget: nativeBudget),
                    identity: AnyHashable("\(store.project.id)-\(store.documentSessionID)-\(store.projectRevision)-\(layout.rawValue)-\(wholeSetlist)"),
                    selectedIDs: store.selectedShotIDs, primaryID: store.selectedShotID,
                    onCommit: { ids, primary in
                        guard store.project.id == contextProjectID, store.documentSessionID == contextDocumentSessionID else { return }
                        store.setTimelineShotSelection(ids, primaryID: primary)
                    },
                    onDoubleClick: { point in
                        guard store.project.id == contextProjectID, store.documentSessionID == contextDocumentSessionID else { return }
                        createShot(at: point, viewport: viewport, data: data)
                    })
                    .help(store.tr("Drag empty space to select shots; Shift-click to add or remove a shot"))
            }.clipped()
    }
    private func marqueePlan(_ viewport: TimelineViewport, data: TimelineRenderData, nativeBudget: Int) -> TimelineMarqueeSelectionPlan {
        let rate = store.project.frameRate.actual
        let visibleFrames = Int64(floor(viewport.rect.minX / pixelsPerSecond * rate))..<Int64(ceil(viewport.rect.maxX / pixelsPerSecond * rate) + 1)
        var items: [TimelineMarqueeSelectionPlan.Item] = []
        for segment in data.visibleSegments(frames: visibleFrames) {
            guard let scene = data.sceneLookup[segment.sceneID] else { continue }
            let startX = Double(segment.visualStart) / rate * pixelsPerSecond
            let xRange = (max(startX, viewport.rect.minX) - startX)..<(min(Double(segment.visualEnd) / rate * pixelsPerSecond, viewport.rect.maxX) - startX)
            let frames = (scene.startFrame + Int64(floor(xRange.lowerBound / pixelsPerSecond * rate)))..<(scene.startFrame + Int64(ceil(xRange.upperBound / pixelsPerSecond * rate)) + 1)
            for row in viewport.laneRange(count: lanes.count, rowHeight: rowHeight) {
                let lane = lanes[row]
                let drawing = overviewDrawing(lane, scene: scene, xRange: xRange, frames: frames, data: data, nativeBudget: nativeBudget)
                var nativeIDs = Set(drawing.interactive.shots.map(\.id))
                if let selected = store.selectedShotID { nativeIDs.insert(selected) }
                let blockHeight = max(28, rowHeight - 14)
                let y = 188 + Double(row) * rowHeight + (rowHeight - blockHeight) / 2 - viewport.rect.minY
                for (id, interval) in drawing.intervals {
                    let x = Double(segment.visualStart + interval.start - scene.startFrame) / rate * pixelsPerSecond - viewport.rect.minX
                    let actualWidth = max(0.001, Double(interval.end - interval.start) / rate * pixelsPerSecond)
                    let rectangle = CGRect(x: x, y: y, width: actualWidth, height: blockHeight)
                    items.append(.init(id: id, rect: rectangle, hitRect: nativeIDs.contains(id) ?
                        CGRect(x: x, y: y, width: max(8, actualWidth), height: blockHeight) : nil))
                }
            }
        }
        return .init(bounds: CGRect(x: 0, y: max(0, 188 - viewport.rect.minY), width: viewport.rect.width,
            height: max(0, min(viewport.rect.height, contentHeight - viewport.rect.minY) - max(0, 188 - viewport.rect.minY))), items: items)
    }
    private func createShot(at point: CGPoint, viewport: TimelineViewport, data: TimelineRenderData) {
        let row = Int(floor((point.y + viewport.rect.minY - 188) / rowHeight))
        guard lanes.indices.contains(row), point.x.isFinite,
              let location = projection.location(at: Int64(max(0, (point.x + viewport.rect.minX) / pixelsPerSecond * store.project.frameRate.actual))) else { return }
        let lane = lanes[row]
        guard !store.project.timelineLanes.isLocked(sourceID: lane.source?.id, route: lane.route) else { return }
        store.newShotEditor(sceneID: location.sceneID, sourceID: lane.source?.id, start: location.frame, route: lane.route)
    }
    private func sceneTracks(_ scene: ShowScene, xRange: Range<Double>, viewport: TimelineViewport, data: TimelineRenderData, nativeBudget: Int) -> some View {
        let w = xRange.upperBound - xRange.lowerBound
        let rows = Array(viewport.laneRange(count: lanes.count, rowHeight: rowHeight))
        let rate = store.project.frameRate.actual
        let selectedLaneID = store.selectedShot.map { TimelineLane.key(sourceID: layout == .cameras ? $0.sourceID : nil, route: $0.route) }
        let markerFrames = (scene.startFrame + Int64(floor(max(0, xRange.lowerBound - 240) / pixelsPerSecond * rate)))..<(scene.startFrame + Int64(ceil(xRange.upperBound / pixelsPerSecond * rate)) + 1)
        return ZStack(alignment: .topLeading) {
            if viewport.intersectsRow(top: 0, height: 44) { ruler(scene, xRange: xRange).offset(y: -viewport.rect.minY) }
            if viewport.intersectsRow(top: 44, height: 28) {
                Button { store.selectScene(scene.id) } label: {
                    Text("\(scene.name) · \(store.tc(scene.startFrame))").font(.system(size: 10, weight: .bold)).lineLimit(1).padding(.horizontal, 6)
                        .frame(width: w, height: 28, alignment: .leading)
                        .background((scene.colorLabel.map { Color(hex: $0.colorHex) } ?? Theme.accent).opacity(store.sceneID == scene.id ? 0.3 : 0.17))
                        .overlay(alignment: .bottom) { if let color = scene.colorLabel { Rectangle().fill(Color(hex: color.colorHex)).frame(height: 3) } }
                }.buttonStyle(.plain).help([scene.name, store.tc(scene.startFrame), scene.songDescription ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")).offset(y: 44 - viewport.rect.minY)
            }
            if viewport.intersectsRow(top: 72, height: 28) {
                ZStack(alignment: .leading) {
                    Theme.panel.opacity(0.5)
                    if pixelsPerSecond < 4 {
                        markerOverview(scene, xRange: xRange, data: data)
                    } else {
                        ForEach(data.visibleMarkers(sceneID: scene.id, frames: markerFrames)) { marker in
                            MarkerBlock(store: store, marker: marker, scene: scene, origin: scene.startFrame, pixelsPerSecond: pixelsPerSecond, magnet: magnet, rate: store.project.frameRate, edges: data.markerEdges[scene.id] ?? []).offset(x: -xRange.lowerBound)
                        }
                    }
                }.frame(width: w, height: 28).clipped().offset(y: 72 - viewport.rect.minY)
            }
            if viewport.intersectsRow(top: 100, height: 44) { waveform(scene, xRange: xRange).offset(y: 100 - viewport.rect.minY) }
            if viewport.intersectsRow(top: 144, height: 44) { videoTrack(scene, xRange: xRange).offset(y: 144 - viewport.rect.minY) }
            ForEach(rows, id: \.self) { index in
                laneView(lanes[index], scene: scene, xRange: xRange, data: data, nativeBudget: nativeBudget).offset(y: 188 + Double(index) * rowHeight - viewport.rect.minY)
                    .zIndex(selectedLaneID == lanes[index].id ? 2 : 0)
            }
            if xRange.lowerBound == 0 { Rectangle().fill(Theme.accent.opacity(0.3)).frame(width: 1, height: viewport.rect.height).allowsHitTesting(false) }
        }.frame(width: w, height: viewport.rect.height, alignment: .topLeading).clipped()
    }
    private func ruler(_ scene: ShowScene, xRange: Range<Double>) -> some View {
        Canvas { context, size in
            guard let grid = TimelineGridPlan(pixels: xRange, pixelsPerSecond: pixelsPerSecond,
                intervalSeconds: TimelineZoom.rulerInterval(pixelsPerSecond: pixelsPerSecond),
                minimumPixelSpacing: 90, maximumLineCount: 256) else { return }
            for index in 0..<grid.count {
                let px = grid.pixel(at: index)
                let second = (px + xRange.lowerBound) / pixelsPerSecond
                var path = Path(); path.move(to: .init(x: px, y: 29)); path.addLine(to: .init(x: px, y: 44)); context.stroke(path, with: .color(Theme.border), lineWidth: 1)
                context.draw(Text(store.tc(scene.startFrame + Int64((second * store.project.frameRate.actual).rounded()))).font(.system(size: 9, design: .monospaced)).foregroundColor(Theme.muted), at: .init(x: px + 5, y: 18), anchor: .leading)
            }
        }.frame(width: xRange.upperBound - xRange.lowerBound, height: 44).background(Theme.panel).contentShape(Rectangle())
    }
    private func seekAt(_ position: CGFloat, scene: ShowScene) {
        let frame = max(scene.startFrame, min(scene.startFrame + scene.durationFrames - 1, scene.startFrame + Int64(position / pixelsPerSecond * store.project.frameRate.actual)))
        if store.sceneID != scene.id { store.selectScene(scene.id) }
        store.seek(frame)
    }
    private func waveform(_ scene: ShowScene, xRange: Range<Double>) -> some View {
        let waveform = store.setlistWaveforms.waveform(for: scene)
        let clip = scene.effectiveAudioClip
        return Canvas { context, size in
            guard let waveform, !waveform.peaks.isEmpty, let clip,
                  let range = clip.timelineRange(in: scene, rate: store.project.frameRate, assetDurationSeconds: waveform.duration) else { return }
            var path = Path(); let audioWidth = waveform.duration * pixelsPerSecond
            guard audioWidth > 0 else { return }
            let count = waveform.peaks.count
            let offset = Double(clip.timelineStartFrame - scene.startFrame) / store.project.frameRate.actual * pixelsPerSecond
            let left = max(xRange.lowerBound, Double(range.lowerBound - scene.startFrame) / store.project.frameRate.actual * pixelsPerSecond)
            let right = min(xRange.upperBound, Double(range.upperBound - scene.startFrame) / store.project.frameRate.actual * pixelsPerSecond,
                            offset + (min(clip.sourceOutSeconds ?? waveform.duration, waveform.duration) - clip.sourceInSeconds) * pixelsPerSecond)
            guard left < right else { return }
            let sourceLeft = min(waveform.duration, max(0, clip.sourceInSeconds + (left - offset) / pixelsPerSecond))
            let sourceRight = min(waveform.duration, max(0, clip.sourceInSeconds + (right - offset) / pixelsPerSecond))
            let first = max(0, min(count, Int(floor(sourceLeft / waveform.duration * Double(count))) - 1))
            let end = max(first, min(count, Int(ceil(sourceRight / waveform.duration * Double(count))) + 1))
            context.clip(to: Path(CGRect(x: left - xRange.lowerBound, y: 0, width: right - left, height: size.height)))
            for i in first..<end {
                let sourceTime = Double(i) / Double(count) * waveform.duration
                guard sourceTime < sourceRight else { continue }
                let px = offset + (sourceTime - clip.sourceInSeconds) * pixelsPerSecond - xRange.lowerBound
                let h = Double(min(1, max(0, waveform.peaks[i]))) * 19; path.move(to: .init(x: px, y: 22-h)); path.addLine(to: .init(x: px, y: 22+h))
            }
            context.stroke(path, with: .color(Theme.green.opacity(0.6)), lineWidth: max(1, audioWidth / Double(count)))
        }.frame(width: xRange.upperBound - xRange.lowerBound, height: 44).background(Theme.panel.opacity(0.35)).clipped()
    }
    private func videoTrack(_ scene: ShowScene, xRange: Range<Double>) -> some View {
        let clip = scene.effectiveVideoClip
        let duration = store.scene?.effectiveVideoClip?.path == clip?.path && store.mediaDuration > 0 ? store.mediaDuration : nil
        let range = clip?.timelineRange(in: scene, rate: store.project.frameRate, assetDurationSeconds: duration)
        let rate = store.project.frameRate.actual
        return ZStack(alignment: .leading) {
            Theme.panel.opacity(0.35)
            if let clip, let range {
                let start = max(xRange.lowerBound, Double(range.lowerBound - scene.startFrame) / rate * pixelsPerSecond)
                let end = min(xRange.upperBound, Double(range.upperBound - scene.startFrame) / rate * pixelsPerSecond)
                if end > start {
                    HStack(spacing: 6) {
                        Image(systemName: "film")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(URL(fileURLWithPath: clip.path).lastPathComponent).fontWeight(.semibold)
                            Text(String(format: "%.2f s → ", clip.sourceInSeconds) + (clip.sourceOutSeconds.map { String(format: "%.2f s", $0) } ?? store.tr("File end"))).foregroundStyle(Theme.muted)
                        }.lineLimit(1)
                        Spacer(minLength: 0)
                    }.font(.system(size: 9)).padding(.horizontal, 8).frame(width: max(1, end-start), height: 36, alignment: .leading)
                        .background(Theme.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Theme.accent.opacity(0.5))).contentShape(Rectangle())
                        .gesture(SpatialTapGesture().onEnded { value in
                            if store.sceneID != scene.id { store.selectScene(scene.id) }
                            store.seek(scene.startFrame + Int64((start + value.location.x) / pixelsPerSecond * rate))
                        })
                        .contextMenu {
                            Button(store.tr("Edit video segment")) { store.selectScene(scene.id); store.selectedShotID = nil }
                            Button(store.tr("Go to video start")) { store.seek(range.lowerBound) }
                        }.help(clip.path).offset(x: start - xRange.lowerBound)
                }
            } else if clip != nil {
                Text(store.tr("Video segment is outside this song")).foregroundStyle(.orange).padding(.leading, 12).font(.system(size: 10))
            }
        }.frame(width: xRange.upperBound-xRange.lowerBound, height: 44, alignment: .leading).clipped()
    }
    private func laneView(_ lane: TimelineLane, scene: ShowScene, xRange: Range<Double>, data: TimelineRenderData, nativeBudget: Int) -> some View {
        let rate = store.project.frameRate.actual
        let frames = (scene.startFrame + Int64(floor(xRange.lowerBound / pixelsPerSecond * rate)))..<(scene.startFrame + Int64(ceil(xRange.upperBound / pixelsPerSecond * rate)) + 1)
        let drawing = overviewDrawing(lane, scene: scene, xRange: xRange, frames: frames, data: data, nativeBudget: nativeBudget)
        var shots = drawing.interactive.shots
        if let selected = store.selectedShotID,
           !shots.contains(where: { $0.id == selected }), let shot = data.shotIndexes[scene.id]?[lane.id]?.shot(id: selected) { shots.append(shot) }
        let neighbours = data.neighbours(sceneID: scene.id, route: lane.route)
        let cameraRows = layout == .cameras ? lanes.compactMap { $0.source?.id } : []
        let originalRow = lanes.firstIndex(where: { $0.id == lane.id }) ?? 0
        return ZStack(alignment: .leading) {
          if drawing.interactive.usesOverview {
            shotOverview(lane, scene: scene, xRange: xRange, data: data, drawing: drawing)
          } else {
            Canvas { context, size in
                let secondsInterval = pixelsPerSecond < 40 ? 5.0 : 1.0
                let interval = beatGrid ? TimelineBeatGrid.intervalSeconds(bpm: scene.bpm) ?? secondsInterval : secondsInterval
                guard let grid = TimelineGridPlan(pixels: xRange, pixelsPerSecond: pixelsPerSecond, intervalSeconds: interval) else { return }
                var path = Path()
                for index in 0..<grid.count {
                    let px = grid.pixel(at: index); path.move(to: .init(x: px, y: 0)); path.addLine(to: .init(x: px, y: size.height))
                }
                context.stroke(path, with: .color(Theme.border.opacity(0.5)), lineWidth: 0.5)
            }.contentShape(Rectangle())
                .onTapGesture { store.selectedShotID = nil }
                .gesture(SpatialTapGesture(count: 2).onEnded { value in
                    guard !store.project.timelineLanes.isLocked(sourceID: lane.source?.id, route: lane.route) else { return }
                    let frame = scene.startFrame + Int64(((xRange.lowerBound + value.location.x) / pixelsPerSecond * rate).rounded(.down))
                    store.newShotEditor(sceneID: scene.id, sourceID: lane.source?.id, start: frame, route: lane.route)
                })
          }
            ForEach(shots) { shot in
                ShotBlock(store: store, shot: shot, scene: scene, pixelsPerSecond: pixelsPerSecond, snapToBeat: snapToBeat, magnet: magnet, rate: store.project.frameRate, source: data.sources[shot.sourceID], neighbours: neighbours, playheadSnap: playheadSnap, cameraRows: cameraRows, originalRow: originalRow, cameraRowHeight: rowHeight, selected: store.selectedShotIDs.contains(shot.id), active: store.activeShotIDs.contains(shot.id), height: max(28, rowHeight - 14), allowsEditing: store.canEditTimelineShot(shot), activity: activity.flag(for: shot.id), groupPreview: groupDragPreview, groupPreviewFlag: groupDragPreview.flag(for: shot.id))
                    .frame(width: max(8, Double(shot.durationFrames) / rate * pixelsPerSecond), height: max(28, rowHeight - 14), alignment: .leading)
                    .offset(x: Double(shot.startFrame - scene.startFrame) / rate * pixelsPerSecond - xRange.lowerBound).zIndex(store.selectedShotIDs.contains(shot.id) ? 2 : 0)
            }
        // A long shot can be wider than this virtualized slice. Keep its
        // timeline origin fixed instead of centering each lane's overflow.
        }.frame(width: xRange.upperBound - xRange.lowerBound, height: rowHeight, alignment: .leading).background(Theme.panel.opacity(0.2)).overlay(alignment: .bottom) { Divider().overlay(Theme.border.opacity(0.5)) }
    }

    private func overviewDrawing(_ lane: TimelineLane, scene: ShowScene, xRange: Range<Double>, frames: Range<Int64>, data: TimelineRenderData, nativeBudget: Int) -> TimelineOverviewDrawingCache.Drawing {
        let width = xRange.upperBound - xRange.lowerBound
        return overviewCache.resolve(projectID: store.project.id, revision: store.projectRevision, layout: layout.rawValue, sceneID: scene.id, laneID: lane.id, frames: frames, width: width, nativeBudget: nativeBudget) {
            data.visibleShots(sceneID: scene.id, laneID: lane.id, frames: frames, retaining: nil)
        }
    }
    private func shotOverview(_ lane: TimelineLane, scene: ShowScene, xRange: Range<Double>, data: TimelineRenderData, drawing: TimelineOverviewDrawingCache.Drawing) -> some View {
        let width = xRange.upperBound - xRange.lowerBound
        let plan = drawing.plan
        let colors = data.sources.mapValues { Color(hex: $0.colorHex) }
        return Canvas { context, size in
            for run in plan.runs {
                let range = plan.pixelRange(for: run)
                let color = colors[run.sourceID] ?? Theme.red
                let rect = CGRect(x: range.lowerBound, y: 7, width: range.upperBound - range.lowerBound, height: max(14, size.height - 14))
                context.fill(Path(rect), with: .color(color.opacity(run.enabled ? 0.32 : 0.08)))
            }
        }.frame(width: width, height: rowHeight).contentShape(Rectangle())
            .overlay {
                TimelineOverviewActivity(activity: activity, selectedIDs: store.selectedShotIDs, intervals: drawing.intervals,
                    sourceStart: scene.startFrame, pixelsPerFrame: pixelsPerSecond / store.project.frameRate.actual, pixelOrigin: xRange.lowerBound)
                    .allowsHitTesting(false)
            }
            .overlay {
                TimelineOverviewHitSurface(identifier: "timeline-overview-\(scene.id.uuidString)-\(lane.id)",
                    onTapWithModifiers: { pixel, doubleClick, anchor, modifiers in
                        overviewTap(pixel, doubleClick: doubleClick, lane: lane, scene: scene, xRange: xRange, data: data, anchor: anchor, extending: modifiers.contains(.shift))
                    }) { _, _, _ in }
            }
            .help(store.tr("Select a shot to adjust its edges, or zoom in"))
    }
    private func overviewTap(_ pixel: Double, doubleClick: Bool, lane: TimelineLane, scene: ShowScene, xRange: Range<Double>, data: TimelineRenderData, anchor: NSView, extending: Bool = false) {
        TimelineOverviewInteraction.tap(pixel, doubleClick: doubleClick, store: store, lane: lane, scene: scene,
            xRange: xRange, pixelsPerSecond: pixelsPerSecond, data: data, extending: extending, quickEdit: { shot in
                _ = TimelineQuickShotEditorPresenter.shared.show(shotID: shot.id, sceneID: scene.id, store: store,
                    anchor: anchor, rect: .init(x: max(0, pixel - 1), y: 7, width: 2, height: max(14, rowHeight - 14)))
            })
    }
    private func markerOverview(_ scene: ShowScene, xRange: Range<Double>, data: TimelineRenderData) -> some View {
        let width = xRange.upperBound - xRange.lowerBound
        let count = min(4096, max(1, Int(ceil(width))))
        let rate = store.project.frameRate.actual
        let frames = (scene.startFrame + Int64(floor(xRange.lowerBound / pixelsPerSecond * rate)))..<(scene.startFrame + Int64(ceil(xRange.upperBound / pixelsPerSecond * rate)) + 1)
        let markers = data.visibleMarkers(sceneID: scene.id, frames: frames)
        let columns = Set(markers.map { marker in
            min(count - 1, max(0, Int((Double(marker.frame - scene.startFrame) / rate * pixelsPerSecond - xRange.lowerBound) / width * Double(count))))
        })
        return Canvas { context, size in
            var path = Path()
            for column in columns {
                let x = Double(column) / Double(count) * size.width
                path.move(to: .init(x: x, y: 4)); path.addLine(to: .init(x: x, y: size.height - 4))
            }
            context.stroke(path, with: .color(Theme.accent), lineWidth: 1)
        }.frame(width: width, height: 28).contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { value in
                guard let frame = TimelineOverviewInteraction.frame(value.location.x, scene: scene, xRange: xRange, pixelsPerSecond: pixelsPerSecond, rate: store.project.frameRate) else { return }
                let tolerance = max(1, Int64(3 / pixelsPerSecond * rate))
                let range = max(scene.startFrame, frame - tolerance)..<min(scene.startFrame + scene.durationFrames, frame + tolerance + 1)
                if let marker = data.visibleMarkers(sceneID: scene.id, frames: range).min(by: { abs($0.frame - frame) < abs($1.frame - frame) }) {
                    store.editMarker(marker.id, sceneID: scene.id)
                }
            })
            .help(store.tr("MARKERS") + " · " + store.tr("Zoom in timeline"))
    }

}

/// Project selection is reduced to this lane once when its content changes.
/// Playback subscribers retain only local selection and never scan global IDs.
private struct TimelineOverviewSelectionPlan {
    let intervals: [UUID: TimelineOverviewDrawingCache.Interval]
    let selectedIDs: Set<UUID>
    let selectedIntervals: [TimelineOverviewDrawingCache.Interval]
    init(selectedIDs: Set<UUID>, intervals: [UUID: TimelineOverviewDrawingCache.Interval]) {
        self.intervals = intervals
        let local = intervals.filter { selectedIDs.contains($0.key) }
        self.selectedIDs = Set(local.keys); selectedIntervals = Array(local.values)
    }
    func activeIntervals(_ ids: Set<UUID>) -> [TimelineOverviewDrawingCache.Interval] {
        ids.compactMap { selectedIDs.contains($0) ? nil : intervals[$0] }
    }
}

private struct TimelineOverviewActivity: View {
    let activity: TimelineActivityState
    let selectedIDs: Set<UUID>
    let intervals: [UUID: TimelineOverviewDrawingCache.Interval]
    let sourceStart: Int64
    let pixelsPerFrame: Double
    let pixelOrigin: Double
    var body: some View {
        let plan = TimelineOverviewSelectionPlan(selectedIDs: selectedIDs, intervals: intervals)
        ZStack {
            TimelineOverviewActiveDecoration(activity: activity, plan: plan, sourceStart: sourceStart,
                pixelsPerFrame: pixelsPerFrame, pixelOrigin: pixelOrigin)
            TimelineOverviewHighlights(intervals: plan.selectedIntervals, sourceStart: sourceStart,
                pixelsPerFrame: pixelsPerFrame, pixelOrigin: pixelOrigin, color: .white, lineWidth: 1.5)
        }
    }
}
private struct TimelineOverviewActiveDecoration: View {
    @ObservedObject var activity: TimelineActivityState
    let plan: TimelineOverviewSelectionPlan
    let sourceStart: Int64
    let pixelsPerFrame: Double
    let pixelOrigin: Double
    var body: some View {
        TimelineOverviewHighlights(intervals: plan.activeIntervals(activity.activeIDs), sourceStart: sourceStart,
            pixelsPerFrame: pixelsPerFrame, pixelOrigin: pixelOrigin, color: Theme.red, lineWidth: 1)
    }
}
private struct TimelineOverviewHighlights: View {
    let intervals: [TimelineOverviewDrawingCache.Interval]
    let sourceStart: Int64
    let pixelsPerFrame: Double
    let pixelOrigin: Double
    let color: Color
    let lineWidth: Double
    var body: some View {
        Canvas { context, size in
            for interval in intervals {
                let start = Double(interval.start - sourceStart) * pixelsPerFrame - pixelOrigin
                let end = Double(interval.end - sourceStart) * pixelsPerFrame - pixelOrigin
                guard end > 0, start < size.width else { continue }
                let left = max(0, start), right = min(size.width, end)
                var path = Path()
                if right - left < 1 { path.move(to: .init(x: left, y: 5)); path.addLine(to: .init(x: left, y: size.height - 5)) }
                else { path.addRect(.init(x: left, y: 5, width: right - left, height: max(14, size.height - 10))) }
                context.stroke(path, with: .color(color), lineWidth: lineWidth)
            }
        }
    }
}

/// Static overview colors are independent of playback/selection overlays.
/// Cache intervals and a bounded set of editable shot copies, with finite viewport history.
private final class TimelineOverviewDrawingCache {
    struct Interval { let start: Int64; let end: Int64 }
    struct Drawing { let plan: TimelineOverviewPlan; let intervals: [UUID: Interval]; let interactive: TimelineInteractiveShotPlan }
    private struct Key: Hashable {
        let layout: String; let sceneID: UUID; let laneID: String; let frames: Range<Int64>; let width: Double; let nativeBudget: Int
    }
    private var projectID: UUID?
    private var revision: UInt64?
    private var drawings: [Key: Drawing] = [:]
    private(set) var rebuildCount = 0
    func resolve(projectID: UUID, revision: UInt64, layout: String, sceneID: UUID, laneID: String, frames: Range<Int64>, width: Double, nativeBudget: Int = TimelineInteractiveShotPlan.maximumBlocks, shots: () -> [Shot]) -> Drawing {
        if self.projectID != projectID || self.revision != revision { drawings.removeAll(keepingCapacity: true); self.projectID = projectID; self.revision = revision }
        let key = Key(layout: layout, sceneID: sceneID, laneID: laneID, frames: frames, width: width, nativeBudget: nativeBudget)
        if let drawing = drawings[key] { return drawing }
        let values = shots()
        let drawing = Drawing(plan: TimelineOverviewPlan(shots: values, frames: frames, pixelWidth: width),
            intervals: Dictionary(values.map { ($0.id, Interval(start: $0.startFrame, end: $0.endFrame)) }, uniquingKeysWith: { _, last in last }),
            interactive: TimelineInteractiveShotPlan(shots: values, pixelsPerFrame: width / Double(max(1, frames.count)), budget: nativeBudget))
        if drawings.count >= 64 { drawings.removeAll(keepingCapacity: true) }
        drawings[key] = drawing; rebuildCount += 1
        return drawing
    }
}

/// Shared by actual overview gestures and the native rendering regression.
/// Hit testing always queries original indexed shots, never a bin representative.
@MainActor enum TimelineOverviewInteraction {
    static func frame(_ pixel: Double, scene: ShowScene, xRange: Range<Double>, pixelsPerSecond: Double, rate: FrameRate) -> Int64? {
        guard pixel.isFinite, pixelsPerSecond.isFinite, pixelsPerSecond > 0,
              pixel >= 0, pixel <= xRange.upperBound - xRange.lowerBound, scene.durationFrames > 0 else { return nil }
        let position = Double(scene.startFrame) + (xRange.lowerBound + pixel) / pixelsPerSecond * rate.actual
        let last = scene.startFrame + scene.durationFrames - 1
        if position <= Double(scene.startFrame) { return scene.startFrame }
        if position >= Double(last) { return last }
        return Int64(position.rounded(.down))
    }
    static func tap(_ pixel: Double, doubleClick: Bool, store: AppStore, lane: TimelineLane, scene: ShowScene, xRange: Range<Double>, pixelsPerSecond: Double, data: TimelineRenderData, extending: Bool = false, quickEdit: ((Shot) -> Void)? = nil) {
        guard store.project.scenes.contains(where: { $0.id == scene.id }),
              let frame = frame(pixel, scene: scene, xRange: xRange, pixelsPerSecond: pixelsPerSecond, rate: store.project.frameRate) else { return }
        let hit = data.visibleShots(sceneID: scene.id, laneID: lane.id, frames: frame..<(frame + 1), retaining: nil).last
        if let hit {
            if doubleClick {
                if let quickEdit { quickEdit(hit) }
                else { store.openShotEditor(hit.id) }
            }
            else { store.selectTimelineShot(hit, sceneID: scene.id, extending: extending) }
        } else if doubleClick {
            store.newShotEditor(sceneID: scene.id, sourceID: lane.source?.id, start: frame, route: lane.route)
        } else if !extending { store.clearTimelineShotSelection() }
    }
}

struct ShotBlock: View {
    let store: AppStore
    let shot: Shot
    let scene: ShowScene
    let pixelsPerSecond: Double
    let snapToBeat: Bool
    let magnet: Bool
    let rate: FrameRate
    let source: CameraSource?
    let neighbours: [Shot]
    var playheadSnap = false
    var cameraRows: [Int] = []
    var originalRow = 0
    var cameraRowHeight: Double = 62
    let selected: Bool
    let active: Bool
    var height: CGFloat = 48
    var allowsEditing = true
    var activity: TimelineShotActivity? = nil
    var groupPreview: TimelineGroupDragPreview = .init()
    @ObservedObject var groupPreviewFlag: TimelineDragShotPreview = .init()
    @State private var dragSession: TimelineShotDragSession?
    @State private var dragDelta = 0.0
    @State private var dragVertical = 0.0
    @State private var hovered = false
    private var snapFrames: Int64 { magnet ? max(1, Int64((8 / pixelsPerSecond * rate.actual).rounded())) : 0 }
    private var color: Color { source.map { Color(hex: $0.colorHex) } ?? Theme.red }
    private func beginDrag(_ kind: TimelineShotDragKind, modifiers: NSEvent.ModifierFlags = []) {
        if !store.selectedShotIDs.contains(shot.id) { store.selectTimelineShot(shot, sceneID: scene.id) }
        guard store.canEditTimelineShot(shot), dragSession == nil else { return }
        let magnets = playheadSnap ? [store.playback.sample.displayFrame(at: ProcessInfo.processInfo.systemUptime)] : []
        var resolvedKind = kind
        var partner: Shot?
        if modifiers.contains(.option), kind == .start || kind == .end {
            partner = neighbours.first { $0.id != shot.id && $0.route == shot.route && (kind == .start ? $0.endFrame == shot.startFrame : $0.startFrame == shot.endFrame) }
            if let candidate = partner, scene.shots.contains(where: { $0.id == candidate.id }), store.canEditTimelineShot(candidate) {
                resolvedKind = kind == .start ? .rollStart : .rollEnd
            } else { partner = nil }
        }
        var group: TimelineGroupMovePlan?
        if kind == .move, store.selectedShotIDs.count > 1 {
            do {
                let selection = store.timelineSelectedShots
                try store.validateTimelineLaneEdits(selection.map(\.shot))
                group = try TimelineGroupMovePlan(project: store.project, selection: selection, magnets: magnets)
            } catch { store.errorMessage = store.tr(error.localizedDescription); return }
        }
        dragSession = TimelineShotDragSession(projectID: store.project.id, sceneID: scene.id, kind: resolvedKind,
            plan: TimelineDragPlan(shot: shot, bounds: scene.startFrame..<(scene.startFrame + scene.durationFrames), neighbours: neighbours, magnets: playheadSnap ? [store.playback.sample.displayFrame(at: ProcessInfo.processInfo.systemUptime)] : [], magnetSnapFrames: playheadSnap ? max(1, Int64((8 / pixelsPerSecond * rate.actual).rounded())) : 0),
            pixelsPerSecond: pixelsPerSecond, rate: rate, bpm: scene.bpm, snapToBeat: snapToBeat, snapFrames: snapFrames,
            cameraRows: group == nil ? cameraRows : [], originalRow: originalRow, rowHeight: cameraRowHeight,
            documentSessionID: store.documentSessionID, groupPlan: group, rollingPartner: partner,
            additionalMagnetSnapFrames: playheadSnap ? max(1, Int64((8 / pixelsPerSecond * rate.actual).rounded())) : 0,
            rollingMagnets: magnets)
        dragDelta = 0; dragVertical = 0
    }
    private func selectOnly(with modifiers: NSEvent.ModifierFlags) -> Bool {
        guard modifiers.contains(.shift) else { return false }
        store.selectTimelineShot(shot, sceneID: scene.id, extending: true)
        return true
    }
    private func finishDrag(_ delta: Double, vertical: Double = 0) {
        if let session = dragSession { store.commitTimelineDrag(session, delta: delta, verticalDelta: vertical) }
        cancelDrag()
    }
    private func cancelDrag() { dragSession = nil; dragDelta = 0; dragVertical = 0; groupPreview.clear() }
    private func updateDrag(_ delta: Double, vertical: Double = 0) {
        dragDelta = delta; dragVertical = vertical
        if let session = dragSession, session.groupPlan != nil || session.rollingPartner != nil {
            groupPreview.update(session.previews(delta: delta, verticalDelta: vertical))
        }
    }
    private func handle(_ kind: TimelineShotDragKind, width: CGFloat) -> some View {
        let label = store.tr(kind == .start ? "Drag left edge to change shot start" : "Drag right edge to change shot length")
        return TimelineShotTrimHandle(enabled: allowsEditing && store.canEditTimelineShot(shot), label: label, identifier: "timeline-shot-\(shot.id.uuidString)-\(kind == .start ? "start" : "end")",
            onBegin: { beginDrag(kind) }, onChange: { updateDrag($0) }, onEnd: { finishDrag($0) },
            onCancel: { cancelDrag() }, onDoubleClick: { },
            onDoubleClickAnchored: { anchor, point in _ = TimelineQuickShotEditorPresenter.shared.show(shotID: shot.id, sceneID: scene.id, store: store, anchor: anchor,
                rect: .init(x: point.x - 1, y: 0, width: 2, height: anchor.bounds.height)) },
            onSelectionMouseDown: { selectOnly(with: $0) }, onBeginWithModifiers: { beginDrag(kind, modifiers: $0) })
            .frame(width: width, height: height)
            .background(color.opacity(selected || hovered || dragSession != nil ? 0.34 : 0.14))
            .overlay {
                Image(systemName: kind == .start ? "chevron.compact.left" : "chevron.compact.right")
                    .font(.system(size: 13, weight: .bold)).foregroundStyle(.white.opacity(selected || hovered ? 0.95 : 0.6)).allowsHitTesting(false)
            }.help(label)
    }
    var body: some View {
        let preview = allowsEditing && store.canEditTimelineShot(shot) ? dragSession?.preview(delta: dragDelta, verticalDelta: dragVertical) ?? groupPreviewFlag.shot ?? shot : shot
        let w = max(dragSession == nil ? 8 : 1, Double(preview.durationFrames) / rate.actual * pixelsPerSecond)
        let gripWidth = min(w, max(8, min(18, w / 3)))
        let showsStartGrip = w >= 26 || dragSession?.kind == .start
        let bodyStart = allowsEditing && showsStartGrip ? gripWidth : 0
        let bodyEnd = allowsEditing ? gripWidth : 0
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) { Text("CAM \(preview.sourceID)").fontWeight(.bold); if w > 120 { Text(shot.transition.rawValue); Spacer(minLength: 0) } }.font(.system(size: 9))
            if w > 65 { Text(shot.notes.isEmpty ? shot.title : shot.notes).font(.system(size: 10)).lineLimit(1) }
        }.padding(.leading, showsStartGrip && allowsEditing ? gripWidth + 3 : 7)
            .padding(.trailing, allowsEditing ? gripWidth + 3 : 4)
            .frame(width: w, height: height, alignment: .leading).contentShape(Rectangle()).clipped()
            .foregroundStyle(color).background(color.opacity(shot.enabled ? selected ? 0.32 : 0.19 : 0.05), in: RoundedRectangle(cornerRadius: 5))
            .overlay(alignment: .leading) {
                if w > bodyStart + bodyEnd {
                    TimelineShotTrimHandle(enabled: true, label: store.tr("Drag shot body to move it; drag its edges to change length"), identifier: "timeline-shot-\(shot.id.uuidString)-body", resizing: false, showsDragCursor: store.canEdit,
                        onBegin: { if allowsEditing { beginDrag(.move) } else { store.selectTimelineShot(shot, sceneID: scene.id) } },
                        onChange: { updateDrag($0) }, onEnd: { finishDrag($0) },
                        onCancel: { cancelDrag() }, onDoubleClick: { },
                        onDoubleClickAnchored: { anchor, point in _ = TimelineQuickShotEditorPresenter.shared.show(shotID: shot.id, sceneID: scene.id, store: store, anchor: anchor,
                            rect: .init(x: point.x - 1, y: 0, width: 2, height: anchor.bounds.height)) },
                        onChange2D: { updateDrag($0.width, vertical: $0.height) }, onEnd2D: { finishDrag($0.width, vertical: $0.height) },
                        onSelectionMouseDown: { selectOnly(with: $0) })
                        .frame(width: max(0, w - bodyStart - bodyEnd), height: height).offset(x: bodyStart)
                }
            }
            .overlay(alignment: .leading) { if allowsEditing && showsStartGrip { handle(.start, width: gripWidth) } }
            .overlay(alignment: .trailing) { if allowsEditing { handle(.end, width: gripWidth) } }
            .overlay {
                if let activity { TimelineShotActivityDecoration(activity: activity, selected: selected, color: color) }
                else { TimelineShotActivityBorder(active: active, selected: selected, color: color) }
            }
            .overlay(alignment: .topTrailing) {
                if shot.alternativeSourceID != nil && w > 48 {
                    Image(systemName: "arrow.triangle.branch").font(.system(size: 10, weight: .bold)).padding(4)
                        .help(store.tr("Alternative camera")).allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if dragSession != nil {
                    Text((preview.sourceID != shot.sourceID ? "CAM \(preview.sourceID) · \(preview.route.label) · " : "") + "\(preview.durationFrames) " + store.tr("frames") + " · " + store.tc(preview.durationFrames))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(.white)
                        .padding(.horizontal, 5).padding(.vertical, 3).background(Theme.inset.opacity(0.97), in: RoundedRectangle(cornerRadius: 3))
                        .fixedSize().allowsHitTesting(false)
                }
            }
            .offset(x: Double(preview.startFrame - shot.startFrame) / rate.actual * pixelsPerSecond, y: dragSession?.rowOffset(verticalDelta: dragVertical) ?? 0)
            .onHover { hovered = $0 }
            .onChange(of: allowsEditing) { _, allowed in if !allowed { cancelDrag() } }
            .onChange(of: shot) { _, _ in if dragSession != nil { cancelDrag() } }
            .help(store.tr(allowsEditing ? (cameraRows.isEmpty ? "Drag shot body to move it; drag its edges to change length" : "Drag horizontally to move time, vertically to choose a camera; drag edges to trim") : "Editing locked"))
            .contextMenu {
                let contextProjectID = store.project.id
                let contextDocumentSessionID = store.documentSessionID
                let copyText: (TimelineShotTextComponent) -> Void = { component in
                    _ = store.copyTimelineShotText(component, shotID: shot.id, sceneID: scene.id,
                        expectedProjectID: contextProjectID, expectedDocumentSessionID: contextDocumentSessionID)
                }
                let pasteText: (TimelineShotTextComponent) -> Void = { component in
                    _ = store.pasteTimelineShotText(component, shotID: shot.id, sceneID: scene.id,
                        expectedProjectID: contextProjectID, expectedDocumentSessionID: contextDocumentSessionID)
                }
                Button(store.tr("Edit shot…")) { store.openShotEditor(shot.id) }
                Menu(store.tr("Describe shot")) {
                    Button(store.tr("Quick shot description…")) {
                        guard store.project.id == contextProjectID, store.documentSessionID == contextDocumentSessionID else { return }
                        ShotDescriptionUIActions.quickDescription(store: store, shotID: shot.id, sceneID: scene.id)
                    }
                    Button(store.tr("Describe consecutive shots…")) {
                        guard store.project.id == contextProjectID, store.documentSessionID == contextDocumentSessionID else { return }
                        store.selectTimelineShot(shot, sceneID: scene.id); store.openDescriptionWorkspace(.sequential)
                    }
                    Button(store.tr("Copy previous camera description")) {
                        guard store.project.id == contextProjectID, store.documentSessionID == contextDocumentSessionID else { return }
                        store.copyPreviousCameraDescription(shotID: shot.id, sceneID: scene.id)
                    }
                    Button(store.tr("Select this camera's shots in song")) {
                        guard store.project.id == contextProjectID, store.documentSessionID == contextDocumentSessionID else { return }
                        store.selectShotsForCamera(shot.sourceID, sceneID: scene.id)
                    }
                    Button(store.tr("Edit selected shot texts…")) {
                        guard store.project.id == contextProjectID, store.documentSessionID == contextDocumentSessionID else { return }
                        if !store.selectedShotIDs.contains(shot.id) { store.selectTimelineShot(shot, sceneID: scene.id) }
                        store.openDescriptionWorkspace(.batch)
                    }
                    let needsReview = store.project.shotDescriptionWorkspace.reviewShotIDs.contains(shot.id)
                    Button(store.tr(needsReview ? "Clear description review flag" : "Flag description for review")) {
                        store.setShotDescriptionReview(!needsReview, shotIDs: [shot.id], expectedProjectID: contextProjectID,
                            expectedDocumentSessionID: contextDocumentSessionID)
                    }
                }.disabled(!store.canEdit)
                if shot.route.kind == .program {
                    Button(store.tr("Alternative camera") + "…") { store.openShotEditor(shot.id) }
                }
                Button(store.tr("Go to shot")) { store.selectTimelineShot(shot, sceneID: scene.id); store.seek(shot.startFrame) }
                Button(store.tr("Add after selected shot…")) { store.selectTimelineShot(shot, sceneID: scene.id); store.newShotAfterSelection() }
                Button(store.tr("Duplicate")) { store.selectTimelineShot(shot, sceneID: scene.id); store.duplicateShot() }
                Button(store.tr(selected && store.selectedShotIDs.count > 1 ? "Copy selected shots" : "Copy shot")) { if !store.selectedShotIDs.contains(shot.id) { store.selectTimelineShot(shot, sceneID: scene.id) }; _ = store.copyTimelineShot() }
                Button(store.tr("Paste shot at playhead")) { _ = store.pasteTimelineShot() }.disabled(!store.canEdit)
                Button(store.tr("Split selected shot at playhead") + " · ⌘ B") { store.selectTimelineShot(shot, sceneID: scene.id); _ = store.splitTimelineShotAtPlayhead() }.disabled(!allowsEditing || !store.canNavigateTimeline)
                Menu(store.tr("Move shared cut")) {
                    ForEach([-5, -1, 1, 5], id: \.self) { amount in
                        Button("\(amount > 0 ? "+" : "")\(amount) " + store.tr("frames")) { store.selectTimelineShot(shot, sceneID: scene.id); _ = store.nudgeTimelineBoundary(Int64(amount)) }
                    }
                }.disabled(!allowsEditing)
                Divider()
                Button(store.tr("Copy shot name")) { copyText(.title) }
                Button(store.tr("Paste shot name")) { pasteText(.title) }.disabled(!store.canEdit)
                Button(store.tr("Copy shot description")) { copyText(.notes) }
                Button(store.tr("Paste shot description")) { pasteText(.notes) }.disabled(!store.canEdit)
                Button(store.tr("Copy name and description")) { copyText(.titleAndNotes) }
                Button(store.tr("Paste name and description")) { pasteText(.titleAndNotes) }.disabled(!store.canEdit)
                Divider()
                Button(store.tr(store.selectedShotIDs.contains(shot.id) && store.selectedShotIDs.count > 1 ? "Delete selected shots" : "Delete")) {
                    guard store.project.id == contextProjectID, store.documentSessionID == contextDocumentSessionID else { return }
                    if !store.selectedShotIDs.contains(shot.id) { store.selectTimelineShot(shot, sceneID: scene.id) }
                    _ = store.deleteTimelineSelection()
                }.disabled(!store.canEdit)
            }
    }
}

private struct TimelineShotActivityDecoration: View {
    @ObservedObject var activity: TimelineShotActivity
    let selected: Bool
    let color: Color
    var body: some View { TimelineShotActivityBorder(active: activity.active, selected: selected, color: color) }
}
private struct TimelineShotActivityBorder: View {
    let active: Bool
    let selected: Bool
    let color: Color
    var body: some View {
        RoundedRectangle(cornerRadius: 5).stroke(selected ? .white : active ? Theme.red : color.opacity(0.6), lineWidth: selected ? 2.5 : active ? 2 : 1)
            .overlay(alignment: .topLeading) { if active { Circle().fill(Theme.red).frame(width: 6, height: 6).padding(3) } }
            .allowsHitTesting(false)
    }
}

/// Native grips capture a pointer until release. Global screen coordinates keep
/// dragging steady while SwiftUI changes the block's width and origin underneath.
struct TimelineShotTrimHandle: NSViewRepresentable {
    let enabled: Bool
    let label: String
    var identifier = ""
    var resizing = true
    var showsDragCursor = true
    let onBegin: () -> Void
    let onChange: (Double) -> Void
    let onEnd: (Double) -> Void
    let onCancel: () -> Void
    let onDoubleClick: () -> Void
    var onDoubleClickAnchored: ((NSView, CGPoint) -> Void)? = nil
    var onChange2D: ((CGSize) -> Void)? = nil
    var onEnd2D: ((CGSize) -> Void)? = nil
    var onSelectionMouseDown: ((NSEvent.ModifierFlags) -> Bool)? = nil
    var onBeginWithModifiers: ((NSEvent.ModifierFlags) -> Void)? = nil
    func makeNSView(context: Context) -> TimelineShotTrimHandleView { TimelineShotTrimHandleView() }
    func updateNSView(_ view: TimelineShotTrimHandleView, context: Context) {
        view.enabled = enabled; view.resizing = resizing; view.showsDragCursor = showsDragCursor; view.setAccessibilityLabel(label)
        view.setAccessibilityIdentifier(identifier)
        view.setAccessibilityElement(true); view.setAccessibilityRole(resizing ? .splitter : .group)
        view.onBegin = onBegin; view.onChange = onChange; view.onEnd = onEnd; view.onCancel = onCancel; view.onDoubleClick = onDoubleClick; view.onChange2D = onChange2D; view.onEnd2D = onEnd2D
        view.onDoubleClickAnchored = onDoubleClickAnchored; view.onSelectionMouseDown = onSelectionMouseDown
        view.onBeginWithModifiers = onBeginWithModifiers
        view.window?.invalidateCursorRects(for: view)
    }
    static func dismantleNSView(_ view: TimelineShotTrimHandleView, coordinator: ()) { view.cancelTracking() }
}

final class TimelineShotTrimHandleView: NSView {
    var enabled = true
    var resizing = true
    var showsDragCursor = true
    var onBegin: (() -> Void)?
    var onChange: ((Double) -> Void)?
    var onEnd: ((Double) -> Void)?
    var onCancel: (() -> Void)?
    var onDoubleClick: (() -> Void)?
    var onDoubleClickAnchored: ((NSView, CGPoint) -> Void)?
    var onChange2D: ((CGSize) -> Void)?
    var onEnd2D: ((CGSize) -> Void)?
    var onSelectionMouseDown: ((NSEvent.ModifierFlags) -> Bool)?
    var onBeginWithModifiers: ((NSEvent.ModifierFlags) -> Void)?
    private var originY = 0.0
    private var origin: Double?
    private var crossedDragThreshold = false
    private var cancelMonitor: Any?
    override var acceptsFirstResponder: Bool { false }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { enabled }
    override func resetCursorRects() { if enabled { addCursorRect(bounds, cursor: showsDragCursor ? (resizing ? .resizeLeftRight : .openHand) : .arrow) } }
    private func screenY(_ event: NSEvent) -> Double { Double(window?.convertPoint(toScreen: event.locationInWindow).y ?? event.locationInWindow.y) }
    private func screenX(_ event: NSEvent) -> Double { Double(window?.convertPoint(toScreen: event.locationInWindow).x ?? event.locationInWindow.x) }
    override func mouseDown(with event: NSEvent) {
        guard enabled else { return }
        if onSelectionMouseDown?(event.modifierFlags) == true { cancelTracking(); return }
        if event.clickCount > 1 {
            cancelTracking()
            if let onDoubleClickAnchored { onDoubleClickAnchored(self, convert(event.locationInWindow, from: nil)) } else { onDoubleClick?() }
            return
        }
        origin = screenX(event); originY = screenY(event); crossedDragThreshold = resizing
        if let onBeginWithModifiers { onBeginWithModifiers(event.modifierFlags) } else { onBegin?() }
        cancelMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }; return self.handleCancelKey(event)
        }
    }
    override func mouseDragged(with event: NSEvent) {
        guard enabled, let origin else { cancelTracking(); return }
        let delta = screenX(event) - origin
        let vertical = originY - screenY(event)
        if max(abs(delta), resizing ? 0 : abs(vertical)) >= 3 { crossedDragThreshold = true }
        if crossedDragThreshold { if let onChange2D { onChange2D(.init(width: delta, height: vertical)) } else { onChange?(delta) } }
    }
    override func mouseUp(with event: NSEvent) {
        guard enabled, let origin else { cancelTracking(); return }
        let delta = screenX(event) - origin
        let vertical = originY - screenY(event)
        let commit = crossedDragThreshold || max(abs(delta), resizing ? 0 : abs(vertical)) >= 3
        let committedDelta = commit ? delta : 0
        self.origin = nil; crossedDragThreshold = false; removeCancelMonitor()
        if let onEnd2D { onEnd2D(.init(width: committedDelta, height: commit ? vertical : 0)) } else { onEnd?(committedDelta) }
    }
    func cancelTracking() { removeCancelMonitor(); crossedDragThreshold = false; guard origin != nil else { return }; origin = nil; onCancel?() }
    func handleCancelKey(_ event: NSEvent) -> NSEvent? {
        guard event.keyCode == 53, origin != nil, let window, event.window === window else { return event }
        cancelTracking(); return nil
    }
    private func removeCancelMonitor() { if let cancelMonitor { NSEvent.removeMonitor(cancelMonitor); self.cancelMonitor = nil } }
    deinit { if let cancelMonitor { NSEvent.removeMonitor(cancelMonitor) } }
}

private struct MarkerBlock: View {
    let store: AppStore
    let marker: TimelineMarker
    let scene: ShowScene
    let origin: Int64
    let pixelsPerSecond: Double
    let magnet: Bool
    let rate: FrameRate
    let edges: [Int64]
    @GestureState private var delta = 0.0
    private var snap: Int64 { magnet ? Int64((8 / pixelsPerSecond * rate.actual).rounded()) : 0 }
    private func preview(_ pixels: Double) -> TimelineMarker {
        guard pixels != 0 else { return marker }
        let bounds = scene.startFrame..<(scene.startFrame + scene.durationFrames)
        let proposed = max(bounds.lowerBound, min(bounds.upperBound-1, marker.frame + Int64((pixels / pixelsPerSecond * rate.actual).rounded())))
        let nearest = timelineNearestEdge(proposed, edges: edges, bounds: bounds)
        var result = marker; result.frame = nearest.map { abs($0-proposed) <= max(0, snap) ? $0 : proposed } ?? proposed; return result
    }
    var body: some View {
        HStack(spacing: 4) { Image(systemName: "bookmark.fill"); Text(marker.title).lineLimit(1) }.font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.accent).padding(.vertical, 5).contentShape(Rectangle())
            .offset(x: Double(preview(delta).frame - origin) / rate.actual * pixelsPerSecond)
            .onTapGesture(count: 2) { store.editMarker(marker.id, sceneID: scene.id) }
            .onTapGesture { if store.sceneID != scene.id { store.selectScene(scene.id) }; store.seek(marker.frame) }
            .gesture(DragGesture(minimumDistance: 3).updating($delta) { v, s, _ in if store.canEdit { s = v.translation.width } }.onEnded { v in if store.canEdit { store.moveMarker(marker, sceneID: scene.id, frame: preview(v.translation.width).frame, snapFrames: snap) } })
            .help(store.tr("Drag marker to move it; click to seek; double-click to edit"))
    }
}
