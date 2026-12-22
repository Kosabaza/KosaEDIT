#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-playback.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import sys
combined = '\n'.join(p.read_text() for p in sorted(Path('Sources/KosaCore').glob('*.swift')))
for name in ['PlaybackState.swift', 'ClockDisplay.swift', 'RemoteStateEncoder.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Scripts/playback-regression.swift').read_text()
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
(Path(sys.argv[1]) / 'Playback.swift').write_text(combined)
PY
swiftc -parse-as-library -O -swift-version 5 "$test_directory/Playback.swift" -o "$test_directory/Playback"
"$test_directory/Playback"
