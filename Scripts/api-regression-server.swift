// Disposable CLI server: real AppStore, Conductor and HTTP/OSC implementation.
// Hardware adapters are inert and the switcher is always in Rehearsal mode.
@main struct APIRegressionServer {
    @MainActor static func main() async throws {
        guard let identifier = Bundle.main.bundleIdentifier, identifier.hasPrefix("pl.kosa.KosaEdit.tests.API.") else { throw NSError(domain: "API test isolation", code: 1) }
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let store = AppStore(initialProject: .demo())
        store.project.settings.controlPermissions.managedRoutes.append(contentsOf: [.init(kind: .preview, index: 1), .init(kind: .aux, index: 1)])
        store.project.settings.rehearsalRoutes = [.init(), .init(kind: .preview), .init(kind: .aux, index: 1)]
        store.project.scenes[0].shots[1].alternativeSourceID = 3
        store.project.shotDescriptionWorkspace.favorites = [.init(name: "Slow push", text: "Favorite slow push", cameraIDs: [1], appliesToAllCameras: false, shortcutSlot: 1)]
        store.changed()
        store.remotePort = 18089; store.oscPort = 19001
        store.toggleRemote()
        for _ in 0..<100 {
            if store.httpReady && store.oscReady {
                let tokenURL = directory.appendingPathComponent("token")
                try Data(store.remoteToken.utf8).write(to: tokenURL, options: .atomic)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tokenURL.path)
                break
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        guard store.httpReady && store.oscReady else { throw NSError(domain: store.errorMessage ?? "API startup timeout", code: 2) }
        try await Task.sleep(nanoseconds: 60_000_000_000)
        store.shutdown()
    }
}
