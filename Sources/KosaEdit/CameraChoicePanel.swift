import SwiftUI
import AppKit
import KosaCore

/// A floating, nonmodal decision window. Clock and hardware queues keep running,
/// and its lifetime belongs to the editor window rather than application alerts.
struct CameraChoicePanelHost: NSViewRepresentable {
    let store: AppStore
    func makeCoordinator() -> Coordinator { Coordinator(store: store) }
    func makeNSView(context: Context) -> Bridge {
        let view = Bridge()
        view.resolve = { [weak coordinator = context.coordinator] owner in coordinator?.attachOwner(owner) }
        return view
    }
    func updateNSView(_ view: Bridge, context: Context) { context.coordinator.refresh() }
    static func dismantleNSView(_ view: Bridge, coordinator: Coordinator) { coordinator.attachOwner(nil) }
    final class Bridge: NSView {
        var resolve: ((NSWindow?) -> Void)?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); resolve?(window) }
    }
    @MainActor final class Coordinator: NSObject, NSWindowDelegate {
        weak var store: AppStore?
        weak var owner: NSWindow?
        private var panel: NSPanel?
        private var displayedIDs: [UUID] = []
        private var dismissedIDs: Set<UUID> = []
        private var ownerObservers: [NSObjectProtocol] = []
        private var visibleRequests: [CameraChoiceRequest] { store?.cameraChoices.filter { !dismissedIDs.contains($0.id) } ?? [] }
        init(store: AppStore) { self.store = store }
        deinit { ownerObservers.forEach(NotificationCenter.default.removeObserver) }
        func attachOwner(_ next: NSWindow?) {
            guard owner !== next else { return }
            dispose(); ownerObservers.forEach(NotificationCenter.default.removeObserver); ownerObservers.removeAll()
            owner = next
            if let next {
                for name in [NSWindow.didDeminiaturizeNotification, NSWindow.didMiniaturizeNotification, NSWindow.didBecomeKeyNotification] {
                    ownerObservers.append(NotificationCenter.default.addObserver(forName: name, object: next, queue: .main) { [weak self] _ in
                        MainActor.assumeIsolated { self?.refresh() }
                    })
                }
            }
            refresh()
        }
        func refresh() {
            guard let store else { dispose(); return }
            dismissedIDs.formIntersection(store.cameraChoices.map(\.id))
            let requests = visibleRequests
            guard let owner, owner.isVisible, !owner.isMiniaturized, !requests.isEmpty else { dispose(); return }
            let ids = requests.map(\.id)
            if panel == nil {
                let panel = NSPanel(contentRect: .init(x: 0, y: 0, width: 560, height: 560),
                    styleMask: [.titled, .closable, .resizable, .utilityWindow, .nonactivatingPanel], backing: .buffered, defer: false)
                panel.title = store.tr("Choose camera before transition")
                panel.isReleasedWhenClosed = false; panel.isFloatingPanel = true
                panel.hidesOnDeactivate = true; panel.collectionBehavior = [.fullScreenAuxiliary]
                panel.contentMinSize = .init(width: 440, height: 520); panel.contentMaxSize = .init(width: 760, height: 900)
                panel.delegate = self
                panel.contentView = NSHostingView(rootView: CameraChoicePromptView(excludedRequestIDs: dismissedIDs).environmentObject(store)
                    .preferredColorScheme(.dark).environment(\.locale, Locale(identifier: store.language)))
                let frame = owner.frame
                panel.setFrameOrigin(.init(x: frame.midX - 280, y: frame.midY - 280))
                owner.addChildWindow(panel, ordered: .above)
                self.panel = panel
            }
            displayedIDs = ids
            panel?.orderFront(nil)
        }
        func windowShouldClose(_ sender: NSWindow) -> Bool {
            // Closing means keeping the planned cameras, at their scheduled time.
            // Suppress these nonces now: logging may repaint before the queued
            // answers arrive, and must not reopen the window being closed.
            dismissedIDs.formUnion(displayedIDs)
            if let store {
                for request in store.cameraChoices where displayedIDs.contains(request.id) {
                    store.chooseCamera(request, sourceID: request.primarySourceID)
                }
            }
            return true
        }
        func windowWillClose(_ notification: Notification) {
            if let window = notification.object as? NSWindow { owner?.removeChildWindow(window) }
            panel?.delegate = nil; panel = nil
        }
        func dispose() {
            guard let panel else { return }
            panel.delegate = nil; owner?.removeChildWindow(panel); panel.close()
            self.panel = nil; displayedIDs = []
        }
    }
}

struct CameraChoicePromptView: View {
    @EnvironmentObject var store: AppStore
    var excludedRequestIDs: Set<UUID> = []
    private var requests: [CameraChoiceRequest] { store.cameraChoices.filter { !excludedRequestIDs.contains($0.id) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(store.tr("Choose camera before transition")).font(.system(size: 20, weight: .bold))
            ClockDisplay(playback: store.playback, fontSize: 26).frame(height: 36)
            Text(store.tr("No answer: the planned camera is used. The clock keeps running.")).font(.callout).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(requests) { request in card(request) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(minHeight: 0, maxHeight: .infinity)
            Button(store.tr("Keep all planned cameras")) {
                for request in requests { store.chooseCamera(request, sourceID: request.primarySourceID) }
            }
        }.padding(18).frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .background(Theme.background).buttonStyle(DockPanelActionStyle())
    }
    private func card(_ request: CameraChoiceRequest) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(request.route.label + " · " + request.transition.rawValue).font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.accent)
                Spacer(minLength: 0)
                Text(store.tc(request.startFrame)).font(.system(size: 12, design: .monospaced))
            }
            let title = store.scheduledShot(request.shotID, sceneID: request.sceneID)?.title ?? request.title
            if !title.isEmpty { Text(title).font(.headline).fixedSize(horizontal: false, vertical: true) }
            TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                let sample = store.playback.sample
                let frame = sample.displayFrame(at: ProcessInfo.processInfo.systemUptime)
                let adjusted = Timecode.advancing(frame, by: Int64(store.project.settings.offsetFrames), rate: sample.rate)
                let delta = max(0, request.startFrame - adjusted)
                let remaining = delta <= Int64((120 * sample.rate.actual).rounded(.up)) ? delta : 0
                let speed = TimelinePlaybackSpeed.validOrNormal(sample.playbackSpeed)
                Text(String(format: store.tr("Transition in %.1f s"), Double(remaining) / (sample.rate.actual * speed)))
                    .font(.system(size: 16, weight: .semibold, design: .monospaced))
            }
            VStack(spacing: 8) {
                choice(request, sourceID: request.primarySourceID, label: "Planned camera", color: Theme.green)
                choice(request, sourceID: request.alternativeSourceID, label: "Alternative camera", color: Theme.accent)
            }
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Theme.panel, in: RoundedRectangle(cornerRadius: 8))
    }
    private func choice(_ request: CameraChoiceRequest, sourceID: Int, label: String, color: Color) -> some View {
        Button { store.chooseCamera(request, sourceID: sourceID) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(store.tr(label)).font(.system(size: 10, weight: .semibold)).foregroundStyle(color)
                Text("CAM \(sourceID) · \(store.source(sourceID)?.name ?? store.tr("Unmapped"))").font(.system(size: 17, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.disabled(!store.isArmed || !available(request, sourceID: sourceID))
    }
    private func available(_ request: CameraChoiceRequest, sourceID: Int) -> Bool {
        guard let source = store.source(sourceID) else { return false }
        let inputs = store.snapshot?.availableInputIDs(for: request.route) ?? []
        return store.simulation || inputs.isEmpty || inputs.contains(source.inputID)
    }
}
