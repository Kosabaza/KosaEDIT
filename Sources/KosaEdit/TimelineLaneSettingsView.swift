import SwiftUI
import KosaCore

/// The same saved lane controls are available in Preferences and the timeline.
struct TimelineLaneSettingsView: View {
    @EnvironmentObject private var store: AppStore
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(store.tr("Hidden lanes keep running automation. Locked lanes reject editing, including group edits and ripple trims."))
                .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(store.tr("Show all lanes")) { var value = store.project.timelineLanes; value.hiddenLaneIDs.removeAll(); store.commitTimelineLaneConfiguration(value) }
                Button(store.tr("Unlock all lanes")) { var value = store.project.timelineLanes; value.lockedLaneIDs.removeAll(); store.commitTimelineLaneConfiguration(value) }
            }
            ForEach(routes, id: \.self) { route in
                DisclosureGroup(route.label) {
                    laneControls(sourceID: nil, route: route, title: store.tr("Entire output"))
                    ForEach(store.project.sources) { source in
                        laneControls(sourceID: source.id, route: route, title: "CAM \(source.id) · \(source.name)")
                    }
                }
            }
        }.disabled(!store.canEdit)
    }
    private var routes: [SwitcherRoute] {
        let values = Set(store.project.scenes.flatMap(\.shots).map(\.route))
        return (values.isEmpty ? [.init()] : Array(values)).sorted { $0.label < $1.label }
    }
    private func laneControls(sourceID: Int?, route: SwitcherRoute, title: String) -> some View {
        let key = TimelineLaneConfiguration.key(sourceID: sourceID, route: route)
        return HStack {
            Text(title).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Toggle(store.tr("Visible"), isOn: Binding(get: { !store.project.timelineLanes.hiddenLaneIDs.contains(key) },
                set: { store.setTimelineLaneHidden(!$0, sourceID: sourceID, route: route) }))
                .disabled(sourceID != nil && store.project.timelineLanes.isHidden(sourceID: nil, route: route))
            Toggle(store.tr("Locked"), isOn: Binding(get: { store.project.timelineLanes.lockedLaneIDs.contains(key) },
                set: { store.setTimelineLaneLocked($0, sourceID: sourceID, route: route) }))
                .disabled(sourceID != nil && store.project.timelineLanes.isLocked(sourceID: nil, route: route))
        }.toggleStyle(.checkbox).font(.caption)
    }
}
