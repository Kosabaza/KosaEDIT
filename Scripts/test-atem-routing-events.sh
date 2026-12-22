#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-atem-events.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
clang++ -std=c++17 -O2 Scripts/atem-routing-event-regression.cpp -framework CoreFoundation -o "$test_directory/ATEMRoutingEvents"
"$test_directory/ATEMRoutingEvents"
