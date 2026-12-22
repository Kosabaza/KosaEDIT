import SwiftUI
import AppKit
import AVFoundation
import QuartzCore

/// A reference-only player surface. AVKit's native controls synchronously walk
/// SwiftUI's focus graph when their player is detached during view destruction.
/// This surface has no key views or AVKit controls; dismantling only unbinds a layer.
struct AudioMatchPreviewView: View {
    let player: AVPlayer
    var translate: (String) -> String = { $0 }

    var body: some View {
        VStack(spacing: 7) {
            Surface(player: player)
                .aspectRatio(16 / 9, contentMode: .fit)
                .frame(minHeight: 140, maxHeight: 260)
                .background(.black)
                .accessibilityLabel(translate("Video preview"))
            Transport(player: player, translate: translate)
        }
    }

    struct Surface: NSViewRepresentable {
        let player: AVPlayer
        func makeNSView(context: Context) -> LayerView {
            let view = LayerView(); view.bind(player); return view
        }
        func updateNSView(_ view: LayerView, context: Context) { view.bind(player) }
        static func dismantleNSView(_ view: LayerView, coordinator: ()) { view.bind(nil) }
    }

    final class LayerView: NSView {
        let playerLayer = AVPlayerLayer()
        override var acceptsFirstResponder: Bool { false }
        override var canBecomeKeyView: Bool { false }
        override var isOpaque: Bool { true }
        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer = true; layer?.backgroundColor = NSColor.black.cgColor
            playerLayer.videoGravity = .resizeAspect
            layer?.addSublayer(playerLayer)
        }
        required init?(coder: NSCoder) { nil }
        func bind(_ player: AVPlayer?) {
            guard playerLayer.player !== player else { return }
            playerLayer.player = player
        }
        override func layout() {
            super.layout()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            playerLayer.frame = bounds
            CATransaction.commit()
        }
    }

    /// Only this small control bar refreshes. The video layer renders independently
    /// and no observers or deferred callbacks can outlive a dismissed preview.
    private struct Transport: View {
        let player: AVPlayer
        let translate: (String) -> String
        @State private var scrubbing = false
        @State private var scrubSeconds = 0.0
        private var duration: Double {
            let value = player.currentItem?.duration.seconds ?? 0
            return value.isFinite && value > 0 ? value : 0
        }
        private var position: Double {
            let value = player.currentTime().seconds
            return value.isFinite ? max(0, value) : 0
        }
        private func seek(_ value: Double) {
            guard duration > 0 else { return }
            player.seek(to: CMTime(seconds: min(duration, max(0, value)), preferredTimescale: 48_000),
                        toleranceBefore: .zero, toleranceAfter: .zero)
        }
        var body: some View {
            TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                VStack(spacing: 5) {
                    Slider(value: Binding(get: { scrubbing ? scrubSeconds : min(duration, position) },
                                          set: { scrubSeconds = $0 }), in: 0...max(0.001, duration),
                           onEditingChanged: { editing in
                               if editing { scrubSeconds = position; scrubbing = true }
                               else { seek(scrubSeconds); scrubbing = false }
                           })
                        .disabled(duration <= 0).accessibilityLabel(translate("Preview position"))
                    HStack(spacing: 8) {
                        Button { if player.rate == 0 { player.play() } else { player.pause() } } label: {
                            Label(translate(player.rate == 0 ? "Play" : "Pause"), systemImage: player.rate == 0 ? "play.fill" : "pause.fill")
                        }.disabled(player.currentItem?.status != .readyToPlay)
                        Button("−5 s") { seek(position - 5) }.disabled(duration <= 0)
                        Button("+5 s") { seek(position + 5) }.disabled(duration <= 0)
                        Spacer(minLength: 2)
                        Text(Self.time(scrubbing ? scrubSeconds : position)).monospacedDigit()
                        Button { player.isMuted.toggle() } label: {
                            Image(systemName: player.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        }.help(translate(player.isMuted ? "Unmute reference audio" : "Mute reference audio"))
                    }
                }.font(.caption)
            }
        }
        private static func time(_ value: Double) -> String {
            let seconds = value.isFinite ? max(0, value) : 0
            return String(format: "%02d:%02d:%06.3f", Int(seconds) / 3600, Int(seconds) / 60 % 60,
                          seconds.truncatingRemainder(dividingBy: 60))
        }
    }
}
