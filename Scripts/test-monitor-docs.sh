#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
monitor_docs_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-monitor-docs.XXXXXX")
trap 'rm -rf "$monitor_docs_directory"' EXIT
python3 - "$monitor_docs_directory" <<'PY'
from pathlib import Path
import sys
script = Path('Scripts/test-user-interface.sh').read_text()
generator = script.split("<<'PY'\n", 1)[1].split('\nPY\n', 1)[0]
begin = generator.index('interface_source =')
end = generator.index('for integration_source', begin)
replacement = """combined += '\\n' + Path('Scripts/user-interface-regression.swift').read_text().split('/// Production native views')[0]
combined += '\\n' + Path('Scripts/monitor-docs-main.swift').read_text()
combined += '\\n' + main[main.index('struct Pill:'):main.index('struct MainView:')]
for monitor_source in ['DirectorView.swift', 'MonitorSettingsView.swift']:
    combined += '\\n' + Path('Sources/KosaEdit', monitor_source).read_text().replace('import KosaCore\\n', '')
"""
generator = generator[:begin] + replacement + generator[end:]
exec(compile(generator, 'monitor-documentation-source-generator', 'exec'))
PY
swiftc -parse-as-library -O -swift-version 5 -module-cache-path "$monitor_docs_directory/ModuleCache" "$monitor_docs_directory/UserInterfaceTests.swift" -o "$monitor_docs_directory/UserInterfaceTests.app/Contents/MacOS/UserInterfaceTests"
"$monitor_docs_directory/UserInterfaceTests.app/Contents/MacOS/UserInterfaceTests"
