#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-source-name-editor.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import plistlib
import sys
import uuid
destination = Path(sys.argv[1])
combined = '\n'.join(p.read_text() for p in sorted(Path('Sources/KosaCore').glob('*.swift')))
combined += '\n' + Path('Sources/KosaEdit/SourceNameEditingView.swift').read_text()
combined += '\n' + Path('Scripts/source-name-editor-regression.swift').read_text()
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
(destination / 'EditorTests.swift').write_text(combined)
contents = destination / 'EditorTests.app' / 'Contents'
(contents / 'MacOS').mkdir(parents=True)
(contents / 'Resources').mkdir(parents=True)
for language in ['en', 'pl']:
    (contents / 'Resources' / (language + '.json')).write_bytes(Path('Sources/KosaEdit/Resources', language + '.json').read_bytes())
with (contents / 'Info.plist').open('wb') as stream:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.SourceNameEditor.' + uuid.uuid4().hex,
                  'CFBundleExecutable': 'EditorTests', 'CFBundlePackageType': 'APPL'}, stream)
PY
swiftc -parse-as-library -swift-version 5 "$test_directory/EditorTests.swift" -o "$test_directory/EditorTests.app/Contents/MacOS/EditorTests"
"$test_directory/EditorTests.app/Contents/MacOS/EditorTests"
