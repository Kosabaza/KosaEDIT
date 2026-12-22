#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-user-interface.XXXXXX")
if [[ "${KOSA_TIMELINE_MOUSE_KEEP:-0}" != "1" ]]; then
  trap 'rm -rf "$test_directory"' EXIT
fi
python3 - "$test_directory" <<'PY'
from pathlib import Path
import plistlib
import shutil
import sys
import uuid
import os

destination = Path(sys.argv[1])
combined = '\n'.join(p.read_text() for p in sorted(Path('Sources/KosaCore').glob('*.swift')))
conductor = Path('Sources/KosaEdit/Conductor.swift').read_text()
for configuration_source in ['ProjectApplicationConfiguration.swift', 'SourceNaming.swift']:
    combined += '\n' + Path('Sources/KosaEdit', configuration_source).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
combined += '\n' + Path('Sources/KosaEdit/ReferenceAudioPlayback.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/ReferenceAudioControls.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/SourceNameEditingView.swift').read_text()
combined += '\n' + conductor[conductor.index('struct ConductorUpdate {'):conductor.index('/// The show clock')]
combined += '\n' + Path('Sources/KosaHardware/CaptureRecording.swift').read_text().split('/// Original samples')[0]
for name in ['AppResources.swift', 'ProjectPresentationCache.swift', 'PlaybackState.swift', 'RemoteStateEncoder.swift', 'LivePreviewState.swift', 'UserPreferences.swift', 'AppStore.swift', 'AppStore+Setlist.swift', 'ReferenceWaveformLoader.swift', 'MediaInspector.swift', 'ReferenceMediaStore.swift', 'SourceRemoval.swift', 'WorkspaceModel.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
combined += '\n' + Path('Sources/KosaEdit/MarkerEditor.swift').read_text().split('struct MarkerEditorView:')[0].replace('import KosaCore\n', '')
main = Path('Sources/KosaEdit/MainView.swift').read_text()
combined += '\n' + main[:main.index('struct Pill:')].replace('import KosaCore\n', '')
combined += '\n' + main[main.index('struct TimecodeField:'):].replace('import KosaCore\n', '')
style = Path('Sources/KosaEdit/ReferenceMediaPanelView.swift').read_text()
combined += '\n' + style[style.index('struct DockPanelActionStyle:'):]
for name in ['TimelineViewport.swift', 'TimelineRenderCache.swift', 'TimelineDragPlan.swift', 'SmoothTimelineScrollView.swift', 'CameraTimelineView.swift', 'TimelineKeyboardNavigation.swift', 'CueListView.swift', 'ClockDisplay.swift', 'MainControlsView.swift', 'ReferencePreviewView.swift', 'UserPreferencesView.swift', 'SetlistEditorView.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
settings = Path('Sources/KosaEdit/SettingsView.swift').read_text()
combined += '\n' + settings[settings.index('struct SongNameSettingsField: View {'):]
fakes = Path('Scripts/appstore-regression.swift').read_text()
combined += '\n' + fakes[:fakes.index('private struct AppStoreTestFailure:')]
combined += '\n' + Path('Sources/KosaEdit/OperatorDisplay.swift').read_text().replace('import KosaCore\n', '')
combined += '\n' + Path('Scripts/operator-native-regression.swift').read_text()
combined += '\n' + Path('Scripts/song-timeline-interface-regression.swift').read_text()
interface_source = Path('Scripts/user-interface-regression.swift').read_text()
if os.environ.get('KOSA_TIMELINE_MOUSE_PROBE') == '1':
    combined += '\n' + interface_source[:interface_source.index('/// Production native views')]
    combined += '\n' + Path('Scripts/timeline-mouse-routing-main.swift').read_text()
else:
    combined += '\n' + interface_source
combined += '\n' + Path('Scripts/shot-duration-interface-regression.swift').read_text()
combined += '\n' + Path('Scripts/timeline-trim-interface-regression.swift').read_text()
combined += '\n' + Path('Scripts/timeline-edit-commands-interface-regression.swift').read_text()
combined += '\n' + Path('Scripts/quick-text-interface-regression.swift').read_text()
combined += '\n' + Path('Scripts/timeline-quick-edit-interface-regression.swift').read_text()
combined += '\n' + Path('Scripts/timeline-mouse-routing-regression.swift').read_text()
combined += '\n' + Path('Scripts/timeline-density-interface-regression.swift').read_text()
for integration_source in ['SettingsNavigation.swift', 'ShotEditorState.swift', 'TimelineEditingStore.swift', 'ProjectDocumentState.swift', 'ShotNameListsView.swift', 'ShotTitleField.swift', 'ShotEditorView.swift', 'InspectorView.swift', 'ProjectDocumentStatusView.swift', 'WindowChromeActionsView.swift']:
    combined += '\n' + Path('Sources/KosaEdit', integration_source).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
if os.environ.get('KOSA_TIMELINE_MOUSE_TRACE') == '1':
    combined = combined.replace('    override func mouseDown(with event: NSEvent) {\n        guard enabled else { return }', '    override func mouseDown(with event: NSEvent) {\n        print("MOUSE_TRACE native down enabled=\\(enabled)")\n        guard enabled else { return }')
    combined = combined.replace('    override func mouseDragged(with event: NSEvent) {\n        guard enabled, let origin', '    override func mouseDragged(with event: NSEvent) {\n        print("MOUSE_TRACE native drag origin=\\(String(describing: origin))")\n        guard enabled, let origin')
    combined = combined.replace('    private func beginDrag(_ kind: TimelineShotDragKind) {', '    private func beginDrag(_ kind: TimelineShotDragKind) {\n        print("MOUSE_TRACE begin \\(kind) edit=\\(store.canEdit)")')
    combined = combined.replace('    private func handle(_ event: NSEvent) -> NSEvent? {\n', '    private func handle(_ event: NSEvent) -> NSEvent? {\n        if [.keyDown, .keyUp].contains(event.type) { print("HANDLE_TRACE type=\\(event.type) code=\\(event.keyCode) chars=\\(event.characters ?? "") modifiers=\\(event.modifierFlags.rawValue) repeat=\\(event.isARepeat) key=\\(window?.isKeyWindow ?? false) selfFocus=\\(window?.firstResponder === self)") }\n')
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
(destination / 'UserInterfaceTests.swift').write_text(combined)
contents = destination / 'UserInterfaceTests.app' / 'Contents'
(contents / 'MacOS').mkdir(parents=True)
resources = contents / 'Resources' / 'KosaEdit_KosaEdit.bundle' / 'Resources'
resources.mkdir(parents=True)
for language in ['en', 'pl']:
    shutil.copyfile(Path('Sources/KosaEdit/Resources', language + '.json'), resources / (language + '.json'))
with (resources.parent / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.InterfaceResources', 'CFBundlePackageType': 'BNDL'}, output)
with (contents / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.UserInterface.' + uuid.uuid4().hex,
                  'CFBundleName': 'KosaEdit Mouse QA' if os.environ.get('KOSA_TIMELINE_MOUSE_PROBE') == '1' else 'KosaEdit UI QA',
                  'CFBundleDisplayName': 'KosaEdit Mouse QA' if os.environ.get('KOSA_TIMELINE_MOUSE_PROBE') == '1' else 'KosaEdit UI QA',
                  'CFBundleExecutable': 'UserInterfaceTests', 'CFBundlePackageType': 'APPL'}, output)
PY
swiftc -parse-as-library "${KOSA_UI_OPTIMIZATION:--O}" -swift-version 5 -module-cache-path "$test_directory/ModuleCache" "$test_directory/UserInterfaceTests.swift" -o "$test_directory/UserInterfaceTests.app/Contents/MacOS/UserInterfaceTests"
print "QA_APP_PATH=$test_directory/UserInterfaceTests.app"
if [[ "${1:-}" == "--compile-only" ]]; then
  print "User interface harness compiled successfully"
  exit 0
fi
"$test_directory/UserInterfaceTests.app/Contents/MacOS/UserInterfaceTests"
