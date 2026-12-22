import SwiftUI
import AppKit

struct NetworkStatusPanelView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                if geometry.size.width >= 430 || (geometry.size.width >= 320 && geometry.size.height <= 180) {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            serverHeader
                            serverStatus
                            ports
                        }.frame(width: min(200, max(geometry.size.width < 430 ? 110 : 142, geometry.size.width * 0.32)), alignment: .leading)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .top, spacing: 6) {
                                serverButton(compact: geometry.size.width < 430)
                                settingsButton(compact: true)
                                companionButton(compact: true)
                            }
                            if store.httpReady {
                                serverAddress
                                operatorActions(compact: geometry.size.width < 500)
                            }
                        }.frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    }.padding(10).frame(maxWidth: .infinity, alignment: .topLeading)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        serverHeader
                        serverStatus
                        ports
                        serverButton(compact: false)
                        if store.httpReady { serverAddress; operatorActions(compact: false) }
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .top, spacing: 6) { settingsButton(compact: false); companionButton(compact: false) }
                                .fixedSize(horizontal: true, vertical: false)
                            VStack(alignment: .leading, spacing: 6) { settingsButton(compact: false); companionButton(compact: false) }
                        }
                    }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
                }
            }.font(.system(size: 10)).controlSize(.small)
        }.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .background(Theme.panel).buttonStyle(DockPanelActionStyle())
    }
    private var serverHeader: some View {
        HStack(spacing: 6) {
            Image(systemName: "network")
            Text(store.tr("Network server")).fontWeight(.bold).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Circle().fill(store.httpReady && store.oscReady ? Theme.green : store.remoteEnabled ? .orange : Theme.muted).frame(width: 8, height: 8)
        }
    }
    private var serverStatus: some View {
        Text(store.tr(store.remoteStatus)).font(.system(size: 12, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
    }
    private func serverButton(compact: Bool) -> some View {
        Button { store.toggleRemote() } label: {
            if compact { Image(systemName: store.remoteEnabled ? "stop.fill" : "play.fill").frame(width: 14, height: 14).foregroundStyle(store.remoteEnabled ? Theme.red : Theme.green) }
            else { Text(store.tr(store.remoteEnabled ? "Stop network server" : "Start network server")).fixedSize(horizontal: false, vertical: true) }
        }.help(store.tr(store.remoteEnabled ? "Stop network server" : "Start network server"))
            .accessibilityLabel(store.tr(store.remoteEnabled ? "Stop network server" : "Start network server"))
    }
    private var serverAddress: some View {
        Text(verbatim: "http://\(RemoteServer.localIPv4()):\(store.remotePort)").textSelection(.enabled)
            .foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
    }
    private var ports: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { httpPort; oscPort }.fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 4) { httpPort; oscPort }
        }
    }
    @ViewBuilder private func operatorActions(compact: Bool) -> some View {
        if compact {
            HStack(spacing: 6) { copyLinkButton(compact: true); openPageButton(compact: true) }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 6) { copyLinkButton(compact: false); openPageButton(compact: false) }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 6) { copyLinkButton(compact: false); openPageButton(compact: false) }
            }
        }
    }
    private var httpPort: some View {
        HStack(spacing: 5) { Text(verbatim: "HTTP :\(store.remotePort)"); Text(store.httpReady ? "●" : "○").foregroundStyle(store.httpReady ? Theme.green : Theme.muted) }
    }
    private var oscPort: some View {
        HStack(spacing: 5) { Text(verbatim: "OSC :\(store.oscPort)"); Text(store.oscReady ? "●" : "○").foregroundStyle(store.oscReady ? Theme.green : Theme.muted) }
    }
    private func settingsButton(compact: Bool) -> some View {
        Button { store.openSettings(.network) } label: {
            if compact { Image(systemName: "gearshape").frame(width: 14, height: 14) }
            else { Text(store.tr("Network settings…")).fixedSize(horizontal: false, vertical: true) }
        }.help(store.tr("Network settings…")).accessibilityLabel(store.tr("Network settings…"))
    }
    private func companionButton(compact: Bool) -> some View {
        Button { store.revealCompanionModule() } label: {
            if compact { Image(systemName: "square.grid.3x3").frame(width: 14, height: 14) }
            else { Text(store.tr("Show Companion module")).fixedSize(horizontal: false, vertical: true) }
        }.help(store.tr("Show Companion module")).accessibilityLabel(store.tr("Show Companion module"))
    }
    private func copyLinkButton(compact: Bool) -> some View {
        Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(store.remoteURL, forType: .string) } label: {
            if compact { Image(systemName: "link").frame(width: 14, height: 14) }
            else { Text(store.tr("Copy operator link")).fixedSize(horizontal: false, vertical: true) }
        }.help(store.tr("Copy operator link")).accessibilityLabel(store.tr("Copy operator link"))
    }
    private func openPageButton(compact: Bool) -> some View {
        Button { if let url = URL(string: store.remoteURL) { NSWorkspace.shared.open(url) } } label: {
            if compact { Image(systemName: "arrow.up.right.square").frame(width: 14, height: 14) }
            else { Text(store.tr("Open operator page")).fixedSize(horizontal: false, vertical: true) }
        }.help(store.tr("Open operator page")).accessibilityLabel(store.tr("Open operator page"))
    }
}
