#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-operator-view.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
swiftc -parse-as-library -swift-version 5 Scripts/operator-view-regression.swift -o "$test_directory/OperatorViewTests"
"$test_directory/OperatorViewTests" Sources/KosaEdit/Resources/operator.html "${1:-docs/qa/2026-10-14-v0.8.5}"
