import SwiftUI
import AppKit
import KosaCore

/// A separate monitor workspace. All presentation options belong to the show,
/// while its independent zoom never changes the editor timeline.
struct DirectorView: View {
    @EnvironmentObject var store: AppStore
    @AppStorage("director.zoom") private var zoom = 45.0
    @State private var window: NSWindow?
    private var configuration: MonitorViewConfiguration { store.monitorConfiguration }
    private var layout: TimelineLayout { configuration.directorTimelineStyle == .cameraLanes ? .cameras : .sequential }
    private func binding<Value>(_ key: WritableKeyPath<MonitorViewConfiguration, Value>) -> Binding<Value> {
        Binding(get: { configuration[keyPath: key] }, set: { changed in var value = configuration; value[keyPath: key] = changed; store.updateMonitorConfiguration(value) })
    }
    var body: some View {
        GeometryReader { geometry in
            let sections = configuration.visibleDirectorSections
            let reservedHeight = sections.filter { $0 != .timeline }.reduce(0.0) { height, section in height + (section == .timecode ? 92 : section == .controls ? 58 : section == .projectStatus ? 52 : 92) }
            ScrollView(.vertical) {
                VStack(spacing: 8) {
                    ForEach(sections) { section in
                        sectionView(section, width: geometry.size.width, timelineHeight: max(220, geometry.size.height - reservedHeight - 24))
                            .accessibilityIdentifier("director-section-" + section.rawValue)
                    }
                    if sections.isEmpty {
                        Text(store.tr("All monitor sections are hidden. Change the monitor layout in Settings.")).foregroundStyle(Theme.muted).padding(24)
                    }
                }.frame(minWidth: 0, maxWidth: .infinity, alignment: .topLeading)
            }.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        }.background(Theme.background).tint(Theme.accent).background(DirectorWindowAccess { window = $0 })
    }
    @ViewBuilder private func sectionView(_ section: DirectorMonitorSection, width: Double, timelineHeight: Double) -> some View {
        switch section {
        case .timecode:
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(store.tr("Director")).font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.accent)
                    ClockDisplay(playback: store.playback, fontSize: min(38, max(20, (width - 40) / 7.1))).frame(width: min(292, max(120, width - 40)), height: 49)
                    Text(store.scene?.name ?? "—").font(.system(size: 13)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                    if configuration.showSongDescription, let description = store.scene?.songDescription, !description.isEmpty {
                        Text(description).font(.system(size: 16, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("director-song-description")
                    }
                }
                Spacer(minLength: 0)
                Button { store.openSettings(.monitors) } label: { Image(systemName: "slider.horizontal.3").frame(width: 28, height: 28) }
                    .help(store.tr("Configure operator and director views"))
            }.padding(16).background(Theme.panel)
        case .controls:
            ViewThatFits(in: .horizontal) {
                presentationControls.fixedSize(horizontal: true, vertical: false)
                ScrollView(.horizontal) { presentationControls.fixedSize(horizontal: true, vertical: false) }.scrollIndicators(.visible)
            }.frame(height: 44).frame(maxWidth: .infinity, alignment: .leading).font(.system(size: 11)).padding(.horizontal, 16).background(Theme.panel)
        case .currentShot:
            summary(title: store.tr("current").uppercased(), source: store.onAirSource, text: store.currentProgramShot?.notes ?? "", color: Theme.red).padding(16).background(Theme.panel)
        case .nextShot:
            CueSummaryView(state: store.cueSummary) { shot in
                summary(title: store.tr("next").uppercased(), source: shot.flatMap { store.source($0.sourceID) },
                        text: shot.map { "\(store.tc($0.startFrame)) · \($0.notes)" } ?? store.tr("End of scene"), color: Theme.green)
            }.padding(16).background(Theme.panel)
        case .timeline:
            CameraTimelineView(layout: layout, scope: binding(\.directorWholeSetlist), zoom: $zoom,
                               rowHeight: configuration.directorRowHeight, showsFocusControls: false, allowsKeyboardNavigation: true)
                .frame(minWidth: 0, maxWidth: .infinity).frame(height: timelineHeight)
        case .projectStatus:
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { projectStatusControls }.fixedSize(horizontal: true, vertical: false)
                ScrollView(.horizontal) { HStack(spacing: 14) { projectStatusControls }.fixedSize(horizontal: true, vertical: false) }
            }.font(.system(size: 11)).padding(10).background(Theme.panel)
        }
    }
    @ViewBuilder private var projectStatusControls: some View {
        Text(store.project.name).help(store.project.name)
        Pill(text: store.clockState, color: store.clockState == "LTC locked" ? Theme.green : .orange)
        Text(store.tr(store.canEdit ? "Editing enabled" : "Editing locked")).foregroundStyle(Theme.muted)
        Button(store.tr(store.isArmed ? "disarm" : "arm")) { store.toggleArm() }.tint(store.isArmed ? Theme.red : Theme.green)
        Button { window?.toggleFullScreen(nil) } label: { Label(store.tr("Full screen"), systemImage: "arrow.up.left.and.arrow.down.right").padding(.vertical, 4) }
    }
    private var presentationControls: some View {
        HStack(spacing: 12) {
            Picker(store.tr("View"), selection: binding(\.directorTimelineStyle)) {
                ForEach(MonitorTimelineStyle.allCases) { Text(store.tr($0.titleKey)).tag($0) }
            }.pickerStyle(.segmented).frame(width: 240)
            Picker(store.tr("Track height"), selection: binding(\.directorRowHeight)) {
                Text(store.tr("Compact")).tag(44.0); Text(store.tr("Standard")).tag(62.0); Text(store.tr("Large")).tag(82.0)
                if ![44.0, 62.0, 82.0].contains(configuration.directorRowHeight) { Text("\(Int(configuration.directorRowHeight))").tag(configuration.directorRowHeight) }
            }.frame(width: 175)
            Text(store.tr("Zoom")).foregroundStyle(Theme.muted)
            Slider(value: Binding(get: { TimelineZoom.sliderPosition(zoom) }, set: { zoom = TimelineZoom.fromSliderPosition($0) }), in: 0...1).frame(width: 140)
        }
    }
    private func summary(title: String, source: CameraSource?, text: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 10, weight: .bold)).foregroundStyle(color)
            Text(source.map { "CAM \($0.id) · \($0.name)" } ?? "—").font(.system(size: 19, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            Text(text).font(.system(size: 12)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }.frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }
}

private struct DirectorWindowAccess: NSViewRepresentable {
    let onResolve: (NSWindow) -> Void
    func makeNSView(context: Context) -> NSView { View(onResolve: onResolve) }
    func updateNSView(_ view: NSView, context: Context) {}
    private final class View: NSView {
        let onResolve: (NSWindow) -> Void
        init(onResolve: @escaping (NSWindow) -> Void) { self.onResolve = onResolve; super.init(frame: .zero) }
        required init?(coder: NSCoder) { fatalError() }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); if let window { DispatchQueue.main.async { self.onResolve(window) } } }
    }
}
