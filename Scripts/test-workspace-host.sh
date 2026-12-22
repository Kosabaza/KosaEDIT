#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-workspace-host.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import plistlib
import shutil
import sys
import uuid

destination = Path(sys.argv[1])
combined = '\n'.join(p.read_text() for p in sorted(Path('Sources/KosaCore').glob('*.swift')))
conductor = Path('Sources/KosaEdit/Conductor.swift').read_text()
for configuration_source in ['ProjectApplicationConfiguration.swift', 'SourceNaming.swift', 'SettingsNavigation.swift', 'TimelineEditingStore.swift', 'TimelineDragPlan.swift', 'TimelineViewport.swift', 'ShotEditorState.swift', 'ProjectDocumentState.swift']:
    combined += '\n' + Path('Sources/KosaEdit', configuration_source).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '').replace('import KosaHardware\n', '')
combined += '\n' + Path('Sources/KosaEdit/ReferenceAudioPlayback.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/ReferenceAudioControls.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/SourceNameEditingView.swift').read_text()
combined += '\n' + conductor[conductor.index('struct ConductorUpdate {'):conductor.index('/// The show clock')]
combined += '\n' + Path('Sources/KosaHardware/CaptureRecording.swift').read_text().split('/// Original samples')[0]
for name in ['AppResources.swift', 'ProjectPresentationCache.swift', 'PlaybackState.swift', 'RemoteStateEncoder.swift', 'LivePreviewState.swift', 'UserPreferences.swift', 'AppStore.swift', 'AppStore+Setlist.swift', 'ReferenceWaveformLoader.swift', 'MediaInspector.swift', 'ReferenceMediaStore.swift', 'SourceRemoval.swift', 'WorkspaceModel.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '').replace('import KosaHardware\n', '')
combined += '\n' + Path('Sources/KosaEdit/MarkerEditor.swift').read_text().split('struct MarkerEditorView:')[0].replace('import KosaCore\n', '')
main = Path('Sources/KosaEdit/MainView.swift').read_text()
combined += '\n' + main[:main.index('struct Pill:')].replace('import KosaCore\n', '')
combined += '\n' + main[main.index('struct TimecodeField:'):main.index('struct MainWindowAccess:')].replace('import KosaCore\n', '') if 'struct MainWindowAccess:' in main else '\n' + main[main.index('struct TimecodeField:'):].replace('import KosaCore\n', '')
for name in ['ProjectDocumentStatusView.swift', 'SetlistEditorView.swift', 'ShotNameListsView.swift', 'ShotTitleField.swift', 'ShotEditorView.swift', 'InspectorView.swift', 'EventLogPanelView.swift', 'ReferenceMediaPanelView.swift', 'ReferenceVideo.swift', 'NetworkStatusPanel.swift', 'CaptureRecordingPanel.swift', 'SwitcherControlPanel.swift', 'TimelineKeyboardNavigation.swift', 'WindowAccess.swift', 'WorkspaceLayout.swift', 'FloatingWorkspacePanels.swift', 'WorkspaceSettingsView.swift', 'SettingsView.swift', 'UserPreferencesView.swift', 'ClockDisplay.swift', 'MainControlsView.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
fakes = Path('Scripts/appstore-regression.swift').read_text()
combined += '\n' + fakes[:fakes.index('private struct AppStoreTestFailure:')]
combined += '\nextension CaptureBackend { var rawValue: String { self == .deckLink ? "DeckLink" : "AVFoundation" } }\nextension CaptureConnection: CaseIterable, Identifiable { static var allCases: [Self] { [.sdi, .hdmi] }; var id: String { label }; var label: String { self == .sdi ? "SDI" : "HDMI" } }\n'
combined += '\n' + Path('Scripts/workspace-host-regression.swift').read_text()
combined += '\n' + Path('Scripts/workspace-v094-native-regression.swift').read_text()
combined += '\n' + Path('Scripts/workspace-v095-native-regression.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/OperatorDisplay.swift').read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Scripts/preferences-v097-native-regression.swift').read_text()
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
(destination / 'WorkspaceHostTests.swift').write_text(combined)
contents = destination / 'WorkspaceHostTests.app' / 'Contents'
(contents / 'MacOS').mkdir(parents=True)
resources = contents / 'Resources' / 'KosaEdit_KosaEdit.bundle' / 'Resources'
resources.mkdir(parents=True)
for language in ['en', 'pl']:
    shutil.copyfile(Path('Sources/KosaEdit/Resources', language + '.json'), resources / (language + '.json'))
with (resources.parent / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.WorkspaceResources', 'CFBundlePackageType': 'BNDL'}, output)
with (contents / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.WorkspaceHost.' + uuid.uuid4().hex,
                  'CFBundleExecutable': 'WorkspaceHostTests', 'CFBundlePackageType': 'APPL'}, output)
PY
swiftc -parse-as-library -swift-version 5 -module-cache-path "$test_directory/ModuleCache" "$test_directory/WorkspaceHostTests.swift" -o "$test_directory/WorkspaceHostTests.app/Contents/MacOS/WorkspaceHostTests"
if [[ "${1:-}" == "--compile-only" ]]; then
  print "Workspace host harness compiled successfully"
  exit 0
fi
"$test_directory/WorkspaceHostTests.app/Contents/MacOS/WorkspaceHostTests"
