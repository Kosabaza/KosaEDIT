#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"

# This executes a command-line test binary, with real SwiftUI/Combine, without
# NSApplication, windows, modal panels, device access, or network connections.
# Its unique bundle ID isolates autosave files; the harness removes its own file.
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-appstore.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import plistlib
import sys
import uuid

destination = Path(sys.argv[1])
sources = sorted(Path('Sources/KosaCore').glob('*.swift'))
store = Path('Sources/KosaEdit/AppStore.swift').read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
conductor = Path('Sources/KosaEdit/Conductor.swift').read_text()
update = conductor[conductor.index('struct ConductorUpdate {'):conductor.index('/// The show clock')]
combined = '\n'.join(path.read_text() for path in sources)
for configuration_source in ['ProjectApplicationConfiguration.swift', 'SourceNaming.swift', 'SettingsNavigation.swift', 'ShotEditorState.swift', 'TimelineEditingStore.swift', 'ProjectDocumentState.swift']:
    combined += '\n' + Path('Sources/KosaEdit', configuration_source).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
combined += '\n' + Path('Sources/KosaEdit/TimelineDragPlan.swift').read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Sources/KosaEdit/TimelineViewport.swift').read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Sources/KosaEdit/ReferenceAudioPlayback.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/SourceNameEditingView.swift').read_text()
combined += '\n' + update + '\n' + Path('Sources/KosaEdit/AppResources.swift').read_text()
combined += '\n' + Path('Sources/KosaHardware/CaptureRecording.swift').read_text().split('/// Original samples')[0]
combined += '\n' + Path('Sources/KosaEdit/ProjectPresentationCache.swift').read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Sources/KosaEdit/PlaybackState.swift').read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Sources/KosaEdit/WorkspaceModel.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/UserPreferences.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/TimelineKeyboardNavigation.swift').read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Sources/KosaEdit/RemoteStateEncoder.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/LivePreviewState.swift').read_text().split('struct CapturePreviewView:')[0]
combined += '\n' + Path('Sources/KosaEdit/AppStore+Setlist.swift').read_text().replace('import KosaCore\n', '')
combined += '\n' + store + '\n' + Path('Scripts/appstore-regression.swift').read_text()
combined += '\n' + Path('Scripts/project-settings-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/source-naming-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/recording-default-title-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/recording-discovered-source-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/setlist-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/preferences-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/manual-playback-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/shuttle-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/reference-audio-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/song-audio-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/wav-song-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/transport-status-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/audio-recording-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/recorded-audio-placement-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/recorded-audio-playback-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/project-context-v095-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/capture-recording-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/audio-reference-match-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/integration-v097-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/cue-selection-store-regression.swift').read_text()
for name in ['ReferenceWaveformLoader.swift', 'MediaInspector.swift', 'ReferenceMediaStore.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Sources/KosaEdit/MarkerEditor.swift').read_text().split('struct MarkerEditorView:')[0].replace('import KosaCore\n', '')
combined += '\n' + Path('Sources/KosaEdit/SourceRemoval.swift').read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Scripts/shot-editor-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/shot-description-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/shot-description-workflow-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/timeline-selection-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/timeline-companion-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/project-upgrade-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/project-document-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/reference-inspection-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/monitor-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/project-protection-store-regression.swift').read_text()
combined += '\n' + Path('Scripts/reference-ripple-store-regression.swift').read_text()
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
(destination / 'AppStoreTests.swift').write_text(combined)
contents = destination / 'AppStoreTests.app' / 'Contents'
(contents / 'MacOS').mkdir(parents=True)
with (contents / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.AppStore.' + uuid.uuid4().hex,
                  'CFBundleExecutable': 'AppStoreTests', 'CFBundlePackageType': 'APPL'}, output)
PY
swiftc -parse-as-library -swift-version 5 "$test_directory/AppStoreTests.swift" \
  -o "$test_directory/AppStoreTests.app/Contents/MacOS/AppStoreTests"
swiftc Scripts/reference-media-fixture.swift -o "$test_directory/VideoFixture"
"$test_directory/VideoFixture" "$test_directory/reference.mov"
KOSA_TEST_REFERENCE_MOVIE="$test_directory/reference.mov" "$test_directory/AppStoreTests.app/Contents/MacOS/AppStoreTests"
