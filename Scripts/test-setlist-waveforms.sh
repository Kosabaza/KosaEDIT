#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
# Real audio files are decoded without opening an audio device or UI window.
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-setlist-waveforms.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import sys
combined = '\n'.join(path.read_text() for path in sorted(Path('Sources/KosaCore').glob('*.swift')))
for name in ['ReferenceWaveformLoader.swift', 'SetlistWaveformCache.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Scripts/setlist-waveform-regression.swift').read_text()
Path(sys.argv[1], 'SetlistWaveformTests.swift').write_text(combined)
PY
swiftc -parse-as-library -swift-version 5 "$test_directory/SetlistWaveformTests.swift" -o "$test_directory/SetlistWaveformTests"
"$test_directory/SetlistWaveformTests" "$test_directory"
