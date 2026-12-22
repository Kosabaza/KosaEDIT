// Compiled with current KosaCore and the actual ProjectPresentationCache by benchmark-performance.sh.
// Labels ending _10000 measure a batch of 10,000 queries; divide ms by 10,000 for per-query cost.
@main struct KosaPerformanceBenchmark {
 static var sink = 0
 static func measure(_ label: String, repeats: Int = 5, _ work: () throws -> Int) rethrows {
  var times: [Double] = []
  for _ in 0..<repeats {
   let start = ProcessInfo.processInfo.systemUptime
   sink &+= try work()
   times.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
  }
  times.sort()
  print(label + " median_ms=" + String(format: "%.3f", times[times.count/2]) + " max_ms=" + String(format: "%.3f", times.last!))
 }
 static func show(count: Int, invalid: Bool = false) -> ShowProject {
  let perScene = count / 10
  let duration = Int64((perScene + 3) / 4 * 25)
  let routes: [SwitcherRoute] = [.init(), .init(kind: .preview), .init(kind: .program,index: 1), .init(kind: .aux)]
  let scenes = (0..<10).map { song -> ShowScene in
   let base = 90000 + Int64(song) * (duration + 250)
   let shots = (0..<perScene).map { index in Shot(sourceID: invalid ? 41 : index % 40 + 1, startFrame: base + Int64(index/4*25), durationFrames: 25, route: routes[index%4], title: "Shot-" + String(song*perScene+index), notes: "Operator note for concert camera") }
   return ShowScene(name: "Song " + String(song), startFrame: base, durationFrames: duration, shots: shots)
  }
  return ShowProject(sources: (1...40).map { .init(id: $0, inputID: UInt64($0), name: "CAM " + String($0)) }, scenes: scenes)
 }
 static func main() throws {
  print("Optimized native CLI benchmark; UI/hardware and disk I/O excluded")
  for count in [1000,5000,10000,40000] {
   let project = show(count: count)
   let scene = project.scenes[0]
   measure("VALIDATE total=" + String(count)) { ProjectIO.validate(project).count }
   measure("SORT40+FILTER current=" + String(scene.shots.count)) {
    var found = 0
    for camera in 1...40 { let sorted = scene.shots.sorted { $0.startFrame < $1.startFrame }; found += sorted.filter { $0.sourceID == camera }.count }
    return found
   }
   measure("CONDUCTOR_PUBLISH_SCAN total=" + String(count),repeats: 50) { project.scenes.flatMap(\.shots).filter { $0.enabled && 90050 >= $0.startFrame && 90050 < $0.endFrame }.count }
   let allShots = project.scenes.flatMap(\.shots)
   measure("INDEX_BUILD total=" + String(count)) { ShotIntervalIndex(allShots).activeIDs(at: 90050).count }
   let index = ShotIntervalIndex(allShots)
   let expectedActive = Set(allShots.filter { $0.enabled && 90050 >= $0.startFrame && 90050 < $0.endFrame }.map(\.id))
   precondition(index.activeIDs(at: 90050) == expectedActive, "Interval index differs from direct scan")
   measure("INDEX_QUERY_10000 total=" + String(count)) { var found = 0; for _ in 0..<10000 { found += index.activeIDs(at: 90050).count }; return found }
   measure("PRESENTATION_BUILD total=" + String(count)) { ProjectPresentationCache(project).shotsByID.count }
   measure("PRESENTATION_CREATE total=" + String(count), repeats: 50) { ProjectPresentationCache(project).scenes.count }
   measure("PRESENTATION_CURRENT_READY total=" + String(count)) {
    let current = ProjectPresentationCache(project)
    let ordered = current.shots(in: scene.id)
    precondition(ordered == presentationOrder(scene.shots))
    precondition(current.shot(id: scene.shots[0].id, sceneID: scene.id) == scene.shots[0])
    return ordered.count + (current.nextProgramShot(sceneID: scene.id, after: scene.startFrame) == nil ? 0 : 1)
   }
   let presentation = ProjectPresentationCache(project)
   let activeNow = Set(scene.shots.filter { $0.enabled && $0.startFrame <= scene.startFrame + 50 && $0.endFrame > scene.startFrame + 50 }.map(\.id))
   let upcoming = presentation.upcomingShots(sceneID: scene.id, sourceID: nil, after: scene.startFrame + 50, activeIDs: activeNow, limit: scene.shots.count)
   precondition(Set(upcoming.map(\.id)) == Set(scene.shots.filter { $0.enabled && $0.endFrame > scene.startFrame + 50 }.map(\.id)), "Scene-scoped upcoming index differs from a direct scan")
   measure("PRESENTATION_UPCOMING_10000 current=" + String(scene.shots.count)) { var found = 0; for _ in 0..<10000 { found += presentation.upcomingShots(sceneID: scene.id, sourceID: nil, after: scene.startFrame + 50, activeIDs: activeNow).count }; return found }
   measure("PRESENTATION40_FILTER current=" + String(scene.shots.count)) { var found = 0; for camera in 1...40 { let sorted = presentation.shots(in: scene.id); found += sorted.filter { $0.sourceID == camera }.count }; return found }
   _ = presentation.validation
   measure("PRESENTATION_VALIDATION_10000 total=" + String(count)) { var found = 0; for _ in 0..<10000 { found += presentation.validation.count }; return found }
   measure("PRESENTATION_NEXT_10000 current=" + String(scene.shots.count)) { var found = 0; for _ in 0..<10000 { found += presentation.nextProgramShot(sceneID: scene.id, after: scene.startFrame + scene.durationFrames - 50) == nil ? 0 : 1 }; return found }
   try measure("JSON_PRETTY_SORTED total=" + String(count),repeats: 3) { let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted,.sortedKeys]; return try encoder.encode(project).count }
   let cachedEngine = TimelineEngine(project: project), legacyEngine = LegacyTimelineEngine(project: project)
   precondition(cachedEngine.arm(at: scene.startFrame) == legacyEngine.arm(at: scene.startFrame))
   var metadataEdit = project; metadataEdit.name = "Updated show name"; metadataEdit.sources[0].name = "New camera name"
   metadataEdit.scenes[0].name = "Updated song label"
   metadataEdit.scenes[0].markers.append(.init(frame: scene.startFrame + 1, title: "New marker"))
   // PAIR labels measure two updates: edited project then restored project.
   measure("LEGACY_ENGINE_METADATA_PAIR total=" + String(count)) { legacyEngine.update(project: metadataEdit); legacyEngine.update(project: project); return legacyEngine.state.isArmed ? 1 : 0 }
   measure("CACHED_ENGINE_METADATA_PAIR total=" + String(count)) { cachedEngine.update(project: metadataEdit); cachedEngine.update(project: project); return cachedEngine.state.isArmed ? 1 : 0 }
   var notesEdit = project; notesEdit.scenes[0].shots[0].notes = "Updated operator instructions while armed"
   measure("LEGACY_ENGINE_NOTES_PAIR total=" + String(count)) { legacyEngine.update(project: notesEdit); legacyEngine.update(project: project); return legacyEngine.state.isArmed ? 1 : 0 }
   measure("CACHED_ENGINE_NOTES_PAIR total=" + String(count)) { cachedEngine.update(project: notesEdit); cachedEngine.update(project: project); return cachedEngine.state.isArmed ? 1 : 0 }
   var sourceEdit = project; sourceEdit.scenes[0].shots[0].sourceID = 2
   measure("LEGACY_ENGINE_ONE_SCENE_SOURCE_PAIR total=" + String(count)) { legacyEngine.update(project: sourceEdit); legacyEngine.update(project: project); return legacyEngine.state.isArmed ? 1 : 0 }
   measure("CACHED_ENGINE_ONE_SCENE_SOURCE_PAIR total=" + String(count)) { cachedEngine.update(project: sourceEdit); cachedEngine.update(project: project); return cachedEngine.state.isArmed ? 1 : 0 }
   var geometricEdit = project; geometricEdit.scenes[0].shots[0].durationFrames = 24
   measure("LEGACY_ENGINE_ONE_SCENE_TRIM_PAIR total=" + String(count)) { legacyEngine.update(project: geometricEdit); legacyEngine.update(project: project); return legacyEngine.state.isArmed ? 1 : 0 }
   measure("CACHED_ENGINE_ONE_SCENE_TRIM_PAIR total=" + String(count)) { cachedEngine.update(project: geometricEdit); cachedEngine.update(project: project); return cachedEngine.state.isArmed ? 1 : 0 }
   for frame in [scene.startFrame + 1, scene.startFrame + 25, scene.startFrame + 50] { precondition(cachedEngine.tick(frame: frame) == legacyEngine.tick(frame: frame), "Cached updates changed emitted/current-route state") }
  }
  for count in [1000,5000,10000] { let project = show(count: count,invalid:true); measure("VALIDATE_UNIQUE_ERRORS total=" + String(count),repeats: 2) { ProjectIO.validate(project).count } }
  let adversarialShots = (0..<40000).map { Shot(sourceID: 1, startFrame: 90000 + Int64($0 * 25), durationFrames: 25) } + [Shot(sourceID: 2, startFrame: 90000, durationFrames: 1000000, route: .init(kind: .aux))]
  let routeIndex = ShotIntervalIndex(adversarialShots)
  let nearEnd: Int64 = 1089975
  precondition(routeIndex.activeIDs(at: nearEnd).count == 2)
  measure("LONG_AUX_SCAN total=40001", repeats: 50) { adversarialShots.filter { $0.enabled && nearEnd >= $0.startFrame && nearEnd < $0.endFrame }.count }
  measure("LONG_AUX_INDEX_QUERY_10000 total=40001") { var found = 0; for _ in 0..<10000 { found += routeIndex.activeIDs(at: nearEnd).count }; return found }
  let longScene = ShowScene(name: "Long AUX", startFrame: 90000, durationFrames: 1_000_000, shots: adversarialShots,
      markers: [TimelineMarker(frame: 90000, title: "Start"), TimelineMarker(frame: nearEnd, title: "Ending")])
  let longPresentation = ProjectPresentationCache(ShowProject(sources: [.init(id: 1, inputID: 1, name: "CAM 1"), .init(id: 2, inputID: 2, name: "CAM 2")], scenes: [longScene]))
  for frame in [89999, 90000, 90025, nearEnd, 1090000] {
   let active = routeIndex.activeIDs(at: Int64(frame))
   for sourceID in [Int?.none, 1, 2, 3] {
    for hintedIDs in [active, Set<UUID>(), routeIndex.activeIDs(at: Int64(frame) + 40), routeIndex.activeIDs(at: Int64(frame) - 40)] {
     let indexed = longPresentation.upcomingShots(sceneID: longScene.id, sourceID: sourceID, after: Int64(frame), activeIDs: hintedIDs, limit: 50_000)
     let expected = adversarialShots.filter { $0.enabled && $0.endFrame > frame && (sourceID == nil || $0.sourceID == sourceID) }
     precondition(Set(indexed.map(\.id)) == Set(expected.map(\.id)), "Upcoming lost a long active lane with empty/stale/dispatch-offset hints or wrong source")
     precondition(zip(indexed, indexed.dropFirst()).allSatisfy { $0.startFrame <= $1.startFrame }, "Upcoming is not time ordered")
    }
   }
  }
  precondition(longPresentation.currentMarker(sceneID: longScene.id, at: 89999) == nil)
  precondition(longPresentation.currentMarker(sceneID: longScene.id, at: nearEnd)?.title == "Ending")
  precondition(longPresentation.nextMarker(sceneID: longScene.id, after: 90000)?.title == "Ending")
  precondition(longPresentation.nextMarker(sceneID: longScene.id, after: nearEnd) == nil)
  measure("LONG_AUX_PRESENTATION_UPCOMING_10000 total=40001") { var found = 0; for _ in 0..<10000 { found += longPresentation.upcomingShots(sceneID: longScene.id, sourceID: nil, after: nearEnd, activeIDs: routeIndex.activeIDs(at: nearEnd)).count }; return found }
  print("sink=" + String(sink))
 }
 static func presentationOrder(_ shots: [Shot]) -> [Shot] { shots.sorted { $0.startFrame < $1.startFrame } }
}
