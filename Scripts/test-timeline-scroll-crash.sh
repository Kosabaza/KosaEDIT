#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-timeline-scroll-crash.XXXXXX")
cleanup() {
    python3 -c 'import shutil, sys; shutil.rmtree(sys.argv[1], ignore_errors=True)' "$test_directory"
}
trap cleanup EXIT
# Optional source path permits a bounded before/after regression check without
# replacing the working application source or launching a previous app build.
scroll_source=${1:-Sources/KosaEdit/SmoothTimelineScrollView.swift}
python3 - "$test_directory" "$scroll_source" <<'PY'
from pathlib import Path
import sys

combined = '\n'.join(p.read_text() for p in sorted(Path('Sources/KosaCore').glob('*.swift')))
for name in ['PlaybackState.swift', 'TimelineViewport.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '')
combined += '\n' + Path(sys.argv[2]).read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Scripts/timeline-scroll-crash-regression.swift').read_text()
Path(sys.argv[1], 'TimelineScrollCrashTests.swift').write_text(combined)
PY
swiftc -O -parse-as-library -swift-version 5 "$test_directory/TimelineScrollCrashTests.swift" -o "$test_directory/TimelineScrollCrashTests"
"$test_directory/TimelineScrollCrashTests"
