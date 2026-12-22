import SwiftUI
import KosaCore

/// Wide docks keep controls beside the tiles. Compact docks use a single
/// vertical document so every action remains reachable without horizontal
/// clipping, while route tiles retain their readable size.
struct SwitcherStatusPanelSizing: Equatable {
    let contentWidth: CGFloat
    let controlsWidth: CGFloat
    let outputsWidth: CGFloat
    let isCompact: Bool

    init(availableWidth: CGFloat) {
        let available = availableWidth.isFinite ? max(0, availableWidth) : 0
        contentWidth = available
        isCompact = available < 366
        controlsWidth = isCompact ? max(0, available - 20) : min(236, max(188, (contentWidth - 45) * 0.44))
        // Twenty points of padding, two twelve-point gaps and the divider.
        outputsWidth = isCompact ? controlsWidth : contentWidth - controlsWidth - 45
    }
}

struct SwitcherStatusPanelView: View {
    @EnvironmentObject var store: AppStore
    @State private var filter = "All outputs"
    private var connected: Bool { store.simulation || store.snapshot?.connected == true }
    private var routes: [SwitcherRoute] { store.monitoredSwitcherRoutes.filter { filter == "All outputs" || $0.kind.rawValue == filter } }
    var body: some View {
        GeometryReader { geometry in
            let sizing = SwitcherStatusPanelSizing(availableWidth: geometry.size.width)
            if sizing.isCompact {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 12) {
                        connectionControls
                            .accessibilityIdentifier("switcher-status-connection-controls")
                        Divider()
                        outputStatus
                            .accessibilityIdentifier("switcher-status-output-tiles")
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .frame(width: sizing.contentWidth)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    ScrollView(.vertical) {
                        connectionControls
                    }
                    .frame(width: sizing.controlsWidth)
                    .frame(minHeight: 0, maxHeight: .infinity)
                    .accessibilityIdentifier("switcher-status-connection-controls")
                    Divider().frame(width: 1)
                    ScrollView(.vertical) {
                        outputStatus
                    }
                    .frame(width: sizing.outputsWidth)
                    .frame(minHeight: 0, maxHeight: .infinity)
                    .accessibilityIdentifier("switcher-status-output-tiles")
                }
                .padding(10)
                .frame(width: sizing.contentWidth, height: max(0, geometry.size.height), alignment: .topLeading)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .font(.system(size: 11)).background(Theme.panel).buttonStyle(DockPanelActionStyle())
    }

    private var connectionControls: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Circle().fill(store.simulation ? .orange : connected ? Theme.green : Theme.red).frame(width: 9, height: 9)
                Text(store.tr(store.simulation ? "Rehearsal outputs" : store.busy ? "Connecting…" : connected ? "Connected" : "Disconnected")).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            Text(store.simulation ? store.tr("Virtual switcher") : "\(store.snapshot?.model ?? "ATEM") · \(store.host)").foregroundStyle(Theme.muted).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack { outputControlButton; connectionButtons; settingsButton }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 6) { outputControlButton; connectionButtons; settingsButton }
            }.controlSize(.small)
            Picker(store.tr("Outputs"), selection: $filter) {
                Text(store.tr("All outputs")).tag("All outputs")
                ForEach(RouteKind.allCases) { Text($0.rawValue).tag($0.rawValue) }
            }.labelsHidden().controlSize(.small)
                .accessibilityLabel(store.tr("Outputs"))
            Menu(store.tr("Displayed outputs")) {
                Button(store.tr("Show all outputs")) { store.showAllSwitcherRoutes() }
                Button(store.tr("Hide all outputs")) { store.hideAllSwitcherRoutes() }
                Divider()
                ForEach(store.switcherRoutes, id: \.self) { route in
                    Toggle(route.label, isOn: Binding(get: { store.project.settings.switcherMonitor.displays(route) }, set: { store.setSwitcherRouteVisible(route, visible: $0) }))
                }
            }.disabled(!store.canEdit)
            if let snapshot = store.snapshot {
                Text("\(snapshot.inputs.count) \(store.tr("inputs")) · \(snapshot.program.count) M/E · \(snapshot.aux.count) AUX · \(snapshot.macros.filter(\.valid).count) \(store.tr("macros"))").foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                if snapshot.videoModeCode != 0 { Text(store.tr("Video format") + ": " + (switcherVideoFormats[snapshot.videoModeCode] ?? store.tr("Unknown video format"))).foregroundStyle(Theme.muted) }
            }
            if !store.simulation {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    if let updated = store.switcherLastUpdated {
                        Text("\(store.tr("Last update")): \(max(0, Int(context.date.timeIntervalSince(updated)))) s").foregroundStyle(connected && context.date.timeIntervalSince(updated) < 2 ? Theme.muted : .orange)
                    } else { Text(store.tr("Waiting for output status")).foregroundStyle(Theme.muted) }
                }
                if let date = store.switcherConnectedSince { Text("\(store.tr("Connected since")): \(date.formatted(date: .omitted, time: .standard))").foregroundStyle(Theme.muted) }
                if let error = store.switcherError { Text(error).foregroundStyle(.orange).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var outputStatus: some View {
        VStack(alignment: .leading, spacing: 9) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 6)], spacing: 6) {
                ForEach(routes, id: \.self) { route in SwitcherOutputTile(route: route).environmentObject(store) }
            }
            if routes.isEmpty { Text(store.tr("No outputs selected for display.")).foregroundStyle(Theme.muted) }
            if store.unmanagedShotCount > 0 { Text("\(store.unmanagedShotCount) · \(store.tr("Timeline shots blocked by output permissions"))").foregroundStyle(.orange) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var outputControlButton: some View { Button(store.tr("Output control")) { store.showSwitcherControl = true } }
    private var settingsButton: some View { Button(store.tr("Settings")) { store.openSettings(.switcher) } }
    @ViewBuilder private var connectionButtons: some View {
        if !store.simulation {
            HStack {
                Button(store.tr(connected ? "Disconnect" : "Connect")) { if connected { store.disconnect() } else { store.connect() } }.disabled(store.busy)
                Button { store.refreshSwitcher() } label: { Image(systemName: "arrow.clockwise") }.disabled(!connected || store.busy).help(store.tr("Refresh outputs"))
            }
        }
    }
}

struct SwitcherOutputTile: View {
    @EnvironmentObject var store: AppStore
    let route: SwitcherRoute
    private var input: UInt64? { store.snapshot?.input(on: route) }
    private var tint: Color { route.kind == .program ? Theme.red : route.kind == .preview ? Theme.green : Theme.accent }
    private var fresh: Bool { store.simulation || store.snapshot?.connected == true }
    private var inTransition: Bool {
        route.kind != .aux && store.snapshot?.meCapabilities.first(where: { $0.index == route.index })?.inTransition == true
    }
    private var name: String {
        guard let input else { return "—" }
        if let source = store.project.sources.first(where: { $0.inputID == input }) { return "CAM \(source.id) · \(source.name)" }
        return store.snapshot?.inputs.first(where: { $0.id == input })?.name ?? "Input \(input)"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(route.label).font(.system(size: 10, weight: .bold)).lineLimit(1)
                    .minimumScaleFactor(0.85).layoutPriority(1)
                Spacer(minLength: 0)
                Image(systemName: store.project.settings.controlPermissions.permits(route) ? "lock.open" : "eye").font(.system(size: 9))
            }.frame(height: 12)
            Text(name).font(.system(size: 12, weight: .semibold)).lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading).frame(height: 30, alignment: .topLeading)
                .help(name)
            HStack(spacing: 4) {
                if inTransition {
                    Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.orange)
                        .help(store.tr("In transition")).accessibilityLabel(store.tr("In transition"))
                }
                if store.recording && store.project.settings.rehearsalRoutes.contains(route) {
                    Label("REC", systemImage: "record.circle").fontWeight(.bold).foregroundStyle(Theme.red)
                }
                Spacer(minLength: 0)
            }.font(.system(size: 9)).frame(height: 14)
        }.padding(8).frame(maxWidth: .infinity).frame(height: 84, alignment: .topLeading)
            .foregroundStyle(fresh && input != nil ? tint : Theme.muted)
            .background(tint.opacity(fresh && input != nil ? 0.16 : 0.035), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(tint.opacity(fresh && input != nil ? 0.6 : 0.15), lineWidth: 1))
            .animation(.easeOut(duration: 0.15), value: input)
            .help(store.tr(store.project.settings.controlPermissions.permits(route) ? "Controlled output" : "Monitor-only output"))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("switcher-output-\(route.kind.rawValue)-\(route.index)")
    }
}

struct SwitcherControlView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var showRecordedShotNames = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Text(store.tr("Output control")).font(.title2); Spacer(); Button(store.tr("Done")) { dismiss() } }
            Text(store.tr("Choose outputs KosaEdit may change. Other outputs remain monitor-only. These permissions are saved in the project; connecting does not change routing.")).font(.callout).foregroundStyle(Theme.muted)
            if store.isArmed { Button(store.tr("Disarm to edit output permissions")) { store.disarm() }.foregroundStyle(.orange) }
            HStack { Text(store.tr("Output")).frame(maxWidth: .infinity, alignment: .leading); Text(store.tr("Control")).frame(width: 90); Text(store.tr("Record changes")).frame(width: 110) }.font(.headline)
            ScrollView {
                LazyVStack(spacing: 5) {
                    ForEach(store.switcherRoutes, id: \.self) { route in
                        HStack {
                            Text(route.label).frame(maxWidth: .infinity, alignment: .leading)
                            if !store.simulation && store.snapshot?.input(on: route) == nil { Text(store.tr("Unavailable")).font(.caption).foregroundStyle(.orange) }
                            Toggle("", isOn: Binding(get: { store.project.settings.controlPermissions.permits(route) }, set: { store.setManagedRoute(route, enabled: $0) })).accessibilityLabel(store.tr("Control") + " · " + route.label).labelsHidden().frame(width: 90)
                            Toggle("", isOn: Binding(get: { store.project.settings.rehearsalRoutes.contains(route) }, set: { store.setRehearsalRoute(route, enabled: $0) })).accessibilityLabel(store.tr("Record changes") + " · " + route.label).labelsHidden().frame(width: 110)
                        }.padding(8).background(Theme.panel, in: RoundedRectangle(cornerRadius: 5)).disabled(store.isArmed)
                    }
                    DisclosureGroup(store.tr("Recorded shot names"), isExpanded: $showRecordedShotNames) {
                        Text(store.tr("New recorded shots use these names on Program, Preview and AUX. Existing shots keep their titles."))
                            .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                        ForEach(store.project.sources) { source in
                            VStack(alignment: .leading, spacing: 5) {
                                Text("CAM \(source.id) · \(source.name)").font(.callout).fontWeight(.semibold)
                                SourceDefaultShotTitleField(sourceID: source.id).id("\(store.project.id)-\(source.id)")
                            }.padding(8).frame(maxWidth: .infinity, alignment: .leading)
                                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 5))
                        }
                    }.padding(.top, 8).accessibilityIdentifier("mixer-recorded-shot-names")
                }
            }
            Text(store.tr("AUTO transitions require Program and Preview control on the same M/E. Record changes can monitor outputs without taking control.")).font(.caption).foregroundStyle(Theme.muted)
            Toggle(store.tr("Allow macro commands"), isOn: Binding(get: { store.project.settings.controlPermissions.allowMacros }, set: { store.setAllowMacros($0) })).disabled(store.isArmed)
            Text(store.tr("Macros may change any switcher setting, including outputs outside this selection. Enable only macros prepared for this show.")).font(.caption).foregroundStyle(.orange)
            if store.unmanagedShotCount > 0 { Text("\(store.unmanagedShotCount) · \(store.tr("Timeline shots blocked by output permissions"))").foregroundStyle(.orange) }
        }.padding(24).frame(width: 650, height: 620).background(Theme.background)
    }
}

// Labels correspond to BMDSwitcherVideoMode in the bundled SDK header.
private let switcherVideoFormats: [UInt32: String] = [
    0x6E747363: "525i59.94 NTSC",
    0x70616C6C: "625i50 PAL",
    0x6E747341: "525i59.94 NTSC 16:9",
    0x70616C41: "625i50 PAL 16:9",
    0x37327030: "720p50",
    0x37327039: "720p59.94",
    0x37327036: "720p60",
    0x31306930: "1080i50",
    0x31306939: "1080i59.94",
    0x31306936: "1080i60",
    0x31307033: "1080p23.98",
    0x31307034: "1080p24",
    0x31307035: "1080p25",
    0x31307037: "1080p29.97",
    0x31307074: "1080p30",
    0x31307030: "1080p50",
    0x31307039: "1080p59.94",
    0x31307073: "1080p60",
    0x34483233: "2160p23.98",
    0x34483234: "2160p24",
    0x34483235: "2160p25",
    0x34483239: "2160p29.97",
    0x34483330: "2160p30",
    0x34483530: "2160p50",
    0x34483539: "2160p59.94",
    0x34483630: "2160p60",
    0x38483233: "4320p23.98",
    0x38483234: "4320p24",
    0x38483235: "4320p25",
    0x38483239: "4320p29.97",
    0x38483330: "4320p30",
    0x38483530: "4320p50",
    0x38483539: "4320p59.94",
    0x38483630: "4320p60",
]
