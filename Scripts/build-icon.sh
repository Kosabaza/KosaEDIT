#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"

# macOS icon export only: the design master is generated from the user's logo.
source_icon="$PWD/Assets/AppIcon/KosaEdit-icon-3d.png"
icon_destination="$PWD/Sources/KosaEdit/Resources/KosaEditIcon.icns"
icon_work=$(mktemp -d "${TMPDIR:-/tmp}/kosa-icon.XXXXXX")
trap 'rm -rf "$icon_work"' EXIT
icon_set="$icon_work/KosaEditIcon.iconset"
mkdir -p "$icon_set"
for points in 16 32 128 256 512; do
  sips -z "$points" "$points" "$source_icon" --out "$icon_set/icon_${points}x${points}.png" >/dev/null
  retina_pixels=$((points * 2))
  sips -z "$retina_pixels" "$retina_pixels" "$source_icon" --out "$icon_set/icon_${points}x${points}@2x.png" >/dev/null
done
iconutil -c icns "$icon_set" -o "$icon_destination"
printf '%s\n' "$icon_destination"
