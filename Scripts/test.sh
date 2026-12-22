#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
python3 Scripts/sync-localizations.py --check
python3 Scripts/test-release-proof.py
developer_dir=${DEVELOPER_DIR:-$(xcode-select -p)}
framework_dir="$developer_dir/Library/Developer/Frameworks"
interop_dir="$developer_dir/Library/Developer/usr/lib"
if [[ -d "$framework_dir/Testing.framework" && -f "$interop_dir/lib_TestingInterop.dylib" ]]; then
  swift test --cache-path .build/cache --disable-xctest \
    -Xswiftc -F -Xswiftc "$framework_dir" \
    -Xlinker -rpath -Xlinker "$framework_dir" \
    -Xlinker -rpath -Xlinker "$interop_dir"
else
  swift test --cache-path .build/cache --disable-xctest
fi
# Stable regression suites. Baseline-comparison scripts requiring external
# directories are deliberately separate from the reproducible release gate.
suites=(
  conductor appstore playback remote-parser remote-state-encoder media wav-ltc-files
  capture-recording timeline-edit-plan timeline-render-cache timeline-host waveform
  capture-preview workspace panel-layout workspace-host timeline-keyboard timeline-shortcut-preferences camera-choice
  user-interface timeline-mouse-routing timeline-scroll-crash timeline-multiselect-ui
  shot-title-cue source-name-editor monitor-configuration project-configuration
  operator-view operator-network reference-audio trusted-media-tools
  shot-description-fields shot-description-cue description-workflow-ui
  hyperdeck-interface audio-match-preview audio-reference-match audio-output-devices
  setlist-waveforms song-timeline-interface status-panels monitor-layout workspace-v095-native
  atem-bridge-poll atem-metadata-callbacks atem-routing-events atem-snapshot-performance
  clock-performance conductor-publish-performance interface-isolation-performance
  operator-module-performance timeline-performance-v097 network-access
  api companion-module
)
start_suite="${2:-}"
if [[ -n "${1:-}" && "${1:-}" != "--from" ]]; then print -u2 'Use --from <suite> only for development checks'; exit 2; fi
if [[ "${1:-}" == "--from" && ( -z "$start_suite" || ${suites[(Ie)$start_suite]} == 0 ) ]]; then print -u2 'Unknown starting suite'; exit 2; fi
started=0
for suite in $suites; do
  if [[ -z "$start_suite" || "$suite" == "$start_suite" ]]; then started=1; fi
  (( started )) || continue
  print "Running $suite"
  zsh "Scripts/test-$suite.sh"
done
