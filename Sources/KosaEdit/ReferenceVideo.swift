import SwiftUI
import AVFoundation
import KosaCore

/// One linked source segment per song. The project retains only the path and trim.
struct ReferenceVideoInspectorView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.openWindow) private var openWindow
    @State private var sourceIn = 0.0
    @State private var sourceOut = 0.0
    @State private var placement: Int64 = 0
    private var clip: ReferenceVideoClip? { store.scene?.effectiveVideoClip }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(store.tr("REFERENCE VIDEO")).font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.muted)
            if let clip {
                Text(URL(fileURLWithPath: clip.path).lastPathComponent).font(.system(size: 11, weight: .semibold)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled).help(clip.path)
                mediaDetails(clip)
                Button(store.tr("Open large video preview")) { openWindow(id: "reference-preview") }
                if let player = store.mediaPlayer {
                    PlayerView(player: player).aspectRatio(16 / 9, contentMode: .fit).frame(maxHeight: 220).overlay {
                        if !store.mediaInRange {
                            Text(store.tr("Outside video segment")).font(.system(size: 11)).padding(8).background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 5))
                        }
                    }
                    .onTapGesture(count: 2) { openWindow(id: "reference-preview") }
                }
                if store.mediaDuration > 0 { Text(String(format: "%.2f s", store.mediaDuration) + " · " + store.tr("source duration")).foregroundStyle(Theme.muted) }
                field("Source In · seconds") { TextField("0", value: $sourceIn, format: .number.precision(.fractionLength(3))) }
                field("Source Out · seconds") { TextField(store.tr("File end"), value: $sourceOut, format: .number.precision(.fractionLength(3))) }
                TimecodeField(label: "Place at timecode", frame: $placement, rate: store.project.frameRate)
                ViewThatFits(in: .horizontal) {
                    HStack { placeAtPlayheadButton; fileEndButton }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 6) { placeAtPlayheadButton; fileEndButton }
                }
                Button(store.tr("Apply video segment")) {
                    var changed = clip; changed.sourceInSeconds = sourceIn; changed.sourceOutSeconds = sourceOut > 0 ? sourceOut : nil; changed.timelineStartFrame = placement
                    store.updateReferenceVideo(changed)
                }.disabled(!store.canEdit)
                Text(store.tr("The source segment is clipped to the selected song. Playback follows the show timecode.")).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                Menu {
                    ForEach(store.project.scenes.filter { $0.id != store.sceneID }) { song in Button(song.name) { store.assignReferenceVideo(to: song.id) } }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 6) { Text(store.tr("Assign this file to song")); Image(systemName: "chevron.down").font(.system(size: 9)) }
                }.disabled(!store.canEdit || store.project.scenes.count < 2)
                ViewThatFits(in: .horizontal) {
                    HStack { relinkButton; removeButton }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 6) { relinkButton; removeButton }
                }.disabled(!store.canEdit)
            } else {
                Button(store.tr("Import video…")) { store.importMedia(video: true) }.disabled(!store.canEdit || store.scene == nil)
            }
            if !store.mediaMessage.isEmpty { Text(store.tr(store.mediaMessage)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            Text(store.tr("Media files are linked. Keep them available at their original location.")).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }.font(.system(size: 10))
            .onAppear { refreshFields() }
            .onChange(of: clip) { _, _ in refreshFields() }
            .onChange(of: store.sceneID) { _, _ in refreshFields() }
            .onChange(of: store.mediaDuration) { _, duration in if clip?.sourceOutSeconds == nil { sourceOut = duration } }
    }
    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(store.tr(label)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            content().frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private var placeAtPlayheadButton: some View { Button(store.tr("Place at playhead")) { placement = max(store.scene?.startFrame ?? 0, store.frame) } }
    private var fileEndButton: some View { Button(store.tr("File end")) { sourceOut = store.mediaDuration }.disabled(store.mediaDuration <= 0) }
    private var relinkButton: some View { Button(store.tr("Relink video…")) { store.importMedia(video: true) } }
    private var removeButton: some View { Button(store.tr("Remove video"), role: .destructive) { store.removeReferenceVideo() } }
    private var createProxyButton: some View {
        Button { store.createReferenceProxy() } label: { Text(store.tr(clip?.proxyPath == nil ? "Create playback proxy…" : "Recreate playback proxy…")).fixedSize(horizontal: false, vertical: true) }
            .disabled(!store.canEdit)
            .help(store.tr("A new proxy preserves the original audio tracks. The source and existing proxy are retained."))
    }
    private var chooseFFmpegButton: some View { Button(store.tr("Choose FFmpeg…")) { store.chooseFFmpeg() } }
    private func refreshFields() {
        sourceIn = clip?.sourceInSeconds ?? 0
        sourceOut = clip?.sourceOutSeconds ?? store.mediaDuration
        placement = clip?.timelineStartFrame ?? store.scene?.startFrame ?? 0
    }
    @ViewBuilder private func mediaDetails(_ clip: ReferenceVideoClip) -> some View {
        let metadata = store.mediaMetadata ?? clip.metadata
        if store.mediaInspecting { HStack { ProgressView().controlSize(.mini); Text(store.tr("Inspecting media…")) } }
        if let metadata {
            Text([metadata.container?.uppercased(), metadata.codec?.uppercased(), metadata.videoFrameRate.map { String(format: "%.3f fps", $0) }].compactMap { $0 }.joined(separator: " · "))
                .font(.system(size: 9)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            if let timecode = metadata.embeddedTimecode {
                field("File timecode") { Text(timecode.label).font(.system(size: 11, weight: .semibold, design: .monospaced)) }
                Text(store.tr(timecode.source)).font(.system(size: 9)).foregroundStyle(Theme.muted)
                Button(store.tr("Use file timecode")) { store.alignReferenceVideoToEmbeddedTimecode() }.disabled(!store.canEdit)
                if timecode.nominalFrameRate != store.project.frameRate.nominal {
                    Text(store.tr("File timecode frame fraction is converted to the nearest project frame.") + " \(timecode.nominalFrameRate) → \(store.project.frameRate.rawValue) fps").foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                }
            } else { Text(store.tr("Embedded timecode is unavailable.")).foregroundStyle(Theme.muted) }
        }
        if let proxy = clip.proxyPath {
            Text(store.tr("Playback proxy") + ": " + URL(fileURLWithPath: proxy).lastPathComponent).foregroundStyle(Theme.green).fixedSize(horizontal: false, vertical: true).help(proxy)
            Button(store.tr("Use original video")) { store.removeReferenceProxy() }.disabled(!store.canEdit || store.proxyCreating)
        } else if !store.mediaInspecting {
            Text(store.tr(store.mediaNativePlayable ? "Native playback available" : "Playback proxy may be required")).foregroundStyle(store.mediaNativePlayable ? Theme.green : .orange)
        }
        if store.proxyCreating {
            HStack { ProgressView().controlSize(.mini); Button(store.tr("Cancel proxy")) { store.cancelReferenceProxy() } }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack { createProxyButton; chooseFFmpegButton }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 6) { createProxyButton; chooseFFmpegButton }
            }
        }
        Button(store.tr("Link playback proxy…")) { store.linkReferenceProxy() }.disabled(!store.canEdit || store.proxyCreating)
        if MediaToolLocator.url("ffmpeg") == nil { Text(store.tr("Proxy conversion requires an external FFmpeg executable.")).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true) }
    }
}

/// Uses the same absolute frame origin as the camera lanes and all-song view.
struct VideoTimelineTrackView: View {
    @EnvironmentObject var store: AppStore
    let scene: ShowScene
    let timelineOrigin: Int64
    let pixelsPerSecond: Double
    let width: CGFloat
    private var clip: ReferenceVideoClip? { scene.effectiveVideoClip }
    private var range: Range<Int64>? {
        guard let clip else { return nil }
        let duration = store.scene?.effectiveVideoClip?.path == clip.path && store.mediaDuration > 0 ? store.mediaDuration : nil
        return clip.timelineRange(in: scene, rate: store.project.frameRate, assetDurationSeconds: duration)
    }
    var body: some View {
        ZStack(alignment: .leading) {
            Theme.panel.opacity(0.35)
            if let clip, let range {
                let clipWidth = Double(range.count) / store.project.frameRate.actual * pixelsPerSecond
                HStack(spacing: 6) {
                    Image(systemName: "film")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(URL(fileURLWithPath: clip.path).lastPathComponent).fontWeight(.semibold)
                        Text(String(format: "%.2f s → ", clip.sourceInSeconds) + (clip.sourceOutSeconds.map { String(format: "%.2f s", $0) } ?? store.tr("File end"))).foregroundStyle(Theme.muted)
                    }.lineLimit(1)
                    Spacer(minLength: 0)
                }.font(.system(size: 9)).padding(.horizontal, 8)
                    .frame(width: max(1, clipWidth), height: 36, alignment: .leading)
                    .background(Theme.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Theme.accent.opacity(0.5)))
                    .contentShape(Rectangle())
                    .gesture(SpatialTapGesture().onEnded { value in
                        if store.sceneID != scene.id { store.selectScene(scene.id) }
                        store.seek(range.lowerBound + Int64(value.location.x / pixelsPerSecond * store.project.frameRate.actual))
                    })
                    .contextMenu {
                        Button(store.tr("Edit video segment")) { store.selectScene(scene.id); store.selectedShotID = nil }
                        Button(store.tr("Go to video start")) { store.seek(range.lowerBound) }
                    }
                    .help(clip.path)
                    .offset(x: Double(range.lowerBound - timelineOrigin) / store.project.frameRate.actual * pixelsPerSecond)
            } else if clip != nil {
                Text(store.tr("Video segment is outside this song")).foregroundStyle(.orange).padding(.leading, 12).font(.system(size: 10))
            } else {
                Text(store.tr("Import reference video for this song")).foregroundStyle(Theme.muted).padding(.leading, 12).font(.system(size: 10))
            }
        }.frame(width: width, height: 44, alignment: .leading).clipped()
    }
}
