import AppKit
import SwiftUI
import KosaCore

struct NetworkAccessSettingsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var newLabel = ""
    @State private var newCamera = 0

    var body: some View {
        Section(store.tr("Network access roles")) {
            Text(store.tr("Operator and director links are read-only. Camera links expose only instructions involving the assigned camera; changing the URL cannot grant control.")).font(.caption).foregroundStyle(Theme.muted)
            LabeledContent(store.tr("Director · all cameras · read-only")) {
                Button(store.tr("Copy link")) { copy(link(token: store.networkAccess.directorToken, camera: nil, all: true)) }
                Button(store.tr("Revoke link")) { store.networkAccess.directorToken = NetworkAccessConfiguration.newToken() }
            }
            ForEach(store.networkAccess.operatorGrants) { grant in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        TextField(store.tr("Operator link name"), text: labelBinding(grant.id)).textFieldStyle(.roundedBorder)
                        Button(store.tr("Copy link")) { copy(link(token: grant.token, camera: grant.sourceID, all: grant.sourceID == nil)) }
                        Button(role: .destructive) { store.networkAccess.operatorGrants.removeAll { $0.id == grant.id } } label: { Image(systemName: "trash") }.help(store.tr("Revoke link"))
                    }
                    cameraPicker(store.tr("Camera access"), selection: cameraBinding(grant.id))
                }
            }
            HStack {
                TextField(store.tr("Operator link name"), text: $newLabel).textFieldStyle(.roundedBorder)
                cameraPicker(store.tr("Camera access"), selection: $newCamera)
                Button(store.tr("Create operator link")) {
                    let label = newLabel.trimmingCharacters(in: .whitespacesAndNewlines)
                    store.networkAccess.operatorGrants.append(.init(label: label.isEmpty ? store.tr("Operator") : label, sourceID: newCamera > 0 ? newCamera : nil))
                    newLabel = ""
                }.disabled(store.networkAccess.operatorGrants.count >= 64)
            }
            Button(store.tr("Revoke all monitor links"), role: .destructive) {
                store.networkAccess.directorToken = NetworkAccessConfiguration.newToken()
                store.networkAccess.operatorGrants = store.networkAccess.operatorGrants.map { original in
                    var grant = original; grant.token = NetworkAccessConfiguration.newToken(); return grant
                }
            }
        }
        Section(store.tr("Companion control access")) {
            HStack {
                SecureField(store.tr("Companion control token"), text: $store.networkAccess.companionToken)
                Button(store.tr("Copy token")) { copy(store.networkAccess.companionToken) }
                Button(store.tr("Rotate control token")) { store.networkAccess.companionToken = NetworkAccessConfiguration.newToken() }
            }
            Toggle(store.tr("Allow existing HTTP / OSC control token"), isOn: $store.networkAccess.allowLegacyControl)
            Text(store.tr("Use the Companion control token for HTTP actions and feedback. The existing token remains compatible while enabled. Revocation takes effect immediately; each project stores its own access list.")).font(.caption).foregroundStyle(Theme.muted)
        }
    }

    private func cameraPicker(_ title: String, selection: Binding<Int>) -> some View {
        Picker(title, selection: selection) {
            Text(store.tr("All upcoming cameras")).tag(0)
            ForEach(store.project.sources) { source in Text("CAM \(source.id) · \(source.name)").tag(source.id) }
        }.frame(maxWidth: 300)
    }
    private func labelBinding(_ id: UUID) -> Binding<String> {
        Binding(get: { store.networkAccess.operatorGrants.first { $0.id == id }?.label ?? "" }, set: { value in
            if let index = store.networkAccess.operatorGrants.firstIndex(where: { $0.id == id }) { store.networkAccess.operatorGrants[index].label = String(value.prefix(256)) }
        })
    }
    private func cameraBinding(_ id: UUID) -> Binding<Int> {
        Binding(get: { store.networkAccess.operatorGrants.first { $0.id == id }?.sourceID ?? 0 }, set: { value in
            if let index = store.networkAccess.operatorGrants.firstIndex(where: { $0.id == id }) { store.networkAccess.operatorGrants[index].sourceID = value > 0 ? value : nil }
        })
    }
    private func link(token: String, camera: Int?, all: Bool) -> String {
        var components = URLComponents(); components.scheme = "http"; components.host = RemoteServer.localIPv4(); components.port = Int(store.remotePort); components.path = "/"
        components.queryItems = [.init(name: "token", value: token), .init(name: "view", value: all ? "all" : "camera")]
        if let camera { components.queryItems?.append(.init(name: "camera", value: String(camera))) }
        return components.url?.absoluteString ?? ""
    }
    private func copy(_ text: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string) }
}
