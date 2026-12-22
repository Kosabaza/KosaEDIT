"""Snapshot shared fixtures once, then compare only the owned timeline sources."""
from pathlib import Path
import hashlib
import json
import plistlib
import shutil
import sys

sys.path.insert(0, str(Path.cwd()))

destination = Path(sys.argv[1]).resolve()
destination.mkdir(parents=True, exist_ok=True)
script = Path('Scripts/test-user-interface.sh').read_text()
preparation = script.split("<<'PY'\n", 1)[1].split('\nPY\n', 1)[0]
exec(compile(preparation, 'inert native fixture preparation', 'exec'))
original = Path('Scripts/user-interface-regression.swift').read_text()
combined = combined.replace(original, original[:original.index('/// Production native views')] + Path('Scripts/timeline-deep-performance.swift').read_text())
names = ['CameraTimelineView.swift', 'SmoothTimelineScrollView.swift', 'TimelineRenderCache.swift', 'TimelineViewport.swift']
baseline = Path('docs/qa/2026-10-16-performance/timeline/before-sources')
sha = lambda value: hashlib.sha256(value).hexdigest()
source_hashes = {}
for mode in ['before', 'after']:
    current = combined
    source_hashes[mode] = {}
    for name in names:
        after = Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
        selected = (baseline / name).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '') if mode == 'before' else after
        current = current.replace(after, selected)
        source_hashes[mode][name] = sha(selected.encode())
    marker = 'struct CameraTimelineView: View {'
    start = current.index(marker)
    boundary = current.index('private final class TimelineOverviewDrawingCache', start)
    camera = current[start:boundary]
    if '    private var surface: some View {' in camera:
        camera = camera.replace('    private var surface: some View {\n',
            '    private var surface: some View {\n        TimelineDeepProbe.surfaces += 1\n        return ', 1)
    else:
        camera = camera.replace('    var body: some View {\n',
            '    var body: some View {\n        let _ = { TimelineDeepProbe.surfaces += 1 }()\n', 1)
    camera = camera.replace('    private func tracks(_ viewport: TimelineViewport) -> some View {\n',
        '    private func tracks(_ viewport: TimelineViewport) -> some View {\n        TimelineDeepProbe.roots += 1\n', 1)
    current = current[:start] + camera + current[boundary:]
    current = current.replace('    func updateNSView(_ view: NSView, context: Context) {\n        let coordinator = context.coordinator',
        '    func updateNSView(_ view: NSView, context: Context) {\n        TimelineDeepProbe.bridges += 1\n        let coordinator = context.coordinator', 1)
    current = current.replace('        "\\(sourceID.map(String.init) ?? "route")-\\(route.kind.rawValue)-\\(route.index)"',
        '        TimelineDeepProbe.laneKeys += 1\n        return "\\(sourceID.map(String.init) ?? "route")-\\(route.kind.rawValue)-\\(route.index)"', 1)
    # Both variants use identical render instrumentation and shared adapters.
    current = current.replace('timeline.tile()', 'TimelineDeepProbe.tiles += 1; timeline.tile()')
    current = current.replace('Canvas { context, size in', 'Canvas { context, size in TimelineDeepProbe.canvases += 1;')
    (destination / (mode + '.swift')).write_text(current)
    app = destination / (mode + '.app')
    shutil.copytree(destination / 'UserInterfaceTests.app', app)
    info = app / 'Contents/Info.plist'
    fields = plistlib.loads(info.read_bytes())
    fields['CFBundleExecutable'] = 'TimelineDeepTests'
    fields['CFBundleIdentifier'] += '.' + mode
    info.write_bytes(plistlib.dumps(fields))
(destination / 'source-snapshot.json').write_text(json.dumps({'timeline': source_hashes, 'sharedFixtureSHA256': sha(combined.encode())}, indent=2) + '\n')
print(destination)
