import SwiftUI
import KosaCore

struct MonitorSettingsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var destination = "operator"
    @AppStorage("director.zoom") private var directorZoom = 45.0
    private var configuration: MonitorViewConfiguration { store.monitorConfiguration }
    var body: some View {
        VStack(spacing: 0) {
            Picker(store.tr("Monitor workspace"), selection: $destination) {
                Text(store.tr("Operator")).tag("operator")
                Text(store.tr("Director")).tag("director")
            }.pickerStyle(.segmented).padding(16)
            Form {
                Section {
                    Text(store.tr("Monitor layouts belong to this project. Visibility and section order also apply to the tablet operator page."))
                        .font(.caption).foregroundStyle(Theme.muted)
                }
                if destination == "operator" { operatorSettings } else { directorSettings }
            }.formStyle(.grouped)
        }
    }
    private func binding<Value>(_ key: WritableKeyPath<MonitorViewConfiguration, Value>) -> Binding<Value> {
        Binding(get: { configuration[keyPath: key] }, set: { value in
            var changed = configuration; changed[keyPath: key] = value; store.updateMonitorConfiguration(changed)
        })
    }
    @ViewBuilder private var operatorSettings: some View {
        Section(store.tr("Operator presentation")) {
            Picker(store.tr("Instructions"), selection: binding(\.operatorScope)) {
                ForEach(OperatorMonitorScope.allCases) { Text(store.tr($0.titleKey)).tag($0) }
            }
            Text(store.tr("Selected camera shows its own instructions and alternative cues. All upcoming cameras preserves the complete cue queue across cameras."))
                .font(.caption).foregroundStyle(Theme.muted)
            LabeledContent(store.tr("Text size")) {
                Slider(value: binding(\.operatorTextScale), in: 0.8...2).frame(maxWidth: 180)
                Text("\(Int(configuration.operatorTextScale * 100))%").monospacedDigit().frame(width: 48)
            }
            Stepper("\(store.tr("Upcoming cue count")): \(configuration.cueLimit)", value: binding(\.cueLimit), in: 1...100)
            Toggle(store.tr("Show song descriptions"), isOn: binding(\.showSongDescription))
            HStack {
                Button(store.tr("Camera operator preset")) { applyOperator(.standard) }
                Button(store.tr("All cameras preset")) { applyOperator(.allCameras) }
                Button(store.tr("Minimal preset")) { applyOperator(.minimalOperator) }
            }.controlSize(.small)
        }
        Section(store.tr("Cue card fields")) {
            Toggle(store.tr("Shot title"), isOn: binding(\.showCueTitle))
            Toggle(store.tr("Shot description"), isOn: binding(\.showCueNotes))
            Toggle(store.tr("Output route"), isOn: binding(\.showCueRoute))
            Toggle(store.tr("Start timecode"), isOn: binding(\.showCueStartTimecode))
            Toggle(store.tr("Countdown"), isOn: binding(\.showCueCountdown))
            Toggle(store.tr("Cue countdown progress bar"), isOn: binding(\.showCueProgress))
            Stepper("\(store.tr("Progress look-ahead · seconds")): \(Int(configuration.cueProgressWindowSeconds))", value: binding(\.cueProgressWindowSeconds), in: 1...120, step: 1)
                .disabled(!configuration.showCueProgress)
        }
        Section(store.tr("Visible sections and order")) {
            ForEach(Array(configuration.operatorSections.enumerated()), id: \.element) { index, section in
                sectionRow(title: section.titleKey, visible: !configuration.hiddenOperatorSections.contains(section), index: index,
                           count: configuration.operatorSections.count, id: "operator-monitor-" + section.rawValue,
                           toggle: { visible in var value = configuration; if visible { value.hiddenOperatorSections.remove(section) } else { value.hiddenOperatorSections.insert(section) }; store.updateMonitorConfiguration(value) },
                           move: { offset in var value = configuration; value.operatorSections.swapAt(index, index + offset); store.updateMonitorConfiguration(value) })
            }
            Text(store.tr("Use the arrow buttons to reorder sections. Hidden sections keep their position and can be restored at any time."))
                .font(.caption).foregroundStyle(Theme.muted)
        }
    }
    @ViewBuilder private var directorSettings: some View {
        Section(store.tr("Director presentation")) {
            Picker(store.tr("Timeline layout"), selection: binding(\.directorTimelineStyle)) {
                ForEach(MonitorTimelineStyle.allCases) { Text(store.tr($0.titleKey)).tag($0) }
            }
            Toggle(store.tr("Whole setlist"), isOn: binding(\.directorWholeSetlist))
            LabeledContent(store.tr("Timeline zoom")) {
                Slider(value: Binding(get: { TimelineZoom.sliderPosition(directorZoom) },
                    set: { directorZoom = TimelineZoom.fromSliderPosition($0) }), in: 0...1)
                Text(String(format: "%.1f", TimelineZoom.clamped(directorZoom))).monospacedDigit().frame(width: 60)
            }
            Toggle(store.tr("Show song descriptions"), isOn: binding(\.showSongDescription))
            Stepper("\(store.tr("Track height")): \(Int(configuration.directorRowHeight))", value: binding(\.directorRowHeight), in: 36...120, step: 2)
            HStack {
                Button(store.tr("Director preset")) { applyDirector(.standard) }
                Button(store.tr("Timeline focus preset")) { applyDirector(.timelineDirector) }
            }.controlSize(.small)
        }
        Section(store.tr("Visible sections and order")) {
            ForEach(Array(configuration.directorSections.enumerated()), id: \.element) { index, section in
                sectionRow(title: section.titleKey, visible: !configuration.hiddenDirectorSections.contains(section), index: index,
                           count: configuration.directorSections.count, id: "director-monitor-" + section.rawValue,
                           toggle: { visible in var value = configuration; if visible { value.hiddenDirectorSections.remove(section) } else { value.hiddenDirectorSections.insert(section) }; store.updateMonitorConfiguration(value) },
                           move: { offset in var value = configuration; value.directorSections.swapAt(index, index + offset); store.updateMonitorConfiguration(value) })
            }
        }
    }
    private func sectionRow(title: String, visible: Bool, index: Int, count: Int, id: String,
                            toggle: @escaping (Bool) -> Void, move: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 8) {
            Toggle(store.tr(title), isOn: Binding(get: { visible }, set: toggle)).accessibilityIdentifier(id)
            Spacer(minLength: 4)
            Text("\(index + 1)").font(.caption).monospacedDigit().foregroundStyle(Theme.muted)
            Button { move(-1) } label: { Image(systemName: "arrow.up").frame(width: 22, height: 20) }
                .disabled(index == 0).help(store.tr("Move section up")).accessibilityLabel(store.tr("Move section up") + " · " + store.tr(title))
            Button { move(1) } label: { Image(systemName: "arrow.down").frame(width: 22, height: 20) }
                .disabled(index == count - 1).help(store.tr("Move section down")).accessibilityLabel(store.tr("Move section down") + " · " + store.tr(title))
        }
    }
    private func applyOperator(_ preset: MonitorViewConfiguration) {
        var value = configuration
        value.operatorScope = preset.operatorScope; value.operatorSections = preset.operatorSections
        value.hiddenOperatorSections = preset.hiddenOperatorSections; value.operatorTextScale = preset.operatorTextScale
        value.cueLimit = preset.cueLimit; value.showCueTitle = preset.showCueTitle; value.showCueNotes = preset.showCueNotes
        value.showCueRoute = preset.showCueRoute; value.showCueStartTimecode = preset.showCueStartTimecode; value.showCueCountdown = preset.showCueCountdown
        value.showCueProgress = preset.showCueProgress; value.cueProgressWindowSeconds = preset.cueProgressWindowSeconds
        store.updateMonitorConfiguration(value)
    }
    private func applyDirector(_ preset: MonitorViewConfiguration) {
        var value = configuration
        value.directorSections = preset.directorSections; value.hiddenDirectorSections = preset.hiddenDirectorSections
        value.directorTimelineStyle = preset.directorTimelineStyle; value.directorWholeSetlist = preset.directorWholeSetlist
        value.directorRowHeight = preset.directorRowHeight; store.updateMonitorConfiguration(value)
    }
}
