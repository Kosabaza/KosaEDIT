#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
if [[ "${1:-}" == "--validated" ]]; then
  python3 Scripts/release-gate.py verify
else
  zsh Scripts/release-gate.sh
fi
# All bundled deliverables are required. Never silently ship a stale/partial app.
for required in output/pdf/KosaEdit-{Manual,Companion,Changelog}-{PL,EN}.pdf \
  output/companion/companion-module-kosaedit-control-0.4.1.tgz \
  Vendor/FFmpeg/bin/{ffmpeg,ffprobe,COPYING.LGPLv2.1} \
  Vendor/FFmpeg/ffmpeg-9.0.2.tar.xz; do
  [[ -f "$required" ]] || { print -u2 "Required resource missing: $required"; exit 1; }
done
swift build --cache-path .build/cache -c release
python3 Scripts/release-gate.py verify
stage=$(mktemp -d "$PWD/build/.KosaEdit-stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app_dir="$stage/KosaEdit.app"
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources/Manuals" "$app_dir/Contents/Resources/Companion" "$app_dir/Contents/Resources/MediaTools"
cp .build/release/KosaEdit "$app_dir/Contents/MacOS/KosaEdit"
cp Scripts/Info.plist "$app_dir/Contents/Info.plist"
cp Sources/KosaEdit/Resources/KosaEditIcon.icns "$app_dir/Contents/Resources/KosaEditIcon.icns"
for resource_bundle in .build/release/*.bundle; do
  [[ -d "$resource_bundle" ]] && cp -R "$resource_bundle" "$app_dir/Contents/Resources/"
done
[[ -d "$app_dir/Contents/Resources/KosaEdit_KosaEdit.bundle" ]] || { print -u2 'Application resource bundle missing'; exit 1; }
for localization in Sources/KosaEdit/Resources/*.lproj; do
  [[ -d "$localization" ]] && cp -R "$localization" "$app_dir/Contents/Resources/"
done
cp output/pdf/KosaEdit-{Manual,Companion,Changelog}-{PL,EN}.pdf "$app_dir/Contents/Resources/Manuals/"
cp output/companion/companion-module-kosaedit-control-0.4.1.tgz "$app_dir/Contents/Resources/Companion/"
cp Integrations/Companion/companion-module-kosaedit-control/README.md "$app_dir/Contents/Resources/Companion/README.md"
cp Vendor/FFmpeg/bin/{ffmpeg,ffprobe,COPYING.LGPLv2.1} "$app_dir/Contents/Resources/MediaTools/"
cp Vendor/FFmpeg/README.md "$app_dir/Contents/Resources/MediaTools/SOURCE-AND-BUILD.md"
cp Vendor/FFmpeg/ffmpeg-9.0.2.tar.xz Scripts/build-media-tools.sh "$app_dir/Contents/Resources/MediaTools/"
codesign --force --sign - "$app_dir/Contents/Resources/MediaTools/ffmpeg"
codesign --force --sign - "$app_dir/Contents/Resources/MediaTools/ffprobe"
python3 - "$app_dir" <<'PY'
from pathlib import Path
import hashlib, json, plistlib, sys
root=Path(sys.argv[1]); info=plistlib.loads((root/'Contents/Info.plist').read_bytes())
files={str(p.relative_to(root)):hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(root.rglob('*')) if p.is_file() and 'MacOS' not in p.relative_to(root).parts}
(root/'Contents/Resources/package-content.json').write_text(json.dumps({'version':info['CFBundleShortVersionString'],'build':info['CFBundleVersion'],'files':files},indent=2,sort_keys=True))
PY
codesign --force --sign - "$app_dir"
codesign --verify --deep --strict "$app_dir"
python3 Scripts/release-gate.py verify
# Publish only a completely assembled and signed bundle; retain the previous
# build for rollback. The working application is never launched by this script.
[[ ! -d build/KosaEdit.previous.app ]] || mv build/KosaEdit.previous.app "$stage/previous.app"
[[ ! -d build/KosaEdit.app ]] || mv build/KosaEdit.app build/KosaEdit.previous.app
if ! mv "$app_dir" build/KosaEdit.app; then
  [[ ! -d build/KosaEdit.previous.app ]] || mv build/KosaEdit.previous.app build/KosaEdit.app
  exit 1
fi
print "$PWD/build/KosaEdit.app"
