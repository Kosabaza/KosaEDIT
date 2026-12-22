#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-project-configuration.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import plistlib
import sys
import uuid
destination = Path(sys.argv[1])
combined = '\n'.join(p.read_text() for p in sorted(Path('Sources/KosaCore').glob('*.swift')))
for name in ['UserPreferences.swift', 'WorkspaceModel.swift', 'MonitorViewConfiguration.swift', 'ProjectApplicationConfiguration.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Scripts/project-configuration-regression.swift').read_text()
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
(destination / 'ConfigurationTests.swift').write_text(combined)
contents = destination / 'ConfigurationTests.app' / 'Contents'
(contents / 'MacOS').mkdir(parents=True)
with (contents / 'Info.plist').open('wb') as stream:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.ProjectConfiguration.' + uuid.uuid4().hex,
                  'CFBundleExecutable': 'ConfigurationTests', 'CFBundlePackageType': 'APPL'}, stream)
PY
swiftc -parse-as-library -swift-version 5 "$test_directory/ConfigurationTests.swift" -o "$test_directory/ConfigurationTests.app/Contents/MacOS/ConfigurationTests"
"$test_directory/ConfigurationTests.app/Contents/MacOS/ConfigurationTests"
