#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-remote-encoder.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
cat Sources/KosaEdit/RemoteStateEncoder.swift Scripts/remote-state-encoder-regression.swift > "$test_directory/RemoteEncoderTests.swift"
swiftc -parse-as-library -swift-version 5 -O "$test_directory/RemoteEncoderTests.swift" -o "$test_directory/RemoteEncoderTests"
"$test_directory/RemoteEncoderTests"
