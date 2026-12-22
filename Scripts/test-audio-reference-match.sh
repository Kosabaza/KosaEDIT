#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-audio-match.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory/AudioMatchTests.swift" <<'PY'
from pathlib import Path
import sys
paths = sorted(Path('Sources/KosaCore').glob('*.swift'))
paths += [Path('Sources/KosaEdit/MediaInspector.swift'), Path('Sources/KosaEdit/AudioReferenceMatchDecoder.swift'), Path('Scripts/audio-reference-match-regression.swift')]
Path(sys.argv[1]).write_text('\n'.join(path.read_text().replace('import KosaCore\n', '') for path in paths))
PY
swiftc -O -parse-as-library -swift-version 5 "$test_directory/AudioMatchTests.swift" -o "$test_directory/AudioMatchTests"
if [[ "${KOSA_MATCH_QA_MEASURE:-0}" == 1 ]]; then
  /usr/bin/time -l "$test_directory/AudioMatchTests" "$@"
else
  "$test_directory/AudioMatchTests" "$@"
fi
