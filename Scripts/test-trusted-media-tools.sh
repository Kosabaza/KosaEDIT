#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
tool_test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-trusted-tools.XXXXXX")
trap 'rm -rf "$tool_test_directory"' EXIT
python3 - "$tool_test_directory" <<'PY'
from pathlib import Path
import plistlib, sys, uuid
directory = Path(sys.argv[1])
paths = sorted(Path('Sources/KosaCore').glob('*.swift'))
paths += [Path('Sources/KosaEdit/MediaInspector.swift'), Path('Scripts/trusted-media-tools-regression.swift')]
(directory / 'TrustedToolTests.swift').write_text('\n'.join(p.read_text().replace('import KosaCore\n', '') for p in paths))
contents = directory / 'TrustedToolTests.app' / 'Contents'
(contents / 'MacOS').mkdir(parents=True)
with (contents / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.TrustedMediaTools.' + uuid.uuid4().hex,
                  'CFBundleExecutable': 'TrustedToolTests', 'CFBundlePackageType': 'APPL'}, output)
PY
swiftc -parse-as-library -swift-version 5 -module-cache-path "$tool_test_directory/ModuleCache" "$tool_test_directory/TrustedToolTests.swift" -o "$tool_test_directory/TrustedToolTests.app/Contents/MacOS/TrustedToolTests"
"$tool_test_directory/TrustedToolTests.app/Contents/MacOS/TrustedToolTests"
