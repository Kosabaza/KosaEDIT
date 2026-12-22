# Changelog
KosaEdit 0.12.1 (38)
20 October 2026 | Compared with 0.12.0 (37), with earlier release history | English

## 0.12.1 compared with 0.12.0 (37)

Fixed Program, Preview and AUX blocks drifting apart when zooming the timeline. Long shots retain one horizontal time reference, including blocks wider than the prepared visible slice.

| Area | In 0.12.0 (37) | In 0.12.1 (38) |
| --- | --- | --- |
| Program/Preview geometry | A block wider than its prepared slice could be centered by default, producing different visual row offsets. | Explicit leading alignment preserves common block start/end coordinates during zoom. |
| Timing and control | Saved cue TC and project routes. | No retiming, data migration or change to routes, clock or switcher commands. |

### Scope of the fix
A camera row renders a prepared timeline slice, while a long ShotBlock can be wider than that slice. The outer frame's default centering shifted that block according to its length. Explicit leading alignment removes this additional offset. This is a display correction; shots do not need to be moved manually and project timing does not need conversion.

Companion 0.4.1, API 0.7 / Feedback 1 and project schema 1 remain unchanged. Regression results belong to the separate release report; this patch does not claim new FPS or physical-switcher latency measurements.

## 0.12.0 compared with 0.11.1 (36)

This release implements five selected improvements: Companion command scheduling, background media work, hidden-selection control, an individual keyboard map and batch video matching. Description-workspace and timeline-smoothness fixes remain.

| Area | In 0.11.1 (36) | In 0.12.0 (37) |
| --- | --- | --- |
| Companion | Serialized ordinary commands. | Module 0.4.1: STOP/DISARM ahead of waiting ordinary work, TTL 2 s and stale/offline command rejection. |
| Media and opening | Some reads could block the interface; collection lacked detailed progress. | Bounded inspections, Cancel and file/byte progress; Open/Recent/Startup/Recovery decode projects in the background. |
| Hidden selection | Selected shots outside display scope were harder to recognize. | Selected/hidden/song counts, Show selected and Remove hidden from selection. |
| Shortcuts | Fixed timeline keys and description modifier groups. | Custom timeline shortcuts: 36 actions, conflicts/reservations, Default/Reset and preferences import/export. |
| Audio/video matching | Analysis for one selected song. | One concert read for several songs, individual candidate review and one-Undo batch Apply. |

### Companion 0.4.1: priority and lifetime
STOP / DISARM discard earlier unsent ordinary commands and run after the active HTTP request. Later ordinary presses can run normally; identical waiting STOP/DISARM presses share a result without extending TTL. The limit is 32 commands including the active request. TTL 2 s starts at the button press, including variable resolution. Lost/stale feedback or connection changes reject unsent work without replay after reconnect. An already dispatched request may still finish; TTL and STOP cannot recall its effects. Import package 0.4.1 to receive this queue. API 0.7 / Feedback 1 and action IDs remain compatible.

### Visible media and document work
Inspections have two parallel workers, a 24-source cache, a 20 s overall deadline and 15 s for ffprobe inspection. Longer conversion and soundtrack analysis have their own progress. Find missing media in folder… and Collect portable project… offer Cancel. Collection reports files/bytes and the current name, checks available capacity, copies in chunks and publishes a complete new folder on success; cancellation/failure removes staging without overwriting an existing destination. Open, Recent, Startup and Recovery use a cancellable background reader, Reading recovery… status and stale-result guards. Startup restores remembered position with transport stopped/disarmed.

### Selection and individual keys
Selection > Show selected reveals lanes and scrolls to the selection; a shot from another song switches the display to Whole setlist without changing the current/live song. It does not seek the clock. Remove hidden from selection removes membership only, never shots. Check the counts before group editing.

In Preferences > Keyboard shortcuts > Custom timeline shortcuts, choose an action, Key and modifiers. Conflicts name the occupied action; reserved combinations are rejected. Default covers one action; Reset timeline shortcuts covers the map. Export user preferences… / Import user preferences… and project configuration retain it. Focus, native text editing and LTC/REC/ARM limits remain; large video preview uses the custom reverse/pause/forward keys.

### One concert, several references
Reference media or Preferences > Match video by audio > Match video to whole setlist… opens the queue. Choose a full concert/proxy and songs with listening audio, set a 4-90 s section relative to each clip In and use Analyse selected songs. One failed song does not block other results. Preview candidate is mandatory for each intended candidate; choosing another candidate resets review. Apply reviewed selection saves the accepted group in one Undo. Song timing, shots, markers and audio stay unchanged; document/session/files/permissions are rechecked. Results are temporary; save the accepted project with Cmd+S.

Six bilingual PDFs explain the changes and retain previous workflows. Project schema 1 remains compatible; older preferences use default keys. Software results belong to the separate release report; physical hardware/network acceptance remains a separate test. This release does not claim new FPS or physical-switcher latency measurements.

## 0.11.1 compared with 0.11.0 (35)

This release improves Shot description workspace: navigation follows the selected shot, and visible menus expose titles and complete descriptions from project lists. Existing timeline performance, project-history and editing improvements remain.

| Area | In 0.11.0 (35) | In 0.11.1 (36) |
| --- | --- | --- |
| Queue / Sequential | Selection and Previous/Next changed editing selection only. | Selection, Previous/Next and advancing after Apply and next place the playhead at the shot start in its owning song. |
| Text libraries | The workspace draft required typing or other tools. | Choose a shot name and Choose a shot description beside the draft fields use camera assignments. |
| Multiline descriptions | Direct library selection was unavailable in this view. | The complete text with paragraph breaks fills the draft; Save / Enter accepts it. |
| Batch | Manual replacement of the group's text. | Menus offer only lists shared by every camera represented in the selection. |
| Live-work protection | Ordinary seek and editing permissions. | The same safeguards protect navigation; Follow retains its chosen state. |

### Quick workflow
Open Timeline > Shot description workspace. In Queue or Sequential, select a shot: permitted navigation moves to its start, including a change of song. Use Choose a shot name and Choose a shot description, or enter text manually. A menu selection only fills the draft and does not seek. Save / Enter accepts the text; Apply and next saves and advances. Previous/Next is navigation, so save an unfinished draft first.

In Batch, enable the fields to replace and select text from lists available to every camera in the group. Entries are copied as ordinary text: later library changes do not rewrite shots. Use Timeline > Manage shot name lists… or Manage shot description lists… to manage the libraries; Description lists… in the workspace opens the description library. The absence of a shared list does not remove project data or manual editing.

### Safeguards and compatibility
Follow LTC / holdover, switch-change REC, project protection, lane locks and armed editing rules remain. Navigation does not stop LTC/REC, grant editing permission or force Follow on. Under ARM, normal seek policy applies: an allowed seek can affect controlled outputs. Saving text alone, Batch, Favorites, Composer and copying the previous description do not request a seek.

Project schema 1, Companion module 0.4.0, API 0.7 and Feedback 1 remain unchanged. Lists are still saved with the project. Six bilingual PDF manuals/guides/changelogs carry 0.11.1 (36); the Companion guide retains its compatible functions. Software test results belong to the separate release report; physical acceptance needs the target hardware. This release does not claim new FPS or physical-switcher latency measurements.

## 0.11.0 compared with 0.10.1 (34)

This release implements the accepted performance, editing and reliability improvements. The native scrub-crash fix from 0.10.1 and the shot-description workspace remain. Software diagnostics distinguish command queueing, switcher readback and interface availability; they do not claim new FPS or physical-switcher latency measurements.

| Area | In 0.10.1 (34) | In 0.11.0 (35) |
| --- | --- | --- |
| Timeline revisions | Label-only edits could invalidate prepared shot geometry. | Geometry, metadata and media revisions avoid rebuilding unchanged shot positions and waveform work. |
| Diagnostics | Short in-memory event list. | Persistent bounded journal, show trace and diagnostic folder with session.json, logs, performance.json and interface.json. |
| ATEM commands | Control work waited behind queued background reads. | Pending control has priority; active SDK calls still complete sequentially. No command replay or macro/AUTO merging. |
| Recovery | One recovery snapshot; write errors could remain invisible. | Visible last-success/error and up to 30 per-project history versions; preview and restore as unsaved changes with one Undo. |
| Group editing | Multiple-shot selection/deletion and batch text, primary-shot clipboard. | Common-offset body drag and Cmd+C/V for complete groups, preserving cameras/routes/spacing; atomic validation and one Undo. |
| Precise cuts | Independent trim and Q/W. | Option-drag rolling, Cmd+B split and Option+arrows one-frame cut adjustment, with Shift five frames. |
| Lane configuration | Global editing permission and output ownership. | Project-owned output/camera lane visibility and editing locks; hidden lanes still run automation and REC. |
| Switch recording | Snapshot sampling during REC. | Program/Preview/AUX SDK events with host receipt timestamps, bounded queue and clock-history mapping; polling fallback. |
| Media | Per-song linked files. | Project media manager, reviewed shared-path relinks, unique-filename folder search and portable Project.kosaedit + Media folder. |
| Network access | Shared read/control credential. | Separate camera-scoped operator, all-camera director and Companion control credentials; server-enforced permissions and revocable links. |
| HyperDeck | FIFO transport queue. | STOP priority after the outstanding response, cancellation of unsent transport/record commands, accurate admission state and coalesced obsolete absolute seek/speed. |
| Stale operations | Some asynchronous drops guarded only the show UUID. | Setlist and media work validate the active document session, preserving reopened copies. |

### Use the new editing tools
With timeline focus, select several shots by marquee or Shift+click. Drag an already selected body to move their common time offset; group camera/output assignments remain fixed. Cmd+C copies the complete selection; Cmd+V places its earliest start at the playhead. Manual mode requires the selected song to contain the group; Auto scene requires an unambiguous song for every shot. Any collision or locked destination rejects the whole operation.

Option-drag the shared edge of adjoining same-output/song shots to roll a cut without moving later timing. Select the left shot and use Option+Left/Right for one frame, with Shift for five. Cmd+B splits the primary shot at the playhead; the right continuation uses CUT and clears macro/alternative start effects. Ordinary arrows, J/K/L, Q/W and field-only context copy/paste keep their established meanings. Lane visibility/locks are in Timeline Options and Preferences > Timeline and playback.

### Recovery, media and operator setup
Preferences > Project shows recovery status and timestamped version previews. Restore retains the current file/connection configuration and requires editing permission. History is bounded to 30 versions, normally at least 30 seconds apart during editing, plus pending flushes.

Preferences > Project media manager lists shared Video/Audio/Proxy/LTC paths. Relink proposals must be reviewed: matching a unique filename does not certify identical content. Collect portable project creates a new folder, deduplicates physical sources and stores relative media links; the original remains in place. Move the complete folder and open its Project.kosaedit.

In Preferences > Network control, create operator links scoped to one camera or all upcoming cameras. The director link is read-only for all cameras. Use the separate Companion control token in Companion; the existing token remains compatible only while enabled. URL camera/view/control parameters cannot widen a monitor grant. Monitor control/feedback calls return HTTP 403; GET /api/session reports its role. Revocation affects subsequent requests and cannot undo already authorized/dispatched operations. Project and history files contain credentials without encryption.

[page]

### Performance evidence and limits
The show trace retains 8192 events; ATEM routing retains up to 4096 events. Queue p95/p99 and observed p95 use host timestamps, with overflow/overwritten counts. Interface reports sample main-loop availability every 100 ms rather than FPS. A delayed command is recorded after 250 ms without confirmation; it is not automatically retried. Export shortly after a problem from Preferences > Event log > Export diagnostic report.

An accelerated two-hour virtual replay exercises 1,440,000 clock pulses and 21,600 Program/Preview/AUX recording intervals with exact per-output totals. This is accelerated logic validation, not a two-hour physical endurance result. Real ATEM/LTC/audio/capture behavior must be rehearsed on the production setup. The release does not claim new FPS or physical latency benchmarks.

Project schema 1, Companion module 0.4.0, API 0.7 and Feedback 1 remain compatible. New project fields have defaults for older files. The consolidated release gate includes newer description, selection, network-permission and timeline regression suites; package creation uses a fresh staged bundle and verifies required resources. Six updated PL/EN PDFs explain the controls and include rolling/access-role diagrams. Detailed validation is recorded separately from hardware acceptance.

[page]

## 0.10.1 compared with 0.10.0 (33)

This hotfix prevents a native timeline crash while dragging the playhead near the viewport edge, including wide or zoomed timelines. Scrubbing and edge autoscroll remain available; the seven shot-description tools from 0.10.0 are retained.

| Area | In 0.10.0 (33) and affected earlier builds | In 0.10.1 (34) |
| --- | --- | --- |
| Playhead dragging | A synchronous clock sample could re-enter scrub input and recursively seek. | Visual sample updates paint the timeline without dispatching new scrub input. |
| Edge autoscroll | An edge pulse could re-enter the same update before it completed. | Mouse and timer pulses are separate from sample rendering; nested ticks/seeks are guarded. |
| Existing operation | Timeline follow, scrubbing, J/K/L and description workflows. | Existing controls and all seven description tools remain. |
| Compatibility | Project schema 1; module 0.4.0 / API 0.7 / Feedback 1. | Same project schema, network commands and Companion package. |

### Confirmed cause and scope
Both supplied macOS crash reports, for **0.9.8 (30)** and **0.9.10 (32)**, show recursive native scrubbing. The same callback path was present in the 0.10.0 source: **onScrub > seek > PlaybackState.sample > setSample > tick > tickScrub > onScrub**. A nested sample could keep entering the input path until the stack overflowed. The fix separates sample-only painting from mouse/timer edge processing and guards nested ticks and seek dispatch. The evidence concerns dragging the playhead; a distinct wheel-only scrolling fault has not been established.

### Using the patched build
Install **0.10.1 (34)**, reopen the last saved project or its recovery copy and verify the working position. Drag the playhead along the ruler and hold it near either viewport edge to check controlled autoscroll on the intended project and zoom level. Follow, scrubbing and J/K/L retain their usual clock/recording permissions. The patch does not change shot timing, project format, media links, token or switcher routing. An existing **Companion 0.4.0** installation needs no module reimport.

The release test report records targeted software verification and its limits. These changes make no new FPS or physical-switcher latency claim. Prior hardware acceptance does not replace a rehearsal of the patched application's manual navigation.

[page]

## 0.10.0 compared with 0.9.10 (32)

The new shot description workspace speeds timeline preparation with an anchored search palette, consecutive-shot editing, atomic batch changes, an instruction composer, favorites and a review queue. Metadata editing preserves playback and switcher control.

| Area | In 0.9.10 (32) | In 0.10.0 (33) |
| --- | --- | --- |
| Description entry | Camera-assigned list menus and manual text. | Search assigned lists, favorites and recents in a keyboard palette beside the block. |
| Song workflow | Open each shot separately. | Sequential mode saves/advances with editor focus and no seek. |
| Multiple shots | Context text paste affects one block. | Batch replaces names and/or descriptions atomically with one Undo. |
| Instruction library | Complete descriptions in lists. | Subject, Shot size, Movement, Notes composer with project phrase banks. |
| Shortcuts | Existing timeline navigation and editing. | Configurable modifier groups for D/E/P and favorite slots 1-9. |
| Repeated framing | Copy text via the clipboard. | One command copies the previous described shot of the same camera/song. |
| Preparation review | Find incomplete instructions manually. | Missing descriptions, working names and manual review flags with filters/progress. |
| Companion | Module 0.3.0 / API 0.6. | Module 0.4.0 / API 0.7: favorites, previous text, review flags and queue feedback. |

Defaults are Cmd+Shift+D for the palette, Cmd+Shift+E for the workspace, Cmd+Shift+P for previous camera text, and Cmd+Control+1-9 for favorite slots. Commands require timeline focus; text fields keep native input. Select this camera's shots in song from a block's menu to apply a shared instruction quickly.

Camera assignments, favorites, recents, phrase banks and review flags persist in `.kosaedit`, recovery and history. Older files remain compatible. Later library edits do not rewrite existing shot text. Password and armed-editing rules also govern the new tools and remote actions; stale sessions/targets are rejected without partial edits.

Description indexes and queues refresh for data/filter changes, not clock ticks or switcher cuts. Batch text editing and Undo/Redo do not submit a new schedule, seek or reload media. The test report distinguishes software regressions from physical acceptance and makes no new FPS or hardware-latency claim.

[page]

## 0.9.10 compared with 0.9.9 (31)

Switch-change recording now retains valid switcher sources that were missing from the project. A completed Program, Preview or AUX take can automatically add SuperSource or another SDK-reported input as a camera, then record its cue with the real input mapping. Existing cameras and custom recorder titles are preserved.

| Area | In 0.9.9 (31) | In 0.9.10 (32) |
| --- | --- | --- |
| Unmapped recorded input | The take was skipped and reported as unmapped. | A known SDK input becomes a camera together with an accepted completed take. |
| SuperSource and internal inputs | Required a project mapping prepared beforehand. | Auto-registration covers reported SuperSource 1/2, media players, generators, BLACK input 0, M/E/internal and physical sources. |
| Identity and repeated uses | Recording depended on existing camera/input mapping. | First unused positive project ID, real input ID retained; the same input is reused across takes/routes. |
| Delayed/final recorder updates | A missing mapping could lose its take. | The interval carries its input description, including final closure with a delayed/cleared UI snapshot. |
| Project history | Existing recorded shots were Undoable and saved. | A new camera and its recorded cues form one edit, saved/recovered in schema 1. |
| Companion | Module 0.3.0 / API 0.6 / Feedback 1. | Same package/actions/schema; accepted new cameras appear through existing sources/output feedback. |

### Record a SuperSource take
Prepare a song covering the TC, connect the switcher and confirm that it reports the required input. In Output control > Record changes select the intended Program, Preview and/or AUX routes. Start REC, select SuperSource on an observed output, then switch away or Stop REC. Only the completed interval intersecting a song creates its cue and any missing camera. Starting REC alone does not create that camera.

For example, with 40 physical cameras mapped, a SuperSource take can add CAM 41, mapped to the real SuperSource input. Later Program/Preview/AUX takes reuse it. Auto-registration has no 40-camera count cap; manual Add camera retains its 40-camera guard. An existing input mapping keeps its label and custom default REC title. New labels use a valid SDK long name, bounded to 256 characters / 4096 UTF-8 bytes, otherwise a valid short name or Input <input ID>. Rename and assign title/description catalogs normally after registration.

### Atomic edits and recording boundaries
Source creation happens only with an accepted take: empty, negative/overflowing, out-of-song, protected or stale-document callbacks do not leave unused cameras. Unknown inputs absent from the captured SDK description/current connected snapshot remain diagnostic. An interval can be clipped into its eligible songs, with one source mapping and one Undo for the accepted operation. Save/recovery and reopening retain these ordinary CameraSource entries without a new project schema.

The input description travels with the recorded interval, so final closure can use the correct source despite delayed UI publication or disconnection cleanup. This does not invent a source during unknown disconnected state, bulk import unused SDK inputs or send configuration writes to the mixer. SuperSource recording captures selection of the composed output; individual boxes, keyer settings and animation are not recorded.

### Companion compatibility and verification
Module 0.3.0, API 0.6 and Feedback 1 remain unchanged. Existing record-start/record-stop trigger the improved local recorder. Newly accepted cameras appear in sources and existing output-name feedback. Automatic Program camera presets still cover the first 40 project sources; configure Route camera and its matching output feedback manually for a higher project camera ID, such as 41. Camera-name synchronization still accepts up to 40 entries per request. Physical input IDs are not the camera argument.

Software regression checks cover source resolution, completed recorder intervals, AppStore persistence/Undo, stale documents and independent Program/Preview/AUX. The release test report gives exact results. No physical mixer was controlled for these checks; model routing, timing and SuperSource composition require a production rehearsal. This release makes no new FPS or hardware-latency claim. Existing field clipboard, Shift/marquee selection, batch deletion, J/K/L and guarded Companion text editing remain available and documented.

[page]

## 0.9.9 compared with 0.9.8 (30)

Timeline editing gains field-only clipboard commands and multi-shot selection/deletion. Companion 0.3.0/API 0.6 adds guarded text editing, camera default recorder titles, frame/cut navigation and feedback for editing permission and the current selection. Existing show timing, J/K/L and output permissions remain in force.

| Area | In 0.9.8 (30) | In 0.9.9 (31) |
| --- | --- | --- |
| Text clipboard | Complete primary-shot copy/paste and text editors. | Right-click copy/paste of name, description or both; destination shot only, exact text preserved. |
| Timeline selection | One primary shot. | Empty-lane marquee, Shift+drag to add, Shift+click to toggle; visible outlines in dense and whole-setlist views. |
| Delete | Single shot. | Delete/Backspace with timeline focus, Cmd+Delete or selected-shot context menu; one Undo for the batch. |
| Companion editing | Display-name imports and operational controls. | Cue name/description edits from text or variables; separate camera-default-title edit for future REC blocks. |
| Companion navigation | Clock, J/K/L and absolute cue/marker seeking. | Previous/next frame and previous/next cut, optionally across the setlist. |
| Companion feedback | ARM, outputs, cues and established status. | Edit permission, password lock, selection count/primary UUID, cue descriptions and camera default titles. |

### Copy text without creating a shot
Right-click a source shot: Copy shot name, Copy shot description or Copy name and description. Paste the matching field into the clicked destination. Individual fields accept plain text from other applications; both fields together use KosaEdit's typed pair. Unicode, line breaks and empty text stay exact. One accepted paste creates one Undo and leaves timing, route, camera and unrelated parameters unchanged. Multiple selection does not fan the paste out. Cmd+C/V continue to copy/paste the complete primary shot; group clipboard operations are not added.

### Select and remove a group
Drag from empty shot-lane space in Camera lanes or Edit track; Shift+drag adds, Shift+click toggles one shot. Escape cancels an in-progress marquee. Headers, markers, reference video and shot move/trim surfaces keep their existing interactions. Delete/Backspace with timeline focus and Cmd+Delete remove the selection; a selected block's menu offers Delete selected shots. One Undo restores the complete edit without changing song duration or media timing. Selection alone does not seek. Password protection and armed-editing permission govern changes; body dragging continues to move one shot.

### Companion 0.3.0 and API 0.6
Import companion-module-kosaedit-control-0.3.0.tgz; existing action and feedback IDs remain stable. New module actions are navigate, edit_cue and camera_default_title. Text actions expand Companion variables, obtain fresh project/document-session identity and exact previous text, and reject stale edits atomically. Empty text deliberately clears a field. The camera-default action changes future REC titles while retaining already created blocks. Edits preserve clock/media state and create one Undo; Save on the Mac retains them. Project password/armed-editing rules apply; opening/saving prevents the remote edit. Navigation uses arrow rules and is blocked by Follow LTC/holdover and switch-change REC.

Feedback adds editing_allowed, project_locked and cues_selected; variables add current_cue_notes, next_cue_notes, project_id, document_session_id, selected_cue_id, selected_cue_count and camera_N_default_shot_name. Presets provide frame/cut steps, current/next notes and edit/selection status. Stale/offline state clears indicators; rejected commands are not replayed. The complete HTTP request now permits 2 MiB (2,097,152 bytes), with a separate 64 KiB header limit. This accommodates full-size old/new name and description pairs, including JSON escaping; oversized requests/headers return 413. Camera defaults remain one line with a 4096-byte UTF-8 limit. No remote password unlock, desktop clipboard, file selection, catalog manager or WAV start is added.

### Documentation and validation scope
Both manuals and Companion guides include the new mouse/keyboard workflows, exact action IDs, guarded JSON examples, feedback and limits. The 0.9.8 description catalogs and all earlier workflows remain documented below. Software regression results are recorded in TEST_REPORT; this release does not claim new FPS figures, listening results or physical switcher latency measurements. Hardware acceptance remains a separate rehearsal.

[page]

## 0.9.8 compared with 0.9.7 (29)

Projects gain reusable shot-description lists for preparing operator instructions. A camera can use several shared or dedicated lists, while choosing an entry copies the complete text into the shot's notes.

| Area | In 0.9.7 (29) | In 0.9.8 (30) |
| --- | --- | --- |
| Reusable text | Camera-filtered lists for shot titles. | Independent description lists with full multiline instructions. |
| Library management | Title catalog manager. | Description-list creation, duplication, deletion and ordering; entry editing, removal and ordering. |
| Camera assignment | Title-list assignments. | Global, shared or unassigned description lists; several lists per camera. |
| Shot editors | Manual descriptions. | Camera-filtered description menus in Add/Edit shot, Quick edit shot and Inspector, with manual text retained. |
| Cue list | Manual note editing. | Assign description, Edit description… with a selector, and inline right-click choices. |
| Saving and interchange | Project notes and existing exports. | Library stored in .kosaedit; CSV correctly quotes multiline notes including single LF/CR. |

[page]

### Preparing and using a description library

Open Timeline > Manage shot description lists…, Preferences > Project or Cameras, or the manager button beside a shot's notes. Add a named list, then Add description for each instruction. One entry may contain paragraphs; line breaks do not split it into separate descriptions. Reorder entries/lists, duplicate a list, and assign all cameras or selected cameras. An unassigned list stays saved but hidden from camera menus.

Save lists commits the whole local draft as one Undo; Cancel discards it. Choose an entry in a shot's description menu and accept that editor normally. Choosing copies the complete text, so later changes or deletion of a catalog do not rewrite existing cues. Manual notes remain editable; existing operator and Companion displays consume those notes.

Limits are 128 lists, 512 descriptions per list, 80 characters per list name and 4096 characters / 65,536 UTF-8 bytes per description. Blank and repeated entries are removed when saving. Project protection, armed editing permissions and stale-editor guards apply. The project format remains schema 1; older files default to an empty description library. CSV/EDL transfer shot content rather than the reusable library. No new remote API or Companion module version is introduced.

### Validation scope

The manuals document the new library and preserve keyboard, timeline, recording and reference-media workflows. Software checks and physical acceptance are reported separately in the release test report. No physical switching or listening result is inferred from document generation.

[page]

## 0.9.7 (29) compared with 0.9.7 (28)

16 October 2026. Live tally and active-shot changes retain unchanged timeline toolbar/host, setlist and camera-name editor structures. Camera/lane row mappings are cached and native scrollers retile after geometry changes. A song-coverage index narrows active-shot searches while preserving overlapping and out-of-song ranges. Operator cue/marker rows are created as needed; unchanged cards avoid repeated text/timecode work, retaining all-camera queues and countdown bars. Identical audio-meter values no longer publish duplicate UI notifications.

Frequent ATEM polling reads Program, Preview, AUX, transitions and video mode. Source names, availability and macro metadata refresh on callbacks, connection and explicit refresh, with a 5 s safety check (1 s without supported callbacks). Commands still validate source availability. Reopening a project invalidates camera-name drafts from the previous document session.

Before/after CPU fixtures and invalidation regressions characterize software work, not displayed FPS or guaranteed hardware latency. Physical rehearsal remains required; the build 28 matching-preview fix is retained. The mobile operator client is a proposal, not an implemented feature.

## 0.9.7 (28) compared with 0.9.7 (27)

15 October 2026. Fixed the matching-preview teardown involved in the reported crash after Apply matched segment. The preview uses AVPlayerLayer with its own Play/Pause, position slider, ±5-second seeking and mute, initially muted. Dismantling publishes no model changes; dismissing pauses and Apply clears preview/context once. Repeated cancellation is idempotent. Required preview, explicit Apply and single-step Undo remain.

Regression checks mount a ready preview and invoke AppStore Apply. An unordered baseline window did not reproduce the identical crash; the user's production crash stack remains the diagnostic evidence.

## 0.9.7 (27) compared with 0.9.7 (26)

15 October 2026. Match video by audio… gains direct entry points in Timeline, at the top of Reference media and in the large video-preview header, in addition to Preferences. Module and preferences names agree; an empty project explains that a song must be added or selected. Analysis, required candidate preview, explicit Apply and Undo remain unchanged.

[page]

## 0.9.7 compared with 0.9.6

This release adds HyperDeck, operator preparation bars, soundtrack-based video matching and unified Preferences. The quick editor gains alternative-camera controls while timeline following/refresh avoids repeated work.

| Area | In 0.9.6 | In 0.9.7 |
| --- | --- | --- |
| HyperDeck | No device module. | Separate TCP 9993 connection, state, transport, confirmed Record and explicit timeline playback mapping. |
| Operator | Numeric cue countdown. | Native/tablet Cue countdown progress bar, 1-120 s window, default 15 s; saved with the project. |
| Quick editor | Alternatives required full editing. | Program offers Alternative camera and Ask before transition · seconds in the double-click popup, default 5 s. |
| Follow | Narrow toolbars could move controls into a menu. | Follow remains visible at every width. |
| Timeline | Active state and resizing could repeat work. | Isolated highlighting, reuse of prepared data and translation revision instead of hashing during drawing. |
| Preferences | Settings and layout had separate entry points. | Cmd+, and Workspace > Preferences…: 18 sections, four groups, search and full embedded Workspace. |
| Video reference | Manual range selection or file TC metadata. | Match video by audio proposes soundtrack-aligned ranges with required Preview and explicit Apply. |

[page]

### HyperDeck: deliberate connection and following

In Preferences > HyperDeck enter host/port; speed/loop, mapping and intervals can be prepared before connecting. Connect reads model, TC, transport, storage and clips. Remote control requires deck permission or explicit Enable session override. Commands depend on advertised support. Manual controls include Play/Pause/Stop, step/jog, shuttle, TC and selected clip. Record requires ready storage; red REC reflects confirmed recording rather than a sent request. Disconnect does not stop a hardware recording.

Follow application timeline maps Application anchor frame to Deck anchor frame plus offset, for the deck timeline or a frame within Clip ID. Default drift tolerance is 8 frames and correction spacing 2 s. Following is chosen per connection, never sends Record and ends on manual transport, recording, disconnection or project replacement. Opening a project never connects or starts the device. Input/codec configuration, formatting/deleting and playlist changes are outside this module.

### Operator instructions and quick editing

Cue countdown progress bar can be hidden separately from Countdown. Progress look-ahead · seconds sets the preparation window. With a 15 s window, the green bar reaches full at cue start; an active cue is full red NOW. It approaches the start rather than timing remaining duration. Native and tablet displays use project configuration. All upcoming cameras keeps the full queue.

Double-click Program to set Alternative camera and notice, default 5 s, without Full editor. Enter commits the draft; Escape/Cancel discards it. Without an operator answer, the planned camera is used. Preview and AUX omit these fields.

### Unified preferences and timeline refresh

Search preferences matches names, translations and keywords. Timeline and playback collects layout, Follow, zoom, 36-120 pt tracks, snap/beat/ripple and 0.25x-8x speed. Workspace is embedded; Keyboard shortcuts documents the existing fixed mappings. Director Timeline zoom shares its window's value. Switcher exposes Output control for M/E/AUX, recording routes and macro permission. Save retains the relevant project settings.

Timeline Follow remains available in narrow windows. Active cues repaint highlighting separately from preparing geometry. Resizing reuses prepared data and translation revision avoids hashing during drawing. Smoothness and physical-output latency still depend on the production setup; no universal percentage improvement is claimed.

[page]

### Finding video by audio with operator review

Preferences > Match video by audio opens expanded. Select the song, music and a long video of the same performance, then Audio In (s) and Analyse (s): 4-90 s, default 60 s. It analyses the first audio track, up to six hours. LTC-only is excluded; Cancel analysis interrupts background decoding/comparison. Available FFmpeg can decode audio alone.

Similarity ranks candidates but is not a probability. Tentative · verify manually requires manual review. Required Preview candidate opens a separate muted player without moving the project playhead. Only Apply matched segment changes the assigned video with Undo; audio, TC and shots stay unchanged. Source/song/audio bounds constrain the range. Repeated or insufficiently distinctive sound can require another reference section. The 32 ms step does not certify frame accuracy. Replaced files/projects/songs or editing locks require a current analysis before Apply.

Six bilingual PDFs explain these workflows and their Companion boundaries. Module 0.2.0 / API 0.5 / Feedback 1 and project schema 1 remain. No remote HyperDeck or matching actions are added. Software results belong to TEST_REPORT_0.9.7.md; physical HyperDeck/ATEM/LTC and listening have separate acceptance plans.

[page]

## 0.9.6 compared with 0.9.5

This release improves the bottom LTC input and Network server panels, aligns switcher-output tile heights and removes the incorrect dependency on an unassigned audio input when recording picture only.

| Area | In 0.9.5 | In 0.9.6 |
| --- | --- | --- |
| Bottom LTC input | Vertical controls sat beneath the timecode and consumed panel height. | Wide panels place status/timecode and compact controls alongside one another; narrow side panels retain a vertical layout. |
| Bottom Network server | Vertical sections left unnecessary empty space. | Wide panels show server status, addresses and controls horizontally; side panels remain readable. |
| M/E and AUX tiles | Names and icons could produce unequal tile heights. | A shared height, two-line names and reserved status space; full names in tooltips. |
| Capture MOV | A missing audio input prevented recording even when only picture was needed. | Video-only recording with no configured audio or explicitly disabled audio; selected audio remains required for A/V recording. |

### Status panels that fit the available space

Move **LTC input** or **Network server** to Bottom using the header menu or drag. At 430 pt or wider, or at least 320 pt wide and at most 180 pt high, controls sit alongside status. Narrow or tall side panels restore the vertical layout without removing functions. Size, placement and collapse state remain part of workspace configuration. Each panel's settings gear opens its relevant settings section.

**Switcher status** retains Program, Preview and AUX tiles in the right column beside connection controls. Tiles share an 84 pt height; long names occupy up to two lines and the tooltip reveals the complete name. The icon row keeps its space even without REC or an active transition. Display filtering remains separate from Control permission and Record changes.

[page]

### Capture recording without audio

**No audio · video only** in Recorded audio channels (or a camera/USB source without Capture audio input) selects picture alone. **Record video…** and **Waiting for video / Recording video** identify that mode; A/V uses **Record video + audio…**. Start requires active capture and is unavailable while recording is busy/finalizing. Delayed callbacks/file selection are guarded by document session.

Video-only is a deliberate recording mode, not a silent fallback after losing selected audio. When audio is configured, the application still waits for valid audio samples for an A/V recording. For picture only, explicitly disable audio or use a source without a configured audio input. A silent MOV contains only its video track. A/V retains its codecs, channels, sample synchronization and finalization. Independent WAV/BWF recording and switch-change REC remain separate functions.

Both manuals and Companion guides cover the adaptive panels and local capture start. **TEST_REPORT_0.9.6.md** records software regressions; picture/audio acceptance with the production capture device remains a separate trial. Project schema 1, Companion 0.2.0 / API 0.5 / Feedback 1 and the approved icon are retained.

[page]

## 0.9.5 compared with 0.9.4

This release adds independent LTC and audio WAV recording, richer song information and more dependable project/workspace changes. Whole-setlist waveform rendering and USB LTC startup avoid unnecessary repeated work.

| Area | In 0.9.4 | In 0.9.5 |
| --- | --- | --- |
| Received LTC recording | Monitor and follow were available, without raw-signal file recording. | Save the monitored channel to a chosen 24-bit WAV, with independent Start/Stop. |
| Separate rehearsal sound | Audio could be attached to a song or captured with MOV. | Record selected-input Mono/Stereo to WAV/BWF, preserve first-sample show TC and automatically assign usable audio ranges to songs. |
| Whole-setlist waveforms | The selected song supplied the waveform view. | All linked song recordings are shown through a shared background peak cache; LTC provenance is excluded. |
| Song information | Songs had name, timing and BPM. | Add a saved multiline description and one of eight color labels; show the description on configured operator/director/tablet views. |
| Empty reference tracks | Timeline could show a missing-video prompt. | Songs with no video keep a clean timeline; assigned-clip range status remains. |
| Panel dragging | Drop overlays/deferred delivery could miss a panel move. | Native title/grip dragging, before/after insertion and cancellation when the document changes. |
| Collapse controls | Header constraints could reduce the clickable height. | Consistent 30 × 28 pt targets in docked and floating headers. |
| Opening projects | Old timeline content could remain when geometry/revisions matched. | Rebuild the native timeline for each loaded document and reject old queued clock/REC events. |
| New project | A demo concert could be used as the initial show. | 10 cameras, no songs and the virtual switcher enabled. |
| USB Follow LTC | Starting could reopen an already active monitor; benign startup notices could interrupt it. | Reuse a validated matching monitor/recent code and ignore notifications when the actual input format is unchanged. |
| Setlist navigation | Song selection during playback did not always seek. | Double-click or Go to song seeks to its start during internal playback, retaining J/K/L speed. |

[page]

### Two WAV workflows, independent of cue REC

In **Audio file recording**, **Record received LTC…** writes actual samples from the active LTC monitor. Choose a new WAV path, confirm sample reception, then stop and wait for Recording saved. It works while monitoring without Follow LTC or ARM. The raw signal contains the timecode and is not sent to reference playback by this recording action.

**Record audio + timecode…** uses a separately chosen input, first channel and Mono/Stereo layout. Start and stop it before or after the switcher rehearsal as needed: **REC** for Program, Preview and AUX changes remains independent. The first hardware sample is anchored against the show clock. **bext TimeReference** contains its sample address, iXML identifies fps/DF/clock, and BWF description retains project/song names. The display shows First sample TC and the clock source.

WAV uses native input sample rate, PCM 24-bit and RIFF/RF64 for long takes. Music recording has a **`.wav.clock-events.json`** sidecar for later seeks and clock changes; a continuous file retains its original starting TC. The clock-event source coordinates also support automatic timeline placement after finalization; it does not synthesize gaps in the original file. Existing files/sidecars are never overwritten. Normal quit waits for input shutdown and file finalization; failures preserve the accepted prefix and their reported reason.

### Recorded audio placed at its timecode

**Automatically place finished audio by timecode** defaults to ON. Forward 1x sample-mapped intervals intersect existing song ranges and save source In/Out into linked audio clips; an empty setlist creates songs named from the file. Midnight splits are supported. Existing audio is preserved, with **Replace audio in selected song** for an explicit replacement; **Place recorded audio** applies the latest source later when automatic placement was off. The result reports skipped/outside/ambiguous ranges, including pause, reverse and non-1x portions. A song currently keeps one range, so later takes of that same song need manual range selection.

WAV recording remains independent of switcher REC. Editing locks, REC or document activity defer placement in a FIFO queue. Pending coordinates and the latest completed source are saved with project settings and restored after reopening; normal quit finalizes the file and permitted placement before Save. New/Open requires recordings and placement to finish first. **Audio timeline start TC / Audio Source In / Out / Apply audio placement** allow precise local correction. Retiming the song can move its audio placement while keeping the original source range. Waveform and playback use the same mapping.

### Song descriptions, labels and all waveforms

Use **Setlist manager > Song description / Song color label**, then Save song. A description supports paragraphs up to 10000 characters; choose no label or Red, Orange, Yellow, Green, Teal, Blue, Purple or Pink. Save/Undo/duplicate retain these values. Color dots identify songs, and Whole setlist colors the corresponding headers and underlines without changing timing.

The current-song sections in Operator, Director and tablet can show the description, controlled through **Show song descriptions**. The full All upcoming cameras instruction queue remains available. Song-header tooltips include notes on the timeline. Whole-setlist waveform rendering reads each linked song recording in the background, shares peak results for reused files and discards obsolete work on project change. LTC import provenance does not become music.

[page]

### Project replacement and workspace controls

Each accepted loaded document gets a new session, even when it shares the project ID of another saved file. Native timeline content/labels are rebuilt and preceding clock updates or recorded intervals cannot alter the replacement. A new show starts with 10 camera lanes and no songs; add/import a song before editing shots. Reopening the last saved project remains available.

Panels can be moved by the native header grip or title. Dropping before/after another panel establishes its position; horizontal window groups use left/right insertion. Empty docks remain drop targets. Cancelled drags and callbacks from an older document cannot rearrange a newly restored workspace. Enlarged collapse/expand buttons retain their full 30 × 28 pt target.

### Follow startup and deliberate song navigation

Follow LTC reuses an already validated monitor for the same device/channel/format, including recent decoded TC. Benign USB startup notifications no longer reset it when the real input characteristics are unchanged. Actual format changes/disconnection still report a failure. This addresses the repeated-click startup path; Scarlett Solo/2i2 4th-generation hardware acceptance is still required.

Double-click a song in the compact setlist or Setlist manager, or use **Go to song**, to seek to its start while internal playback continues at the current J/K/L speed. LTC LOCK/holdover, switch-change REC and pending document operations retain their manual-navigation guards. A song without reference video no longer displays a missing-video timeline message.

Both manuals and Companion guides cover the new local recording workflow and its difference from **record-start / record-stop**. **TEST_REPORT_0.9.5.md** records software checks; physical ATEM/LTC/Scarlett/SSL listening and long-take acceptance remain separate. Project schema 1, Companion 0.2.0 / API 0.5 / Feedback 1 remain unchanged.

[page]

## 0.9.4 compared with 0.9.3

The main transport provides direct LTC synchronization control and clearer switch-change recording status. The switcher panel keeps output tiles alongside connection controls, and multi-file LTC import follows timecode order.

| Area | In 0.9.3 | In 0.9.4 |
| --- | --- | --- |
| LTC synchronization | Follow LTC was controlled in the input panel or settings. | LTC LOCK appears beside ARM and identifies whether following is enabled. Monitoring and incoming signal remain separate. |
| Switch-change REC | The header could show an outdated state around an asynchronous start/stop. | A recording command is tracked until its matching confirmation; delayed older status cannot overwrite the accepted state. |
| Switcher status layout | Output tiles appeared below connection controls. | Controls and diagnostics on the left, output tiles on the right, with independent vertical and narrow-panel horizontal scrolling. |
| Batch LTC-WAV import | New songs followed file selection order. | Ready preview rows follow decoded LTC; accepted new songs follow their final edited start TC. Existing manual setlist order is preserved. |

### Direct access to LTC following

Use **LTC LOCK** beside ARM to start or stop the existing Follow LTC mode. The button identifies whether the show clock is configured to follow LTC, rather than merely whether the audio input contains a signal. ON is green with a closed lock; OFF is dark with an open lock. ON includes waiting or holdover, without claiming that valid LTC is present. Received timecode and detailed waiting, lock and holdover states remain in LTC input. Starting or stopping following disarms automation; verify the position before enabling ARM. Monitoring alone continues to allow manual transport.

### Confirmed rehearsal recording

Header **REC** records observed switcher changes into timeline shots. ON is red, OFF dark, and Pending identifies an unconfirmed command: start stays dark and stop stays red until the newest confirmation. Its state is kept separate from captured picture/audio recording. Start and stop commands wait for matching confirmation from the internal recording engine; the visible status does not mistake an older queued update for the result of the new command. The recording routes, title defaults and final segment closure retain their existing behavior.

[page]

### Output tiles alongside controls

Program, Preview and AUX tiles are in the right column of Switcher status, beside connection and diagnostic controls. Each column has its own vertical scroll. A narrow panel exposes horizontal scrolling rather than placing outputs below the buttons. Enlarge or float the panel for a wider monitoring view. Output display filters, control permissions and recorded routes remain independent.

### Timecode order for imported songs

After the complete WAV analysis, successfully decoded rows are ordered by the read LTC; error rows remain visible. No preview row jumps during analysis. Import then orders the accepted new batch by each **final Start timecode**, including manual edits, and appends it to the existing setlist as one Undo operation. Existing manually arranged songs are not globally sorted or retimed. Equal final starts still fail overlap validation. Original LTC provenance stays unchanged, and the LTC files are never played.

The complete manuals and Companion guides have been updated in both languages. **TEST_REPORT_0.9.4.md** describes software checks; physical ATEM, LTC input and listening acceptance remain separate. Project schema 1, Companion module 0.2.0 / API 0.5 / Feedback 1 remain unchanged.

[page]

## 0.9.3 compared with 0.9.2

Songs can now be created from WAV recordings containing an audible LTC signal. A separate music or rehearsal recording can be assigned to each song for reference listening, while its video remains available.

| Area | In 0.9.2 | In 0.9.3 |
| --- | --- | --- |
| Song creation from LTC | Song name and timecode were entered in Setlist manager. | Scan one or several LTC WAV files offline; propose names from filenames, review/edit and accept the entire batch as one Undo. |
| Timing source | Live audio LTC monitoring and video TC metadata were available. | Read LTC from audio samples, infer the file-start TC from sample position and retain file provenance with the song. |
| Music with reference video | A linked audio file supplied a waveform; the video player's soundtrack took priority. | Keep the picture and select Automatic, Song audio or Video audio for one exclusive listening source per song. |
| Project persistence | Song audio paths and reference playback settings were saved. | Save LTC provenance, music link and per-song source choice; originals remain linked files. |

### Import timing files without hearing LTC

Choose **Import songs from LTC WAV…**, select WAV files and the project's frame rate/channel options, then run the cancellable background scan. Review each decoded start, duration and filename-derived **Song name**; edit names before committing or later in Setlist manager. Invalid/discontinuous LTC, ambiguity, overlapping ranges and timecode-day violations must be resolved before the complete batch can be accepted. A failed or cancelled operation does not insert a partial setlist.

**The LTC WAV is not music and is never assigned to the reference player by this import.** Its file path and decoded timing describe the song's origin. Add a separate recording if you want to rehearse with sound. Import does not start the clock, enable Follow LTC or arm outputs.

[page]

### Attach the recording to an existing song

Select the song and use **Attach audio recording…**. Playback starts from file zero at the song's start TC, without changing the name, bounds, shots or video segment. Add/relink/remove preserves original disk files. Automatic prefers the song recording when assigned; explicit Song audio recording and Reference video audio select only that source. The video can remain visible while the soundtrack is replaced by the recording.

Existing mute, volume, selected output, J/K/L and speed controls apply. Continuous native reference audio keeps the selected rate without repeated drift seeks; reverse audio remains muted. Source readiness and file errors are shown locally. Editing protection, rehearsal REC and stale-project/song checks remain in force. Save with Cmd+S; one accepted project edit has Undo.

The complete manuals and Companion guides describe the local workflows. **TEST_REPORT_0.9.3.md** records software validation; physical listening on SSL 2+/MacBook speakers and production LTC acceptance remain separate. Project schema 1, Companion module 0.2.0 / API 0.5 / Feedback 1 remain unchanged.

[page]

## 0.9.2 compared with 0.9.1

Each camera can define a default shot title, so switch-change rehearsal recording creates useful timeline blocks as the rehearsal happens.

| Area | In 0.9.1 | In 0.9.2 |
| --- | --- | --- |
| Recorded shot title | Every block received the fixed title **Rehearsal take**. | A separate default per camera; an empty setting uses its current display name. |
| Entering a title | Catalog titles were available when editing a block. | Type the REC default manually or select from project lists available to that camera. |
| Project saving | No separate recording title on a camera. | The default is retained in .kosaedit. Older projects get an empty value, so new blocks use the camera display name. |

### Set a title and use it in rehearsal

Open **Settings > Cameras** or **Output control > Recorded shot names**. Choose **Default shot name**. **Enter or Save** commits the complete draft; **Escape** discards it. Clear the entry or select **Use camera name** in the list menu, then commit to use the camera display name again. Text is a single line, surrounding whitespace is trimmed, and its limit is 4096 UTF-8 bytes.

REC uses the committed title when creating a block for each selected **Program, Preview and AUX**, including Stop REC closing the final interval. A change during REC can apply to an interval that is still open. Existing shots are unchanged. Save the project to retain the setting.

### Independence and editing protection

The default title does not alter the camera display name, input mapping or Capture filename. Companion camera-name imports preserve a custom title; only an empty default follows the new camera name. This metadata can be committed during ARM or REC in an unlocked project. One save creates one Undo step without restarting reference playback or configuring outputs. A stale draft cannot overwrite a changed camera or a different project.

The PL/EN manuals and Companion guides cover the new workflow. **TEST_REPORT_0.9.2.md** records regression checks; hardware acceptance remains a separate step. Project schema remains 1, Companion module 0.2.0 / API 0.5 / Feedback 1.

[page]

## 0.9.1 compared with 0.9.0

This release improves two everyday timeline tasks: Q/W cue editing with assigned reference video, and changing common shot parameters without opening the large editor.

| Area | In 0.9.0 | In 0.9.1 |
| --- | --- | --- |
| Q/W and video | Ripple could alter a video segment; an edit inside it was rejected. | Video does not participate in ripple. Its file, proxy, metadata, In/Out and placement remain unchanged. Cues and markers still close the selected time. |
| Song length with video | All-output ripple shortened the song. | The song's start and duration remain fixed when video is assigned, including songs with an additional audio file. |
| Shot double-click | Opened the full Edit shot window. | Opens a small editor beside the block for title, notes, camera, output, start and duration. |

### Q/W with a fixed reference

There is no need to unlink reference video before editing cues. **Q** still removes cue time from the previous edit to the playhead; **W** removes it from the playhead to the next edit. **All outputs in this song** ripples cues and markers while preserving the complete video assignment and song range. This also applies to legacy `videoPath`, a currently missing file and MXF without readable timecode. Normal project-data validation still applies.

Without video, the earlier song-shortening policy and standalone-audio guard remain. **Selected output only** preserves duration, markers, other outputs and media. **Option-Q/W** still performs regular trimming without closing time.

### Small editor beside the shot

**Double-click** a body, edge or shot in the dense overview to open **Quick edit shot**. Choose a catalog title or type one. **Save shot / Enter** accepts the complete draft in one Undo step. **Shift-Enter / Option-Enter** adds a line in notes. **Escape, Cancel, X or an outside click** discards the draft; leaving a field does not save. **Full editor…** transfers the draft to the full editor without committing it.

Exact placement still rejects same-output collisions and respects timecode bounds, ARM editing policy and project protection. A stale draft cannot overwrite a changed shot or a different project. Double-clicking another song's shot does not seek the live show clock.

### Documentation and validation

The PL/EN manuals cover the new behavior, with an authentic native quick-editor image and a fixed-reference diagram. **TEST_REPORT_0.9.1.md** describes regression coverage. Software tests use isolated projects and adapters; they are not physical ATEM, LTC or capture acceptance. Project schema remains 1, Companion remains 0.2.0 / API 0.5 / Feedback 1.

[page]

## 0.9.0 compared with 0.8.5

Historical release description for 0.9.0. Q/W reference-video behavior changed in 0.9.1, as described above.

This release adds project-specific operator and director presentation, faster timeline editing, configurable virtual outputs, expanded capture recording and an editing password. The continuous reference-audio control and native shot-edge tracking from earlier releases are retained.

| Area | In 0.8.5 | In 0.9.0 |
| --- | --- | --- |
| Monitor views | Mostly fixed sections with separate view preferences. | Visibility, section order, camera scope, cue fields, text scale and director timeline are stored per project. |
| Timeline editing | Horizontal moves and edge trims. | Vertical camera changes, playhead snapping, Q/W ripple and Option-Q/W regular trim, typed shot Copy/Paste and Cmd-N new shot. |
| Capture recording | One recording profile with fewer limits and diagnostics. | H.264, HEVC or ProRes 422; quality, audio channels, disk floor, signal timeout, duration limit and USB/camera resolution. |
| Virtual switcher | Fixed topology. | 1–4 M/E and 0–64 AUX, stored per project. Output display, control permissions and rehearsal monitoring remain separate. |

### Timeline editing and shortcuts

Click the timeline to give it keyboard focus. Drag the body vertically in **Camera lanes** to change the camera, while horizontal movement changes timing; the output route remains unchanged. Both edges still trim duration. **Playhead snap** is independent of the neighbor magnet. One committed drag creates one Undo; Escape cancels it.

**Q** removes the interval from the previous edit to the playhead; **W** removes the interval from the playhead to the next edit. Choose **All outputs in this song** or **Selected output only**. The song-wide mode moves cues and markers and shortens that song. Later songs retain their absolute timecodes. Route-only mode leaves the song, markers and other outputs unchanged. **Option-Q / Option-W** perform regular trims without closing the gap. This follows the documented Adobe Premiere Pro distinction between ripple and regular trim.

**Cmd-C / Cmd-V** copy and paste the selected shot at the playhead in the same project, including title, notes, camera, route and transition settings. Paste creates a new identity and rejects overlaps or an out-of-song position. Text fields retain ordinary text Copy/Paste. **Cmd-N** opens New shot; **Cmd-Shift-N** creates a new project. ARM disables project edits by default; Allow live editing can change that policy. Q/W and transport navigation also require LTC follow and rehearsal REC to be stopped. Password protection always blocks project edits.

Double-click a title or notes in **Inspector**, **Edit shot** or **Cue list**: Enter saves, Escape cancels. Project and camera name lists remain available.

[page]

## Monitor views, recording and project protection

### Operator and director presentation

**Settings > Operator and director views** controls visible sections and their order separately for each role. Operator views support a selected-camera queue and **All upcoming cameras**; cue title, notes, route, start timecode and countdown can be shown independently. Presets, text scale and cue-count limit simplify setup. Director settings include timeline style, whole setlist and row height. The saved configuration applies to native displays and browser operator pages; an explicit browser camera/all selection overrides its default scope.

### Capture and output management

Capture options select video codec/quality, audio layout, a free-disk safety floor, signal timeout and automatic duration limit. Camera/USB inputs support device default, 720p or 1080p when available; restart capture after changing this setting. DeckLink uses the detected SDI/HDMI format. Recording status reports resolution, codec, channels, sample rate, written bytes, free disk and encoder backlog. Overload and timestamp problems are reported; signal loss, a duration limit or the disk threshold finalizes the healthy prefix where possible. Validate the resulting recording before relying on it.

The **Virtual switcher** has configurable M/E and AUX counts and affects rehearsal only. Retained outputs keep their routing; new outputs start at BLACK. **Displayed switcher outputs** selects Program, Preview and AUX tiles without changing output-control permissions or the routes monitored by rehearsal REC. Main-window minimize and maximize/restore controls have larger hit areas.

### Password and compatibility

**Settings > Project protection** sets an editing password. The main lock button and **Cmd-Option-L** lock or request unlock. Protected projects reopen locked; a password operation from a previous project/session cannot unlock the current one. Playback, LTC, monitor views and switcher operation remain available. Stop rehearsal REC before locking.

**This is an application editing guard, not file encryption.** Project data and saved access tokens remain readable in the project file. An older application or direct file editing can bypass the guard. There is no password recovery inside the application. Store a backup before enabling protection.

The project schema remains 1, Companion remains 0.2.0 / API 0.5 / Feedback 1. The updated PL/EN manuals cover the complete current interface and include diagrams, examples and screenshots from an inert demonstration project.

### Validation limits

Software regression results and scope are documented in **TEST_REPORT_0.9.0.md**. Tests use isolated preferences, inert adapters and synthetic video/audio; they do not control the user's show. Physical ATEM/LTC/capture tests and listening on SSL 2+ or MacBook speakers are still required. Ripple editing cannot remove an interior interval from a single reference-video clip because that would require split media; standalone song audio also cannot be globally rippled. Use route-only ripple or regular trim for these cases. No unsupported PTZ or cloud collaboration is claimed.

[page]

## 0.8.5 compared with 0.8.4

Fixed shots ignoring mouse drags when the timeline was zoomed out. Earlier tests called grips directly and missed the complete view's restriction. New regression tests dispatch input through the full window and application event queue.

| Area | In 0.8.4 | In 0.8.5 |
| --- | --- | --- |
| Editing when zoomed out | Below 4 px/s the overview disabled gestures even on wide blocks. | Sparse timelines keep editable blocks at every scale, including Fit. |
| Mouse movement | Shot bodies used a separate SwiftUI gesture. | Body and both edges use native mouse tracking. |
| Dense timelines | Native control limits depended on zoom. | A shared budget of 256 blocks; selection may add one block. |

### Timeline operation

Drag the right edge to change the end, the left edge to change the start, or the body to move the shot. One Undo restores the entire committed change. Magnet snapping, song bounds, the one-frame minimum, independent Program/Preview/AUX routes and the armed editing lock remain available. Escape cancels a drag.

In a dense overview, select a shot to expose its grip. Very short blocks expose the right grip; zooming in makes left-edge editing easier. Native click and focus detection for J/K/L and arrow navigation was corrected as well.

### Other fixes and performance

- Waveform analysis uses Accelerate: a 180 s, four-channel, 48 kHz benchmark averaged **89.72 → 24.39 ms**, or **3.68x faster**, with identical peaks. This measures waveform computation, not audible hardware playback.
- Late media metadata and camera deletion confirmations cannot modify another project.
- Alternative-camera prompts refresh edited shot titles while preserving the decision and transition time.
- Operator views clear stale tally when state publication stops. The response timeout now also covers the JSON body.

Complete mouse routes were tested in Camera lanes, Edit track and the whole setlist at 25, 3.75 and 0.1 px/s, together with timing, projects, media, networking and interface modules. Detailed results and verification limits are in **TEST_REPORT_0.8.5.md**. Physical hardware tests and audible SSL 2+/MacBook playback were not performed. The project schema and continuous reference-audio behavior from 0.8.3 are retained.

[page]

## 0.8.4 compared with 0.8.3

This historical release improved mouse trimming, used the latest approved app icon and included bilingual changelogs. The zoomed-out editing restriction was removed in 0.8.5. The following pages also compare 0.8.3 with 0.8.2.

| Area | In 0.8.3 | In 0.8.4 |
| --- | --- | --- |
| Shot edges | A narrow right handle, difficult to grab on short shots. | Start and end handles, larger mouse targets, a resize cursor and live duration feedback. |
| Resize preview | The new preview width was centered within the old block width. | Preview keeps the correct shot anchor while changing its edge. |
| Commit | The gesture used data captured when dragging began. | Releasing the mouse rechecks the project, shot, edit lock and current collisions. |

### Changing duration with the mouse

- Drag the **right edge** to change the end and duration while keeping the shot start.
- Drag the **left edge** to change the start and duration while keeping the shot end.
- Drag the **body** to move the entire shot without changing its duration.

While dragging, the preview shows duration in frames and timecode. The magnet and optional beat snapping remain available. A shot lasts at least one frame; its edge stops at the song boundary or an adjacent shot on the same output. Program, Preview and individual AUX routes retain independent ranges.

Mouse trimming does not extend the song or move later songs. To extend a song, enter an explicit duration in **Inspector** or **Add/Edit shot**. Short blocks show only the right grip. Zoom in with **+**; if a block remains too narrow, extend it with the right grip or edit its start in Inspector. The full-show overview also requires zooming in to edit edges. Escape cancels edge dragging. The armed edit lock still applies. A committed change creates one Undo step.

### Icon and documentation

The package uses the latest generated image: the red 3D emblem on a graphite tile, in the approved version reduced by approximately 10%. Building the application exports all ICNS resolutions from this image and assigns the icon to the macOS package.

**Documentation > Dziennik zmian / Changelog** opens the bundled Polish or English PDF. Companion remains **0.2.0 / API 0.5 / Feedback 1**. The project format and existing playback features are retained.

[page]

## 0.8.3 compared with 0.8.2: audio

These changes address recurring reference-audio interruptions reported on SSL 2+ and MacBook speakers. Player control was improved; physical listening was not part of the software tests.

| Area | In 0.8.2 | In 0.8.3 |
| --- | --- | --- |
| Continuous playback | Gentle rate correction chased the show clock. | The player keeps the selected rate; drift alone does not change playback speed. |
| Buffering | A temporary effective rate of 0 could repeat the start command. | The last command is cached for each player; waiting does not repeatedly reissue it. |
| Audio processing | The spectral algorithm, configured when loading. | The timeDomain algorithm, also configured once per playback item. |
| Video previews | Native controls could operate the player independently. | Small and large previews use application transport and J/K/L. |

### Behavior during a show

At normal native playback speed 1x, the player retains 1x. The same rule applies to other selected rates and **Follow LTC**. **Reference offset** displays the difference from the show clock. **Resync reference** aligns media once at the operator's request, without changing the show clock or switcher control.

Starting, changing direction, manual seeks, genuine TC jumps and segment boundaries still align or stop preview. **K** also cancels a pending resume while buffering. Replacing the player or actually changing the audio output resets its cached command. Reverse audio remains muted; codecs without native fast playback support use silent frame preview.

Mixing of all audio tracks is retained. The timeDomain algorithm preserves pitch at supported native rates. J/K/L still supports speeds up to **8x**, as in the earlier release.

### What the tests established

Two scenarios of **180 simulated seconds** each, with timestamp jitter at 2- and 5-second intervals, produced **0 seeks and 1 initial rate command** per scenario. A 60-second waiting and buffering recovery scenario was also checked. Offline Sony FX6 decoding confirmed continuity of 30 seconds from each of four channels and correct mixing.

These results cover player commands and decoded data. They do not confirm that all glitches are resolved at a physical output. Before rehearsal, listen for several minutes at 1x on each intended device, then check pause, seeking and Resync.

[page]

## 0.8.3 compared with 0.8.2: shots

### Exact duration instead of clipping the input

The Inspector's previous **1.853** value was not a fixed application limit. The number was immediately clipped to the available range while typing. **Duration · frames** now retains the complete draft and commits it only on Enter or field exit.

| Action | In 0.8.2 | In 0.8.3 |
| --- | --- | --- |
| Entering a long shot | Editing could stop at the available range. | Enter values such as 10000 or 12000 frames; typing does not change the project before committing. |
| Ending beyond the song | Duration edits were clipped to the song end. | An explicit duration can extend its own song if boundaries and collisions allow it. |
| Output conflict | The requested length could be silently shortened. | An exact save reports an error and retains previous timing. |

Enter frames **without separators**, for example **10000**, rather than **10,000**. Add/Edit shot saves the same exact duration. One Undo restores the shot and song duration together. Media, markers and later song positions are retained.

With **Auto scene**, the edit cannot pass the next song's start; the TC day end always remains a limit. Collision checks apply to the same output, including different cameras. Explicit **Replace this time range** still trims or splits blocks. **Until next cut / Set duration to song end** use the existing song end.

### Icon introduced in 0.8.3

The custom icon uses the supplied red emblem, a 3D finish, a rounded graphite tile and centering. The final choice was the version reduced by approximately 10% from the first approved 3D design. Generative sizing is approximate; the original image was preserved. Version 0.8.4 uses this same latest image.

### Verification scope and compatibility

Version 0.8.3 passed **758 software checks**: Core 275, application state 160, native interface 290 and offline audio 33. Three skipped UI interactions are excluded. There was no physical SSL 2+/MacBook listening test or live ATEM, LTC or capture test.

Camera-assigned shot name lists, zoom/Fit, J/K/L up to 8x, project settings and Companion are retained from earlier releases. They are not new in 0.8.3 or 0.8.4. The update does not change the project schema.

Comparison sources: **CHANGES_0.8.4.md**, **CHANGES_0.8.3.md**, **CHANGES_0.8.2.md** and **TEST_REPORT_0.8.4.md / TEST_REPORT_0.8.3.md** in the project's docs folder. The reports separate software testing from hardware acceptance.
