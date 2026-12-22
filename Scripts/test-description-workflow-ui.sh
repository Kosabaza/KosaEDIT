#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-description-workflow-ui.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import plistlib
import sys
import uuid

destination = Path(sys.argv[1])
combined = '\n'.join(p.read_text() for p in sorted(Path('Sources/KosaCore').glob('*.swift')))
conductor = Path('Sources/KosaEdit/Conductor.swift').read_text()
for configuration_source in ['ProjectApplicationConfiguration.swift', 'SourceNaming.swift', 'SettingsNavigation.swift', 'ShotEditorState.swift', 'ProjectDocumentState.swift']:
    combined += '\n' + Path('Sources/KosaEdit', configuration_source).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
combined += '\n' + Path('Sources/KosaEdit/ReferenceAudioPlayback.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/ReferenceAudioControls.swift').read_text()
combined += '\n' + Path('Sources/KosaEdit/SourceNameEditingView.swift').read_text()
combined += '\n' + conductor[conductor.index('struct ConductorUpdate {'):conductor.index('/// The show clock')]
combined += '\n' + Path('Sources/KosaHardware/CaptureRecording.swift').read_text().split('/// Original samples')[0]
for name in ['AppResources.swift', 'ProjectPresentationCache.swift', 'PlaybackState.swift', 'RemoteStateEncoder.swift', 'LivePreviewState.swift', 'AppStore.swift', 'AppStore+Setlist.swift', 'UserPreferences.swift', 'ReferenceWaveformLoader.swift', 'MediaInspector.swift', 'ReferenceMediaStore.swift', 'SourceRemoval.swift', 'WorkspaceModel.swift', 'TimelineKeyboardNavigation.swift', 'TimelineEditingStore.swift', 'TimelineDragPlan.swift', 'TimelineViewport.swift', 'ShotTitleField.swift', 'ShotNameListsView.swift', 'ShotDescriptionWorkspaceView.swift', 'ShotDescriptionPalette.swift', 'ShotDescriptionDraftComposer.swift']:
    combined += '\n' + Path('Sources/KosaEdit', name).read_text().replace('import KosaCore\n', '').replace('import KosaHardware\n', '')
combined += '\n' + Path('Sources/KosaEdit/MarkerEditor.swift').read_text().split('struct MarkerEditorView:')[0].replace('import KosaCore\n', '')
main = Path('Sources/KosaEdit/MainView.swift').read_text()
combined += '\n' + main[:main.index('struct Pill:')].replace('import KosaCore\n', '')
# The unordered hidden window does not expose or activate SwiftUI buttons via
# public AX/mouse APIs. Wrap the actual production action closures in this
# fixture only, keeping their real SwiftUI view and state update handlers.
for label, identifier, callback in [
    ('Previous', 'description-previous', 'step(-1)'), ('Next', 'description-next', 'step(1)'),
    ('Reload shot', 'description-reload', 'loadSelectedDraft()'), ('Apply to selected shots', 'description-batch-apply', 'applyBatch()')]:
    original = 'Button(tr("' + label + '")) { ' + callback + ' }'
    replacement = 'DescriptionWorkflowProbedButton(tr("' + label + '"), identifier: "' + identifier + '") { ' + callback + ' }'
    if combined.count(original) != 1:
        raise RuntimeError('Expected one production action for ' + identifier)
    combined = combined.replace(original, replacement)
for label, identifier, binding in [
    ('Replace shot titles', 'description-batch-replace-title', 'batchTitle'),
    ('Replace shot descriptions', 'description-batch-replace-notes', 'batchNotes')]:
    original = 'Toggle(tr("' + label + '"), isOn: $' + binding + ')'
    replacement = 'DescriptionWorkflowProbedToggle(title: tr("' + label + '"), identifier: "' + identifier + '", isOn: $' + binding + ')'
    if combined.count(original) != 1:
        raise RuntimeError('Expected one production toggle for ' + identifier)
    combined = combined.replace(original, replacement)
fakes = Path('Scripts/appstore-regression.swift').read_text()
fakes = fakes[:fakes.index('private struct AppStoreTestFailure:')]
combined += '\n' + fakes + '\n' + Path('Scripts/description-workflow-ui-regression.swift').read_text()
from Scripts.app_test_support import append_test_support
combined = append_test_support(combined)
(destination / 'DescriptionWorkflowUITests.swift').write_text(combined)
contents = destination / 'DescriptionWorkflowUITests.app' / 'Contents'
(contents / 'MacOS').mkdir(parents=True)
with (contents / 'Info.plist').open('wb') as output:
    plistlib.dump({'CFBundleIdentifier': 'pl.kosa.KosaEdit.tests.DescriptionWorkflowUI.' + uuid.uuid4().hex,
                  'CFBundleExecutable': 'DescriptionWorkflowUITests', 'CFBundlePackageType': 'APPL'}, output)
PY
swiftc -parse-as-library -swift-version 5 -module-cache-path "$test_directory/ModuleCache" "$test_directory/DescriptionWorkflowUITests.swift" -o "$test_directory/DescriptionWorkflowUITests.app/Contents/MacOS/DescriptionWorkflowUITests"
"$test_directory/DescriptionWorkflowUITests.app/Contents/MacOS/DescriptionWorkflowUITests"
