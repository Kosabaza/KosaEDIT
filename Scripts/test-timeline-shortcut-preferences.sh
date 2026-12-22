#!/bin/zsh
set -euo pipefail
export DEVELOPER_DIR=/Library/Developer/CommandLineTools
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-shortcut-preferences.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import plistlib
import sys
import uuid

destination = Path(sys.argv[1])
views = Path('Sources/KosaEdit/TimelinePreferencesView.swift').read_text()
views = views[views.index('private struct TimelineShortcutPreferences:'):views.index('private struct DescriptionKeyboardPreferences:')]
# Hidden SwiftUI button accessibility is unavailable in this offscreen host.
# Capture the existing production closures and disabled value in this generated
# fixture only; the wrapper still renders and forwards to SwiftUI.Button.
for label in ['Save', 'Default']:
    views = views.replace('Button(translate("' + label + '"))', 'ShortcutFixtureButton(translate("' + label + '"))')
views = views.replace('.disabled(error != nil)', '.shortcutFixtureDisabled(error != nil)')
combined = 'import SwiftUI\nimport AppKit\n'
combined += Path('Sources/KosaEdit/UserPreferences.swift').read_text()
combined += '\nenum Theme { static let muted = Color.secondary }\n' + views
combined += '\n' + Path('Scripts/timeline-shortcut-preferences-regression.swift').read_text()
(destination / 'ShortcutPreferences.swift').write_text(combined)
contents = destination / 'ShortcutPreferencesTests.app' / 'Contents'
(contents / 'MacOS').mkdir(parents=True)
with (contents / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.ShortcutPreferences.' + uuid.uuid4().hex,
                  'CFBundleExecutable': 'ShortcutPreferencesTests', 'CFBundlePackageType': 'APPL'}, output)
PY
swiftc -parse-as-library -swift-version 5 -module-cache-path "$test_directory/ModuleCache" \
  "$test_directory/ShortcutPreferences.swift" -o "$test_directory/ShortcutPreferencesTests.app/Contents/MacOS/ShortcutPreferencesTests"
"$test_directory/ShortcutPreferencesTests.app/Contents/MacOS/ShortcutPreferencesTests"
