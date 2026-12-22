#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-interface-isolation.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory/Interface.swift" "${KOSA_INTERFACE_SOURCE_DIRECTORY:-Sources/KosaEdit}" <<'PY'
from pathlib import Path
import sys
root = Path(sys.argv[2])
combined = '\n'.join(p.read_text() for p in sorted(Path('Sources/KosaCore').glob('*.swift')))
main = Path('Sources/KosaEdit/MainView.swift').read_text()
combined += '\n' + main[:main.index('struct Pill:')]
source = (root / 'SourceNameEditingView.swift').read_text().split('/// Recording reads only')[0]
# Instrument only the isolated fixture, never the running application.
marker = 'private struct SourceNameEditor:' if 'private struct SourceNameEditor:' in source else 'struct SourceNameLabel:'
head, tail = source.split(marker, 1)
tail = tail.replace('var body: some View {', 'var body: some View {\n        let _ = InterfaceProbe.cameraBodies += 1', 1)
combined += '\n' + head + marker + tail
layout = (root / 'WorkspaceLayout.swift').read_text()
combined += '\n' + layout[layout.index('struct SetlistPanelView:'):layout.index('struct SourcesPanelView:')]
helpers = Path('Sources/KosaEdit/SetlistEditorView.swift').read_text()
combined += '\n' + helpers[:helpers.index('struct SetlistEditorView:')]
combined += '\n' + Path('Scripts/interface-isolation-performance.swift').read_text()
Path(sys.argv[1]).write_text(combined.replace('import KosaCore\n', '').replace('import KosaHardware\n', ''))
PY
swiftc -O -parse-as-library -swift-version 5 "$test_directory/Interface.swift" -o "$test_directory/Interface"
"$test_directory/Interface"
