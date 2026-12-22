import SwiftUI
import AppKit
import KosaCore

@main struct KosaEditApp: App {
    @Environment(\.openWindow) private var openWindow
    @AppStorage("workspace.timelineFocus") private var timelineFocus = false
    @AppStorage("timeline.wholeSetlist") private var wholeSetlist = false
    @StateObject private var store = AppStore()
    @NSApplicationDelegateAdaptor(KosaAppDelegate.self) private var delegate
    var body: some Scene {
        WindowGroup("KosaEdit") {
            MainView(workspace: store.workspace).environmentObject(store).preferredColorScheme(.dark).environment(\.locale, Locale(identifier: store.language))
                .frame(minWidth: 1000, minHeight: 680)
                .onAppear { delegate.store = store; NSApplication.shared.setActivationPolicy(.regular); NSApplication.shared.activate(ignoringOtherApps: true); store.restoreLastSessionIfNeeded() }
                .onOpenURL { if store.confirmReplacement() { store.openProjectFile($0) } }
        }
        .defaultSize(width: 1500, height: 920)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button(store.tr("Preferences…")) { store.openSettings(.user) }.keyboardShortcut(",")
            }
            CommandGroup(replacing: .newItem) {
                Button(store.tr("New show")) { store.newProject() }.keyboardShortcut("n", modifiers: [.command, .shift])
                Button(store.tr("open")) { store.open() }.keyboardShortcut("o")
                RecentProjectsMenu(preferences: store.preferences).environmentObject(store)
                Button(store.tr("save")) { store.save() }.keyboardShortcut("s")
                Button(store.tr("Save As…")) { store.save(as: true) }.keyboardShortcut("s", modifiers: [.command, .shift])
                Divider()
                Button(store.tr("Project media manager")) { store.openSettings(.mediaLibrary) }
                Button(store.tr("Recovery and version history")) { store.openSettings(.project) }
                Button(store.tr("Import CSV…")) { store.importTimeline(edl: false) }
                Button(store.tr("Import EDL…")) { store.importTimeline(edl: true) }
                Button(store.tr("Import songs from LTC WAV…")) { store.openWAVSongImport() }.disabled(!store.canEdit || store.recording)
                Button(store.tr("Export CSV…")) { store.exportTimeline(edl: false) }
                Button(store.tr("Export EDL…")) { store.exportTimeline(edl: true) }
            }
            CommandGroup(replacing: .undoRedo) {
                Button(store.tr("Undo")) { store.undo() }.keyboardShortcut("z")
                Button(store.tr("Redo")) { store.redo() }.keyboardShortcut("z", modifiers: [.command, .shift])
            }
            CommandGroup(replacing: .pasteboard) {
                Button(store.tr("Cut")) { NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: nil) }.keyboardShortcut("x")
                Button(store.tr("Copy")) { NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil) }.keyboardShortcut("c")
                Button(store.tr("Paste")) { NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil) }.keyboardShortcut("v")
            }
            CommandMenu(store.tr("Show control")) {
                Button(store.tr("Arm / disarm")) { store.toggleArm() }.keyboardShortcut(.space, modifiers: [.command, .shift])
                Button(store.tr("Disarm")) { store.disarm() }.keyboardShortcut(".")
                Button(store.tr("Play / stop internal clock")) { store.togglePlay() }.keyboardShortcut(.space, modifiers: [])
                Button(store.tr("Resume automation")) { store.resume() }.keyboardShortcut("r", modifiers: [.command, .shift])
                Button(store.tr("Record rehearsal")) { store.toggleRecording() }.keyboardShortcut("r")
                Button(store.tr(store.captureRecordingIncludesAudio ? "Record video + audio…" : "Record video…")) { store.toggleCaptureRecording() }.keyboardShortcut("r", modifiers: [.command, .option])
                Button(store.tr("Output control")) { store.showSwitcherControl = true }
                Divider()
                Button(store.tr("Play reverse · J")) { store.shuttleTimeline(.reverse) }.disabled(!store.canAdjustPlaybackSpeed)
                Button(store.tr("Pause playback · K")) { store.shuttleTimeline(.pause) }.disabled(!store.canAdjustPlaybackSpeed)
                Button(store.tr("Play forward · L")) { store.shuttleTimeline(.forward) }.disabled(!store.canAdjustPlaybackSpeed)
                Menu(store.tr("Playback speed")) {
                    ForEach(TimelinePlaybackSpeed.presets, id: \.self) { value in Button(String(format: "%.3g×", value)) { store.setPlaybackSpeed(value) } }
                }.disabled(!store.canAdjustPlaybackSpeed)
                Divider()
                ForEach(1...9, id: \.self) { id in Button("Camera \(id)") { if let source = store.source(id) { store.manualCamera(source) } }.keyboardShortcut(KeyEquivalent(Character(String(id))), modifiers: .command) }
            }
            CommandMenu(store.tr("Timeline")) {
                Button(store.tr("Previous frame") + " ←") { store.navigateTimeline(.previousFrame, wholeSetlist: wholeSetlist) }.disabled(!store.canNavigateTimeline)
                Button(store.tr("Next frame") + " →") { store.navigateTimeline(.nextFrame, wholeSetlist: wholeSetlist) }.disabled(!store.canNavigateTimeline)
                Button(store.tr("Previous cut") + " ↑") { store.navigateTimeline(.previousCut, wholeSetlist: wholeSetlist) }.disabled(!store.canNavigateTimeline)
                Button(store.tr("Next cut") + " ↓") { store.navigateTimeline(.nextCut, wholeSetlist: wholeSetlist) }.disabled(!store.canNavigateTimeline)
                Divider()
                Button(shortcutTitle("newShot", .newShot)) { store.newShotEditor(route: store.selectedShot?.route ?? .init()) }
                    .keyboardShortcut(defaultMenuShortcut(.newShot, "n"))
                Button(shortcutTitle("Quick add at playhead", .quickAdd)) { store.addShot() }
                    .keyboardShortcut(defaultMenuShortcut(.quickAdd, "n", modifiers: [.command, .option]))
                Button(shortcutTitle("Split selected shot at playhead", .split)) { _ = store.splitTimelineShotAtPlayhead() }
                    .disabled(!store.canEdit || !store.canNavigateTimeline || store.selectedShot == nil)
                Menu(store.tr("Move shared cut")) {
                    ForEach([-5, -1, 1, 5], id: \.self) { amount in
                        Button("\(amount > 0 ? "+" : "")\(amount) " + store.tr("frames")) { _ = store.nudgeTimelineBoundary(Int64(amount)) }
                    }
                }.disabled(!store.canEdit || store.selectedShot == nil)
                Button(store.tr("Timeline lanes")) { store.openSettings(.timeline) }
                Button(shortcutTitle("Duplicate shot", .duplicate)) { store.duplicateShot() }
                    .keyboardShortcut(defaultMenuShortcut(.duplicate, "d"))
                Button(store.selectedShotIDs.count > 1 ? String(format: store.tr("Delete %d selected shots"), store.selectedShotIDs.count) : store.tr("Delete shot")) {
                    store.deleteTimelineSelection()
                }.keyboardShortcut(defaultMenuShortcut(.deleteSelection, .delete)).disabled(!store.canEdit || store.selectedShotIDs.isEmpty)
                Button(store.tr("Add marker")) { store.addMarker() }.keyboardShortcut("m", modifiers: [.command, .shift])
                Button(store.tr("Marker editor…")) { store.editMarker() }
                Button(store.tr("Import reference audio…")) { store.importMedia(video: false) }
                Button(store.tr("Import rehearsal video…")) { store.importMedia(video: true) }
                Button(store.tr("Match video by audio…")) { store.openSettings(.audioMatch) }
                Button(store.tr("Setlist manager…")) { store.showSetlistEditor = true }.keyboardShortcut("l", modifiers: [.command, .shift])
                Button(store.tr("Manage shot name lists…")) { store.openShotNameLists() }
                Button(store.tr("Manage shot description lists…")) { store.openShotDescriptionLists() }
                Divider()
                Button(store.tr("Quick shot description…")) { ShotDescriptionUIActions.quickDescription(store: store) }
                    .disabled(!store.canEdit || store.selectedShotID == nil)
                Button(store.tr("Shot description workspace…")) { store.openDescriptionWorkspace() }
                Button(store.tr("Describe consecutive shots…")) { store.openDescriptionWorkspace(.sequential) }
                Button(store.tr("Edit selected shot texts…")) { store.openDescriptionWorkspace(.batch) }
                    .disabled(!store.canEdit || store.selectedShotIDs.isEmpty)
                Button(store.tr("Copy previous camera description")) { store.copyPreviousCameraDescription() }
                    .disabled(!store.canEdit || store.selectedShotID == nil)
                Button(store.tr("Select this camera's shots in song")) { store.selectShotsForCamera(store.selectedShot?.sourceID ?? store.selectedSourceID) }
                Menu(store.tr("Favorite descriptions")) {
                    ForEach(1...9, id: \.self) { slot in
                        Button(String(format: store.tr("Apply favorite slot %d"), slot)) { store.applyDescriptionFavoriteSlot(slot) }
                    }
                    Divider()
                    Button(store.tr("Manage favorite descriptions…")) { store.openDescriptionWorkspace(.favorites) }
                }.disabled(!store.canEdit)
            }
            CommandMenu(store.tr("Workspace")) {
                Toggle(store.tr("Focus timeline"), isOn: $timelineFocus).keyboardShortcut("f", modifiers: [.command, .shift])
                Button(store.tr("Director view")) { openWindow(id: "director") }
                Button(store.tr("Operator view")) { openWindow(id: "operator") }
                Button(store.tr("Open large video preview")) { openWindow(id: "reference-preview") }
                Button(store.tr("User preferences…")) { store.openSettings(.user) }
                WorkspaceMenuItems(workspace: store.workspace, store: store)
                Button(store.tr("Minimize")) { store.minimizeWindow() }.keyboardShortcut("m")
                Button(store.tr("Maximize / restore window")) { store.maximizeWindow() }.keyboardShortcut(.return, modifiers: [.command, .option])
                Divider()
                Button(store.tr(store.isProjectLocked ? "Unlock project" : "Lock project")) {
                    if store.isProjectLocked { store.requestProjectUnlock() } else { store.lockProject() }
                }.keyboardShortcut("l", modifiers: [.command, .option])
            }
            CommandMenu(store.tr("Documentation")) {
                Button("Podręcznik PL · PDF") { store.openManual("PL") }
                Button("User manual EN · PDF") { store.openManual("EN") }
                Divider()
                Button("Dziennik zmian · PL · PDF") { store.openChangelog("PL") }
                Button("Changelog · EN · PDF") { store.openChangelog("EN") }
                Divider()
                Button("Companion · PL · PDF") { store.openCompanionGuide("PL") }
                Button("Companion · EN · PDF") { store.openCompanionGuide("EN") }
            }
        }
        Window("KosaEdit · Operator", id: "operator") { OperatorView().environmentObject(store).preferredColorScheme(.dark).environment(\.locale, Locale(identifier: store.language)).frame(minWidth: 600, minHeight: 400) }.defaultSize(width: 1000, height: 700)
        Window("KosaEdit · Director", id: "director") { DirectorView().environmentObject(store).preferredColorScheme(.dark).environment(\.locale, Locale(identifier: store.language)).frame(minWidth: 850, minHeight: 500) }.defaultSize(width: 1200, height: 800)
        Window("KosaEdit · Video preview", id: "reference-preview") { ReferencePreviewView(preferences: store.preferences).environmentObject(store).preferredColorScheme(.dark).environment(\.locale, Locale(identifier: store.language)).frame(minWidth: 680, minHeight: 420) }.defaultSize(width: 1280, height: 800)
    }
    private func shortcutTitle(_ title: String, _ action: TimelineShortcutAction) -> String {
        let preferences = store.preferences.configuration
        return store.tr(title) + (action == .split || preferences.timelineShortcuts[action.rawValue] != nil ? " · " + preferences.timelineShortcut(action).display : "")
    }
    private func defaultMenuShortcut(_ action: TimelineShortcutAction, _ key: KeyEquivalent, modifiers: EventModifiers = .command) -> KeyboardShortcut? {
        // Custom combinations are handled by the focused timeline responder.
        // Removing the old global equivalent also protects native text input.
        store.preferences.configuration.timelineShortcuts[action.rawValue] == nil ? KeyboardShortcut(key, modifiers: modifiers) : nil
    }
}

@MainActor final class KosaAppDelegate: NSObject, NSApplicationDelegate {
    weak var store: AppStore?
    private var audioQuitPreparationInFlight = false
    private var audioQuitPrepared = false
    func applicationDidFinishLaunching(_ notification: Notification) {
        let iconURL = Bundle.main.url(forResource: "KosaEditIcon", withExtension: "icns")
            ?? AppResources.url("KosaEditIcon", extension: "icns")
        if let iconURL, let icon = NSImage(contentsOf: iconURL) {
            NSApplication.shared.applicationIconImage = icon
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if audioQuitPreparationInFlight { return .terminateLater }
        if store?.projectDocumentActivity == .opening { store?.cancelProjectOpening() }
        if store?.projectDocumentActivity == .saving {
            Task { @MainActor [weak self] in
                while self?.store?.projectDocumentActivity == .saving { try? await Task.sleep(nanoseconds: 50_000_000) }
                guard let self else { sender.reply(toApplicationShouldTerminate: false); return }
                let decision = self.applicationShouldTerminate(sender)
                if decision != .terminateLater { sender.reply(toApplicationShouldTerminate: decision == .terminateNow) }
            }
            return .terminateLater
        }
        if let store, store.recording {
            _ = store.confirmReplacement(); audioQuitPrepared = false
            return .terminateCancel
        }
        if let store, !audioQuitPrepared,
           store.hasActiveAudioFileRecording || store.audioRecording.placementBusy || store.audioRecording.pendingPlacement != nil {
            // Finalize and place audio before the save prompt, otherwise a new
            // clip could arrive after the project's final save snapshot.
            audioQuitPreparationInFlight = true
            store.disarm(); store.stop()
            store.finishAudioFileRecordingsAndPlacement { [weak self] in
                guard let self else { sender.reply(toApplicationShouldTerminate: false); return }
                self.audioQuitPreparationInFlight = false; self.audioQuitPrepared = true
                let decision = self.applicationShouldTerminate(sender)
                if decision != .terminateLater {
                    if decision == .terminateCancel { self.audioQuitPrepared = false }
                    sender.reply(toApplicationShouldTerminate: decision == .terminateNow)
                }
            }
            return .terminateLater
        }
        guard store?.confirmReplacement(allowUnplacedRecordedAudio: audioQuitPrepared) != false else { audioQuitPrepared = false; return .terminateCancel }
        if let store, store.captureRecordingNeedsFinish {
            store.finishCaptureBeforeQuit { saved in sender.reply(toApplicationShouldTerminate: saved) }
            return .terminateLater
        }
        store?.shutdown()
        return .terminateNow
    }
}
