import SwiftUI
import AppKit
import KosaCore

struct OperatorView: View {
    @EnvironmentObject var store: AppStore
    @AppStorage("operator.cameraID") private var sourceID = 0
    private var configuration: MonitorViewConfiguration { store.monitorConfiguration }
    private var camera: CameraSource? { store.source(sourceID) ?? store.project.sources.first }
    private var cameraSelection: Binding<Int> { Binding(get: { camera?.id ?? 0 }, set: { sourceID = $0 }) }
    private var scale: Double { configuration.operatorTextScale }
    var body: some View {
        GeometryReader { geometry in
            let availableWidth = max(0, geometry.size.width - 48)
            let clockSize = min(min(92.0, max(48.0, geometry.size.width / 13)) * scale, max(24, availableWidth / 7.1))
            VStack(alignment: .leading, spacing: 12) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { title; toolbarControls }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 10) {
                        title
                        ScrollView(.horizontal) { toolbarControls.fixedSize(horizontal: true, vertical: false) }.frame(height: 34)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(configuration.visibleOperatorSections) { section in
                            operatorSection(section, clockSize: clockSize, availableWidth: availableWidth)
                                .accessibilityIdentifier("operator-section-" + section.rawValue)
                        }
                        if configuration.visibleOperatorSections.isEmpty {
                            Text(store.tr("All monitor sections are hidden. Change the monitor layout in Settings.")).foregroundStyle(Theme.muted)
                        }
                    }.frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                }.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            }.padding(24).frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        }.background(Theme.background)
    }
    private var title: some View { Text("KosaEdit / \(store.tr("operator"))").font(.system(size: 20, weight: .bold)) }
    private var toolbarControls: some View {
        HStack(spacing: 12) {
            Picker(store.tr("Instructions"), selection: Binding(get: { configuration.operatorScope }, set: { scope in var value = configuration; value.operatorScope = scope; store.updateMonitorConfiguration(value) })) {
                ForEach(OperatorMonitorScope.allCases) { Text(store.tr($0.titleKey)).tag($0) }
            }.frame(width: 180)
            Picker(store.tr("Camera"), selection: cameraSelection) {
                if store.project.sources.isEmpty { Text("—").tag(0) }
                ForEach(store.project.sources) { Text("CAM \($0.id) · \($0.name)").tag($0.id) }
            }.frame(width: 210).disabled(store.project.sources.isEmpty || configuration.operatorScope == .allCameras)
            Button { store.openSettings(.monitors) } label: { Image(systemName: "slider.horizontal.3").frame(width: 24, height: 24) }
                .help(store.tr("Configure operator and director views"))
        }
    }
    @ViewBuilder private func operatorSection(_ section: OperatorMonitorSection, clockSize: Double, availableWidth: Double) -> some View {
        switch section {
        case .timecode:
            ClockDisplay(playback: store.playback, fontSize: clockSize).frame(width: clockSize * 7.1, height: clockSize * 1.3)
        case .camera:
            VStack(alignment: .leading, spacing: 4) {
                if configuration.operatorScope == .allCameras {
                    Text(store.tr("All upcoming cameras")).font(.system(size: 28 * scale, weight: .bold)).foregroundStyle(Theme.accent)
                } else if let camera {
                    Text("CAM \(camera.id) · \(camera.name)").font(.system(size: 28 * scale, weight: .bold)).foregroundStyle(Color(hex: camera.colorHex))
                    if !camera.operatorName.isEmpty { Text(camera.operatorName).font(.system(size: 18 * scale, weight: .medium)).foregroundStyle(Theme.muted) }
                } else { Text(store.tr("No cameras in this project")).foregroundStyle(Theme.muted) }
            }.fixedSize(horizontal: false, vertical: true)
        case .song:
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if let color = store.scene?.colorLabel { Circle().fill(Color(hex: color.colorHex)).frame(width: 14 * scale, height: 14 * scale).accessibilityLabel(store.tr(color.titleKey)) }
                    Text(store.scene?.name ?? "—").font(.system(size: 23 * scale, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                }
                if configuration.showSongDescription, let description = store.scene?.songDescription, !description.isEmpty {
                    Text(description).font(.system(size: 22 * scale, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("operator-song-description")
                }
            }
        case .outputs:
            VStack(alignment: .leading, spacing: 8) {
                Text(store.tr("ACTUAL OUTPUTS")).font(.system(size: 12 * scale, weight: .bold)).foregroundStyle(Theme.muted)
                if !store.simulation && store.snapshot?.connected != true { Text(store.tr("Switcher disconnected")).foregroundStyle(Theme.red) }
                else if configuration.operatorScope == .allCameras {
                    ForEach(store.project.sources) { source in
                        let routes = store.cameraRoutesUsed(source.id)
                        if !routes.isEmpty { HStack(alignment: .top, spacing: 10) { Text("CAM \(source.id)").font(.system(size: 19 * scale, weight: .bold)); Text(routes.joined(separator: " · ")).font(.system(size: 21 * scale, weight: .bold)).fixedSize(horizontal: false, vertical: true) } }
                    }
                } else if let camera {
                    let routes = store.cameraRoutesUsed(camera.id)
                    Text(routes.isEmpty ? "—" : routes.joined(separator: " · ")).font(.system(size: 24 * scale, weight: .bold))
                        .foregroundStyle(routes.contains { $0.hasPrefix("PROGRAM") } ? Theme.red : Theme.green).fixedSize(horizontal: false, vertical: true)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        case .cues:
            OperatorCuesView(sourceID: configuration.operatorScope == .allCameras ? nil : camera?.id ?? 0,
                             configuration: configuration, availableWidth: availableWidth)
        case .markers:
            OperatorMarkersView(scale: scale, availableWidth: availableWidth)
        case .technicalStatus:
            VStack(alignment: .leading, spacing: 8) {
                Text(store.tr("Technical status")).font(.system(size: 12 * scale, weight: .bold)).foregroundStyle(Theme.muted)
                Text("\(store.tr(store.automationState)) · \(store.tr(store.clockState))").font(.system(size: 18 * scale, weight: .medium))
                Text("\(store.tr("Received LTC")): \(store.ltcStatusText)").font(.system(size: 15 * scale)).foregroundStyle(Theme.muted)
                ClockDisplay(playback: store.playback, content: .receivedLTC, fontSize: 24 * scale).frame(width: 187 * scale, height: 31 * scale)
            }
        }
    }
}

/// Cue membership refreshes at 5 Hz; each countdown observes the independent
/// display clock. Camera scope never silently falls back to an all-camera feed.
private struct OperatorCuesView: View {
    @EnvironmentObject var store: AppStore
    let sourceID: Int?
    let configuration: MonitorViewConfiguration
    let availableWidth: Double
    private var scale: Double { configuration.operatorTextScale }
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            let cues = sourceID == 0 ? [] : store.upcomingShots(sourceID: sourceID, limit: configuration.cueLimit)
            LazyVStack(alignment: .leading, spacing: 16) {
                Text(store.tr("TIMELINE CUES")).font(.system(size: 12 * scale, weight: .bold)).foregroundStyle(Theme.muted)
                ForEach(cues) { shot in cueCard(shot) }
                if cues.isEmpty { Text(store.tr("No upcoming cues")).font(.system(size: 18 * scale)).foregroundStyle(Theme.muted) }
            }.frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        }
    }
    private func cueCard(_ shot: Shot) -> some View {
        OperatorCueCard(shot: shot, active: store.activeShotIDs.contains(shot.id),
            allCameras: sourceID == nil, alternative: sourceID != nil && sourceID != shot.sourceID,
            cameraName: sourceID == nil ? store.source(shot.sourceID)?.name ?? "—" : "",
            configuration: configuration, availableWidth: availableWidth, playback: store.playback,
            frameRate: store.project.frameRate, alternativeLabel: store.tr("Alternative camera"),
            nowLabel: store.tr("NOW"), progressLabel: store.tr("Time until cue"))
            .equatable()
    }
}

/// Immutable card presentation prevents an unrelated tally from rebuilding
/// every instruction. Its native countdown/progress keep their own clocks.
private struct OperatorCueCard: View, Equatable {
    let shot: Shot
    let active: Bool
    let allCameras: Bool
    let alternative: Bool
    let cameraName: String
    let configuration: MonitorViewConfiguration
    let availableWidth: Double
    let playback: PlaybackState
    let frameRate: FrameRate
    let alternativeLabel: String
    let nowLabel: String
    let progressLabel: String
    private var scale: Double { configuration.operatorTextScale }
    static func == (left: Self, right: Self) -> Bool {
        left.shot == right.shot && left.active == right.active && left.allCameras == right.allCameras &&
        left.alternative == right.alternative && left.cameraName == right.cameraName &&
        left.configuration == right.configuration && left.availableWidth == right.availableWidth &&
        left.playback === right.playback && left.frameRate == right.frameRate &&
        left.alternativeLabel == right.alternativeLabel && left.nowLabel == right.nowLabel && left.progressLabel == right.progressLabel
    }
    var body: some View {
        let stacked = availableWidth < 850 * scale
        let arrangement = stacked ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 20))
        return VStack(alignment: .leading, spacing: 14) {
            arrangement {
                VStack(alignment: .leading, spacing: 9) {
                    if allCameras {
                        Text("CAM \(shot.sourceID) · \(cameraName)").font(.system(size: 22 * scale, weight: .bold)).foregroundStyle(Theme.accent).fixedSize(horizontal: false, vertical: true)
                    } else if alternative {
                        Text(alternativeLabel).font(.system(size: 20 * scale, weight: .bold)).foregroundStyle(Theme.accent)
                    }
                    if configuration.showCueRoute { Text(shot.route.label.uppercased()).font(.system(size: 27 * scale, weight: .heavy)).foregroundStyle(shot.route.kind == .program ? Theme.red : Theme.green).fixedSize(horizontal: false, vertical: true) }
                    if configuration.showCueTitle && !shot.title.isEmpty { Text(shot.title).font(.system(size: 24 * scale, weight: .semibold)).fixedSize(horizontal: false, vertical: true) }
                    if configuration.showCueNotes && !shot.notes.isEmpty { Text(shot.notes).font(.system(size: 26 * scale, weight: .medium)).fixedSize(horizontal: false, vertical: true) }
                    if configuration.showCueStartTimecode { Text(Timecode.format(shot.startFrame, rate: frameRate)).font(.system(size: 20 * scale, design: .monospaced)).foregroundStyle(Theme.muted) }
                }.frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                if configuration.showCueCountdown {
                    ClockDisplay(playback: playback, content: .countdown(frame: shot.startFrame, active: active, now: nowLabel), fontSize: 36 * scale, color: active ? .systemRed : .systemGreen, alignment: .right)
                        .frame(width: min(190 * scale, max(0, availableWidth - 40)), height: 47 * scale)
                }
            }
            if configuration.showCueProgress {
                CueProgressView(playback: playback, targetFrame: shot.startFrame, active: active,
                    windowSeconds: configuration.cueProgressWindowSeconds, label: progressLabel)
                    .frame(height: 10 * scale).accessibilityIdentifier("operator-cue-progress-\(shot.id)")
            }
        }.padding(20).frame(minWidth: 0, maxWidth: .infinity, alignment: .leading).background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(active ? Theme.red : Theme.border, lineWidth: active ? 2 : 1))
    }
}

private struct OperatorMarkersView: View {
    @EnvironmentObject var store: AppStore
    let scale: Double
    let availableWidth: Double
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            let current = store.currentMarker, next = store.nextMarker
            LazyVStack(alignment: .leading, spacing: 12) {
                Text(store.tr("SONG MARKERS")).font(.system(size: 16 * scale, weight: .bold)).foregroundStyle(Theme.muted)
                let arrangement = availableWidth < 800 * scale ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                arrangement { markerCard(current, title: "CURRENT MARKER", next: false); markerCard(next, title: "NEXT MARKER", next: true) }
                ForEach(store.sortedMarkers) { marker in
                    OperatorMarkerRow(marker: marker, active: marker.id == current?.id, scale: scale, frameRate: store.project.frameRate)
                        .equatable()
                }
            }
        }
    }
    private func markerCard(_ marker: TimelineMarker?, title: String, next: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(store.tr(title)).font(.system(size: 12 * scale, weight: .bold)).foregroundStyle(Theme.accent)
            Text(marker?.title ?? "—").font(.system(size: 25 * scale, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            if let marker {
                Text(store.tc(marker.frame)).font(.system(size: 18 * scale, design: .monospaced))
                if next { ClockDisplay(playback: store.playback, content: .countdown(frame: marker.frame, active: false, now: ""), fontSize: 23 * scale, color: .systemGreen, alignment: .right).frame(width: 140 * scale, height: 30 * scale) }
            }
        }.padding(16).frame(minWidth: 0, maxWidth: .infinity, alignment: .topLeading).background(Theme.panel, in: RoundedRectangle(cornerRadius: 8))
    }
}

/// Only a changed marker/highlight/scale needs to format and lay out its row.
private struct OperatorMarkerRow: View, Equatable {
    let marker: TimelineMarker
    let active: Bool
    let scale: Double
    let frameRate: FrameRate
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(Timecode.format(marker.frame, rate: frameRate)).font(.system(size: 16 * scale, design: .monospaced)).fixedSize(horizontal: true, vertical: false)
            Text(marker.title).font(.system(size: 20 * scale, weight: .medium)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }.foregroundStyle(active ? Theme.accent : Theme.muted).padding(10).background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
    }
}
