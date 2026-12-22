import Foundation
import KosaCore

extension AppStore {
    var virtualSwitcherConfiguration: VirtualSwitcherConfiguration { project.settings.virtualSwitcher.normalized }
    var captureRecordingOptions: CaptureRecordingOptions { project.settings.captureRecording.normalized }
    var monitoredSwitcherRoutes: [SwitcherRoute] {
        (snapshot?.outputRoutes ?? switcherRoutes).filter { project.settings.switcherMonitor.displays($0) }
    }
    func setVirtualSwitcherConfiguration(_ configuration: VirtualSwitcherConfiguration) {
        guard canEdit, !isArmed, !recording else { return }
        mutate { $0.settings.virtualSwitcher = configuration.normalized }
    }
    func setSwitcherRouteVisible(_ route: SwitcherRoute, visible: Bool) {
        let available = snapshot?.outputRoutes ?? switcherRoutes
        mutate { $0.settings.switcherMonitor.set(route, visible: visible, available: available) }
    }
    func showAllSwitcherRoutes() { mutate { $0.settings.switcherMonitor = .init() } }
    func hideAllSwitcherRoutes() { mutate { $0.settings.switcherMonitor = .init(routes: []) } }
    func setCaptureRecordingOptions(_ options: CaptureRecordingOptions) {
        guard canEdit, !captureRecordingStatus.isActive, !captureRecordingBusy else { return }
        mutate { $0.settings.captureRecording = options.normalized }
    }
}
