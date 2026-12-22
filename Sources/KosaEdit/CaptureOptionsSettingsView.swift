import SwiftUI
import KosaCore

struct CaptureRecordingSettingsSection: View {
    @EnvironmentObject var store: AppStore
    private func binding<T>(_ key: WritableKeyPath<CaptureRecordingOptions, T>) -> Binding<T> {
        Binding(get: { store.captureRecordingOptions[keyPath: key] }, set: { value in
            var options = store.captureRecordingOptions; options[keyPath: key] = value
            store.setCaptureRecordingOptions(options)
        })
    }
    var body: some View {
        Section(store.tr("Capture recording options")) {
            Picker(store.tr("Camera / USB capture resolution"), selection: binding(\.captureResolution)) {
                ForEach(CaptureVideoResolution.allCases) { Text(store.tr($0.rawValue)).tag($0) }
            }
            Text(store.tr("Restart capture after changing resolution. This setting applies to cameras and USB devices exposed through AVFoundation; DeckLink records the detected SDI/HDMI format.")).font(.caption).foregroundStyle(Theme.muted)
            Picker(store.tr("Video codec"), selection: binding(\.videoCodec)) {
                ForEach(CaptureVideoCodec.allCases) { Text($0.rawValue).tag($0) }
            }
            Picker(store.tr("Video quality"), selection: binding(\.videoQuality)) {
                ForEach(CaptureVideoQuality.allCases) { Text(store.tr($0.rawValue)).tag($0) }
            }.disabled(store.captureRecordingOptions.videoCodec == .proRes422)
            Picker(store.tr("Recorded audio channels"), selection: binding(\.audioChannels)) {
                ForEach(CaptureAudioChannels.allCases) { Text(store.tr($0.rawValue)).tag($0) }
            }
            Text(store.tr("With no capture audio input, MOV recording contains video only. Selected or embedded audio remains required unless No audio · video only is selected.")).font(.caption).foregroundStyle(Theme.muted)
            Stepper("\(store.tr("Free disk safety limit · MB")): \(store.captureRecordingOptions.minimumFreeDiskMB)", value: binding(\.minimumFreeDiskMB), in: 0...102_400, step: 256)
            Stepper("\(store.tr("Signal timeout · seconds")): \(Int(store.captureRecordingOptions.signalTimeoutSeconds))", value: binding(\.signalTimeoutSeconds), in: 1...30, step: 1)
            LabeledContent(store.tr("Automatic stop · seconds")) {
                TextField(store.tr("0 = unlimited"), value: binding(\.maximumDurationSeconds), format: .number)
                    .labelsHidden().textFieldStyle(.roundedBorder).frame(width: 110)
            }
            Text(store.tr("MOV recording preserves capture timestamps with PCM audio. Codec availability depends on this Mac. The selected audio layout is converted from the capture source; stereo keeps mono sources mono. 0 disables automatic stop or the disk safety limit. Automatic stops save the accepted prefix and show the reason.")).font(.caption).foregroundStyle(Theme.muted)
            Text(store.tr("Stopping capture or losing the signal finalizes the healthy recorded prefix. Timestamp or format errors and encoder overload are reported explicitly. Finish recording before changing these options.")).font(.caption).foregroundStyle(Theme.muted)
        }.disabled(!store.canEdit || store.captureRecordingStatus.isActive || store.captureRecordingBusy)
    }
}
