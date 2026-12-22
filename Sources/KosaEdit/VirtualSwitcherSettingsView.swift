import SwiftUI
import KosaCore

struct VirtualSwitcherSettingsSection: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        Section(store.tr("Virtual switcher configuration")) {
            Stepper("\(store.tr("M/E blocks")): \(store.virtualSwitcherConfiguration.meCount)", value: Binding(
                get: { store.virtualSwitcherConfiguration.meCount }, set: { value in
                    var configuration = store.virtualSwitcherConfiguration; configuration.meCount = value
                    store.setVirtualSwitcherConfiguration(configuration)
                }), in: 1...4).disabled(!store.canEdit || store.isArmed || store.recording)
            Stepper("\(store.tr("AUX outputs")): \(store.virtualSwitcherConfiguration.auxCount)", value: Binding(
                get: { store.virtualSwitcherConfiguration.auxCount }, set: { value in
                    var configuration = store.virtualSwitcherConfiguration; configuration.auxCount = value
                    store.setVirtualSwitcherConfiguration(configuration)
                }), in: 0...64).disabled(!store.canEdit || store.isArmed || store.recording)
            Text(store.tr("Virtual topology belongs to this project and is used only in rehearsal mode. Surviving outputs keep their routing; new outputs start at BLACK. Disarm and stop recording switch changes before changing the topology.")).font(.caption).foregroundStyle(Theme.muted)
            if store.isArmed { Button(store.tr("Disarm")) { store.disarm() } }
        }
    }
}

struct SwitcherMonitoringSettingsSection: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        Section(store.tr("Displayed switcher outputs")) {
            HStack {
                Button(store.tr("Show all outputs")) { store.showAllSwitcherRoutes() }
                Button(store.tr("Hide all outputs")) { store.hideAllSwitcherRoutes() }
            }
            ForEach(store.switcherRoutes, id: \.self) { route in
                Toggle(route.label, isOn: Binding(get: { store.project.settings.switcherMonitor.displays(route) },
                    set: { store.setSwitcherRouteVisible(route, visible: $0) }))
            }
            Text(store.tr("Display selection changes the Switcher status panel only. Output control and recording selections remain independent.")).font(.caption).foregroundStyle(Theme.muted)
        }.disabled(!store.canEdit)
    }
}
