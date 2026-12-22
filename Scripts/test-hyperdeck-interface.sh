#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-hyperdeck.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import sys
out = Path(sys.argv[1])
parts = [p.read_text() for p in sorted(Path('Sources/KosaCore').glob('*.swift'))]
for name in ['Sources/KosaHardware/HyperDeckClient.swift', 'Sources/KosaEdit/HyperDeckStore.swift', 'Sources/KosaEdit/HyperDeckSettingsView.swift']:
    parts.append(Path(name).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', ''))
fake = Path('Tests/KosaCoreTests/HyperDeckClientTests.swift').read_text()
parts.append(fake[fake.index('private final class LoopbackHyperDeck:'):fake.index('private func waitForHyperDeck(')].replace('private final class LoopbackHyperDeck:', 'final class LoopbackHyperDeck:'))
parts.append(Path('Scripts/hyperdeck-interface-regression.swift').read_text())
(out / 'HyperDeckInterface.swift').write_text('\n'.join(parts))
PY
swiftc -parse-as-library -swift-version 5 -module-cache-path "$test_directory/ModuleCache" "$test_directory/HyperDeckInterface.swift" -o "$test_directory/HyperDeckInterface"
"$test_directory/HyperDeckInterface"
