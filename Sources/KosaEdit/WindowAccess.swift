import SwiftUI
import AppKit

struct MainWindowAccess: NSViewRepresentable {
    let onResolve: (NSWindow) -> Void
    let onMiniaturized: () -> Void
    func makeNSView(context: Context) -> ResolverView { let view = ResolverView(); view.onResolve = onResolve; view.onMiniaturized = onMiniaturized; return view }
    func updateNSView(_ view: ResolverView, context: Context) { view.onResolve = onResolve; view.onMiniaturized = onMiniaturized; if let window = view.window { onResolve(window) } }
    final class ResolverView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        var onResolve: ((NSWindow) -> Void)?
        var onMiniaturized: (() -> Void)?
        private var miniaturizeObserver: NSObjectProtocol?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let miniaturizeObserver { NotificationCenter.default.removeObserver(miniaturizeObserver) }
            miniaturizeObserver = nil
            if let window {
                onResolve?(window)
                miniaturizeObserver = NotificationCenter.default.addObserver(forName: NSWindow.didMiniaturizeNotification, object: window, queue: .main) { [weak self] _ in self?.onMiniaturized?() }
            }
        }
        deinit { if let miniaturizeObserver { NotificationCenter.default.removeObserver(miniaturizeObserver) } }
    }
}
