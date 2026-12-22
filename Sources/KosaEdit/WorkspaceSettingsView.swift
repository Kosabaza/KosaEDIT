import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct WorkspaceSettingsView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var workspace: WorkspaceLayoutStore
    var embedded = false
    @State private var newPresetName = ""
    @State private var selectedPresetID: UUID?
    @State private var pendingDeletion: WorkspacePreset?
    @State private var savedName: String?
    @State private var fileError: String?
    @State private var groupName = ""
    @State private var groupPanels: Set<WorkspacePanel> = []

    private var presetName: String { WorkspaceLayoutStore.normalizedPresetName(newPresetName) }
    private var existingPreset: WorkspacePreset? {
        workspace.presets.first { $0.name.caseInsensitiveCompare(presetName) == .orderedSame }
    }
    private var selectedPreset: WorkspacePreset? { workspace.presets.first { $0.id == selectedPresetID } }

    var body: some View {
        VStack(spacing: 0) {
            if !embedded {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.tr("Customize workspace")).font(.system(size: 21, weight: .semibold))
                    Text(store.tr("Sizes, visibility and saved layouts")).font(.callout).foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 8)
                Button(store.tr("Done")) { dismiss() }.keyboardShortcut(.defaultAction)
            }.padding(20)
            Divider().overlay(Theme.border)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    presetSettings
                    workspaceBehavior
                    dockSizes
                    panelSettings
                    windowGroupSettings
                }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider().overlay(Theme.border)
            HStack(spacing: 12) {
                Image(systemName: "externaldrive").foregroundStyle(Theme.muted)
                Text(store.tr("The active workspace is saved with the project. Named layouts are also available on this Mac.")).font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }.padding(.horizontal, 20).padding(.vertical, 12)
        }
        .frame(minWidth: embedded ? 0 : 680, idealWidth: embedded ? nil : 800, maxWidth: embedded ? .infinity : 960,
               minHeight: embedded ? 0 : 520, idealHeight: embedded ? nil : 650, maxHeight: embedded ? .infinity : 780)
        .background(Theme.background)
        .alert(store.tr("Workspace file"), isPresented: Binding(get: { fileError != nil }, set: { if !$0 { fileError = nil } })) {
            Button(store.tr("OK")) { fileError = nil }
        } message: { Text(fileError ?? "") }
        .alert(store.tr("Delete saved layout?"), isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } })) {
            Button(store.tr("Cancel"), role: .cancel) { pendingDeletion = nil }
            Button(store.tr("Delete"), role: .destructive) {
                if let preset = pendingDeletion {
                    workspace.deletePreset(preset.id)
                    if selectedPresetID == preset.id { selectedPresetID = nil }
                }
                pendingDeletion = nil
            }
        } message: {
            Text(String(format: store.tr("Delete “%@”? The current workspace will stay unchanged."), pendingDeletion?.name ?? ""))
        }
        .onChange(of: workspace.presets.map(\.id)) { _, ids in
            if let selectedPresetID, !ids.contains(selectedPresetID) { self.selectedPresetID = nil }
        }
    }

    private var presetSettings: some View {
        section("Workspace layouts", systemImage: "rectangle.3.group") {
            Text(store.tr("Apply a starting layout or save your current panel sizes and positions.")).font(.callout).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                ForEach([WorkspaceBuiltinPreset.editing, .live, .compact], id: \.rawValue) { preset in
                    Button(store.tr(preset.titleKey)) { workspace.applyBuiltin(preset); savedName = nil }
                }
                Spacer(minLength: 0)
                Button(store.tr("Reset layout")) { workspace.resetLayout(); savedName = nil }
                    .help(store.tr("Restore the default workspace. Your saved layouts are kept."))
            }
            Divider().overlay(Theme.border)
            HStack(alignment: .center, spacing: 10) {
                TextField(store.tr("New layout name"), text: $newPresetName)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: newPresetName) { _, value in
                        if value.count > 80 { newPresetName = String(value.prefix(80)) }
                        if !value.isEmpty { savedName = nil }
                    }
                    .onSubmit { savePreset() }
                Button(store.tr(existingPreset == nil ? "Save current layout" : "Update saved layout")) { savePreset() }
                    .disabled(presetName.isEmpty)
            }
            if existingPreset != nil && !presetName.isEmpty {
                Text(store.tr("A layout with this name already exists. Saving replaces its settings.")).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            } else if let savedName {
                Label(String(format: store.tr("Saved layout: %@"), savedName), systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(Theme.green)
            }
            if workspace.presets.isEmpty {
                Text(store.tr("No saved layouts yet.")).font(.caption).foregroundStyle(Theme.muted)
            } else {
                HStack(spacing: 10) {
                    Picker(store.tr("Saved layouts"), selection: $selectedPresetID) {
                        Text(store.tr("Choose a saved layout")).tag(Optional<UUID>.none)
                        ForEach(workspace.presets) { preset in Text(preset.name).tag(Optional(preset.id)) }
                    }.frame(maxWidth: .infinity)
                    Button(store.tr("Apply")) { if let selectedPresetID { workspace.applyPreset(selectedPresetID); savedName = nil } }.disabled(selectedPreset == nil)
                    Button(role: .destructive) { pendingDeletion = selectedPreset } label: { Image(systemName: "trash") }
                        .disabled(selectedPreset == nil).help(store.tr("Delete saved layout"))
                }
            }
            HStack(spacing: 10) {
                Button(store.tr("Import workspace…")) { importWorkspace() }
                Button(store.tr("Export workspace…")) { exportWorkspace() }
                Text(store.tr("Share panel layouts without changing project or mixer settings.")).font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var workspaceBehavior: some View {
        section("Panel behavior", systemImage: "slider.horizontal.3") {
            Picker(store.tr("Panel density"), selection: Binding(get: { workspace.configuration.density }, set: { workspace.setDensity($0) })) {
                ForEach(WorkspaceDensity.allCases) { density in Text(store.tr(density.titleKey)).tag(density) }
            }.pickerStyle(.segmented)
            HStack(spacing: 12) {
                Text(store.tr("Collapsed horizontal panel width")).font(.callout).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                numericSize(Binding(get: { workspace.configuration.collapsedPanelWidth }, set: { workspace.setCollapsedPanelWidth($0) }), range: 140...500, label: store.tr("Collapsed horizontal panel width"))
            }
            Text(store.tr("Drag a panel by its grip or title to reorder it or move it to another dock. Drop on Float panel to open a separate window.")).font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            Toggle(store.tr("Fit panels to available space"), isOn: Binding(get: { workspace.configuration.fitPanels }, set: { workspace.setFitPanels($0) }))
            Text(store.tr("Fit expands or reduces panels to fill the dock. Turn it off to keep their preferred sizes and scroll the dock. Panel content stays scrollable when it does not fit.")).font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            Toggle(store.tr("Lock resize handles"), isOn: Binding(get: { workspace.configuration.locked }, set: { workspace.setLocked($0) }))
            Text(store.tr("Prevent accidental resizing and panel dragging in the main window. Numeric settings and panel menus remain available.")).font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 24) {
                Toggle(store.tr("Show live cues"), isOn: Binding(get: { workspace.configuration.showLiveCues }, set: { workspace.setShowLiveCues($0) }))
                Toggle(store.tr("Show status bar"), isOn: Binding(get: { workspace.configuration.showStatusBar }, set: { workspace.setShowStatusBar($0) }))
                Spacer(minLength: 0)
                Button(store.tr("Expand all panels")) { workspace.expandAll() }
            }
        }
    }

    private var dockSizes: some View {
        section("Dock sizes", systemImage: "sidebar.left") {
            Text(store.tr("Side docks use a width; top and bottom docks use a height. These preferred sizes are restored when the main window has enough room.")).font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 18), GridItem(.flexible(), spacing: 18)], alignment: .leading, spacing: 14) {
                dockSize(.left, title: "Left dock width", value: workspace.configuration.leftWidth, range: 160...1600)
                dockSize(.right, title: "Right dock width", value: workspace.configuration.rightWidth, range: 160...1600)
                dockSize(.top, title: "Top dock height", value: workspace.configuration.topHeight, range: 70...1200)
                dockSize(.bottom, title: "Bottom dock height", value: workspace.configuration.bottomHeight, range: 70...1200)
            }
        }
    }

    private func dockSize(_ location: WorkspaceLocation, title: String, value: Double, range: ClosedRange<Double>) -> some View {
        let binding = Binding<Double>(get: {
            switch location {
            case .left: workspace.configuration.leftWidth
            case .right: workspace.configuration.rightWidth
            case .top: workspace.configuration.topHeight
            case .bottom: workspace.configuration.bottomHeight
            case .hidden, .floating: value
            }
        }, set: { workspace.setDockSize(location, $0) })
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text(store.tr(title)).font(.callout).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                numericSize(binding, range: range, label: store.tr(title))
            }
            Slider(value: binding, in: range, step: 10).accessibilityLabel(store.tr(title))
        }
    }

    private var panelSettings: some View {
        section("Panels", systemImage: "rectangle.split.3x1") {
            Text(store.tr("Preferred size is the panel height on the sides and its width in top or bottom docks. Use the arrows to change order within a dock.")).font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            ForEach([WorkspaceLocation.left, .right, .top, .bottom, .floating, .hidden], id: \.rawValue) { location in
                let panels = workspace.panels(in: location).map(\.panel)
                if !panels.isEmpty {
                    VStack(alignment: .leading, spacing: 9) {
                        Text(store.tr(location.titleKey)).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent)
                        ForEach(Array(panels.enumerated()), id: \.element) { index, panel in
                            panelRow(panel, location: location, index: index, count: panels.count)
                        }
                    }.padding(.top, 7)
                }
            }
        }
    }

    private var windowGroupSettings: some View {
        section("Window groups", systemImage: "rectangle.3.group") {
            Text(store.tr("Combine panels in one separate window. Choose tabs or a resizable split, then drag panel grips into the group header to add more panels.")).font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            ForEach(workspace.configuration.windowGroups) { group in
                VStack(alignment: .leading, spacing: 10) {
                    WorkspaceGroupNameField(workspace: workspace, groupID: group.id)
                    Picker(store.tr("Group layout"), selection: Binding(get: { workspace.group(group.id)?.layout ?? .tabs }, set: { layout in workspace.updateGroup(group.id) { $0.layout = layout } })) {
                        ForEach(WorkspaceGroupLayout.allCases) { layout in Text(store.tr(layout.titleKey)).tag(layout) }
                    }.pickerStyle(.segmented)
                    Text(group.panels.map { store.tr($0.rawValue) }.joined(separator: " · ")).font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Toggle(store.tr("Show window group"), isOn: Binding(get: { !(workspace.group(group.id)?.hidden ?? true) }, set: { shown in workspace.updateGroup(group.id) { $0.hidden = !shown } })).toggleStyle(.checkbox)
                        Spacer(minLength: 0)
                        Button(store.tr("Reset window position")) { workspace.updateGroup(group.id) { $0.windowGeometry = .init(x: 0, y: 0, width: 800, height: 600) } }
                    }
                    HStack {
                        Button(store.tr("Separate all panels")) { workspace.dissolveGroup(group.id, dock: false) }
                        Button(store.tr("Dock group panels")) { workspace.dissolveGroup(group.id, dock: true) }
                    }
                }.padding(12).background(Theme.inset, in: RoundedRectangle(cornerRadius: 8))
            }
            Divider().overlay(Theme.border)
            TextField(store.tr("New window group name"), text: $groupName).textFieldStyle(.roundedBorder)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading) {
                ForEach(WorkspacePanel.allCases) { panel in
                    Toggle(store.tr(panel.rawValue), isOn: Binding(get: { groupPanels.contains(panel) }, set: { selected in if selected { groupPanels.insert(panel) } else { groupPanels.remove(panel) } })).toggleStyle(.checkbox)
                }
            }
            Button(store.tr("Create window group")) {
                workspace.createGroup(name: groupName, panels: WorkspacePanel.allCases.filter { groupPanels.contains($0) })
                groupName = ""; groupPanels = []
            }.disabled(groupPanels.isEmpty || WorkspaceLayoutStore.normalizedPresetName(groupName).isEmpty)
        }
    }

    private func panelRow(_ panel: WorkspacePanel, location: WorkspaceLocation, index: Int, count: Int) -> some View {
        let horizontal = location == .top || location == .bottom
        let preferredTitle = location == .hidden ? "Preferred size" : horizontal ? "Preferred width" : "Preferred height"
        let sizeRange = (horizontal ? 180.0 : 90.0)...4000.0
        let length = Binding<Double>(get: { max(sizeRange.lowerBound, workspace.state(for: panel).length) }, set: { workspace.setLength(panel, $0) })
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(store.tr(panel.rawValue)).font(.system(size: 13, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Picker(store.tr("Panel location"), selection: Binding(get: { workspace.state(for: panel).location }, set: { workspace.setLocation(panel, to: $0) })) {
                    ForEach(WorkspaceLocation.allCases, id: \.rawValue) { location in Text(store.tr(location.titleKey)).tag(location) }
                }.labelsHidden().frame(width: 135).accessibilityLabel("\(store.tr(panel.rawValue)) · \(store.tr("Panel location"))")
                Button { workspace.move(panel, by: -1) } label: { Image(systemName: "arrow.up") }.disabled(index == 0)
                    .help(store.tr("Move earlier in dock")).accessibilityLabel("\(store.tr(panel.rawValue)) · \(store.tr("Move earlier in dock"))")
                Button { workspace.move(panel, by: 1) } label: { Image(systemName: "arrow.down") }.disabled(index == count - 1)
                    .help(store.tr("Move later in dock")).accessibilityLabel("\(store.tr(panel.rawValue)) · \(store.tr("Move later in dock"))")
            }
            if let group = workspace.group(for: panel) {
                HStack {
                    Label(group.name, systemImage: "rectangle.3.group").font(.caption).foregroundStyle(Theme.accent)
                    Spacer(minLength: 0)
                    Button(store.tr("Separate panel from group")) { workspace.setLocation(panel, to: .floating) }
                }
            }
            if location == .floating {
                Text(store.tr("Move or resize the separate window. Its position and size are saved automatically.")).font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    Button(store.tr("Dock panel")) { workspace.setLocation(panel, to: panel.defaultLocation) }
                    Button(store.tr("Reset window position")) { workspace.setWindowGeometry(panel, .init(x: 0, y: 0, width: 440, height: 500)) }
                    Spacer(minLength: 0)
                    Toggle(store.tr("Collapsed"), isOn: Binding(get: { workspace.state(for: panel).collapsed }, set: { workspace.setCollapsed(panel, $0) })).toggleStyle(.checkbox)
                }
            } else {
              HStack(spacing: 16) {
                Toggle(store.tr("Collapsed"), isOn: Binding(get: { workspace.state(for: panel).collapsed }, set: { workspace.setCollapsed(panel, $0) })).toggleStyle(.checkbox)
                Spacer(minLength: 0)
                Text(store.tr(preferredTitle)).font(.caption).foregroundStyle(Theme.muted)
                numericSize(length, range: sizeRange, label: "\(store.tr(panel.rawValue)) · \(store.tr(preferredTitle))")
            }
            Slider(value: length, in: sizeRange, step: 10)
                .accessibilityLabel("\(store.tr(panel.rawValue)) · \(store.tr(preferredTitle))")
                .help(store.tr("Preferred size is used when this panel is expanded."))
            }
        }.padding(12).background(Theme.inset, in: RoundedRectangle(cornerRadius: 8))
    }

    private func numericSize(_ value: Binding<Double>, range: ClosedRange<Double>, label: String) -> some View {
        HStack(spacing: 5) {
            TextField(label, value: Binding(get: { value.wrappedValue }, set: { value.wrappedValue = min(range.upperBound, max(range.lowerBound, $0.isFinite ? $0 : range.lowerBound)) }), format: .number.precision(.fractionLength(0)))
                .multilineTextAlignment(.trailing).textFieldStyle(.roundedBorder).frame(width: 64)
            Text(store.tr("pt")).font(.caption).foregroundStyle(Theme.muted)
            Stepper(label, value: value, in: range, step: 10).labelsHidden().fixedSize()
        }
    }

    private func section<Content: View>(_ title: String, systemImage: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(store.tr(title), systemImage: systemImage).font(.system(size: 14, weight: .semibold))
            content()
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
    }

    private func savePreset() {
        guard !presetName.isEmpty else { return }
        let name = presetName
        if workspace.savePreset(name: name) {
            selectedPresetID = workspace.presets.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.id
            newPresetName = ""
            savedName = name
        }
    }
    private func exportWorkspace() {
        let panel = NSSavePanel(); panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "KosaEdit-workspace.json"
        panel.title = store.tr("Export workspace…")
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do { try workspace.exportLayout(name: selectedPreset?.name ?? "My workspace").write(to: url, options: .atomic) }
            catch { fileError = store.tr(error.localizedDescription) }
        }
    }
    private func importWorkspace() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.json]; panel.canChooseDirectories = false; panel.allowsMultipleSelection = false
        panel.title = store.tr("Import workspace…")
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                let attributes = try url.resourceValues(forKeys: [.fileSizeKey])
                guard (attributes.fileSize ?? 0) <= 1_048_576 else { throw WorkspaceImportError.tooLarge }
                let name = try workspace.importLayout(Data(contentsOf: url))
                newPresetName = name; savedName = nil
            } catch { fileError = store.tr(error.localizedDescription) }
        }
    }
}

private struct WorkspaceGroupNameField: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject var workspace: WorkspaceLayoutStore
    let groupID: UUID
    @State private var draft = ""
    @FocusState private var focused: Bool
    var body: some View {
        TextField(store.tr("Group name"), text: $draft).textFieldStyle(.roundedBorder).focused($focused)
            .onAppear { draft = workspace.group(groupID)?.name ?? "" }
            .onSubmit { commit() }
            .onChange(of: focused) { wasFocused, focused in if wasFocused && !focused { commit() } }
            .onChange(of: workspace.group(groupID)?.name) { _, name in if !focused { draft = name ?? "" } }
    }
    private func commit() {
        let name = WorkspaceLayoutStore.normalizedPresetName(draft)
        if !name.isEmpty { workspace.updateGroup(groupID) { $0.name = name } }
        draft = workspace.group(groupID)?.name ?? ""
    }
}
