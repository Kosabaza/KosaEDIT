#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-status-panels.XXXXXX")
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
for configuration_source in ['ProjectApplicationConfiguration.swift', 'SourceNaming.swift']:
    combined += '\n' + Path('Sources/KosaEdit', configuration_source).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
combined += '\n' + Path('Sources/KosaEdit/ReferenceAudioPlayback.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/ReferenceAudioControls.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/SourceNameEditingView.swift').read_text()
combined += '\n' + conductor[conductor.index('struct ConductorUpdate {'):conductor.index('/// The show clock')]
combined += '\n' + Path('Sources/KosaHardware/CaptureRecording.swift').read_text().split('/// Original samples')[0]
for name in ['AppResources.swift', 'ProjectPresentationCache.swift', 'PlaybackState.swift', 'RemoteStateEncoder.swift', 'LivePreviewState.swift', 'AppStore.swift', 'AppStore+Setlist.swift', 'UserPreferences.swift', 'ReferenceWaveformLoader.swift', 'MediaInspector.swift', 'ReferenceMediaStore.swift', 'SourceRemoval.swift', 'WorkspaceModel.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
combined += '\n' + Path('Sources/KosaEdit/ClockDisplay.swift').read_text().replace('import KosaCore\n', '')
workspace = Path('Sources/KosaEdit/WorkspaceLayout.swift').read_text()
combined += '\n' + workspace[workspace.index('struct SetlistPanelView:'):].replace('import KosaCore\n', '')
combined += '\n' + Path('Sources/KosaEdit/MarkerEditor.swift').read_text().split('struct MarkerEditorView:')[0].replace('import KosaCore\n', '')
main = Path('Sources/KosaEdit/MainView.swift').read_text()
combined += '\n' + main[:main.index('struct Pill:')].replace('import KosaCore\n', '')
combined += '\n' + main[main.index('struct TimecodeField:'):main.index('struct MainWindowAccess:')].replace('import KosaCore\n', '') if 'struct MainWindowAccess:' in main else '\n' + main[main.index('struct TimecodeField:'):].replace('import KosaCore\n', '')
for name in ['SetlistEditorView.swift', 'InspectorView.swift', 'EventLogPanelView.swift', 'ReferenceMediaPanelView.swift', 'ReferenceVideo.swift', 'NetworkStatusPanel.swift', 'CaptureRecordingPanel.swift', 'SwitcherControlPanel.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '')
fakes = Path('Scripts/appstore-regression.swift').read_text()
combined += '\n' + fakes[:fakes.index('private struct AppStoreTestFailure:')]
combined += '\n' + Path('Scripts/status-panels-v096-native-regression.swift').read_text()
combined += '\n' + Path('Scripts/switcher-tiles-v096-native-regression.swift').read_text()
combined += '\n' + Path('Scripts/capture-v096-native-regression.swift').read_text()
for integration_source in ['SettingsNavigation.swift', 'ShotEditorState.swift', 'TimelineEditingStore.swift', 'TimelineDragPlan.swift', 'TimelineViewport.swift', 'ProjectDocumentState.swift', 'ShotNameListsView.swift', 'ShotTitleField.swift', 'ShotEditorView.swift', 'ProjectDocumentStatusView.swift']:
    combined += '\n' + Path('Sources/KosaEdit', integration_source).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
(destination / 'StatusPanelTests.swift').write_text(combined)
contents = destination / 'StatusPanelTests.app' / 'Contents'
(contents / 'MacOS').mkdir(parents=True)
resources = contents / 'Resources' / 'KosaEdit_KosaEdit.bundle' / 'Resources'
resources.mkdir(parents=True)
for language in ['en', 'pl']:
    shutil.copyfile(Path('Sources/KosaEdit/Resources', language + '.json'), resources / (language + '.json'))
with (resources.parent / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.StatusPanelResources', 'CFBundlePackageType': 'BNDL'}, output)
with (contents / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.StatusPanels.' + uuid.uuid4().hex,
                  'CFBundleExecutable': 'StatusPanelTests', 'CFBundlePackageType': 'APPL'}, output)
PY
swiftc -parse-as-library -swift-version 5 "$test_directory/StatusPanelTests.swift" -o "$test_directory/StatusPanelTests.app/Contents/MacOS/StatusPanelTests"
if [[ "${1:-}" == "--compile-only" ]]; then
  print "Compact status panel harness compiled successfully"
  exit 0
fi
"$test_directory/StatusPanelTests.app/Contents/MacOS/StatusPanelTests"
