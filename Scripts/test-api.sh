#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-api.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import plistlib, shutil, sys, uuid
destination = Path(sys.argv[1])
def source(name):
    return Path(name).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
combined = '\n'.join(source(str(p)) for p in sorted(Path('Sources/KosaCore').glob('*.swift')))
for configuration_source in ['ProjectApplicationConfiguration.swift', 'SourceNaming.swift']:
    combined += '\n' + Path('Sources/KosaEdit', configuration_source).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
combined += '\n' + Path('Sources/KosaEdit/ReferenceAudioPlayback.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/SourceNameEditingView.swift').read_text()
combined += '\n' + source('Sources/KosaEdit/SettingsNavigation.swift')
for document_source in ['ProjectDocumentState.swift', 'ShotEditorState.swift', 'TimelineEditingStore.swift', 'TimelineDragPlan.swift', 'TimelineViewport.swift']:
    combined += '\n' + source('Sources/KosaEdit/' + document_source)
combined += '\n' + source('Scripts/conductor-regression.swift').split('private extension Conductor')[0]
fakes = source('Scripts/appstore-regression.swift')
combined += '\n' + fakes[fakes.index('struct AudioInputDevice:'):fakes.index('enum LTCAudioReceiver')]
combined += '\nextension LTCAudioReceiver { static func devices() throws -> [AudioInputDevice] { [] } }\n'
combined += '\n' + fakes[fakes.index('struct CaptureDevice:'):fakes.index('final class RemoteServer')]
combined += '\n' + source('Sources/KosaHardware/CaptureRecording.swift').split('/// Original samples')[0]
combined += '\n' + source('Sources/KosaEdit/LivePreviewState.swift').split('struct CapturePreviewView:')[0]
for name in ['ProjectPresentationCache.swift', 'PlaybackState.swift', 'WorkspaceModel.swift', 'RemoteStateEncoder.swift', 'CompanionFeedback.swift', 'Conductor.swift', 'AppStore.swift', 'AppStore+Setlist.swift', 'UserPreferences.swift', 'AppResources.swift', 'RemoteControl.swift', 'MediaInspector.swift', 'ReferenceMediaStore.swift', 'ReferenceWaveformLoader.swift', 'SourceRemoval.swift']:
    combined += '\n' + source('Sources/KosaEdit/' + name)
combined += '\n' + source('Sources/KosaEdit/MarkerEditor.swift').split('struct MarkerEditorView:')[0]
combined += '\n' + source('Scripts/api-regression-server.swift')
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
(destination / 'Server.swift').write_text(combined)
contents = destination / 'Server.app/Contents'
(contents / 'MacOS').mkdir(parents=True)
with (contents / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.API.' + uuid.uuid4().hex, 'CFBundleExecutable': 'Server', 'CFBundlePackageType': 'APPL'}, output)
resource_bundle = contents / 'Resources/KosaEdit_KosaEdit.bundle'
resource_bundle.mkdir(parents=True)
with (resource_bundle / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.API.resources', 'CFBundleName': 'KosaEdit resources', 'CFBundlePackageType': 'BNDL'}, output)
shutil.copytree('Sources/KosaEdit/Resources', resource_bundle / 'Resources')
PY
swiftc -parse-as-library -swift-version 5 "$test_directory/Server.swift" -o "$test_directory/Server.app/Contents/MacOS/Server"
if [[ "${1:-}" == "--compile-only" ]]; then
  print "API server harness compiled successfully"
  exit 0
fi
python3 - "$test_directory" <<'PY'
from pathlib import Path
import subprocess, sys, time, plistlib, tempfile
directory = Path(sys.argv[1])
with (directory / 'server.log').open('w') as log:
    server = subprocess.Popen([str(directory / 'Server.app/Contents/MacOS/Server'), str(directory)], stdout=log, stderr=log)
    try:
        for _ in range(120):
            if (directory / 'token').exists(): break
            if server.poll() is not None: raise RuntimeError((directory / 'server.log').read_text())
            time.sleep(0.1)
        if not (directory / 'token').exists(): raise RuntimeError('Disposable test server did not become ready')
        subprocess.run([sys.executable, 'Scripts/test-companion.py', '--port', '18089', '--token-file', str(directory / 'token')], check=True)
    finally:
        server.terminate()
        try: server.wait(timeout=5)
        except subprocess.TimeoutExpired: server.kill(); server.wait()
        identifier = plistlib.loads((directory / 'Server.app/Contents/Info.plist').read_bytes())['CFBundleIdentifier']
        recovery = Path(tempfile.gettempdir()) / (identifier + '-recovery.kosaedit')
        if recovery.exists(): recovery.unlink()
PY
