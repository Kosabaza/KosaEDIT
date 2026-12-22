import SwiftUI

struct WindowChromeActionsView: View {
    @EnvironmentObject private var store: AppStore
    var body: some View {
        HStack(spacing: 5) {
            action("minus", label: "Minimize", identifier: "window-minimize", perform: store.minimizeWindow)
            action(store.mainWindowMaximized ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                   label: "Maximize / restore window", identifier: "window-maximize", perform: store.maximizeWindow)
        }
    }
    private func action(_ icon: String, label: String, identifier: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                .frame(width: 38, height: 32).contentShape(Rectangle())
                .background(Theme.inset, in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.border))
        }.buttonStyle(.plain).help(store.tr(label)).accessibilityLabel(store.tr(label)).accessibilityIdentifier(identifier)
    }
}
