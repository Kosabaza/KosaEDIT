#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
audio_test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-reference-audio.XXXXXX")
trap 'rm -rf "$audio_test_directory"' EXIT
python3 - "$audio_test_directory" <<'PY'
from pathlib import Path
import plistlib, sys, uuid
directory = Path(sys.argv[1])
paths = sorted(Path('Sources/KosaCore').glob('*.swift'))
paths += [Path('Sources/KosaEdit/MediaInspector.swift'), Path('Sources/KosaEdit/ReferenceAudioPlayback.swift'), Path('Scripts/reference-audio-regression.swift')]
(directory / 'ReferenceAudioTests.swift').write_text('\n'.join(p.read_text().replace('import KosaCore\n', '') for p in paths))
contents = directory / 'ReferenceAudioTests.app' / 'Contents'
(contents / 'MacOS').mkdir(parents=True)
with (contents / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.ReferenceAudio.' + uuid.uuid4().hex,
                  'CFBundleExecutable': 'ReferenceAudioTests', 'CFBundlePackageType': 'APPL'}, output)
PY
swiftc -parse-as-library -swift-version 5 -module-cache-path "$audio_test_directory/ModuleCache" "$audio_test_directory/ReferenceAudioTests.swift" -o "$audio_test_directory/ReferenceAudioTests.app/Contents/MacOS/ReferenceAudioTests"
"$audio_test_directory/ReferenceAudioTests.app/Contents/MacOS/ReferenceAudioTests" "$@"
