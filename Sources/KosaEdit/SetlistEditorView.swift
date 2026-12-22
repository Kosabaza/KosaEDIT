import SwiftUI
import AppKit
import UniformTypeIdentifiers
import KosaCore

/// A custom data type prevents dragging a workspace panel or an external text
/// fragment into the setlist. Project identity is checked again after loading.
enum SetlistSongDrag {
    static let type = "app.kosaedit.setlist-song"
    struct Payload: Codable { let projectID: UUID; let sceneID: UUID; let documentSessionID: UUID? }
    static func provider(projectID: UUID, sceneID: UUID, documentSessionID: UUID? = nil) -> NSItemProvider {
        let provider = NSItemProvider()
        let data = try? JSONEncoder().encode(Payload(projectID: projectID, sceneID: sceneID, documentSessionID: documentSessionID))
        provider.registerDataRepresentation(forTypeIdentifier: type, visibility: .all) { completion in
            completion(data, nil); return nil
        }
        return provider
    }
}

/// Shared by compact and full setlists, including during internal playback.
struct SetlistSongNavigationGesture: ViewModifier {
    let store: AppStore
    let sceneID: UUID
    private let projectID: UUID
    private let documentSessionID: UUID
    @MainActor init(store: AppStore, sceneID: UUID) {
        self.store = store; self.sceneID = sceneID
        projectID = store.project.id; documentSessionID = store.documentSessionID
    }
    func body(content: Content) -> some View {
        content.simultaneousGesture(TapGesture(count: 2).onEnded { _ in
            guard store.project.id == projectID, store.documentSessionID == documentSessionID else { return }
            _ = store.navigateToSetlistSong(sceneID)
        })
            .help(store.tr("Double-click to go to song start"))
    }
}

struct SetlistSongDrop: DropDelegate {
    let store: AppStore
    let before: UUID?
    func validateDrop(info: DropInfo) -> Bool { store.canEdit && info.hasItemsConforming(to: [SetlistSongDrag.type]) }
    func dropUpdated(info: DropInfo) -> DropProposal? { .init(operation: store.canEdit ? .move : .forbidden) }
    func performDrop(info: DropInfo) -> Bool {
        guard store.canEdit, let provider = info.itemProviders(for: [SetlistSongDrag.type]).first else { return false }
        let expectedDocumentSessionID = store.documentSessionID
        let expectedProjectID = store.project.id
        provider.loadDataRepresentation(forTypeIdentifier: SetlistSongDrag.type) { data, _ in
            guard let data, data.count < 1024, let payload = try? JSONDecoder().decode(SetlistSongDrag.Payload.self, from: data) else { return }
            Task { @MainActor in
                guard store.canEdit, payload.projectID == store.project.id, store.project.id == expectedProjectID,
                      store.documentSessionID == expectedDocumentSessionID,
                      payload.documentSessionID.map({ $0 == expectedDocumentSessionID }) ?? true else { return }
                store.moveSetlistSong(payload.sceneID, before: before)
            }
        }
        return true
    }
}

struct SetlistEditorView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var selection: UUID?
    @State private var name = ""
    @State private var songDescription = ""
    @State private var colorLabel: SongColorLabel?
    @State private var startTC = ""
    @State private var durationTC = ""
    @State private var endTC = ""
    @State private var bpm = "120"
    @State private var timingMode = SetlistTimingMode.moveContents
    @State private var useEnd = false
    @State private var message = ""
    @State private var confirmDelete = false
    @State private var showArrange = false
    private var selected: ShowScene? { store.project.scenes.first { $0.id == selection } }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(store.tr("Setlist manager")).font(.title2.weight(.semibold))
                Spacer()
                Button(store.tr("Import songs from LTC WAV…")) { store.openWAVSongImport() }.disabled(!store.canEdit || store.recording)
                Button(store.tr("Arrange songs…")) { showArrange = true }.disabled(!store.canEdit || store.project.scenes.isEmpty)
                Button(store.tr("Done")) { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(18)
            Divider()
            HSplitView {
                songList.frame(minWidth: 230, idealWidth: 290)
                ScrollView { editor.padding(20).frame(maxWidth: .infinity, alignment: .leading) }.frame(minWidth: 420)
            }
        }.frame(minWidth: 780, idealWidth: 1000, minHeight: 520, idealHeight: 680)
            .background(Theme.background)
            .onAppear { selection = [store.setlistEditingSceneID, store.sceneID].compactMap { $0 }.first { id in store.project.scenes.contains { $0.id == id } } ?? store.project.scenes.first?.id; timingMode = store.preferences.configuration.shiftSongContents ? .moveContents : .boundariesOnly; refresh() }
            .onChange(of: selection) { _, _ in refresh() }
            .onChange(of: store.project.scenes.map(\.id)) { _, ids in
                if let selection, !ids.contains(selection) { self.selection = ids.first }
            }
            .onChange(of: store.project.frameRate) { _, _ in refresh() }
            .sheet(isPresented: $showArrange, onDismiss: { refresh() }) { SetlistArrangeView().environmentObject(store) }
            .alert(store.tr("Delete song?"), isPresented: $confirmDelete) {
                Button(store.tr("Cancel"), role: .cancel) {}
                Button(store.tr("Delete song"), role: .destructive) { if let selection { _ = store.removeSetlistSong(selection) } }
            } message: { Text(store.tr("The song and its shots, markers and media links will be removed. The original media files are kept. You can undo this edit.")) }
    }

    private var songList: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(store.project.scenes.enumerated()), id: \.element.id) { index, scene in
                        Button { selection = scene.id } label: {
                            HStack(alignment: .top, spacing: 9) {
                                Image(systemName: "line.3.horizontal").foregroundStyle(Theme.muted).padding(.top, 3)
                                Text(String(index + 1)).monospacedDigit().foregroundStyle(Theme.muted).frame(minWidth: 24, alignment: .trailing)
                                if let color = scene.colorLabel { Circle().fill(Color(hex: color.colorHex)).frame(width: 10, height: 10).padding(.top, 4).accessibilityLabel(store.tr(color.titleKey)) }
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(scene.name).font(.system(size: 13, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                                    Text(store.tc(scene.startFrame)).font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.muted)
                                    Text(String(format: store.tr("%d shots · %d markers"), scene.shots.count, scene.markers.count)).font(.system(size: 10)).foregroundStyle(Theme.muted)
                                }
                                Spacer(minLength: 0)
                            }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
                                .background(selection == scene.id ? Theme.accent.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 7))
                        }.buttonStyle(.plain)
                            .modifier(SetlistSongNavigationGesture(store: store, sceneID: scene.id))
                            .onDrag { SetlistSongDrag.provider(projectID: store.project.id, sceneID: scene.id, documentSessionID: store.documentSessionID) }
                            .onDrop(of: [SetlistSongDrag.type], delegate: SetlistSongDrop(store: store, before: scene.id))
                            .contextMenu {
                                Button(store.tr("Duplicate song")) { if let id = store.duplicateSetlistSong(scene.id) { selection = id } }.disabled(!store.canEdit)
                                Button(store.tr("Go to song")) { store.navigateToSetlistSong(scene.id) }.disabled(!store.canNavigateTimeline || store.recording)
                            }
                    }
                    Text(store.tr("Drop a song here to move it to the end"))
                        .font(.system(size: 11)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                        .padding(16).frame(maxWidth: .infinity).contentShape(Rectangle())
                        .onDrop(of: [SetlistSongDrag.type], delegate: SetlistSongDrop(store: store, before: nil))
                }.padding(8)
            }
            Divider()
            HStack {
                Button { if let id = store.addSetlistSong() { selection = id } } label: { Label(store.tr("Add song"), systemImage: "plus") }
                Spacer()
                Button { moveEarlier() } label: { Image(systemName: "arrow.up") }.help(store.tr("Move song earlier")).disabled(!canMoveEarlier)
                Button { moveLater() } label: { Image(systemName: "arrow.down") }.help(store.tr("Move song later")).disabled(!canMoveLater)
            }.padding(12).disabled(!store.canEdit)
            Text(store.tr("Dragging changes setlist order. Timecodes stay unchanged until you arrange songs."))
                .font(.system(size: 11)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true).padding([.horizontal, .bottom], 12)
        }.background(Theme.panel)
    }

    @ViewBuilder private var editor: some View {
        if let selected {
            VStack(alignment: .leading, spacing: 16) {
                Text(store.tr("Song settings")).font(.headline)
                labeled("Song name") { TextField(store.tr("Song name"), text: $name) }
                labeled("Song description") {
                    TextEditor(text: $songDescription).font(.system(size: 13)).frame(minHeight: 85, idealHeight: 100)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.border))
                    Text(store.tr("Show notes for this song in operator and director views. Visibility is configured in Monitor settings."))
                        .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                }
                labeled("Song color label") {
                    Picker(store.tr("Song color label"), selection: $colorLabel) {
                        Text(store.tr("No color label")).tag(nil as SongColorLabel?)
                        ForEach(SongColorLabel.allCases) { color in
                            HStack { Circle().fill(Color(hex: color.colorHex)).frame(width: 10, height: 10); Text(store.tr(color.titleKey)) }.tag(Optional(color))
                        }
                    }.labelsHidden()
                }
                SongAudioAttachmentView(sceneID: selected.id)
                if let reference = selected.ltcReference {
                    Text(store.tr("LTC source") + ": " + URL(fileURLWithPath: reference.path).lastPathComponent + " · " + Timecode.format(reference.detectedStartFrame, rate: reference.frameRate))
                        .font(.caption).foregroundStyle(Theme.muted).textSelection(.enabled).help(reference.path)
                }
                labeled("Start timecode") { TextField("HH:MM:SS:FF", text: $startTC).monospaced().onSubmit { reconcileLength() } }
                Picker(store.tr("Song length"), selection: $useEnd) {
                    Text(store.tr("Duration")).tag(false)
                    Text(store.tr("End timecode")).tag(true)
                }.pickerStyle(.segmented).onChange(of: useEnd) { oldValue, _ in reconcileLength(usingEnd: oldValue) }
                if useEnd { labeled("End timecode") { TextField("HH:MM:SS:FF", text: $endTC).monospaced().onSubmit { reconcileLength() } } }
                else { labeled("Duration") { TextField("HH:MM:SS:FF", text: $durationTC).monospaced().onSubmit { reconcileLength() } } }
                if let range = draftRange {
                    Text(store.tr(useEnd ? "Duration" : "End timecode") + ": " + SetlistEditing.boundaryTimecode(useEnd ? range.duration : range.start + range.duration, rate: store.project.frameRate))
                        .font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.muted)
                }
                labeled("Tempo · BPM") { TextField("120", text: $bpm) }
                Picker(store.tr("When changing start timecode"), selection: $timingMode) {
                    ForEach(SetlistTimingMode.allCases) { Text(store.tr($0.rawValue)).tag($0) }
                }.pickerStyle(.radioGroup)
                Text(store.tr(timingMode == .moveContents ? "Shots, markers and reference video move by the same number of frames. Media source in/out stays unchanged." : "Shots, markers and reference video keep their absolute timecodes. Content outside the new song must be corrected before saving or arming."))
                    .font(.system(size: 12)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                Button(store.tr("Use this timing behavior by default")) { store.preferences.update { $0.shiftSongContents = timingMode == .moveContents } }.font(.system(size: 11))
                HStack(spacing: 10) {
                    Button(store.tr("Save song")) { save() }.buttonStyle(.borderedProminent).disabled(!store.canEdit)
                    Button(store.tr("Revert fields")) { refresh() }
                    Button(store.tr("Go to song")) { store.navigateToSetlistSong(selected.id) }.disabled(!store.canNavigateTimeline || store.recording)
                }
                HStack(spacing: 10) {
                    Button(store.tr("Duplicate song")) { if let id = store.duplicateSetlistSong(selected.id) { selection = id } }.disabled(!store.canEdit)
                    Button(store.tr("Delete song"), role: .destructive) { confirmDelete = true }.disabled(!store.canEdit)
                }
                warnings(selected)
                if !message.isEmpty { Text(message).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
                if !store.canEdit { Text(store.tr("Editing is locked while automation is armed. Disarm or allow live editing in Settings.")).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            }.textFieldStyle(.roundedBorder)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Text(store.tr("Add a song to begin building your setlist.")).foregroundStyle(Theme.muted)
                Button(store.tr("Add song")) { if let id = store.addSetlistSong() { selection = id } }.disabled(!store.canEdit)
            }
        }
    }

    private func labeled<Content: View>(_ key: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) { Text(store.tr(key)).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.muted); content() }
    }
    @ViewBuilder private func warnings(_ scene: ShowScene) -> some View {
        if let warning = SetlistEditing.warnings(for: scene.id, in: store.project), !warning.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(store.tr("Song checks")).font(.headline)
                if warning.shotsOutsideSong > 0 { Text(String(format: store.tr("%d shots are outside the song. Correct them before saving or arming."), warning.shotsOutsideSong)).foregroundStyle(.orange) }
                if warning.markersOutsideSong > 0 { Text(String(format: store.tr("%d markers are outside the song. Correct them before saving or arming."), warning.markersOutsideSong)).foregroundStyle(.orange) }
                if warning.referenceVideoOutsideSong { Text(store.tr("The reference video segment does not intersect this song.")).foregroundStyle(.orange) }
                if warning.overlappingSongs > 0 { Text(String(format: store.tr("This song overlaps %d other songs in absolute timecode. Verify output cues or arrange the setlist."), warning.overlappingSongs)).foregroundStyle(.orange) }
            }.font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
        }
    }
    private var draftRange: (start: Int64, duration: Int64)? {
        parsedRange(usingEnd: useEnd)
    }
    private func parsedRange(usingEnd: Bool) -> (start: Int64, duration: Int64)? {
        guard let start = try? SetlistEditing.parseBoundaryTimecode(startTC, rate: store.project.frameRate),
              let value = try? SetlistEditing.parseBoundaryTimecode(usingEnd ? endTC : durationTC, rate: store.project.frameRate, allowDayEnd: true) else { return nil }
        let duration = usingEnd ? value - start : value
        guard duration > 0, duration <= store.project.frameRate.framesPerDay - start else { return nil }
        return (start, duration)
    }
    private func refresh() {
        name = selected?.name ?? ""; startTC = selected.map { store.tc($0.startFrame) } ?? ""
        songDescription = selected?.songDescription ?? ""; colorLabel = selected?.colorLabel
        durationTC = selected.map { SetlistEditing.boundaryTimecode($0.durationFrames, rate: store.project.frameRate) } ?? ""
        endTC = selected.flatMap { scene -> String? in
            guard scene.startFrame >= 0, scene.durationFrames > 0, scene.startFrame < store.project.frameRate.framesPerDay,
                  scene.durationFrames <= store.project.frameRate.framesPerDay - scene.startFrame else { return nil }
            return SetlistEditing.boundaryTimecode(scene.startFrame + scene.durationFrames, rate: store.project.frameRate)
        } ?? ""
        bpm = selected.map { String(format: "%g", $0.bpm) } ?? "120"; message = ""
    }
    private func reconcileLength(usingEnd: Bool? = nil) {
        guard let range = parsedRange(usingEnd: usingEnd ?? useEnd) else { return }
        durationTC = SetlistEditing.boundaryTimecode(range.duration, rate: store.project.frameRate)
        endTC = SetlistEditing.boundaryTimecode(range.start + range.duration, rate: store.project.frameRate)
    }
    private func save() {
        guard let selected, let range = draftRange, let tempo = Double(bpm.replacingOccurrences(of: ",", with: ".")) else { message = store.tr("Enter valid start and duration or end timecodes, and a positive tempo."); return }
        if store.updateSetlistSong(selected.id, edit: .init(name: name, startFrame: range.start, durationFrames: range.duration, bpm: tempo, timingMode: timingMode, songDescription: songDescription, colorLabel: colorLabel, updatesColorLabel: true)) {
            refresh(); message = store.tr("Song saved")
        } else { message = store.errorMessage ?? store.tr("The song could not be changed.") }
    }
    private var canMoveEarlier: Bool { selection.flatMap { id in store.project.scenes.firstIndex { $0.id == id } }.map { $0 > 0 } ?? false }
    private var canMoveLater: Bool { selection.flatMap { id in store.project.scenes.firstIndex { $0.id == id } }.map { $0 + 1 < store.project.scenes.count } ?? false }
    private func moveEarlier() {
        guard let selection, let index = store.project.scenes.firstIndex(where: { $0.id == selection }), index > 0 else { return }
        store.moveSetlistSong(selection, before: store.project.scenes[index - 1].id)
    }
    private func moveLater() {
        guard let selection, let index = store.project.scenes.firstIndex(where: { $0.id == selection }), index + 1 < store.project.scenes.count else { return }
        store.moveSetlistSong(selection, before: index + 2 < store.project.scenes.count ? store.project.scenes[index + 2].id : nil)
    }
}

private struct SetlistArrangeView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var startTC = ""
    @State private var gapTC = "00:00:00:00"
    @State private var message = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(store.tr("Arrange songs")).font(.title2)
            Text(store.tr("Place songs one after another in setlist order. All shots, markers and reference video placements move with their songs. This is one undoable edit."))
                .fixedSize(horizontal: false, vertical: true)
            Text(store.tr("First song start timecode")).foregroundStyle(Theme.muted)
            TextField("HH:MM:SS:FF", text: $startTC).monospaced()
            Text(store.tr("Gap between songs")).foregroundStyle(Theme.muted)
            TextField("HH:MM:SS:FF", text: $gapTC).monospaced()
            if !message.isEmpty { Text(message).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Button(store.tr("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(store.tr("Arrange songs")) { arrange() }.buttonStyle(.borderedProminent).disabled(!store.canEdit)
            }
        }.padding(24).frame(width: 540).background(Theme.background)
            .onAppear { startTC = store.project.scenes.first.map { store.tc($0.startFrame) } ?? store.tc(store.frame); gapTC = store.tc(0) }
    }
    private func arrange() {
        guard let start = try? Timecode.parse(startTC, rate: store.project.frameRate),
              let gap = try? Timecode.parse(gapTC, rate: store.project.frameRate) else { message = store.tr("Enter a valid project timecode."); return }
        if store.arrangeSetlistSongs(from: start, gapFrames: gap) { dismiss() }
        else { message = store.errorMessage ?? store.tr("The song could not be changed.") }
    }
}
