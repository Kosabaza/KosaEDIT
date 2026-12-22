#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-media.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory/MediaTests.swift" <<'PY'
from pathlib import Path
import sys
paths = sorted(Path('Sources/KosaCore').glob('*.swift'))
paths += [Path('Sources/KosaEdit/MediaInspector.swift'), Path('Scripts/media-inspection-regression.swift')]
Path(sys.argv[1]).write_text('\n'.join(path.read_text().replace('import KosaCore\n', '') for path in paths))
PY
swiftc -parse-as-library -swift-version 5 "$test_directory/MediaTests.swift" -o "$test_directory/MediaTests"
"$test_directory/MediaTests" "$@"
