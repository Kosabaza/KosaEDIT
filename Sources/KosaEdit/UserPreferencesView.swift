import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct UserPreferencesView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            HStack { Text(store.tr("User preferences")).font(.title2.bold()); Spacer(); Button(store.tr("Done")) { dismiss() } }.padding(20)
            UserPreferencesForm(preferences: store.preferences)
        }.frame(minWidth: 620, idealWidth: 760, minHeight: 520, idealHeight: 700).background(Theme.background)
    }
}

struct UserPreferencesForm: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject var preferences: UserPreferencesStore
    @State private var fileError: String?
    private func binding<T>(_ path: WritableKeyPath<UserPreferences, T>) -> Binding<T> { Binding(get: { preferences.configuration[keyPath: path] }, set: { value in preferences.update { $0[keyPath: path] = value } }) }
    var body: some View {
        Form {
            Section(store.tr("Startup and projects")) {
                Toggle(store.tr("Reopen last project at startup"), isOn: binding(\.reopenLastProject))
                Toggle(store.tr("Restore song and playhead position"), isOn: binding(\.restorePlayhead)).disabled(!preferences.configuration.reopenLastProject)
                Text(store.tr("Projects reopen stopped and disarmed. Unsaved edits remain available through Recover last edit.")).font(.caption).foregroundStyle(Theme.muted)
                Picker(store.tr("language"), selection: Binding(get: { store.language }, set: { store.language = $0; store.loadTranslations() })) {
                    Text("English").tag("en"); Text("Polski").tag("pl")
                }
                Button(store.tr("Clear recent projects")) { preferences.clearRecentProjects() }
            }
            Section(store.tr("Editing defaults")) {
                Toggle(store.tr("Move shots, markers and video when changing song timecode"), isOn: binding(\.shiftSongContents))
                LabeledContent(store.tr("New shot duration · seconds")) { TextField("5", value: binding(\.newShotSeconds), format: .number).labelsHidden().frame(width: 100) }
                Text(store.tr("New shot duration can be set up to 24 hours. The shot editor keeps shots within the song."))
                    .font(.caption).foregroundStyle(Theme.muted)
                LabeledContent(store.tr("Temporary speed adjustment · percent")) { TextField("5", value: binding(\.speedNudgePercent), format: .number).labelsHidden().frame(width: 100) }
                Text(store.tr("Hold the slower or faster button to adjust the internal clock temporarily. Release restores the selected speed.")).font(.caption).foregroundStyle(Theme.muted)
            }
            Section(store.tr("Cue view options")) {
                Toggle(store.tr("Follow the active cue"), isOn: binding(\.cueFollowActive))
                Toggle(store.tr("Strong active row highlighting"), isOn: binding(\.cueStrongHighlight))
                LabeledContent(store.tr("Cue row height")) { Slider(value: binding(\.cueRowHeight), in: 24...80, step: 1); Text("\(Int(preferences.configuration.cueRowHeight))").monospacedDigit().frame(width: 30) }
                LabeledContent(store.tr("Cue text size")) { Slider(value: binding(\.cueFontSize), in: 10...24, step: 1); Text("\(Int(preferences.configuration.cueFontSize))").monospacedDigit().frame(width: 30) }
                ForEach([("song", "Song"), ("camera", "Camera"), ("title", "Title"), ("notes", "Notes"), ("route", "Route"), ("transition", "Transition"), ("duration", "Duration")], id: \.0) { key, title in
                    Toggle(store.tr(title), isOn: Binding(get: { preferences.configuration.cueVisibleColumns.contains(key) }, set: { enabled in preferences.update { p in p.cueVisibleColumns.removeAll { $0 == key }; if enabled { p.cueVisibleColumns.append(key) } } }))
                }
                Text(store.tr("Drag column headers to reorder them. Resize their edges; positions and widths are saved on this Mac.")).font(.caption).foregroundStyle(Theme.muted)
            }
            Section(store.tr("Video preview")) {
                Toggle(store.tr("Fill video preview window"), isOn: binding(\.videoFill))
                Toggle(store.tr("Show timecode over video"), isOn: binding(\.videoShowClock))
                Toggle(store.tr("Show current and next camera over video"), isOn: binding(\.videoShowShot))
            }
            Section(store.tr("Portable preferences")) {
                Button(store.tr("Import user preferences…")) { importPreferences() }
                Button(store.tr("Export user preferences…")) { exportPreferences() }
                Button(store.tr("Reset user preferences")) { preferences.reset(); store.language = preferences.configuration.language; store.loadTranslations() }
                Text(store.tr("Preferences do not contain projects, recent file paths, network tokens or mixer permissions. Workspace layouts are exported separately.")).font(.caption).foregroundStyle(Theme.muted)
            }
        }.formStyle(.grouped)
            .alert("KosaEdit", isPresented: Binding(get: { fileError != nil }, set: { if !$0 { fileError = nil } })) {
                Button(store.tr("OK")) { fileError = nil }
            } message: { Text(fileError ?? "") }
    }
    private func importPreferences() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.json]; panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try preferences.importConfiguration(from: url); store.language = preferences.configuration.language; store.loadTranslations() }
        catch { fileError = store.tr(error.localizedDescription) }
    }
    private func exportPreferences() {
        let panel = NSSavePanel(); panel.allowedContentTypes = [.json]; panel.nameFieldStringValue = "KosaEdit-user-preferences.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try preferences.export(to: url) } catch { fileError = error.localizedDescription }
    }
}

struct RecentProjectsMenu: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject var preferences: UserPreferencesStore
    var body: some View {
        Menu(store.tr("Open recent")) {
            if preferences.recentProjects.isEmpty { Text(store.tr("No recent projects")) }
            ForEach(preferences.recentProjects) { entry in
                Button(entry.name) { store.openRecentProject(entry) }.help(entry.path)
            }
            Divider(); Button(store.tr("Clear recent projects")) { preferences.clearRecentProjects() }
        }
    }
}
