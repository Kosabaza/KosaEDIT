#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
adapter_source=${1:-Sources/KosaHardware/ATEMClient.swift}
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-atem-performance.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$adapter_source" "$test_directory" <<'PY'
from pathlib import Path
import sys
adapter=Path(sys.argv[1]).read_text().replace('import KosaCore\n','').replace('import CATEM\n','')
combined='\n'.join(p.read_text() for p in sorted(Path('Sources/KosaCore').glob('*.swift')))+'\n'+adapter+'\n'+Path('Scripts/atem-snapshot-performance.swift').read_text()
Path(sys.argv[2],'ATEMPerformance.swift').write_text(combined)
PY
extra_flags=()
if rg -q 'refreshMetadata: Bool' "$adapter_source"; then extra_flags+=(-D LIGHT_ATEM); fi
swiftc -O -swift-version 5 "${extra_flags[@]}" "$test_directory/ATEMPerformance.swift" -o "$test_directory/ATEMPerformance"
"$test_directory/ATEMPerformance"
