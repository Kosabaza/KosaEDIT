#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
# Executes actual OSC parsing code only. No application, server, MIDI or audio
# endpoints are started by this harness.
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-remote-parser.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import sys
destination = Path(sys.argv[1])
combined = '\n'.join(path.read_text() for path in sorted(Path('Sources/KosaCore').glob('*.swift')))
combined += '\n' + Path('Sources/KosaEdit/AppResources.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/CompanionFeedback.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/RemoteControl.swift').read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Scripts/remote-parser-regression.swift').read_text()
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
(destination / 'RemoteParserTests.swift').write_text(combined)
PY
swiftc -parse-as-library -swift-version 5 "$test_directory/RemoteParserTests.swift" -o "$test_directory/RemoteParserTests"
"$test_directory/RemoteParserTests"
