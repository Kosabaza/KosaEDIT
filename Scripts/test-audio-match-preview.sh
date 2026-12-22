#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
mode=${1:-fixed}
if [[ "$mode" != fixed && "$mode" != baseline ]]; then
  print -u2 'Usage: test-audio-match-preview.sh [fixed|baseline]'
  exit 2
fi
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-match-preview.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" "$mode" <<'PY'
from pathlib import Path
import sys, plistlib, uuid, shutil
out=Path(sys.argv[1]); mode=sys.argv[2]
source=Path('Scripts/test-appstore.sh').read_text().split("<<'PY'\n",1)[1].split('\nPY\n',1)[0]
# Reuse the production AppStore assembly and inert hardware adapters, without
# invoking the broad regression @main or duplicating its behavioral tests.
fakes="Path('Scripts/appstore-regression.swift').read_text().split('private struct AppStoreTestFailure:')[0]"
source=source.replace("Path('Scripts/appstore-regression.swift').read_text()", fakes)
source='\n'.join(line for line in source.splitlines() if not ("combined +=" in line and "Path('Scripts/" in line and "appstore-regression.swift" not in line))
namespace={'__name__':'__audio_match_preview_harness__'}
sys.argv=[sys.argv[0],str(out)]
exec(compile(source,'<AppStore assembly>','exec'),namespace)
combined=(out/'AppStoreTests.swift').read_text()
if mode=='baseline':
    current=Path('Sources/KosaEdit/AudioReferenceMatchStore.swift').read_text().replace('import KosaCore\n','').replace('import KosaHardware\n','')
    previous=Path('docs/qa/2026-10-15-v0.9.7-build28/before-sources/AudioReferenceMatchStore.swift').read_text().replace('import KosaCore\n','').replace('import KosaHardware\n','')
    assert current in combined, 'Could not replace exact matcher store for baseline'
    combined=combined.replace(current, previous,1)
    view=Path('docs/qa/2026-10-15-v0.9.7-build28/before-sources/AudioReferenceMatchView.swift').read_text()
else:
    preview=Path('Sources/KosaEdit/AudioMatchPreviewView.swift')
    assert preview.exists(), 'Production AudioMatchPreviewView.swift is not ready'
    combined+='\n'+preview.read_text()
    view=Path('Sources/KosaEdit/AudioReferenceMatchView.swift').read_text()
combined+='\n'+Path('Sources/KosaEdit/MainView.swift').read_text().split('struct Pill:')[0]
combined+='\n'+view+'\n'+Path('Scripts/audio-match-preview-regression.swift').read_text()
if mode == 'fixed':
    combined+='\n'+Path('Scripts/batch-audio-match-regression.swift').read_text()
from Scripts.app_test_support import append_test_support
combined=append_test_support(combined)
combined=combined.replace('import KosaCore\n','').replace('import KosaHardware\n','')
(out/'AudioMatchPreviewTests.swift').write_text(combined)
contents=out/'AudioMatchPreviewTests.app'/'Contents'
(contents/'MacOS').mkdir(parents=True)
with (contents/'Info.plist').open('wb') as stream:
    plistlib.dump({'CFBundleIdentifier':'pl.kosa.KosaEdit.tests.AudioMatchPreview.'+uuid.uuid4().hex,
                  'CFBundleExecutable':'AudioMatchPreviewTests','CFBundlePackageType':'APPL'},stream)
resources = contents / 'Resources' / 'KosaEdit_KosaEdit.bundle' / 'Resources'
resources.mkdir(parents=True)
for language in ['en', 'pl']:
    shutil.copyfile(Path('Sources/KosaEdit/Resources', language + '.json'), resources / (language + '.json'))
with (resources.parent / 'Info.plist').open('wb') as stream:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.MatchPreviewResources', 'CFBundlePackageType': 'BNDL'}, stream)
PY
swiftc Scripts/reference-media-fixture.swift -o "$test_directory/VideoFixture"
"$test_directory/VideoFixture" "$test_directory/private-silent-reference.mov"
compile_flags=()
if [[ "$mode" == baseline ]]; then compile_flags+=(-D KOSA_PREVIEW_BASELINE); fi
swiftc -parse-as-library -swift-version 5 "${compile_flags[@]}" -module-cache-path "$test_directory/ModuleCache" "$test_directory/AudioMatchPreviewTests.swift" -o "$test_directory/AudioMatchPreviewTests.app/Contents/MacOS/AudioMatchPreviewTests"
KOSA_MATCH_PREVIEW_MOVIE="$test_directory/private-silent-reference.mov" "$test_directory/AudioMatchPreviewTests.app/Contents/MacOS/AudioMatchPreviewTests"
