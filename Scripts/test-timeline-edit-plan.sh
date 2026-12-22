#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-timeline-edit-plan.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import sys
combined = '\n'.join(p.read_text() for p in sorted(Path('Sources/KosaCore').glob('*.swift')))
for name in ['TimelineViewport.swift', 'TimelineDragPlan.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n','')
combined += '\n' + Path('Scripts/timeline-edit-plan-regression.swift').read_text()
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
Path(sys.argv[1], 'TimelineEditPlan.swift').write_text(combined)
PY
swiftc -O -parse-as-library -swift-version 5 "$test_directory/TimelineEditPlan.swift" -o "$test_directory/TimelineEditPlan"
"$test_directory/TimelineEditPlan"
