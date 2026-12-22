#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-clock-performance.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory/ClockPerformance.swift" <<'PY'
from pathlib import Path
import sys
core = '\n'.join(p.read_text() for p in sorted(Path('Sources/KosaCore').glob('*.swift')))
clock = Path('Sources/KosaEdit/Conductor.swift').read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
# Instrument only this isolated harness, without adding work to the app clock.
clock = clock.replace('var onUpdate:', 'var benchmarkTick: ((Double) -> Void)?\n    var onUpdate:')
clock = clock.replace('let current = now\n', 'let current = now\n        benchmarkTick?(current)\n')
decoder = Path('Sources/KosaHardware/LTCDecoder.swift').read_text().replace('import KosaCore\n', '')
fake = Path('Scripts/conductor-regression.swift').read_text().split('private extension Conductor {')[0]
pcm = Path('Sources/KosaHardware/PCMFileRecording.swift').read_text().replace('import KosaCore\n', '')
Path(sys.argv[1]).write_text(core + '\n' + pcm + '\n' + clock + '\n' + decoder + '\n' + fake + '\n' + Path('Scripts/clock-performance.swift').read_text())
PY
swiftc -O "$test_directory/ClockPerformance.swift" -o "$test_directory/ClockPerformance"
"$test_directory/ClockPerformance"
