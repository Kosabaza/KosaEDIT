// The actual ATEMClient.swift runs against an inert C-ABI replacement. There
// is no SDK loading, socket, physical device or main application interaction.
import Foundation
import Darwin

enum CATEMCommandKind { case program, preview, aux, macro, cut, auto }
enum CATEMTransition { case cut, mix, dip, wipe, dve, stinger }
let CATEMCommandProgram = CATEMCommandKind.program, CATEMCommandPreview = CATEMCommandKind.preview, CATEMCommandAux = CATEMCommandKind.aux, CATEMCommandMacro = CATEMCommandKind.macro, CATEMCommandCut = CATEMCommandKind.cut, CATEMCommandAuto = CATEMCommandKind.auto
let CATEMTransitionCut = CATEMTransition.cut, CATEMTransitionMix = CATEMTransition.mix, CATEMTransitionDip = CATEMTransition.dip, CATEMTransitionWipe = CATEMTransition.wipe, CATEMTransitionDVE = CATEMTransition.dve, CATEMTransitionStinger = CATEMTransition.stinger
private var fullCalls = 0, lightCalls = 0, commandCalls = 0
private var fakeConnected = false, fakeRevision: UInt64 = 1, fakeMetadataEvents = true
private var fakeProgram: UInt64 = 1, fakePreview: UInt64 = 2, fakeAux: UInt64 = 3, fakeTransition = false
private var fakeName = "Camera", fakeModel = "Private ATEM", fakeVideoMode: UInt32 = 25
private var fakeMECount = 4
private var fullJSON = "", lightJSON = ""
private var routingJSON = "{\"supported\":false,\"droppedCount\":0,\"events\":[]}"
private let inputIDs = (0..<128).map(UInt64.init)
private func rebuildFixtureJSON() {
    let inputs: [[String: Any]] = inputIDs.map { ["id": $0, "name": "\(fakeName) \($0) with production stage description", "shortName": "C\($0)", "type": "external", "availabilityMask": UInt32.max] }
    let mes: [[String: Any]] = (0..<fakeMECount).map { ["index": $0, "program": fakeProgram, "preview": fakePreview, "inTransition": fakeTransition, "inputIDs": inputIDs, "transitions": ["CUT", "MIX", "DIP", "WIPE", "DVE", "STINGER"]] }
    let aux: [[String: Any]] = (0..<24).map { ["index": $0, "sdkID": 8000 + $0, "name": "Stage AUX \($0)", "source": fakeAux, "inputIDs": inputIDs] }
    let macros: [[String: Any]] = (0..<100).map { ["index": $0, "name": "Production macro \($0)", "valid": true, "hasUnsupportedOps": false] }
    let full: [String: Any] = ["model": fakeModel, "videoModeCode": fakeVideoMode, "connected": fakeConnected, "inputs": inputs, "meBlocks": mes, "auxiliaries": aux, "macros": macros, "metadataRevision": fakeRevision, "metadataEvents": fakeMetadataEvents]
    let light: [String: Any] = ["videoModeCode": fakeVideoMode, "connected": fakeConnected, "program": [UInt64](repeating: fakeProgram, count: fakeMECount), "preview": [UInt64](repeating: fakePreview, count: fakeMECount), "aux": [UInt64](repeating: fakeAux, count: 24), "inTransition": [Bool](repeating: fakeTransition, count: fakeMECount), "metadataRevision": fakeRevision, "metadataEvents": fakeMetadataEvents]
    fullJSON = String(data: try! JSONSerialization.data(withJSONObject: full), encoding: .utf8)!
    lightJSON = String(data: try! JSONSerialization.data(withJSONObject: light), encoding: .utf8)!
}
func CATEMCreate() -> OpaquePointer? { OpaquePointer(bitPattern: 1) }
func CATEMDestroy(_ session: OpaquePointer) {}
func CATEMIsConnected(_ session: OpaquePointer?) -> Int32 { fakeConnected ? 1 : 0 }
func CATEMConnect(_ session: OpaquePointer?, _ host: UnsafePointer<CChar>, _ error: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> Int32 { fakeConnected = true; rebuildFixtureJSON(); return 1 }
func CATEMDisconnect(_ session: OpaquePointer?) { fakeConnected = false }
func CATEMCopyRoutingEventsJSON(_ session: OpaquePointer?, _ error: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> UnsafeMutablePointer<CChar>? { let result = routingJSON; routingJSON = "{\"supported\":false,\"droppedCount\":0,\"events\":[]}"; return strdup(result) }
func CATEMCopySnapshotJSON(_ session: OpaquePointer?, _ error: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> UnsafeMutablePointer<CChar>? { fullCalls += 1; if !fakeConnected { error.pointee = strdup("Fake disconnected"); return nil }; return strdup(fullJSON) }
func CATEMCopyOutputStateJSON(_ session: OpaquePointer?, _ error: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> UnsafeMutablePointer<CChar>? { lightCalls += 1; if !fakeConnected { error.pointee = strdup("Fake disconnected"); return nil }; return strdup(lightJSON) }
func CATEMFreeString(_ value: UnsafeMutablePointer<CChar>) { free(value) }
func CATEMExecute(_ session: OpaquePointer?, _ kind: CATEMCommandKind, _ index: UInt32, _ input: UInt64, _ transition: CATEMTransition, _ frames: UInt32, _ error: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> Int32 { commandCalls += 1; return 1 }

private var checks = 0
private func verify(_ value: @autoclosure () -> Bool, _ message: String) { checks += 1; guard value() else { print("FAIL " + message); exit(1) }; print("PASS " + message) }
private func measure(_ name: String, repeats: Int, _ body: () throws -> Void) rethrows -> Double {
    var values: [Double] = []
    for _ in 0..<5 { let start = ProcessInfo.processInfo.systemUptime; for _ in 0..<repeats { try body() }; values.append((ProcessInfo.processInfo.systemUptime - start) * 1000 / Double(repeats)) }
    let median = values.sorted()[values.count / 2]
    print("BENCH \(name) median_ms_per_poll=\(median) samples=\(values)")
    return median
}

let client = ATEMClient()
let initial = try client.connect(host: "private-fake-only.invalid")
verify(initial.inputs.count == 128 && initial.program.count == 4 && initial.aux.count == 24 && initial.macros.count == 100, "full connect metadata remains complete")
routingJSON = """
{"supported":true,"droppedCount":2,"events":[{"kind":0,"index":0,"inputID":7,"uptime":100.25},{"kind":1,"index":1,"inputID":8,"uptime":100.5},{"kind":2,"index":3,"inputID":9,"uptime":100.75},{"kind":7,"index":0,"inputID":1,"uptime":101}]}
"""
let pollCounts = (fullCalls, lightCalls)
let events = client.drainRoutingEvents()
verify(events.supported && events.droppedCount == 2 && events.events.count == 3, "routing notifications decode Program Preview AUX and reject unknown kinds")
verify(events.events.map(\.route) == [.init(), .init(kind: .preview, index: 1), .init(kind: .aux, index: 3)] && events.events.last?.uptime == 100.75, "SDK reception timestamp and route index survive decoding")
verify(fullCalls == pollCounts.0 && lightCalls == pollCounts.1 && client.drainRoutingEvents().events.isEmpty, "event drain performs no blocking SDK snapshot calls and consumes the batch")
let before = fullCalls
let elapsed = try measure("ATEM actual Swift adapter steady snapshot", repeats: 200) { _ = try client.snapshot() }
#if LIGHT_ATEM
verify(fullCalls == before && lightCalls == 1000, "steady polling does not rebuild metadata")
#else
verify(fullCalls - before == 1000 && lightCalls == 0, "baseline performs a full snapshot for every poll")
#endif
fakeProgram = 7; fakePreview = 8; fakeAux = 9; fakeTransition = true; rebuildFixtureJSON()
let changed = try client.snapshot()
verify(changed.program == [7,7,7,7] && changed.preview == [8,8,8,8] && changed.aux == [UInt64](repeating: 9, count: 24), "dynamic Program Preview AUX changes are visible on the next poll")
verify(changed.meCapabilities.allSatisfy(\.inTransition), "transition progress is never cached as topology")
verify(changed.inputs == initial.inputs && changed.macros == initial.macros, "dynamic changes preserve names capabilities and macros")
fakeRevision += 1; fakeName = "Renamed"; rebuildFixtureJSON()
let renamed = try client.snapshot()
verify(renamed.inputs.first?.name.hasPrefix("Renamed") == true, "metadata revision invalidates input names")
#if LIGHT_ATEM
let explicitBefore = fullCalls
_ = try client.snapshot(refreshMetadata: true)
verify(fullCalls == explicitBefore + 1, "explicit refresh always fetches current metadata")
#endif
fakeVideoMode = 30; fakeRevision += 1; rebuildFixtureJSON()
let mode = try client.snapshot(); verify(mode.videoModeCode == 30, "video mode changes refresh capabilities before publication")
try client.execute(.source(inputID: 3, route: .init(), transition: .mix, frames: 25))
verify(commandCalls == 1, "commands retain their direct adapter dispatch")
#if LIGHT_ATEM
verify(initial.program == [1,1,1,1] && initial.meCapabilities.allSatisfy { !$0.inTransition } && initial.inputs.first?.name.hasPrefix("Camera") == true,
       "later routing and metadata merges never mutate a previously published snapshot")
fakeMECount = 2; rebuildFixtureJSON(); let topologyBefore = fullCalls
let topology = try client.snapshot()
verify(fullCalls == topologyBefore + 1 && topology.program.count == 2 && topology.meCapabilities.count == 2, "topology shape changes force complete capability refresh")
fakeMetadataEvents = false; rebuildFixtureJSON(); let fallbackBefore = fullCalls
_ = try client.snapshot()
fakeName = "Fallback renamed"; rebuildFixtureJSON(); Thread.sleep(forTimeInterval: 1.05)
let fallback = try client.snapshot()
verify(fullCalls == fallbackBefore + 2 && fallback.inputs.first?.name.hasPrefix("Fallback renamed") == true, "unsupported metadata callbacks refresh changed properties within one second")
fakeMetadataEvents = true; rebuildFixtureJSON(); _ = try client.snapshot()
fakeName = "Unnotified AUX-capability fallback"; rebuildFixtureJSON(); let safetyBefore = fullCalls
Thread.sleep(forTimeInterval: 5.05); let safety = try client.snapshot()
verify(fullCalls == safetyBefore + 1 && safety.inputs.first?.name.hasPrefix("Unnotified") == true, "bounded safety refresh also covers metadata without a supported SDK event")
fakeModel = "Different private ATEM model"; fakeMECount = 4; fakeRevision = 1; fakeName = "New session"; rebuildFixtureJSON()
let reconnectBefore = fullCalls; let reopened = try client.connect(host: "second-private-fake.invalid")
verify(fullCalls == reconnectBefore + 1 && reopened.model == fakeModel && reopened.inputs.first?.name.hasPrefix("New session") == true && reopened.meCapabilities.count == 4,
       "reconnect with reset metadata revision cannot retain the previous model topology or input names")
#endif
client.disconnect()
do { _ = try client.snapshot(); print("FAIL disconnected snapshot was accepted"); exit(1) } catch { verify(true, "disconnected snapshots never expose cached connected state") }
print("RESULT checks=\(checks) full_calls=\(fullCalls) light_calls=\(lightCalls) full_bytes=\(fullJSON.utf8.count) light_bytes=\(lightJSON.utf8.count) median_ms=\(elapsed)")
