import SwiftUI
import KosaCore

struct TimelinePreferencesView: View {
    @EnvironmentObject private var store: AppStore
    @AppStorage("timeline.wholeSetlist") private var wholeSetlist = false
    @AppStorage("timeline.follow") private var follow = true
    @AppStorage("timeline.magnet") private var magnet = true
    @AppStorage("timeline.playheadSnap") private var playheadSnap = true
    @AppStorage("timeline.beatGrid") private var beatGrid = false
    @AppStorage("timeline.beatSnap") private var beatSnap = false
    @AppStorage("timeline.rowHeight") private var rowHeight = 62.0
    @AppStorage("workspace.timelineFocus") private var timelineFocus = false
    var body: some View {
        Form {
            Section(store.tr("Timeline display")) {
                Picker(store.tr("Timeline layout"), selection: $store.layout) {
                    ForEach(TimelineLayout.allCases) { Text(store.tr($0.rawValue)).tag($0) }
                }
                Toggle(store.tr("Whole setlist"), isOn: $wholeSetlist)
                Toggle(store.tr("Follow playhead"), isOn: $follow)
                Toggle(store.tr("Focus timeline"), isOn: $timelineFocus)
                LabeledContent(store.tr("Track height")) {
                    Slider(value: $rowHeight, in: 36...120, step: 1)
                    Text("\(Int(rowHeight.isFinite ? min(120, max(36, rowHeight)) : 62))").monospacedDigit().frame(width: 36)
                }
                LabeledContent(store.tr("Timeline zoom")) {
                    Slider(value: Binding(get: { log(TimelineZoom.clamped(store.zoom)) },
                        set: { store.zoom = TimelineZoom.clamped(exp($0)) }), in: log(TimelineZoom.minimum)...log(TimelineZoom.maximum))
                    Text(String(format: "%.1f", store.zoom)).monospacedDigit().frame(width: 60)
                }
                Text(store.tr("These controls use the same settings as the timeline toolbar and are saved with the project."))
                    .font(.caption).foregroundStyle(Theme.muted)
            }
            Section(store.tr("Timeline editing")) {
                Toggle(store.tr("Magnetic snapping to neighbouring shots"), isOn: $magnet)
                Toggle(store.tr("Snap to playhead"), isOn: $playheadSnap)
                Toggle(store.tr("Beat grid"), isOn: $beatGrid)
                Toggle(store.tr("Snap to beat"), isOn: $beatSnap)
                Picker(store.tr("Ripple scope"), selection: Binding(get: { store.timelineRippleScope }, set: { store.timelineRippleScope = $0 })) {
                    ForEach(TimelineRippleScope.allCases, id: \.self) { Text(store.tr($0.rawValue)).tag($0) }
                }
                Toggle(store.tr("Auto scene"), isOn: Binding(get: { store.project.settings.autoScene }, set: { value in store.mutate { $0.settings.autoScene = value } }))
                    .disabled(!store.canEdit)
                Button(store.tr("Editing defaults")) { store.settingsSection = .user }
            }
            Section(store.tr("Fast shot descriptions")) {
                Button(store.tr("Shots to describe")) { store.showSettings = false; store.openDescriptionWorkspace(.queue) }
                Button(store.tr("Describe consecutive shots")) { store.showSettings = false; store.openDescriptionWorkspace(.sequential) }
                Button(store.tr("Favorites and phrase banks…")) { store.showSettings = false; store.openDescriptionWorkspace(.favorites) }
                Text(store.tr("Search camera lists, reuse favorites, describe consecutive shots or apply a description to the whole selection with one Undo."))
                    .font(.caption).foregroundStyle(Theme.muted)
            }
            Section(store.tr("Timeline lane visibility and editing locks")) {
                TimelineLaneSettingsView()
            }
            Section(store.tr("Manual playback")) {
                Picker(store.tr("Playback speed"), selection: Binding(get: { abs(store.basePlaybackSpeed) }, set: { store.setPlaybackSpeed($0) })) {
                    ForEach([0.25, 0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4, 6, 8], id: \.self) { Text(String(format: "%.2g×", $0)).tag($0) }
                }.disabled(!store.canAdjustPlaybackSpeed)
                Text(store.tr("LTC follow and switcher REC keep realtime speed. J/K/L and temporary speed correction use the internal clock."))
                    .font(.caption).foregroundStyle(Theme.muted)
            }
        }.formStyle(.grouped)
    }
}

struct KeyboardPreferencesView: View {
    @EnvironmentObject private var store: AppStore
    private let shortcuts: [(String, String)] = [
        ("Preferences…", "⌘ ,"), ("New project", "⌘ ⇧ N"), ("Save project", "⌘ S"),
        ("Add marker", "⌘ ⇧ M"),
        ("Roll a shared cut with the mouse", "⌥ + drag edge"),
        ("Arm / disarm", "⌘ ⇧ Space"), ("Disarm", "⌘ ."), ("Record rehearsal", "⌘ R"),
        ("Record video + audio…", "⌘ ⌥ R"), ("Focus timeline", "⌘ ⇧ F"), ("Minimize", "⌘ M")
    ]
    var body: some View {
        Form {
            TimelineShortcutPreferences(preferences: store.preferences, translate: store.tr)
            Section(store.tr("Keyboard shortcuts")) {
                ForEach(shortcuts, id: \.0) { title, keys in
                    LabeledContent(store.tr(title)) { Text(keys).font(.system(.body, design: .monospaced)).textSelection(.enabled) }
                }
                Text(store.tr("Click the timeline before editing with J/K/L, arrows, Q/W or copy/paste. Text fields keep normal typing. Opposite J/L slows one step before reversing. Double-click a shot for quick editing and the alternative camera."))
                    .font(.caption).foregroundStyle(Theme.muted)
            }
            DescriptionKeyboardPreferences(preferences: store.preferences, translate: store.tr)
        }.formStyle(.grouped)
    }
}

private struct TimelineShortcutPreferences: View {
    @ObservedObject var preferences: UserPreferencesStore
    let translate: (String) -> String
    @State private var editing: TimelineShortcutAction?
    var body: some View {
        Section(translate("Custom timeline shortcuts")) {
            ForEach(TimelineShortcutAction.allCases) { action in
                LabeledContent(translate(action.title) + (action.favoriteSlot.map { " \($0)" } ?? "")) {
                    Button(preferences.configuration.timelineShortcut(action).display) { editing = action }
                        .font(.system(.body, design: .monospaced))
                        .accessibilityIdentifier("timeline-shortcut-" + action.rawValue)
                }
            }
            Button(translate("Reset timeline shortcuts")) { preferences.resetTimelineShortcuts() }
            Text(translate("Timeline shortcuts are saved in user preferences and included in preferences export and project configuration. Custom keys work when the timeline has focus; text fields retain native typing and shortcuts."))
                .font(.caption).foregroundStyle(Theme.muted)
        }.sheet(item: $editing) { action in
            TimelineShortcutEditor(preferences: preferences, action: action,
                initial: preferences.configuration.timelineShortcut(action), translate: translate)
        }
    }
}

private struct TimelineShortcutEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var preferences: UserPreferencesStore
    let action: TimelineShortcutAction
    let translate: (String) -> String
    @State private var binding: TimelineShortcutBinding
    init(preferences: UserPreferencesStore, action: TimelineShortcutAction, initial: TimelineShortcutBinding, translate: @escaping (String) -> String) {
        self.preferences = preferences; self.action = action; self.translate = translate
        _binding = State(initialValue: initial)
    }
    private func modifier(_ flag: Int) -> Binding<Bool> {
        Binding(get: { binding.modifiers & flag != 0 }, set: { enabled in
            if enabled { binding.modifiers |= flag } else { binding.modifiers &= ~flag }
        })
    }
    private var error: String? {
        switch preferences.configuration.validateTimelineShortcut(binding, for: action) {
        case .none: return nil
        case .invalidKey: return translate("Choose a supported key.")
        case .reserved: return translate("This shortcut is reserved by macOS or an application command. Choose another combination.")
        case .conflict(let other): return String(format: translate("This shortcut is already used by %@."), translate(other.title) + (other.favoriteSlot.map { " \($0)" } ?? ""))
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(translate(action.title) + (action.favoriteSlot.map { " \($0)" } ?? "")).font(.headline)
            Picker(translate("Key"), selection: $binding.keyCode) {
                ForEach(TimelineShortcutBinding.keys, id: \.code) { key in Text(translate(key.label)).tag(key.code) }
            }.accessibilityIdentifier("timeline-shortcut-key")
            HStack {
                Toggle("⌃", isOn: modifier(TimelineShortcutBinding.control))
                Toggle("⌥", isOn: modifier(TimelineShortcutBinding.option))
                Toggle("⇧", isOn: modifier(TimelineShortcutBinding.shift))
                Toggle("⌘", isOn: modifier(TimelineShortcutBinding.command))
            }.toggleStyle(.checkbox)
            Text(binding.display).font(.system(.title2, design: .monospaced))
            if let error { Text(error).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("timeline-shortcut-error") }
            HStack {
                Button(translate("Default")) { binding = action.defaultBinding(preferences.configuration) }.accessibilityIdentifier("timeline-shortcut-default")
                Spacer()
                Button(translate("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(translate("Save")) {
                    if preferences.setTimelineShortcut(binding, for: action) == nil { dismiss() }
                }.keyboardShortcut(.defaultAction).disabled(error != nil).accessibilityIdentifier("timeline-shortcut-save")
            }
        }.padding(20).frame(width: 440)
    }
}

private struct DescriptionKeyboardPreferences: View {
    @ObservedObject var preferences: UserPreferencesStore
    let translate: (String) -> String
    private func binding<T>(_ path: WritableKeyPath<UserPreferences, T>) -> Binding<T> {
        Binding(get: { preferences.configuration[keyPath: path] }, set: { value in preferences.update { $0[keyPath: path] = value } })
    }
    var body: some View {
        Section(translate("Fast shot description shortcuts")) {
            Toggle(translate("Enable description shortcuts"), isOn: binding(\.descriptionShortcutsEnabled))
            LabeledContent(translate("Quick description"), value: preferences.configuration.timelineShortcut(.descriptionPalette).display)
            LabeledContent(translate("Shot description workspace"), value: preferences.configuration.timelineShortcut(.descriptionWorkspace).display)
            LabeledContent(translate("Copy previous camera description"), value: preferences.configuration.timelineShortcut(.previousCameraDescription).display)
            Text(translate("Description shortcuts work when the timeline owns keyboard focus. Text fields keep normal typing. Favorite slots and camera assignments are saved with each project."))
                .font(.caption).foregroundStyle(Theme.muted)
        }
    }
}
