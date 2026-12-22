#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
validation_dir=$(mktemp -d "${TMPDIR:-/tmp}/kosa-release-gate.XXXXXX")
trap 'rm -rf "$validation_dir"' EXIT
mkdir -p build/validation
validation_log="$PWD/build/validation/release-$(date +%Y%m%d-%H%M%S).log"
python3 Scripts/sync-localizations.py
zsh Scripts/build-icon.sh > "$validation_dir/icon.log" 2>&1
python3 Scripts/release-gate.py begin "$validation_dir/inputs.json"
if ! zsh Scripts/test.sh > "$validation_log" 2>&1; then
  tail -80 "$validation_log"
  print -u2 "Release checks failed: $validation_log"
  exit 1
fi
python3 Scripts/release-gate.py finish "$validation_dir/inputs.json" "$validation_log"
tail -10 "$validation_log"
print "Release checks passed: $validation_log"
