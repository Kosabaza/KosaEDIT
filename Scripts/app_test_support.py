"""Keep isolated concatenated Swift fixtures aligned with application modules."""
from pathlib import Path

def append_test_support(combined):
    combined = combined.replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
    def include(name, declaration):
        nonlocal combined
        if declaration not in combined:
            combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
    if 'struct ProjectApplicationConfiguration:' in combined:
        include('MonitorViewConfiguration.swift', 'struct MonitorViewConfiguration:')
    if 'func currentProjectConfiguration()' in combined:
        include('AudioReferenceBatchMatchStore.swift', 'struct AudioReferenceBatchSelection:')
        if 'func testLoadAndWait(' not in combined:
            combined += '\n' + Path('Scripts/appstore-document-load-test-support.swift').read_text()
            marker = '    private func readProjectDocument(_ url: URL, completion: @escaping (Result<(ShowProject, ProjectApplicationConfiguration?), Error>) -> Void) {\n'
            if combined.count(marker) != 1:
                raise RuntimeError('Expected one production document reader scheduling point')
            combined = combined.replace(marker, marker + '        if synchronousDocumentReadsForTests { completion(Result { try Self.decodeProjectDocument(url) }); return }\n')
        include('TimelineSelectionVisibility.swift', 'struct TimelineSelectionVisibility {')
        include('ShotDescriptionWorkflowStore.swift', 'struct ShotDescriptionEditTarget:')
        include('ShotDescriptionWorkspaceState.swift', 'enum ShotDescriptionWorkspaceMode:')
        include('CompanionDescriptionProjection.swift', 'final class CompanionDescriptionProjection {')
        include('TimelineLaneConfigurationStore.swift', 'func canEditTimelineShot(')
        include('InterfacePerformanceMonitor.swift', 'final class InterfacePerformanceMonitor')
        include('ProjectToolsStore.swift', 'func restoreProjectHistory(')
        include('TimelineCompanionControl.swift', 'func performTimelineCompanionCommand(')
        if 'public final class HyperDeckClient:' not in combined and 'public final class HyperDeckClient ' not in combined:
            combined += '\n' + Path('Sources/KosaHardware/HyperDeckClient.swift').read_text().replace('import KosaCore\n', '')
        include('HyperDeckStore.swift', 'final class HyperDeckStore:')
        include('AudioReferenceMatchDecoder.swift', 'final class AudioReferenceMatchJob:')
        include('AudioReferenceMatchStore.swift', 'final class AudioReferenceMatchState:')
        if 'enum LTCAudioError:' not in combined:
            receiver = Path('Sources/KosaHardware/LTCAudioReceiver.swift').read_text()
            combined += '\n' + receiver[receiver.index('public enum LTCAudioError:'):receiver.index('/// Selects a particular CoreAudio')]
        for name, declaration in [('AudioInputCapture.swift', 'public final class AudioInputCapture'), ('PCMFileRecording.swift', 'public final class PCMRecordingSession')]:
            if declaration not in combined:
                combined += '\n' + Path('Sources/KosaHardware', name).read_text().replace('import KosaCore\n', '')
        include('AudioRecordingStore.swift', 'final class AudioRecordingState:')
        include('AudioPlacementStore.swift', 'func configureRecordedAudioPlacementObservers()')
        include('SetlistWaveformCache.swift', 'final class SetlistWaveformCache:')
        include('SongAudioPlayback.swift', 'final class SongAudioPlayback:')
        include('WAVSongImportStore.swift', 'func importWAVSongs(')
        include('ProjectProtection.swift', 'func resetProjectProtectionSession()')
        include('CaptureSwitcherConfigurationStore.swift', 'var virtualSwitcherConfiguration:')
        include('TimelineKeyboardNavigation.swift', 'var canNavigateTimeline:')
    if 'struct SettingsView:' in combined or 'struct WorkspaceView<Content:' in combined or 'struct CaptureRecordingControls:' in combined:
        include('AudioRecordingPanelView.swift', 'struct AudioRecordingPanelView:')
    if 'struct SettingsView:' in combined:
        include('NetworkAccessSettingsView.swift', 'struct NetworkAccessSettingsView:')
        include('ProjectHistoryView.swift', 'struct ProjectHistoryView:')
        include('ProjectMediaManagerView.swift', 'struct ProjectMediaManagerView:')
        include('HyperDeckSettingsView.swift', 'struct HyperDeckSettingsView:')
        include('AudioReferenceMatchView.swift', 'struct AudioReferenceMatchView:')
        include('AudioMatchPreviewView.swift', 'struct AudioMatchPreviewView:')
        include('TimelinePreferencesView.swift', 'struct TimelinePreferencesView:')
        include('WorkspaceSettingsView.swift', 'struct WorkspaceSettingsView:')
        include('MonitorSettingsView.swift', 'struct MonitorSettingsView:')
        include('ProjectProtectionSettingsView.swift', 'struct ProjectProtectionSettingsView:')
        include('CaptureOptionsSettingsView.swift', 'struct CaptureRecordingSettingsSection:')
        include('VirtualSwitcherSettingsView.swift', 'struct VirtualSwitcherSettingsSection:')
    if 'struct OperatorView:' in combined:
        include('CueProgressView.swift', 'struct CueProgressView:')
    if 'struct TimelinePreferencesView:' in combined or 'struct CameraTimelineView:' in combined:
        include('TimelineLaneSettingsView.swift', 'struct TimelineLaneSettingsView:')
    if 'struct ProjectDocumentStatusView:' in combined:
        include('ProjectHistoryView.swift', 'struct ProjectHistoryView:')
    if 'struct AudioReferenceMatchView:' in combined:
        include('AudioReferenceBatchMatchView.swift', 'struct AudioReferenceBatchMatchView:')
        include('AudioMatchPreviewView.swift', 'struct AudioMatchPreviewView:')
    if 'struct MainView:' in combined:
        include('ProjectProtectionSettingsView.swift', 'struct ProjectProtectionSettingsView:')
        include('WindowChromeActionsView.swift', 'struct WindowChromeActionsView:')
    if 'struct CameraTimelineView:' in combined:
        include('TimelineQuickShotEditor.swift', 'final class TimelineQuickShotEditorPresenter:')
        include('TimelineMarqueeSelection.swift', 'struct TimelineMarqueeSelection:')
    if 'ShotDescriptionField(' in combined:
        include('ShotDescriptionField.swift', 'struct ShotDescriptionField:')
    if 'ShotDescriptionPaletteModel(' in combined or 'struct ShotDescriptionField:' in combined:
        include('ShotDescriptionPalette.swift', 'final class ShotDescriptionPaletteModel:')
    if 'ShotDescriptionDraftComposer(' in combined:
        include('ShotDescriptionDraftComposer.swift', 'struct ShotDescriptionDraftComposer:')
    if 'ShotDescriptionWorkspaceView(' in combined:
        include('ShotDescriptionWorkspaceView.swift', 'struct ShotDescriptionWorkspaceView:')
    if 'ShotDescriptionTextEditor(' in combined:
        include('ShotDescriptionTextEditor.swift', 'struct ShotDescriptionTextEditor:')
    if 'TimelineQuickShotTextField(' in combined:
        include('TimelineQuickShotEditor.swift', 'struct TimelineQuickShotTextField:')
        include('ShotTitleField.swift', 'struct ShotQuickTextField:')
        include('ShotDescriptionField.swift', 'struct ShotDescriptionField:')
        include('ShotDescriptionListsView.swift', 'struct ShotDescriptionListsView:')
        include('ShotDescriptionPalette.swift', 'final class ShotDescriptionPaletteModel:')
        include('ShotDescriptionDraftComposer.swift', 'struct ShotDescriptionDraftComposer:')
    if 'ShotDescriptionListsView(' in combined:
        include('ShotDescriptionListsView.swift', 'struct ShotDescriptionListsView:')
    if 'struct ReferenceMediaPanelView:' in combined or 'struct SetlistEditorView:' in combined:
        include('SongAudioAttachmentView.swift', 'struct SongAudioAttachmentView:')
    if 'struct WorkspaceView<Content:' in combined or 'struct SetlistEditorView:' in combined:
        if 'public final class LTCDecoder {' not in combined:
            combined += '\n' + Path('Sources/KosaHardware/LTCDecoder.swift').read_text().replace('import KosaCore\n', '')
        include('WAVLTCFileScanner.swift', 'enum WAVLTCFileScanner')
        include('WAVSongImportView.swift', 'struct WAVSongImportView:')
    return combined
