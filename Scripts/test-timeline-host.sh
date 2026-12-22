#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-timeline-host.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import sys
combined = '\n'.join(p.read_text() for p in sorted(Path('Sources/KosaCore').glob('*.swift')))
for name in ['PlaybackState.swift', 'TimelineViewport.swift', 'SmoothTimelineScrollView.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Scripts/timeline-host-regression.swift').read_text()
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
Path(sys.argv[1], 'TimelineHostTests.swift').write_text(combined)
PY
swiftc -O -parse-as-library -swift-version 5 "$test_directory/TimelineHostTests.swift" -o "$test_directory/TimelineHostTests"
"$test_directory/TimelineHostTests"
