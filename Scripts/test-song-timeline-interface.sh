#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-song-timeline-native.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import sys
script = Path('Scripts/test-user-interface.sh').read_text()
preparation = script.split("<<'PY'\n", 1)[1].split('\nPY\n', 1)[0]
exec(compile(preparation, 'test-user-interface fixture preparation', 'exec'))
original = Path('Scripts/user-interface-regression.swift').read_text()
replacement = original[:original.index('/// Production native views')] + Path('Scripts/song-timeline-focus-main.swift').read_text()
combined = combined.replace(original, replacement)
(destination / 'UserInterfaceTests.swift').write_text(combined)
PY
swiftc -parse-as-library -O -swift-version 5 -module-cache-path "$test_directory/ModuleCache" \
  "$test_directory/UserInterfaceTests.swift" -o "$test_directory/UserInterfaceTests.app/Contents/MacOS/UserInterfaceTests"
"$test_directory/UserInterfaceTests.app/Contents/MacOS/UserInterfaceTests"
