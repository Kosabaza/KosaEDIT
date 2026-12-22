import SwiftUI
import CoreGraphics

@MainActor final class CapturePreviewState: ObservableObject { @Published var image: CGImage? }
@MainActor final class AudioLevelState: ObservableObject { @Published var level: Float = 0 }

struct CapturePreviewView: View {
    @ObservedObject var state: CapturePreviewState
    var maximumHeight: CGFloat = 145
    var body: some View {
        if let image = state.image {
            Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fit).frame(maxHeight: maximumHeight)
        }
    }
}

struct AudioLevelMeterView: View {
    @ObservedObject var state: AudioLevelState
    var body: some View { ProgressView(value: Double(state.level), total: 1).tint(Theme.green) }
}
