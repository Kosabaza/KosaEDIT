#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-workspace.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import sys
source = Path('Sources/KosaEdit/WorkspaceModel.swift').read_text()
source += '\n' + Path('Scripts/workspace-regression.swift').read_text()
(Path(sys.argv[1]) / 'Workspace.swift').write_text(source)
PY
swiftc -parse-as-library -O -swift-version 5 -module-cache-path "$test_directory/ModuleCache" "$test_directory/Workspace.swift" -o "$test_directory/Workspace"
"$test_directory/Workspace"
