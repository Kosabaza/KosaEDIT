#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-module-performance.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory/Modules.swift" "${KOSA_MODULE_SOURCE_DIRECTORY:-Sources/KosaEdit}" <<'PY'
from pathlib import Path
import sys
root=Path(sys.argv[2])
paths=sorted(Path('Sources/KosaCore').glob('*.swift'))
combined='\n'.join(p.read_text() for p in paths)
main=Path('Sources/KosaEdit/MainView.swift').read_text()
combined+='\n'+main[:main.index('struct Pill:')]
for name in ['ProjectPresentationCache.swift','PlaybackState.swift','MonitorViewConfiguration.swift','ClockDisplay.swift']:
 combined+='\n'+Path('Sources/KosaEdit',name).read_text()
for name in ['CueProgressView.swift','OperatorDisplay.swift']:
 text=(root/name).read_text()
 if name == 'OperatorDisplay.swift': text=text.replace('Timecode.format(', 'ModulePerformanceProbe.format(')
 combined+='\n'+text
combined+='\n'+Path('Scripts/operator-module-performance.swift').read_text()
Path(sys.argv[1]).write_text(combined.replace('import KosaCore\n','').replace('import KosaHardware\n',''))
PY
bundle="$test_directory/Modules.app"
mkdir -p "$bundle/Contents/MacOS"
python3 - "$bundle/Contents/Info.plist" <<'PY'
import plistlib, sys, uuid
with open(sys.argv[1], 'wb') as destination:
 plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.ModulesPerformance.' + uuid.uuid4().hex,
               'CFBundleExecutable': 'Modules', 'CFBundlePackageType': 'APPL'}, destination)
PY
swiftc -O -parse-as-library -swift-version 5 "$test_directory/Modules.swift" -o "$bundle/Contents/MacOS/Modules"
"$bundle/Contents/MacOS/Modules"
