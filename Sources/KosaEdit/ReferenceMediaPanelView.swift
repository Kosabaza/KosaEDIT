import SwiftUI

/// Media settings have their own scroll range rather than sharing a small form.
struct ReferenceMediaPanelView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Menu {
                    Button(store.tr("Import audio…")) { store.importMedia(video: false) }
                    Button(store.tr("Import video…")) { store.importMedia(video: true) }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 6) { Text(store.tr("Reference media")); Image(systemName: "chevron.down").font(.system(size: 9)) }
                }.disabled(!store.canEdit || store.scene == nil)
                Button { store.openSettings(.audioMatch) } label: {
                    Label(store.tr("Match video by audio…"), systemImage: "waveform.path")
                }
                .help(store.tr("Find the song within a long concert video using its soundtrack."))
                if let sceneID = store.sceneID { SongAudioAttachmentView(sceneID: sceneID) }
                ReferenceAudioControls()
                Divider()
                ReferenceVideoInspectorView()
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
        }.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity).background(Theme.panel).buttonStyle(DockPanelActionStyle())
    }
}

/// Native macOS bordered buttons always draw one line, even when their SwiftUI
/// Text asks to wrap. Dock actions use this style so all words stay readable.
struct DockPanelActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.lineLimit(nil).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .foregroundStyle(enabled ? Color.primary : Theme.muted)
            .background(Theme.border.opacity(configuration.isPressed ? 0.85 : 0.6), in: RoundedRectangle(cornerRadius: 5))
            .opacity(enabled ? 1 : 0.55)
            .contentShape(RoundedRectangle(cornerRadius: 5))
    }
}
