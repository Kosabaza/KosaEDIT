#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"

# Actual CueTable / AppStore / AppKit, with inert hardware/network adapters and
# a unique preferences namespace. The test windows are never ordered on screen.
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-cue-descriptions.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import plistlib
import shutil
import sys
import uuid

destination = Path(sys.argv[1])
def source(name):
    return Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')

combined = '\n'.join(path.read_text() for path in sorted(Path('Sources/KosaCore').glob('*.swift')))
for name in ['ProjectApplicationConfiguration.swift', 'SourceNaming.swift', 'SettingsNavigation.swift', 'ShotEditorState.swift', 'TimelineEditingStore.swift', 'TimelineDragPlan.swift', 'TimelineViewport.swift', 'ProjectDocumentState.swift', 'ReferenceAudioPlayback.swift', 'SourceNameEditingView.swift']:
    combined += '\n' + source(name)
conductor = source('Conductor.swift')
combined += '\n' + conductor[conductor.index('struct ConductorUpdate {'):conductor.index('/// The show clock')]
combined += '\n' + Path('Sources/KosaHardware/CaptureRecording.swift').read_text().split('/// Original samples')[0]
for name in ['AppResources.swift', 'ProjectPresentationCache.swift', 'PlaybackState.swift', 'WorkspaceModel.swift', 'UserPreferences.swift', 'TimelineKeyboardNavigation.swift', 'RemoteStateEncoder.swift']:
    combined += '\n' + source(name)
combined += '\n' + source('LivePreviewState.swift').split('struct CapturePreviewView:')[0]
for name in ['AppStore+Setlist.swift', 'AppStore.swift', 'ReferenceWaveformLoader.swift', 'MediaInspector.swift', 'ReferenceMediaStore.swift', 'SourceRemoval.swift']:
    combined += '\n' + source(name)
combined += '\n' + source('MarkerEditor.swift').split('struct MarkerEditorView:')[0]
combined += '\n' + source('MainView.swift').split('struct Pill:')[0]
combined += '\n' + source('CueListView.swift')
fakes = Path('Scripts/appstore-regression.swift').read_text()
combined += '\n' + fakes[:fakes.index('private struct AppStoreTestFailure:')]
combined += '\n' + Path('Scripts/shot-description-cue-regression.swift').read_text()
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
(destination / 'CueDescriptionTests.swift').write_text(combined)
contents = destination / 'CueDescriptionTests.app' / 'Contents'
(contents / 'MacOS').mkdir(parents=True)
resources = contents / 'Resources' / 'KosaEdit_KosaEdit.bundle' / 'Resources'
resources.mkdir(parents=True)
for language in ['en', 'pl']:
    shutil.copyfile(Path('Sources/KosaEdit/Resources', language + '.json'), resources / (language + '.json'))
with (resources.parent / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.CueDescriptionResources', 'CFBundlePackageType': 'BNDL'}, output)
with (contents / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.CueDescriptions.' + uuid.uuid4().hex,
                  'CFBundleExecutable': 'CueDescriptionTests', 'CFBundlePackageType': 'APPL'}, output)
PY
swiftc -parse-as-library -swift-version 5 -module-cache-path "$test_directory/ModuleCache" "$test_directory/CueDescriptionTests.swift" \
    -o "$test_directory/CueDescriptionTests.app/Contents/MacOS/CueDescriptionTests"
if [[ "${1:-}" == "--compile-only" ]]; then
    print "Cue description harness compiled successfully"
    exit 0
fi
"$test_directory/CueDescriptionTests.app/Contents/MacOS/CueDescriptionTests"
