#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
monitor_test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-monitor-configuration.XXXXXX")
trap 'rm -rf "$monitor_test_directory"' EXIT
swiftc -parse-as-library -swift-version 5 Sources/KosaEdit/MonitorViewConfiguration.swift Scripts/monitor-configuration-regression.swift -o "$monitor_test_directory/MonitorConfigurationTests"
"$monitor_test_directory/MonitorConfigurationTests"
