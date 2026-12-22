import SwiftUI
import AVKit
import AppKit

struct ReferencePreviewView: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject var preferences: UserPreferencesStore
    @State private var keyboardActive = false
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(store.scene?.name ?? store.tr("No scene")).font(.headline).lineLimit(1)
                Spacer()
                Button { store.openSettings(.audioMatch) } label: {
                    Label(store.tr("Match video by audio…"), systemImage: "waveform.path")
                }
                Toggle(store.tr("Fill"), isOn: Binding(get: { preferences.configuration.videoFill }, set: { value in preferences.update { $0.videoFill = value } })).toggleStyle(.button)
                Button { NSApplication.shared.keyWindow?.toggleFullScreen(nil) } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }.help(store.tr("Full screen video"))
            }.padding(12)
            ZStack(alignment: .topLeading) {
                Color.black
                if let player = store.mediaPlayer {
                    LargeReferencePlayer(player: player, fill: preferences.configuration.videoFill)
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "video.slash").font(.system(size: 48)).foregroundStyle(Theme.muted)
                        Text(store.tr(store.mediaMessage.isEmpty ? "Select a song with reference video or import a video file." : store.mediaMessage)).multilineTextAlignment(.center)
                        if store.scene?.effectiveVideoClip == nil { Button(store.tr("Import video…")) { store.importMedia(video: true) }.disabled(!store.canEdit || store.scene == nil) }
                    }.padding(30)
                }
                VStack(alignment: .leading, spacing: 8) {
                    if preferences.configuration.videoShowClock { ClockDisplay(playback: store.playback, fontSize: 42).frame(width: 320, height: 56) }
                    if preferences.configuration.videoShowShot {
                        Text(store.onAirSource.map { "PROGRAM · CAM \($0.id) · \($0.name)" } ?? "PROGRAM · —").font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.red)
                        CueSummaryView(state: store.cueSummary) { shot in
                            Text(shot.map { "NEXT · \(store.tc($0.startFrame)) · CAM \($0.sourceID)" } ?? store.tr("End of scene")).font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.green)
                        }
                    }
                }.padding(12).background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 8)).padding(16).allowsHitTesting(false)
                if store.mediaPlayer != nil && !store.mediaInRange {
                    VStack { Spacer(); HStack { Spacer(); Text(store.tr("Outside video segment")).padding(12).background(.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 8)); Spacer() }; Spacer() }
                }
            }.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                .background(TimelineKeyboardNavigation(store: store, wholeSetlist: false,
                    allowsArrows: false, acceptsVideoSurface: true, onFocusChange: { keyboardActive = $0 }))
                .overlay { Rectangle().strokeBorder(keyboardActive ? Theme.accent : .clear, lineWidth: 2).allowsHitTesting(false) }
            HStack {
                Text(store.scene?.effectiveVideoClip.map { URL(fileURLWithPath: $0.path).lastPathComponent } ?? "").lineLimit(1).foregroundStyle(Theme.muted)
                Spacer()
                Text(store.tr(keyboardActive ? "Video keyboard controls active" : "Click video to use shuttle shortcuts") + " · " +
                    [.reverse, .pause, .forward].map { preferences.configuration.timelineShortcut($0).display }.joined(separator: " "))
                    .foregroundStyle(keyboardActive ? Theme.accent : Theme.muted)
            }.font(.caption).padding(10)
            ReferenceAudioControls(compact: true).padding(.horizontal, 10).padding(.bottom, 10)
            EditorTransportView()
        }.background(Theme.background).buttonStyle(DockPanelActionStyle())
    }
}

/// The timeline owns transport. This view uses the same AVPlayer as the small
/// preview, so opening a second window does not decode the file twice.
struct LargeReferencePlayer: NSViewRepresentable {
    let player: AVPlayer
    let fill: Bool
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView(); view.controlsStyle = .none; view.player = player
        view.videoGravity = fill ? .resizeAspectFill : .resizeAspect
        return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
        let gravity: AVLayerVideoGravity = fill ? .resizeAspectFill : .resizeAspect
        if view.videoGravity != gravity { view.videoGravity = gravity }
    }
}
