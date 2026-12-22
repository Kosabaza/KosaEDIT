#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-timeline-performance.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import os, sys
script = Path('Scripts/test-user-interface.sh').read_text()
preparation = script.split("<<'PY'\n", 1)[1].split('\nPY\n', 1)[0]
exec(compile(preparation, 'test-user-interface fixture preparation', 'exec'))
if 'struct CueProgressView:' not in combined and Path('Sources/KosaEdit/CueProgressView.swift').exists():
    combined += '\n' + Path('Sources/KosaEdit/CueProgressView.swift').read_text().replace('import KosaCore\n', '')
original = Path('Scripts/user-interface-regression.swift').read_text()
combined = combined.replace(original, original[:original.index('/// Production native views')] + Path('Scripts/timeline-performance-v097.swift').read_text())
baseline = os.environ.get('KOSA_TIMELINE_BASELINE_DIRECTORY')
if baseline:
    for name in ['CameraTimelineView.swift', 'SmoothTimelineScrollView.swift', 'TimelineRenderCache.swift', 'TimelineViewport.swift']:
        current = Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
        old = Path(baseline, name).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
        combined = combined.replace(current, old)
    combined = combined.replace('magnet: true, playheadSnap: true, selectedShotID: nil, canEdit: true,\n              language: "en", translations: 0,',
        'magnet: true, playheadSnap: true, selectedShotID: nil, activeShotIDs: [], canEdit: true,\n              language: "en", translations: [:],')
if baseline:
    combined += '\n@MainActor func runTimelineActivityV097Regression(check: (String, Bool) -> Void) {}\n'
else:
    combined += '\n' + Path('Scripts/timeline-activity-v097-regression.swift').read_text()
combined = combined.replace('    private func tracks(_ viewport: TimelineViewport) -> some View {',
    '    private func tracks(_ viewport: TimelineViewport) -> some View {\n        TimelinePerformanceProbe.trackRoots += 1')
combined = combined.replace('func updateState(_ data: Data) { stateLock.withLock { stateData = data; stateWasOnMain = Thread.isMainThread } }',
    'func updateState(_ data: Data) { stateLock.withLock { stateData = data; stateWasOnMain = Thread.isMainThread }; TimelineRemoteBridge.shared.deliver(data) }')
http = Path('Sources/KosaEdit/RemoteControl.swift').read_text().split('final class OSCReceiver')[0].replace('import KosaCore\n', '').replace('final class RemoteServer {', 'final class TimelineHTTPProbeServer {')
http = http.replace('listener.newConnectionHandler = { [weak self] connection in',
    'listener.newConnectionHandler = { [weak self] connection in\n            guard case .hostPort(let peer, _) = connection.endpoint, peer == .ipv4(IPv4Address("127.0.0.1")!) || peer == .ipv6(IPv6Address("::1")!) else { connection.cancel(); return }')
combined += '\n' + http + '\n' + Path('Sources/KosaEdit/CompanionFeedback.swift').read_text()
(destination / 'UserInterfaceTests.swift').write_text(combined)
PY
swiftc -parse-as-library -O -swift-version 5 -module-cache-path "$test_directory/ModuleCache" \
  "$test_directory/UserInterfaceTests.swift" -o "$test_directory/UserInterfaceTests.app/Contents/MacOS/UserInterfaceTests"
"$test_directory/UserInterfaceTests.app/Contents/MacOS/UserInterfaceTests"
