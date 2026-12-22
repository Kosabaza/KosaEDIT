#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
conductor_source=${1:-Sources/KosaEdit/Conductor.swift}
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-clock-performance.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$conductor_source" "$test_directory" <<'PY'
from pathlib import Path
import sys
parts=[p.read_text() for p in sorted(Path('Sources/KosaCore').glob('*.swift'))]
parts += [Path('Sources/KosaHardware/PCMFileRecording.swift').read_text(),Path(sys.argv[1]).read_text()]
fakes=Path('Scripts/conductor-regression.swift').read_text().split('private let testShow =')[0]
parts += [fakes,Path('Scripts/conductor-publish-performance.swift').read_text()]
combined='\n'.join(parts).replace('import KosaCore\n','').replace('import KosaHardware\n','')
from Scripts.app_test_support import append_test_support
Path(sys.argv[2],'ConductorPerformance.swift').write_text(append_test_support(combined))
PY
swiftc -O -swift-version 5 "$test_directory/ConductorPerformance.swift" -o "$test_directory/ConductorPerformance"
"$test_directory/ConductorPerformance"
