#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
# Exercises only immutable timeline indexing. No UI or hardware is initialized.
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-timeline-render-cache.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import sys
destination = Path(sys.argv[1])
combined = '\n'.join(path.read_text() for path in sorted(Path('Sources/KosaCore').glob('*.swift')))
combined += '\n' + Path('Sources/KosaEdit/TimelineViewport.swift').read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Sources/KosaEdit/TimelineDragPlan.swift').read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Sources/KosaEdit/TimelineRenderCache.swift').read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Scripts/timeline-render-cache-regression.swift').read_text()
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
(destination / 'TimelineCacheTests.swift').write_text(combined)
PY
swiftc -O -parse-as-library -swift-version 5 "$test_directory/TimelineCacheTests.swift" -o "$test_directory/TimelineCacheTests"
"$test_directory/TimelineCacheTests"
