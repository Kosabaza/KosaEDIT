#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"

# Compile the production conductor with fake audio/ATEM adapters. No devices,
# SDK connections, app process, or SwiftPM build directory are used.
conductor_source="${1:-Sources/KosaEdit/Conductor.swift}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-conductor.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$conductor_source" "$test_directory/ConductorTests.swift" <<'PY'
from pathlib import Path
import sys

sources = sorted(Path('Sources/KosaCore').glob('*.swift'))
conductor = Path(sys.argv[1]).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
combined = '\n'.join(path.read_text() for path in sources)
combined += '\n' + Path('Sources/KosaHardware/PCMFileRecording.swift').read_text().replace('import KosaCore\n', '')
combined += '\n' + conductor + '\n' + Path('Scripts/conductor-regression.swift').read_text()
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
Path(sys.argv[2]).write_text(combined)
PY
swiftc "$test_directory/ConductorTests.swift" -o "$test_directory/ConductorTests"
"$test_directory/ConductorTests"
