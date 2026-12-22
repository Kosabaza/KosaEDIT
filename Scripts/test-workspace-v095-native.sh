#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-workspace-drag.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory" <<'PY'
from pathlib import Path
import sys
root = Path.cwd()
code = Path('Sources/KosaEdit/WorkspaceModel.swift').read_text()
layout = Path('Sources/KosaEdit/WorkspaceLayout.swift').read_text()
content_start = layout.index('struct WorkspacePanelContentView:')
content_end = layout.index('private struct WorkspaceDockView')
layout = layout[:content_start] + 'struct WorkspacePanelContentView: View { let panel: WorkspacePanel; var body: some View { Color.clear } }\n' + layout[content_end:layout.index('struct WorkspaceMenuItems:')]
code += '\n' + layout.replace('import KosaCore\n', '')
floating = Path('Sources/KosaEdit/FloatingWorkspacePanels.swift').read_text()
code += '\n' + floating[:floating.index('/// A separate observation boundary')]
code += '''
private enum Theme {
 static let background = Color.black, panel = Color(red: 0.08, green: 0.09, blue: 0.12)
 static let border = Color.gray.opacity(0.2), accent = Color.cyan, muted = Color.gray
}
private struct WorkspaceSettingsView: View {
 let workspace: WorkspaceLayoutStore
 var body: some View { Color.clear }
}
private final class SongAudioStub { let player: AnyObject? = nil }
@MainActor final class AppStore: ObservableObject {
 let workspace: WorkspaceLayoutStore
 @Published var showWorkspaceSettings = false
 @Published var language = "en"
 let mediaPlayer: AnyObject? = nil
 fileprivate let songAudioPlayback = SongAudioStub()
 private var translations: [String: String] = [:]
 init(defaults: UserDefaults) { workspace = WorkspaceLayoutStore(defaults: defaults) }
 func loadTranslations() {
'''
code += '  let url = URL(fileURLWithPath: ' + repr(str(root / 'Sources/KosaEdit/Resources')).replace("'", '"') + ').appendingPathComponent(language + ".json")\n'
code += '''
  if let data = try? Data(contentsOf: url) { translations = (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:] }
 }
 func tr(_ key: String) -> String { translations[key] ?? key }
 func openSettings(for panel: WorkspacePanel) {}
}
'''
code += Path('Scripts/workspace-v095-native-regression.swift').read_text()
code += '''
@main @MainActor enum WorkspaceDragNativeRegression {
 static func main() {
  NSApplication.shared.setActivationPolicy(.prohibited)
  let name = "pl.kosa.KosaEdit.tests.WorkspaceDrag." + UUID().uuidString
  let defaults = UserDefaults(suiteName: name)!
  defer { defaults.removePersistentDomain(forName: name) }
  let store = AppStore(defaults: defaults)
  var checks = 0, failures = 0
  runWorkspaceV095NativeRegressions(store: store, folder: URL(fileURLWithPath: "/tmp")) { label, result in
   checks += 1; if !result { failures += 1 }
   print((result ? "PASS " : "FAIL ") + label)
  }
  print("Workspace native drag regression: \\(checks - failures) passed, \\(failures) failed")
  if failures > 0 { exit(1) }
 }
}
'''
(Path(sys.argv[1]) / 'WorkspaceDrag.swift').write_text(code)
PY
swiftc -parse-as-library -swift-version 5 -module-cache-path "$test_directory/ModuleCache" "$test_directory/WorkspaceDrag.swift" -o "$test_directory/WorkspaceDrag"
"$test_directory/WorkspaceDrag"
