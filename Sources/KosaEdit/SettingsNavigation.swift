import SwiftUI

/// Transient UI navigation; switching a tab does not alter project configuration.
enum SettingsSection: String, CaseIterable, Hashable {
    case project, switcher, ltc, policies, network, capture, referenceMedia, cameras, monitors, security, inspector, eventLog, user
    case timeline, workspace, shortcuts, hyperDeck, audioMatch, mediaLibrary

    var titleKey: String { switch self {
    case .project: return "Project"
    case .switcher: return "connection"
    case .ltc: return "ltc"
    case .policies: return "policies"
    case .network: return "network"
    case .capture: return "Capture"
    case .referenceMedia: return "Reference media"
    case .cameras: return "Cameras"
    case .monitors: return "Operator and director views"
    case .security: return "Project protection"
    case .inspector: return "Inspector"
    case .eventLog: return "Event log"
    case .user: return "User preferences"
    case .timeline: return "Timeline and playback"
    case .workspace: return "Workspace"
    case .shortcuts: return "Keyboard shortcuts"
    case .hyperDeck: return "HyperDeck"
    case .mediaLibrary: return "Project media manager"
    case .audioMatch: return "Match video by audio"
    } }
    var icon: String { switch self {
    case .project: return "doc"
    case .switcher: return "network"
    case .ltc: return "waveform"
    case .policies: return "bolt"
    case .network: return "antenna.radiowaves.left.and.right"
    case .capture: return "video"
    case .referenceMedia: return "film"
    case .cameras: return "video.fill"
    case .monitors: return "rectangle.on.rectangle"
    case .security: return "lock.shield"
    case .inspector: return "slider.horizontal.3"
    case .eventLog: return "list.bullet.rectangle"
    case .user: return "person.crop.circle"
    case .timeline: return "timeline.selection"
    case .workspace: return "rectangle.3.group"
    case .shortcuts: return "keyboard"
    case .hyperDeck: return "externaldrive"
    case .mediaLibrary: return "folder"
    case .audioMatch: return "waveform.path"
    } }

    var group: String {
        switch self {
        case .user, .timeline, .workspace, .shortcuts: return "Application"
        case .project, .cameras, .inspector, .referenceMedia, .audioMatch, .mediaLibrary, .security, .policies: return "Project and show"
        case .switcher, .hyperDeck, .ltc, .capture, .network: return "Devices and network"
        case .monitors, .eventLog: return "Views and diagnostics"
        }
    }
    static let groups = ["Application", "Project and show", "Devices and network", "Views and diagnostics"]
    func matches(_ query: String, translate: (String) -> String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        let aliases: String
        switch self {
        case .network: aliases = "HTTP OSC MIDI Companion Stream Deck token port"
        case .switcher: aliases = "ATEM mixer ME AUX virtual switcher output routing permission mikser wyjścia wirtualny"
        case .capture: aliases = "video camera recording audio WAV BWF LTC MOV codec resolution quality channels disk timeout automatic stop nagrywanie dźwięk rozdzielczość jakość kanały dysk limit"
        case .ltc: aliases = "timecode Focusrite SSL Scarlett follow monitor device input channel offset timeout holdover wejście kanał przesunięcie utrata"
        case .timeline: aliases = "follow snap magnet beat zoom row height JKL QW speed ripple scope śledzenie przyciąganie odtwarzanie prędkość zakres"
        case .workspace: aliases = "panels windows dock drag drop size layout floating groups density locked fit collapsed panele okna układ rozmiar grupa gęstość blokada zwijanie"
        case .hyperDeck: aliases = "Extreme play pause stop record chase clips remote slot jog shuttle loop drift tolerance correction refresh interval nagrywanie odtwarzanie zdalne klipy gniazdo tolerancja korekta interwał"
        case .mediaLibrary: aliases = "relink collect portable missing media paths folder proxy audio video LTC przenośny projekt brakujące media ścieżki"
        case .audioMatch: aliases = "synchronization waveform fingerprint alignment reference automatic matching fragment synchronizacja dźwięk automatyczne dopasowanie fragment"
        case .monitors: aliases = "operator director cue countdown progress bar zoom text scale sections order title notes route reżyser pasek powiększenie tekst skala sekcje kolejność opis"
        case .inspector: aliases = "alternative camera shot title notes transition duration kamera alternatywna ujęcie opis"
        case .cameras: aliases = "camera names default shot title description notes list operator nazwy kamer listy opisy ujęć"
        case .user: aliases = "startup language recent project defaults editing video preview nudge start cue view text size row columns highlight preferences import export język ostatni projekt tekst rozmiar wiersz kolumny podświetlenie"
        case .project: aliases = "setlist songs timecode FPS frame rate name tempo BPM duration start import export files CSV EDL WAV shot description lists camera assignments opisy ujęć listy przypisanie kamer utwory pliki nazwa tempo czas początek"
        case .security: aliases = "password lock unlock project hasło blokada"
        case .shortcuts: aliases = "keyboard JKL QW arrows copy paste keys skróty klawiatura strzałki"
        case .policies: aliases = "manual takeover LTC loss reconnect offset policies holdover automatyka polityki"
        case .referenceMedia: aliases = "video audio output volume mute preview source In Out MXF FFmpeg proxy odtwarzacz dźwięk wyjście głośność wyciszenie"
        case .eventLog: aliases = "diagnostics logging errors warnings event log zdarzenia błędy"
        }
        let text = [titleKey, rawValue, translate(titleKey), group, translate(group), aliases].joined(separator: " ")
        return query.split(whereSeparator: \.isWhitespace).allSatisfy { text.localizedStandardContains(String($0)) }
    }

    static func section(for panel: WorkspacePanel) -> Self {
        switch panel {
        case .setlist: return .project
        case .cameras: return .cameras
        case .inspector: return .inspector
        case .mixer: return .switcher
        case .ltc: return .ltc
        case .network: return .network
        case .capture: return .capture
        case .referenceMedia: return .referenceMedia
        case .eventLog: return .eventLog
        }
    }
}

@MainActor extension AppStore {
    func openSettings(_ section: SettingsSection = .project) {
        settingsSection = section
        showSettings = true
    }
    func openSettings(for panel: WorkspacePanel) { openSettings(SettingsSection.section(for: panel)) }
}
