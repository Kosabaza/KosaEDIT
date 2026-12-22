#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-timeline-multiselect.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import plistlib
import sys
import uuid

destination = Path(sys.argv[1])
combined = '\n'.join(p.read_text() for p in sorted(Path('Sources/KosaCore').glob('*.swift')))
conductor = Path('Sources/KosaEdit/Conductor.swift').read_text()
for configuration_source in ['ProjectApplicationConfiguration.swift', 'SourceNaming.swift', 'SettingsNavigation.swift', 'ShotEditorState.swift', 'ProjectDocumentState.swift']:
    combined += '\n' + Path('Sources/KosaEdit', configuration_source).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
combined += '\n' + Path('Sources/KosaEdit/ReferenceAudioPlayback.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/ReferenceAudioControls.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/SourceNameEditingView.swift').read_text()
combined += '\n' + conductor[conductor.index('struct ConductorUpdate {'):conductor.index('/// The show clock')]
combined += '\n' + Path('Sources/KosaHardware/CaptureRecording.swift').read_text().split('/// Original samples')[0]
for name in ['AppResources.swift', 'ProjectPresentationCache.swift', 'PlaybackState.swift', 'RemoteStateEncoder.swift', 'LivePreviewState.swift', 'AppStore.swift', 'AppStore+Setlist.swift', 'UserPreferences.swift', 'ReferenceWaveformLoader.swift', 'MediaInspector.swift', 'ReferenceMediaStore.swift', 'SourceRemoval.swift', 'WorkspaceModel.swift', 'TimelineKeyboardNavigation.swift', 'TimelineEditingStore.swift', 'TimelineDragPlan.swift', 'TimelineViewport.swift', 'CameraTimelineView.swift', 'TimelineRenderCache.swift', 'SmoothTimelineScrollView.swift', 'ShotTitleField.swift', 'ShotNameListsView.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
combined += '\n' + Path('Sources/KosaEdit/MarkerEditor.swift').read_text().split('struct MarkerEditorView:')[0].replace('import KosaCore\n', '')
main = Path('Sources/KosaEdit/MainView.swift').read_text()
combined += '\n' + main[:main.index('struct Pill:')].replace('import KosaCore\n', '')
fakes = Path('Scripts/appstore-regression.swift').read_text()
fakes = fakes[:fakes.index('private struct AppStoreTestFailure:')]
combined += '\n' + fakes + '\n' + Path('Scripts/timeline-multiselect-ui-regression.swift').read_text()
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
(destination / 'TimelineMultiselectTests.swift').write_text(combined)
contents = destination / 'TimelineMultiselectTests.app' / 'Contents'
(contents / 'MacOS').mkdir(parents=True)
with (contents / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.TimelineMultiselect.' + uuid.uuid4().hex,
                  'CFBundleExecutable': 'TimelineMultiselectTests', 'CFBundlePackageType': 'APPL'}, output)
PY
swiftc -parse-as-library -swift-version 5 -module-cache-path "$test_directory/ModuleCache" "$test_directory/TimelineMultiselectTests.swift" -o "$test_directory/TimelineMultiselectTests.app/Contents/MacOS/TimelineMultiselectTests"
"$test_directory/TimelineMultiselectTests.app/Contents/MacOS/TimelineMultiselectTests"
