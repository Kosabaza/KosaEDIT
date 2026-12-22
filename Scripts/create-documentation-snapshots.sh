#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
snapshot_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-documentation.XXXXXX")
trap 'rm -rf "$snapshot_directory"' EXIT
python3 - "$snapshot_directory" <<'PY'
from pathlib import Path
import sys,uuid,plistlib,shutil
destination=Path(sys.argv[1])
combined='\n'.join(p.read_text() for p in sorted(Path('Sources/KosaCore').glob('*.swift')))
conductor=Path('Sources/KosaEdit/Conductor.swift').read_text()
combined+='\n'+conductor[conductor.index('struct ConductorUpdate {'):conductor.index('/// The show clock')]
combined+='\n'+Path('Sources/KosaHardware/CaptureRecording.swift').read_text().split('/// Original samples')[0]
excluded={'KosaEditApp.swift','Conductor.swift','RemoteControl.swift'}
for p in sorted(Path('Sources/KosaEdit').glob('*.swift')):
    if p.name not in excluded: combined+='\n'+p.read_text()
fakes=Path('Scripts/appstore-regression.swift').read_text()
combined+='\n'+fakes[:fakes.index('private struct AppStoreTestFailure:')]
combined+='\nextension CaptureBackend { var rawValue: String { self == .deckLink ? "DeckLink" : "AVFoundation" } }\nextension CaptureConnection: CaseIterable, Identifiable { static var allCases: [Self] { [.sdi, .hdmi] }; var id: String { label }; var label: String { self == .sdi ? "SDI" : "HDMI" } }\n'
combined+='\n'+Path('Scripts/documentation-snapshots.swift').read_text()
combined=combined.replace('import KosaCore\n','').replace('import KosaHardware\n','')
(destination/'Snapshots.swift').write_text(combined)
contents=destination/'Snapshots.app'/'Contents';(contents/'MacOS').mkdir(parents=True)
resources=contents/'Resources'/'KosaEdit_KosaEdit.bundle'/'Resources';resources.mkdir(parents=True)
for language in ['en','pl']:shutil.copyfile(Path('Sources/KosaEdit/Resources')/(language+'.json'),resources/(language+'.json'))
with (resources.parent/'Info.plist').open('wb') as out:plistlib.dump({'CFBundleIdentifier':'pl.kosa.KosaEdit.tests.DocumentResources','CFBundlePackageType':'BNDL'},out)
with (contents/'Info.plist').open('wb') as out:plistlib.dump({'CFBundleIdentifier':'pl.kosa.KosaEdit.tests.Documentation.'+uuid.uuid4().hex,'CFBundleExecutable':'Snapshots','CFBundlePackageType':'APPL'},out)
PY
swiftc -parse-as-library -swift-version 5 -module-cache-path "$snapshot_directory/ModuleCache" "$snapshot_directory/Snapshots.swift" -o "$snapshot_directory/Snapshots.app/Contents/MacOS/Snapshots"
"$snapshot_directory/Snapshots.app/Contents/MacOS/Snapshots"
