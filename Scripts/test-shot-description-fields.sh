#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-description-fields.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import sys, plistlib, uuid
out=Path(sys.argv[1])
combined='\n'.join(p.read_text() for p in sorted(Path('Sources/KosaCore').glob('*.swift')))
theme=Path('Sources/KosaEdit/MainView.swift').read_text().split('struct Pill:')[0]
combined+='\n'+theme
quick=Path('Sources/KosaEdit/ShotTitleField.swift').read_text()
combined+='\n'+quick[quick.index('/// A local draft commits once'):]
popover=Path('Sources/KosaEdit/TimelineQuickShotEditor.swift').read_text()
combined+='\n'+popover[popover.index('struct TimelineQuickShotTextField:'):popover.index('/// The overview is a painted aggregate')]
for name in ['ShotDescriptionListsView.swift','ShotDescriptionField.swift']:
    combined+='\n'+Path('Sources/KosaEdit',name).read_text()
# The field now embeds the production search/composer. This draft-only fixture
# deliberately omits the timeline popover presenter and its live AppStore hooks.
palette=Path('Sources/KosaEdit/ShotDescriptionPalette.swift').read_text()
combined+='\n'+palette[:palette.index('@MainActor final class ShotDescriptionPalettePresenter:')]
combined+='\n'+palette[palette.index('struct ShotDescriptionPaletteContent:'):]
for name in ['ShotDescriptionDraftComposer.swift','ShotDescriptionTextEditor.swift']:
    combined+='\n'+Path('Sources/KosaEdit',name).read_text()
combined+='\n'+Path('Scripts/shot-description-fields-regression.swift').read_text()
combined=combined.replace('import KosaCore\n','')
(out/'DescriptionFields.swift').write_text(combined)
contents=out/'DescriptionFields.app'/'Contents'
(contents/'MacOS').mkdir(parents=True)
with (contents/'Info.plist').open('wb') as stream:
    plistlib.dump({'CFBundleIdentifier':'pl.kosa.KosaEdit.tests.DescriptionFields.'+uuid.uuid4().hex,
                  'CFBundleExecutable':'DescriptionFields','CFBundlePackageType':'APPL'},stream)
PY
swiftc -parse-as-library -swift-version 5 -module-cache-path "$test_directory/ModuleCache" "$test_directory/DescriptionFields.swift" -o "$test_directory/DescriptionFields.app/Contents/MacOS/DescriptionFields"
"$test_directory/DescriptionFields.app/Contents/MacOS/DescriptionFields"
