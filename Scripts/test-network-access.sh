#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-network-access.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import sys
combined = '\n'.join(path.read_text() for path in sorted(Path('Sources/KosaCore').glob('*.swift')))
for name in ['AppResources.swift', 'CompanionFeedback.swift', 'RemoteControl.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Scripts/network-access-regression.swift').read_text()
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
Path(sys.argv[1], 'NetworkAccessTests.swift').write_text(combined)
PY
swiftc -parse-as-library -swift-version 5 "$test_directory/NetworkAccessTests.swift" -o "$test_directory/NetworkAccessTests"
"$test_directory/NetworkAccessTests"
