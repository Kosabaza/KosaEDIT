#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-wav-ltc-tests.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import sys
destination = Path(sys.argv[1])
files = sorted(Path('Sources/KosaCore').glob('*.swift'))
files += [Path('Sources/KosaHardware/LTCDecoder.swift'), Path('Sources/KosaEdit/WAVLTCFileScanner.swift'), Path('Scripts/wav-ltc-file-regression.swift')]
combined = '\n'.join(f.read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '') for f in files)
(destination / 'WAVLTCFileTests.swift').write_text(combined)
PY
swiftc -parse-as-library -O -swift-version 5 "$test_directory/WAVLTCFileTests.swift" -o "$test_directory/WAVLTCFileTests" -framework AVFoundation
"$test_directory/WAVLTCFileTests"
