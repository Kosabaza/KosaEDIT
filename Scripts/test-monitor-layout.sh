#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-monitor-layout.XXXXXX")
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
for configuration_source in ['MonitorViewConfiguration.swift', 'ProjectApplicationConfiguration.swift', 'SourceNaming.swift']:
    combined += '\n' + Path('Sources/KosaEdit', configuration_source).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
combined += '\n' + Path('Sources/KosaEdit/ReferenceAudioPlayback.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/ReferenceAudioControls.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/SourceNameEditingView.swift').read_text()
combined += '\n' + conductor[conductor.index('struct ConductorUpdate {'):conductor.index('/// The show clock')]
combined += '\n' + Path('Sources/KosaHardware/CaptureRecording.swift').read_text().split('/// Original samples')[0].replace('import KosaCore\n', '')
for name in ['AppResources.swift', 'ProjectPresentationCache.swift', 'PlaybackState.swift', 'ClockDisplay.swift', 'RemoteStateEncoder.swift', 'LivePreviewState.swift', 'AppStore.swift', 'AppStore+Setlist.swift', 'ProjectProtection.swift', 'UserPreferences.swift', 'ReferenceWaveformLoader.swift', 'MediaInspector.swift', 'ReferenceMediaStore.swift', 'SourceRemoval.swift', 'WorkspaceModel.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
combined += '\n' + Path('Sources/KosaEdit/MarkerEditor.swift').read_text().split('struct MarkerEditorView:')[0].replace('import KosaCore\n', '')
main = Path('Sources/KosaEdit/MainView.swift').read_text()
combined += '\n' + main[:main.index('struct MainView:')].replace('import KosaCore\n', '')
for name in ['DirectorView.swift', 'OperatorDisplay.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Scripts/operator-native-regression.swift').read_text()
fakes = Path('Scripts/appstore-regression.swift').read_text()
combined += '\n' + fakes[:fakes.index('private struct AppStoreTestFailure:')]
combined += '\n' + Path('Scripts/monitor-layout-regression.swift').read_text()
for integration_source in ['SettingsNavigation.swift', 'ShotEditorState.swift', 'TimelineKeyboardNavigation.swift', 'TimelineEditingStore.swift', 'TimelineDragPlan.swift', 'TimelineViewport.swift', 'ProjectDocumentState.swift', 'ShotNameListsView.swift', 'ShotTitleField.swift', 'ShotEditorView.swift', 'ProjectDocumentStatusView.swift']:
    combined += '\n' + Path('Sources/KosaEdit', integration_source).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
(destination / 'MonitorLayoutTests.swift').write_text(combined)
contents = destination / 'MonitorLayoutTests.app' / 'Contents'
(contents / 'MacOS').mkdir(parents=True)
resources = contents / 'Resources' / 'KosaEdit_KosaEdit.bundle' / 'Resources'
resources.mkdir(parents=True)
for language in ['en', 'pl']:
    shutil.copyfile(Path('Sources/KosaEdit/Resources', language + '.json'), resources / (language + '.json'))
with (resources.parent / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.MonitorResources', 'CFBundlePackageType': 'BNDL'}, output)
with (contents / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.MonitorLayout.' + uuid.uuid4().hex,
                  'CFBundleExecutable': 'MonitorLayoutTests', 'CFBundlePackageType': 'APPL'}, output)
PY
swiftc -parse-as-library -swift-version 5 -module-cache-path "$test_directory/ModuleCache" "$test_directory/MonitorLayoutTests.swift" -o "$test_directory/MonitorLayoutTests.app/Contents/MacOS/MonitorLayoutTests"
if [[ "${1:-}" == "--compile-only" ]]; then
  print "Monitor layout harness compiled successfully"
  exit 0
fi
"$test_directory/MonitorLayoutTests.app/Contents/MacOS/MonitorLayoutTests"
