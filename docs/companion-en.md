# KosaEdit
Bitfocus Companion and network integration
EN | 0.12.1 (38) | Module 0.4.1 | API 0.7 / Feedback 1 | 2026-10-20

A complete setup and operation reference for KosaEdit Control module 0.4.1, HTTP API 0.7 and feedback schema 1. Configure a private rehearsal project before using physical show outputs. The integration package is supplied locally with KosaEdit; it is not a Bitfocus-certified module.

[page]
[toc]

## 1. Installation and connection
Version **0.12.1 (38)** includes module **0.4.1**, **API 0.7 / Feedback 1**. New actions apply camera description favorites, copy the preceding same-camera shot description, set review flags and select the next shot to describe without seeking the clock. Existing frame/cut navigation, cue-text editing, default recorder titles and J/K/L up to 8x remain. Description actions require KosaEdit 0.10.0/API 0.7; earlier metadata editing works from API 0.6. Projects reopen stopped and disarmed at 1x; start the server explicitly using saved token/ports.

1. Use Companion **4.1.4 or newer** with the Node 22 module runtime. In Companion → Modules select **Import module package** and choose `output/companion/companion-module-kosaedit-control-0.4.1.tgz` from the KosaEdit folder.
2. Add the **KosaEdit** connection. This private module is supplied with KosaEdit; it does not require a module-store listing.
3. In KosaEdit, open Settings → Network control, select the HTTP port, copy the **Companion control token** and start the network server.
4. In Companion, set Mac host/IP (without `http://`), port and access token. Leave the polling interval at **200 ms** initially. The connection becomes green after fresh feedback arrives.
5. Open Presets → KosaEdit and drag **ARM**, **DISARM**, **REC**, **LTC**, **LTC IN** and switcher status onto the button page. Camera presets are populated from the project, up to 40 cameras.
6. For another M/E or AUX, edit both the camera action and the **Camera currently on output** feedback on the button. Public route numbers start at 1; camera IDs are KosaEdit IDs.

The supplied presets show observed state and include a red **OFFLINE** override. ARM/REC are red when active; DISARM/LTC/connection are green; PAUSED and rehearsal output indicators are amber. Colors can be edited in the button's Feedbacks tab. API availability and switcher connection are separate indicators. A disconnected API never reports DISARMED as a confirmed state.

Import instructions follow the [official Companion Modules guide](https://companion.free/user-guide/v4.1/modules/). Source and in-module help are in `Integrations/Companion/companion-module-kosaedit-control`. Importing the package is a manual setup step; KosaEdit does not edit your existing Companion connections.

### Timeline zoom alignment in 0.12.1
The local timeline keeps long Program, Preview and AUX shot blocks aligned to one horizontal time reference while zooming, including blocks wider than the prepared visible slice. This is a display-geometry correction; project timing, routes, manual navigation and control commands keep their existing behavior. **Module 0.4.1 / API 0.7 / Feedback 1** remain unchanged, so an installed 0.4.1 package needs no reimport for this patch.

### Native timeline hotfix 0.10.1
KosaEdit **0.12.1 (38)** retains the native playhead-drag fix and all existing actions. Install the **0.4.1** package to obtain STOP/DISARM priority, TTL and stale-command rejection. **API 0.7 / Feedback 1**, project schema and action IDs remain compatible; an existing 0.4.0 module can still connect but does not gain the new queue behavior until upgraded.

### Compact local server panel
At 430 pt or wider, or at least 320 pt wide and at most 180 pt high, Network server places status/HTTP/OSC and compact controls alongside one another; a narrow or tall side panel remains vertical. Its settings gear opens Network control and the module symbol has a full tooltip. Moving/resizing it does not start the server, change ports/token or extend the API. Starting remains explicit.

Local Capture offers **Record video…** for picture alone when a camera/USB source has no assigned audio input or **No audio · video only** is selected. With configured/embedded sound, **Record video + audio…** still requires its samples. **capture-record-stop** ends either MOV mode; the module still cannot choose its file or start capture recording. **record-start / record-stop** and independent WAV remain separate.

### Preferences, HyperDeck and video matching
**Cmd+,** or **Workspace > Preferences…** opens unified settings with search across 19 sections. Panel gears still open their corresponding section. **Preferences > HyperDeck** configures a separate TCP connection, default 9993, transport, Record and explicit Follow application timeline. Companion module 0.4.1 adds no dedicated HyperDeck actions or feedback. After following is enabled locally, existing Play/Stop/seek clock changes can guide its playback; follow never initiates Record. Disconnection/project replacement disables it, and opening a project never connects the deck.

**Preferences > Match video by audio** locally compares music and a video soundtrack from the same performance. Choose 4-90 s, review Similarity candidates, open the required muted Preview candidate and explicitly Apply matched segment. Audio, timecode and shots stay unchanged. No remote file import, match approval or new analysis feedback is exposed. A tentative result does not confirm picture alignment; verify it on the Mac and save the project.

### Music recordings and imported LTC files
Use **Import songs from LTC WAV…** locally to create songs; attach music separately. LTC is never played. Companion does not select/import Mac files; existing song and seek actions work after acceptance.

Imported LTC-WAV songs are appended in final start-timecode order, including edited starts. Existing manual setlist order is retained. Recheck indexed song buttons after adding or arranging songs; select-song with songID identifies a particular song regardless of position.

**Listening source** is saved per song: Automatic prefers attached song audio; **Song audio recording** or **Reference video audio** selects that source explicitly. Only one is heard, while video picture remains. Existing mute, volume and audio-output actions apply to the chosen source. J/K/L controls the show clock; reverse audio stays muted. Check file/source readiness locally and save the project.

### Local WAV recording and song context
**Audio file recording** in LTC input, Capture / recording or Preferences > Capture adds two local recording modes. **Record received LTC…** saves the monitored signal to a raw WAV. **Record audio + timecode…** uses a separately selected input, Mono/Stereo and its own Start/Stop to save 24-bit PCM with BWF first-sample TC. The show clock, including Follow LTC and offset, supplies this metadata. Keep the audio WAV and its `.wav.clock-events.json` sidecar together if the clock changes during the take.

**record-start / record-stop** still operate timeline switch-change recording only. They do not start or stop either WAV mode. **capture-record-stop** remains MOV capture only. WAV file selection and recording control are local; module 0.4.1 adds no WAV actions or dedicated WAV feedback. Check each local status before finishing a production.

**Automatically place finished audio by timecode** is ON by default locally. Completed forward 1x sample-mapped ranges link to matching songs with source In/Out; an empty setlist can create songs from the take. Existing song audio is preserved until **Replace audio in selected song**. Paused/reverse/other-speed or ambiguous sections are reported for manual placement. Editing locks, switch-change REC and document activity defer the FIFO queue; Save/recovery retains it and the latest source coordinates. **Place recorded audio** and range fields remain local. Companion does not import these files or expose a new placement action.

Song descriptions and eight color labels are saved locally with the song. Rich `GET /api/state` includes `sceneDescription` and `sceneColor`, while the tablet operator uses the configured **Show song descriptions** visibility. Companion's existing song variable remains the song name; it does not become a description variable. Description/color edits do not change camera-name mappings, cue UUIDs or setlist indexes.

A fresh project now contains 10 cameras, no songs and enabled Rehearsal outputs. Add/import songs locally before assigning position-based song buttons. Project replacement rebuilds the native timeline and invalidates old document events; save and check the new file's banner before resuming. Double-clicking a setlist song during internal playback keeps the current shuttle speed, subject to Follow LTC/REC guards.

### New in 0.11.0: separate monitoring credentials
In **Preferences > Network control > Network access roles**, create a labeled operator link for one camera or All upcoming cameras. The director link is read-only for all cameras. Copy operator link in the Network server panel now uses the director credential, preserving camera selection without granting commands.

Use **Companion control token > Copy token** in Companion. Existing connections can keep the older token while **Allow existing HTTP / OSC control token** is enabled. The dedicated token supports HTTP and OSC. Module **0.4.1 / API 0.7 / Feedback 1** retains compatible IDs; import the 0.4.1 package to receive the queue improvements.

Revoke link or deleting an operator grant invalidates that address immediately. Revoke all monitor links rotates director/operator credentials while retaining their labels and assignments; copy fresh links afterwards. Rotate control token requires updating Companion. Revocation cannot undo a previously dispatched hardware command. Project/recovery files retain credentials without encryption.

`GET /api/session` reports role, cameraID, readOnly and canControl without secrets. Read-only `/api/state` excludes selected-cue edit data, audio devices and reference-player details. Camera-specific links filter instructions on the server; changing camera/view/control parameters cannot widen permission. Use a control token for `/api/control` and `/api/feedback`.

### Local timeline editing additions
The editor adds group Cmd+C/V and body dragging, Option-drag rolling at a shared edge, Cmd+B split, Option+Left/Right cut adjustment by one frame (with Shift: five), and project-owned visibility/editing locks for camera/output lanes. Module 0.4.1 adds no remote group-paste, rolling, split or lane-lock actions. Its existing metadata actions respect the relevant editing permissions.

## 2. Button feedback and design
Boolean feedback also includes editing_allowed, project_locked and cues_selected. Existing feedback includes ARM/DISARM/PAUSED, clock running, rehearsal switch recording, video/audio capture recording, LTC following, LTC monitoring, incoming LTC signal, switcher connection, rehearsal mode, camera on a selected Program/Preview/AUX output and output control permission. The same camera can illuminate several route buttons at once. LTC signal feedback continues while following is disabled.

The main KosaEdit transport now provides **LTC LOCK ON/OFF** beside ARM. It controls the same following state as Companion's LTC action/feedback, independently of LTC IN signal monitoring. ON can include Waiting for LTC or Internal holdover. **REC ON/OFF/Pending** identifies the local switch-change recorder: starting becomes red only after the newest command is confirmed; stopping retains red until confirmation. This is separate from capture_recording, and does not require a different REC command.

Set button text to variables such as `$(kosaedit:timecode)`, `$(kosaedit:song)` or `$(kosaedit:received_timecode)`, replacing `kosaedit` with your connection label. Available variables include `online`, `armed`, `automation`, `running`, `recording`, `capture_recording`, `capture_phase`, `ltc_following`, `ltc_signal`, `ltc_monitoring`, `switcher_connected`, `switcher_status`, `clock`, `show`, `song`, `song_id`, `state_age_ms` and `last_command_error`.

Output variables are generated for available routes. Examples: `program_1_camera`, `program_1_name`, `program_1_input`, `program_1_managed`, `program_1_record`; use the same suffixes with `preview_2` or `aux_3`. `camera` is the project camera ID, `input` is the physical switcher input ID. Unknown or stale values clear instead of retaining an old tally.

Quick camera renaming in KosaEdit updates output-name variables on the next feedback publication. Camera IDs, physical input IDs and route assignments stay unchanged, so existing camera action/feedback buttons continue to target the same source.

The module polls authenticated `GET /api/feedback` (schema 1), approximately five times per second. Request failures invalidate feedback; unchanged publication timestamps invalidate it after the greater of two seconds or four poll intervals. Elapsed time is measured on the Companion machine, so Mac clock offsets do not create false timeouts. This is operator indication, not frame-accurate triggering. Commands are explicit, serialized and never retried or replayed after network loss; accepted commands do not optimistically light a button.

**REC** starts/stops switch-change rehearsal recording. Video/audio recording starts locally in Capture to choose its destination; Companion can stop an active recording. Permission-denied commands appear in `last_command_error`; check Output control locally.

Software tests exercise HTTP and the real Companion module IPC lifecycle, including disconnect clearing. Physical Stream Deck USB behavior and production ATEM/network latency still require a rehearsal.

## 3. Camera names from ATEM variables
### An ATEM connection as the name source
1. Open your ATEM connection's variable browser in Companion. Copy its actual input-name variables; their identifiers depend on the module and connection label.
2. In the KosaEdit connection, enter **Camera-name mapping (JSON object)**, for example:

```json
{"1":"$(atem:input_1_name)","2":"$(atem:input_2_name)"}
```

`atem` and `input_1_name` are examples, not guaranteed variable names. Keys `1` and `2` identify KosaEdit cameras. Values may also contain literal text.

3. Add the **SYNC CAM NAMES** preset or **Sync configured camera names from Companion variables** action, then press the button.
4. Check the labels in KosaEdit and Save. All mapped labels change in **one Undo** operation, retaining input IDs, shots and alternative assignments; importing is allowed while armed when the project is unlocked.

**Import one camera name from Companion** accepts a single camera and text or a variable. Each mapping value expands separately, preserving quotes and Polish characters. An empty/unresolved variable, missing/duplicate camera or invalid name rejects the entire import without partial changes. Each import request accepts up to 40 mapped cameras and 256 characters per name; this is not a total project-camera limit.

### Importing after connection
**Automatically sync these names after connection / reconnect** defaults to **off**. If enabled, the mapping is applied once after fresh connection/reconnect feedback, not every 200 ms. Press Sync again after changing an input name. Import can replace manual project labels. Rejected imports are not retried until another explicit Sync or a new opted-in connection.

Existing action and feedback IDs stay stable when upgrading from 0.3.0 to 0.4.1. The older module remains compatible with the new app; the new navigation and metadata actions require KosaEdit 0.9.9/API 0.6. The module reports an update requirement on an older application.

### Camera display name and recorded shot title
KosaEdit 0.9.2 lets each camera define a **Default shot name** locally in Preferences > Cameras or **Output control > Recorded shot names**, manually or from that camera's project title lists. The existing Companion camera-name actions change only the display name; they leave a custom default title untouched. If the default is empty, a new recorded block uses the current camera name, including a name imported from Companion.

**record-start / record-stop** use the same title rule for every selected Program, Preview and AUX route. The title is copied when each observed interval is closed, including the final open take at Stop REC. A committed title change during REC can apply to an interval that has not closed yet; existing blocks remain unchanged. Save the `.kosaedit` project locally to retain the camera default. This is timeline switch-change recording and does not rename a Capture MOV file. The new camera_default_title action edits this setting remotely with current edit permission and expected-text checks; see chapter 4.

## 4. Variables and cue information
Feedback covers video readiness, effective mute, pending camera choice, a camera's active cue and clock direction. A scheduled cue and the actual output remain distinct.

| Group | Variables |
| --- | --- |
| Camera and clock | camera_N_name, playback_speed, playback_direction |
| Cues | current_cue, current_cue_id, current_cue_camera; next_cue, next_cue_id, next_cue_camera, next_cue_timecode |
| Markers | current_marker, next_marker, next_marker_id |
| Camera choice | choice_request_id, choice_primary_camera, choice_alternative_camera |
| Reference audio | media_ready, media_has_audio, audio_muted, audio_effective_muted, audio_volume, audio_output_uid, audio_status |

`audio_muted` is the requested setting; `audio_effective_muted` also reflects actual preview mute. Current-cue variables describe the first active entry; **Camera used in an active timeline cue** checks camera activity across all published routes. It does not replace physical Program/Preview/AUX feedback.

### New editing actions in module 0.4.0
| Action ID | Button action and options |
| --- | --- |
| navigate | Timeline: step one frame / jump to adjacent cut. Choose previous-frame, next-frame, previous-cut or next-cut; Whole setlist is off by default. |
| edit_cue | Edit cue name / description from text or variables. Target First active cue, Next upcoming cue or a UUID present in current feedback; replace Name, Description or both atomically. Empty text clears that field. |
| camera_default_title | Set camera default name for newly recorded cues. Choose a project camera and text/variable; empty text restores the camera-name fallback. |

Navigation uses the same rules as timeline arrows: it seeks, retains internal playback if already running, preserves ARM and applies the configured seek policy. Follow LTC/holdover and switch-change REC prevent manual navigation. Whole-setlist navigation crosses songs in displayed setlist order; the default stays in the selected song. The command does not change the local timeline zoom or selection scope.

Metadata actions require current edit permission: the project must be unlocked and not busy opening/saving; ARM requires **Allow editing while armed**. Switch-change REC alone does not prohibit a text edit when permission remains available. Accepted text changes create one Undo, preserve timeline time/camera/routes and do not seek or reload reference media. Save on the Mac to persist them. A changed camera default affects new recorder blocks, including an interval still open at the next close; already created blocks retain their names.

The module captures project UUID, opened-document session UUID and the expected old text from fresh feedback. If another editor changes the targeted field, a project is reopened/replaced, the cue disappears or feedback goes stale, the action fails instead of overwriting newer text. Check **last_command_error**, wait for fresh feedback and explicitly press again. Variables are expanded at the button press; unresolved variables are rejected. A configured empty string is an intentional clear, so check the variable's meaning before assigning a cue-text button.

### A Stream Deck page for instructions
1. Add the **editing** preset for permission and selection count, plus **cue_notes** and **next_cue_notes** for read-only descriptions. Preset IDs identify the supplied definitions; their visible button text uses variables.
2. Add an **edit_cue** action to a prepared instruction button. Choose Next upcoming cue, Description and a literal instruction such as “Wide stage, hold until chorus” or your own Companion variable.
3. Press once in a rehearsal project; verify the cue on the Mac. Use local Undo if the instruction is unsuitable, then Save.
4. Configure **camera_default_title** separately for REC naming. Existing camera-name synchronization changes the display label, not a custom recorder title.
5. Add the four **navigate_previous-frame**, **navigate_next-frame**, **navigate_previous-cut**, **navigate_next-cut** presets for arrow-style review. Stop Follow LTC/REC before using them.

**editing_allowed** is true only while a metadata edit is currently permitted. **project_locked** reports the password lock; **cues_selected** is true when at least one timeline shot is selected. Offline feedback makes these indicators false and clears their variables. A selection count is a local edit selection, not the number of active cameras or current outputs. The selected cue UUID may refer to a future cue; it need not be the active one.

| New variables | Meaning |
| --- | --- |
| current_cue_notes / next_cue_notes | Full notes for the first active cue / next upcoming cue. |
| editing_allowed / project_locked | Current edit permission / password-lock state, 1 or 0. |
| selected_cue_id / selected_cue_count | Primary selected timeline cue UUID / selection count. |
| project_id / document_session_id | Project identity / current opened-document session. |
| camera_N_default_shot_name | Camera N's custom default title; empty means the camera-name fallback. |

Example button text: `$(kosaedit:next_cue)` followed by `$(kosaedit:next_cue_notes)`. Match `kosaedit` to the connection label. Long descriptions are preserved in variables but may not fit a physical key; use short dedicated instruction buttons or the operator screen for paragraphs.

Project title/description catalogs remain managed on the Mac: **Timeline > Manage shot description lists…** and the title manager. A camera can use several lists. The description catalog supports 128 lists, 512 entries per list and 4096 characters / 65,536 UTF-8 bytes per entry. Line breaks do not split entries; choosing one copies the complete text into notes. Older `.kosaedit` files load an empty description library. Module 0.4.1 does not download catalogs or manage their assignments; configure Companion text/variable buttons for the phrases you need.

### Direct HTTP: guarded text edits
These commands use authenticated POST `/api/control`. Copy current project/session/cue IDs and exact expected strings from a **fresh** `GET /api/feedback`; use the raw title, which can be empty, rather than a displayed fallback. Replace every example value. The module supplies this context automatically.

```json
{
  "action": "navigate",
  "direction": "next-cut",
  "wholeSetlist": true
}
```

```json
{
  "action": "edit-cue",
  "projectID": "PROJECT_UUID",
  "documentSessionID": "SESSION_UUID",
  "cueID": "CUE_UUID",
  "title": "New name",
  "expectedTitle": "Exact old name",
  "notes": "Wide stage\nHold until chorus",
  "expectedNotes": "Exact old description"
}
```

Send only title plus expectedTitle, notes plus expectedNotes, or both pairs. A combined change is atomic: a mismatch in either expected field rejects the entire edit with 409. For camera defaults, use this recipe with the source's exact current **defaultShotTitle**, including an empty string:

```json
{
  "action": "camera-default-title",
  "projectID": "PROJECT_UUID",
  "documentSessionID": "SESSION_UUID",
  "sourceID": 4,
  "title": "Drum fill",
  "expectedTitle": ""
}
```

The complete HTTP request is limited to **2 MiB (2,097,152 bytes)**, including headers and encoded JSON; headers have a separate **64 KiB (65,536-byte)** limit. Requests exceeding either limit return **413**. Each cue field permits 65,536 UTF-8 bytes, and the request budget accommodates old/new name and description pairs with JSON escaping. Camera defaults are one line, up to 4096 UTF-8 bytes. These actions do not expose the desktop clipboard, password unlock, file dialogs, WAV starts or catalog management.

## 5. Output permissions and recording modes
Before using camera buttons, grant the relevant routes locally in Output control > Control. Program and Preview M/E 1 are enabled by default; other M/E and AUX require selection. A command targeting a monitor-only route returns HTTP 409. Allow macro commands defaults to off; enable it only for prepared show macros, which may change settings outside the route selection.

Record changes chooses routes for rehearsal switch recording. record-start/record-stop operate that timeline recording. MOV capture recording with audio starts locally from Capture; the API does not choose a recording destination on the Mac.

GET /api/state includes outputs: kind, index (one-based), label, inputID (string), managed and record. Unavailable current read returns empty inputID; switcherConnected distinguishes connection state. captureRecording includes phase, seconds, videoFrames and audioFrames. allowMacros reports project permission. Monitoring does not grant write access. The token and local recording path are not exposed in these new fields.

### REC can register an unmapped SuperSource input
KosaEdit **0.9.10** extends the existing **record-start / record-stop** workflow. When a completed selected Program/Preview/AUX take overlaps a song, a valid SDK-reported input missing from the project is automatically added as a camera and assigned to its new cue. SuperSource 1/2 and other reported internal/physical inputs work the same way; BLACK input ID 0 is valid. The camera appears when the interval is closed by switching away, Stop REC or another normal flush, not as soon as REC starts. Prepare songs and select Record changes routes locally first.

The first unused positive project camera ID is assigned while its real switcher input ID is retained. Repeated takes/outputs reuse the mapping; existing camera labels and default REC titles stay unchanged. Save/recovery stores camera and cue together, with one Undo for that accepted interval. Unknown SDK inputs or intervals outside songs do not produce unused cameras. This records selection of the **composited SuperSource output**, not box positions/keyer animation, and does not configure the hardware.

Existing `sources`, output camera-name feedback and operator camera lists reflect accepted new cameras on the next publication. Recording discovered inputs uses the established actions and feedback; the current **module 0.4.1 / API 0.7 / Feedback 1** additionally extends description editing. The module generates Program camera presets for the **first 40 project sources** only. For an additional source, configure the existing Route camera action and Camera currently on output feedback manually with its **project camera ID**, plus the matching route/index. Do not enter the physical SuperSource input ID as the camera argument. The existing numeric camera action supports these higher IDs.

For example, after 40 mapped cameras, a recorded SuperSource take can appear as CAM 41. Set camera=41 for both action and feedback and check the actual input/output locally. Name synchronization remains limited to 40 mapped entries per request, not 40 total project cameras. New camera names come from valid SDK long/short names, with Input <input ID> as fallback; rename/default-title/catalog editing remains available on the Mac. Hardware timing/availability still needs rehearsal verification.

## 6. Automation and camera command recipes
All examples below are JSON POST bodies for `/api/control`. `argument` for cameras is the KosaEdit camera ID, which may differ from the switcher's physical input ID. Public output indexes and setlist positions start at **1**. Macro indexes start at **0**.

| Button | Body |
| --- | --- |
| ARM automation | `{"action":"arm"}` |
| DISARM automation | `{"action":"disarm"}` |
| Resume suspended automation | `{"action":"resume"}` |
| Play internal clock | `{"action":"play"}` |
| Stop internal clock and rehearsal recording | `{"action":"stop"}` |
| Camera 4 to M/E 1 Program | `{"action":"camera","argument":4}` |
| Camera 4 to M/E 2 Program | `{"action":"camera","argument":4,"route":"program","index":2}` |
| Camera 4 to M/E 1 Preview | `{"action":"camera","argument":4,"route":"preview","index":1}` |
| Camera 4 to AUX 2 | `{"action":"camera","argument":4,"route":"aux","index":2}` |
| Run macro 1 as displayed by the ATEM UI | `{"action":"macro","argument":0}` |

## 7. Songs, seeking, LTC and switch recording
| Button | Body |
| --- | --- |
| Next / previous song | `{"action":"next"}` / `{"action":"previous"}` |
| Select second song | `{"action":"select-song","argument":2}` |
| Select stable song ID | `{"action":"select-song","songID":"UUID_FROM_STATE"}` |
| Seek to an absolute frame | `{"action":"seek","frame":90000}` |
| Seek to an absolute timecode | `{"action":"seek","timecode":"01:00:00:00"}` |
| Next / previous song marker | `{"action":"next-marker"}` / `{"action":"previous-marker"}` |
| Start / stop rehearsal recording | `{"action":"record-start"}` / `{"action":"record-stop"}` |
| Follow / stop following LTC | `{"action":"ltc-start"}` / `{"action":"ltc-stop"}` |

Timecode uses the project's frame rate; use `;` for drop-frame labels. LTC start follows the decoder using the input device and channel selected in KosaEdit. LTC stop stops following that clock and disarms automation; input monitoring continues, so operators can still see incoming LTC. Recording captures Program/Preview/AUX routes selected in Output control into song ranges; starting REC disarms automation. Start/stop commands are explicit, so repeated button presses do not toggle these states unexpectedly.

A manual camera command has the same takeover behavior as a manual command in KosaEdit. ARM is required for timeline automation; intentional manual cuts remain available while automation is disarmed. Preview, Program and AUX are separate routes. Unsupported switcher outputs, missing cameras, invalid songs and invalid timecodes are rejected rather than acknowledged as successful.

## 8. Shuttle, media and camera decisions
**J/K/L timeline transport** follows keyboard rules: 1x, 1.25x, 1.5x, 2x, 3x, 4x, 6x and 8x. The opposite key first reduces speed by one step in the current direction; at 1x it changes direction. K pauses while preserving ARM. Follow LTC, holdover and switch-recording REC still block these actions.

Send these bodies through POST `/api/control` with the same token. Replace UUID and UID placeholders with feedback/device-list values; do not send the placeholder text.

| Feature | Body |
| --- | --- |
| J / K / L | `{"action":"shuttle","key":"j"}`; key may also be k or l |
| Speed/direction without starting | `{"action":"playback-speed","speed":-4}` |
| Cue by UUID | `{"action":"seek-cue","cueID":"CUE_UUID"}` |
| Marker by UUID | `{"action":"seek-marker","markerID":"MARKER_UUID"}` |
| One camera name | `{"action":"rename-camera","sourceID":4,"name":"Drums"}` |
| Current camera decision | `{"action":"choose-camera","requestID":"UUID","sourceID":4}` |
| Explicit mute | `{"action":"audio-mute","muted":true}` |
| Volume 75% | `{"action":"audio-volume","volume":0.75}` |
| Audio output | `{"action":"audio-output","uid":"OUTPUT_UID"}`; empty UID selects System default |
| Finish capture REC | `{"action":"capture-record-stop"}` |

Set timeline speed / direction accepts signed magnitude 0.25-8 and does not start a paused clock; pause through K, not speed 0. A camera decision requires an active requestID and one of its two cameras. The module reads the pending request; stale answers are rejected. Audio outputs come from the Mac. Starting A/V recording and choosing its file remain local; remote Stop finishes an already active recording.

Batch camera-name import is **POST-only** and atomic:

```json
{"action":"sync-camera-names","names":[
  {"sourceID":1,"name":"Wide"},
  {"sourceID":2,"name":"Close"}
]}
```

## 9. Generic HTTP, state and responses
1. In KosaEdit, open Settings → Network control. Choose the HTTP port, copy the **Companion control token** and start the network server.
2. In Companion, add Generic HTTP Requests. Set Base URL to `http://MAC_IP:8088` using the actual Mac address and configured port.
3. On a button, add a POST action, URI `/api/control`, Content Type `application/json`.
4. Set Header to `{"Authorization":"Bearer REPLACE_WITH_PROJECT_TOKEN"}`. Replace the placeholder with the token from KosaEdit.
5. Paste one command from the table into Body. Optionally save the response status in a custom variable.

The module supports headers, JSON bodies and response variables. Exact field placement can vary with the installed Companion module version. Official Generic HTTP module help: https://github.com/bitfocus/companion-module-generic-http/blob/master/companion/HELP.md

### Response status and state
| HTTP status | Meaning |
| --- | --- |
| 200 | State, capability description or operator page returned |
| 202 | Command validated and dispatched |
| 400 | Invalid action, arguments or project reference |
| 401 | Missing, revoked, ambiguous or incorrect token |
| 403 | Monitor-only credential used for control or Companion feedback |
| 405 | Wrong HTTP method |
| 409 | Current state, document session or expected text prevents the operation |
| 413 | Complete request exceeds 2 MiB or headers exceed 64 KiB |
| 415 | POST does not use `application/json` |
| 503 | Application command handler unavailable |

`202` is **not a physical switcher acknowledgement**. Read `/api/state` afterwards to confirm automation, clock, recording and actual output state. Rejected commands return JSON with `accepted:false` and an `error` message. Unknown fields, ambiguous destinations, missing required arguments, boolean camera IDs and fractional indexes are rejected.

Use authenticated `GET /api/state` for rich clock, song, cue, marker, source and output state. It also contains `projectID`, `documentSessionID`, `editingAllowed`, `projectLocked`, `selectedCueID` and `selectedCueCount`; chapter 4 describes guarded editing. Camera `routesUsed` reflect switcher readings; `plannedRoutes` reflect active shots. Markers expose absolute frame/TC, title and countdown. Publication is approximately five times per second, for operator feedback rather than frame-accurate triggering.

`GET /api/capabilities` lists actions and fields. `docs/companion-actions.json` contains editable command recipes, **not a Companion import file**.

## 10. Tablet operator configuration
After reordering the setlist locally, check buttons that choose a numeric song position. The same index can now refer to a different song. Use `select-song` with `songID` when a button must retain a particular song; duplicated songs have new IDs. KosaEdit saves its network settings in the project; the Companion connection itself remains configured in Companion.

Open the operator link copied from KosaEdit on a tablet or another computer on the same LAN. Select the camera assigned to that operator, or add `&camera=2` to preselect CAM 2. The view emphasizes large timecode, that camera's actual/planned output labels, its current and upcoming shot instructions, and song markers. It omits the general camera-status bank and routine ARM/LTC/system-status controls. English and Polish are available.

Operator/director links are read-only at the server. Adding `&control=1` cannot promote them; `/api/control` and `/api/feedback` return HTTP 403. A page using a Companion or enabled legacy control credential can still request the control layout with `&control=1`.

### New local editing and media workflows
KosaEdit 0.12.0 adds a timeline **selected · hidden · songs** counter and **Selection > Show selected / Remove hidden from selection**. Show selected reveals display scope without seeking; removing hidden membership never deletes shots. Companion's existing selected_cue_count still refers to the Mac selection, including hidden members.

The **Custom timeline shortcuts** map configures 36 actions with conflict/reserved-key validation, Default/Reset and user-preferences import/export. Companion actions invoke logical operations, so local keyboard remapping does not require changing Stream Deck buttons. Native text fields keep their keyboard behavior.

**Match video to whole setlist…** decodes one concert soundtrack for several song references, requires preview of each candidate and commits the accepted selection in one Undo. Song TC/audio remain unchanged. Media collection has Cancel and file/byte progress, and project startup/recovery reads run in the background. These remain local workflows; module 0.4.1 adds no batch-matching, media-copy or keyboard-map actions.

### Camera instructions or the complete queue
In **Preferences > Operator and director views > Operator**, choose **Selected camera** for that operator's cues or **All upcoming cameras** for the complete cross-camera queue. Configure section order/visibility, text size (80-200%), upcoming cards (1-100) and title, notes, route, start TC and countdown fields. Save the project; the tablet applies its operator layout. Technical status is hidden by default, while the general camera-status bank stays omitted.

The camera selector and `camera=2` preselect the camera identity/output badges; All upcoming cameras still shows the full instructions queue. Director has separate native timeline/section settings. Presentation and output ownership remain separate. A camera-scoped link also restricts its returned sources/cues on the server and overrides URL camera/view changes.

### Operator countdown progress
In **Preferences > Operator and director views > Operator > Cue card fields**, set **Cue countdown progress bar** and **Progress look-ahead · seconds**: 1-120 s, default 15 s. Visibility is separate from numeric Countdown. Saved project settings apply to native and tablet displays, for one camera and All upcoming cameras.

Upcoming cues fill green; an active cue shows a full red NOW bar. This approaches the cue start, rather than timing shot duration or reporting physical Program. Pause freezes it; stale network state stops animation and dims cards. Rich-state **monitorViews.operator** adds **showCueProgress** and **cueProgressWindowSeconds** presentation fields; these presentation fields require no separate API commands or Stream Deck variables.

## 11. OSC message reference
For OSC, use Companion's Generic OSC connection with the Mac IP and KosaEdit UDP port (default `9000`). Choose a multi-argument message: the first argument is a **string access token**, followed by an **integer** only where required. Official Generic OSC module help: https://github.com/bitfocus/companion-module-generic-osc/blob/master/companion/HELP.md

| Address | Arguments |
| --- | --- |
| `/kosa/arm`, `/kosa/disarm`, `/kosa/resume`, `/kosa/play`, `/kosa/stop`, `/kosa/next` | token string; OSC type tags `,s` |
| `/kosa/camera` | token string, camera ID integer; type tags `,si` |
| `/kosa/macro` | token string, zero-based macro index integer; type tags `,si` |

OSC camera commands target M/E 1 Program. Use HTTP JSON for output routing, explicit recording/LTC controls, seeking and song IDs. KosaEdit accepts individual OSC messages; bundles and float arguments are not supported. OSC has no delivery acknowledgement, so check HTTP state. Legacy authenticated GET control remains available, for example `/api/control?action=camera&argument=4&token=...`; POST is recommended because it keeps command arguments separate from URLs.

## 12. Physical setup acceptance
Create a private rehearsal project, keep automation disarmed, enable Rehearsal outputs and exercise all buttons. Confirm actual output tags and takeover/resume behavior; test a wrong token and a nonexistent camera. Next, run the same checks with the intended ATEM model and a recording of its Program output. Verify LTC loss/recovery, manual overrides, Companion/Mac disconnection and remote-view recovery. The local API tests do not certify Wi-Fi reliability, real ATEM latency or frame-accurate switching. Keep the server on the production LAN; this build serves HTTP, without Internet hosting or TLS termination.

### Acceptance record for the actual installation
Use a copy of the project and note the KosaEdit/Companion versions, switcher model/firmware, fps, generator, audio input/channel and network. Mark each scenario Passed, Failed, Not run or Not applicable, with its observed result.

| Scenario | Expected evidence |
| --- | --- |
| Valid and wrong token | Fresh authenticated feedback; a wrong token returns 401 and does not change the show. |
| Program, Preview and AUX buttons | Correct source on the intended physical bus; the action and feedback use the same one-based route number. |
| Monitor-only output | Rejected write and a readable last_command_error; monitoring remains available. |
| ARM, DISARM, K and RESUME | Observed state matches the Mac; K preserves ARM, DISARM stops future automation. |
| LTC monitor and follow | Incoming TC is visible while independent; Follow controls the clock, and manual shuttle is blocked until stopped. |
| Name synchronization and lock | All names apply together with one Undo; locked-project import is rejected without partial edits. |
| Rehearsal and captured MOV | Correct selected routes create cue blocks; separate A/V recording has a finalized playable file. |
| Lost connection and recovery | OFFLINE clears stale indicators; reconnection does not replay queued or rejected commands. |
| Tablet camera and full queue | Project order/field choices appear; selected-camera and all-camera scopes show their intended instructions. |

For timing acceptance, record physical Program and LTC on a common recorder and measure planned versus observed switches. HTTP 202, a green connection or a software-test pass is not a frame-accurate hardware acknowledgement. Keep the project copy, button page and test recordings with the acceptance record.

## 13. Configuration, lock and troubleshooting
### Project lock and the route display filter
The project-editing password is separate from the LAN token. A locked project still runs its clock, switcher commands and operator feedback. Camera-name imports and switch-change record-start are rejected with a current-state error until the project is unlocked locally. The API does not offer a password-unlock action or transmit the password verifier.

Virtual rehearsal topology is project-owned: 1-4 M/E and 0-64 AUX. Route buttons outside the configured virtual topology are rejected even if an old permission or shot still references them. Physical hardware uses its actual discovered topology. The Switcher status **Displayed outputs** selection changes local tiles only; it does not change API output feedback, ownership or recording permissions.

### State and feedback are different schemas
| Endpoint | Purpose |
| --- | --- |
| GET /api/capabilities | API version, accepted actions/fields, one-based output indexes and zero-based macros. |
| GET /api/state | Rich operator state; output kinds use Program, Preview, AUX. Includes additive monitorViews and projectLocked in 0.9.0. |
| GET /api/feedback | Compact language-independent schema 1; output kinds use program, preview, aux and include mapped cameraID/cameraName. Used by the native Companion module. |
| POST /api/control | A validated operator command, authorized with the same Bearer token. |

`monitorViews` describes the operator/director scope, ordered section identifiers, hidden sections, text/row size, cue limit and card fields. `projectLocked` reports the editing guard in the rich state. Module 0.4.1 provides project_locked and editing_allowed feedback. Password unlock remains local; no password verifier is exposed. Capture's rich state retains phase, seconds, videoFrames and audioFrames; local recording codec/disk diagnostics are shown on the Mac.

### STOP / DISARM priority and command lifetime (0.4.1)
The queue retains at most **32 commands including the active request**. Ordinary commands run in order. **STOP and DISARM discard earlier unsent ordinary commands**, then execute immediately after the active HTTP request. Ordinary presses made afterwards can run normally. Repeated identical waiting STOP/DISARM presses share one result without extending expiry.

Every unsent command has **TTL 2 s**, measured from the button press, including time spent resolving variables. Lost/stale feedback immediately rejects pending work and blocks new dispatch. Commands and variable resolutions from an old connection are never replayed after reconnect; configuration changes and connection removal also invalidate unsent work.

**An already dispatched request is allowed to finish.** Expiry, loss of feedback, reconfiguration or a later STOP cannot recall it or undo its effects. A delayed response does not certify physical execution time. `202 Accepted` remains application dispatch; actual output tally comes from later feedback. If a command expired or was rejected, inspect last_command_error, wait for fresh state and press again deliberately.

### Build a dependable Stream Deck page
1. Put API available/OFFLINE and switcher connection on separate indicators. Add an amber Rehearsal outputs indication so virtual confirmation is recognizable.
2. Keep dedicated ARM, DISARM and RESUME buttons. Use observed feedback instead of a local state toggle.
3. Create camera buttons for the intended Program, Preview and AUX routes. Match the action route and feedback route exactly; confirm local Output control permission.
4. Add J/K/L and current/next cue variables for rehearsal review. Follow LTC and switch-change REC intentionally block manual shuttle.
5. Add explicit REC start/stop and LTC start/stop buttons when accidental toggles would be confusing. A/V recording start remains on the Mac.
6. Add a manual camera-name Sync button. Test the mapping with literal names first, then real ATEM variables. Save imported labels in KosaEdit.

[note:Respond to loss of feedback|OFFLINE means the state is unknown. Do not infer DISARM, a successful cut or a completed recording. Check the Mac locally; commands are not retried or replayed when connectivity returns.]

### MIDI reference
Enable MIDI locally in Network settings. KosaEdit connects the available sources and publishes KosaEdit Input. Note-on messages on any channel with positive velocity use the fixed map below; zero velocity/note-off does not execute an action.

| Notes | Action |
| --- | --- |
| 0-39 | Camera IDs 1-40, M/E 1 Program manual CUT. |
| 60 / 61 | ARM / DISARM. |
| 62 / 63 | Play / Stop. |
| 64 / 65 | Resume / Next song. |

MIDI and OSC use the same local permissions and takeover behavior. These adapters do not expose all JSON actions, route selection or a custom mapping editor. Use the native Companion HTTP module for richer control.

### Diagnose a button without changing the show
| Symptom | Check |
| --- | --- |
| Connection remains OFFLINE | KosaEdit server Running, correct Mac address/HTTP port/token and no firewall or subnet mismatch. |
| ARM indication is wrong after disconnect | Remove conflicting custom feedback and retain the OFFLINE override. Stale publication is deliberately invalidated. |
| Camera button is rejected | Project camera ID, actual route count, output ownership and live connection; inspect last_command_error. |
| Camera name import fails | Actual variable expression, resolved nonempty text, existing IDs, 256-character name limit and unlocked project. |
| J/K/L does not act | Follow LTC/holdover or switch-change REC; inspect clock and recording feedback. |
| Button chooses wrong song after reorder | Replace position-based selection with stable songID through HTTP or a cue/marker UUID workflow. |
| Recording button affects timeline rather than MOV | record-start/stop is switch recording; capture-record-stop finishes an already active MOV. |

Use a private rehearsal project to exercise commands, wrong tokens, disabled output permissions and network loss. Then test physical Stream Deck, Ethernet, ATEM and LTC with a recorded Program output. The software regression results do not certify those devices.


[page]
## 14. Description favorites and writing workflow
### Prepare project favorites on the Mac
Open **Timeline > Shot description workspace…**, choose **Favorites** and add a name, the complete description, camera assignments and optional shortcut slot 1-9. Save the workspace, then save the project. Favorite IDs, text, assignments, slots, composer phrases, recent descriptions and review flags travel with `.kosaedit`. A favorite assigned to all cameras cannot share its slot with another applicable favorite; the same slot may be reused for separate cameras. Assignment changes never rewrite existing shots.

Companion 0.4.1 reads favorite summaries from fresh feedback: UUID, label, slot and camera scope. It does not repeatedly download full template descriptions or whole phrase catalogs. On the Mac, changes are cached by project revision; incoming clock ticks and camera cuts do not rebuild the description queue or favorite index. The selected shot's description is published separately, including a selection outside the upcoming cue window.

### The seven native writing tools
The Mac workspace combines all seven description workflows. **Cmd+Shift+D** opens the camera-filtered quick palette beside a selected shot: search assigned lists, favorites and recent descriptions, use Up/Down, then Enter. While a search is pending, wait for its matching results before applying; manual text remains available. The magnifying glass in a shot editor uses that editor's local draft.

**Cmd+Shift+E** opens the workspace. **Describe consecutive shots** saves with Enter and focuses the next description; Shift+Enter adds a line. **Batch edit** applies enabled name/description fields to a captured selection in one Undo, including **Select this camera in song**. **Description composer** builds ordinary editable text from **Subject → Shot size → Movement → Additional notes**. Project phrase banks can be edited and saved.

**Favorites** assigns camera scopes and slots; default **Cmd+Control+1–9** applies the matching saved favorite. **Cmd+Shift+P** copies a previous described same-camera shot in the song. **Shots to describe** filters missing descriptions, working names and review flags, with previous/next selection and progress. Individual timeline/description/favorite keys and the description-shortcut enable switch are configurable in **Preferences > Keyboard shortcuts**; use the timeline's keyboard focus and leave text fields in control while typing. Companion supplements these local tools with explicit favorite/copy/review/queue buttons. Local batch editing handles multiple shots; Companion targets one primary selected shot.

### Build a description page on Stream Deck
1. Import `companion-module-kosaedit-control-0.4.1.tgz` and connect to KosaEdit 0.11.0/API 0.7.
2. Drag presets **DESC 1** through **DESC 9** onto the page. Select a timeline shot on the Mac. The button name follows the favorite assigned to that camera and slot.
3. Press a favorite. It replaces the description of the **primary selected shot only**, retains its camera/time/route, clears its review flag and creates one Undo step including recent-history changes.
4. Add **COPY PREV DESCRIPTION**, **REVIEW**, **REVIEW DONE**, **DESCRIBE NEXT**, **DESCRIBE PREV** and the completion indicator.
5. **DESCRIBE NEXT/PREV** changes selection only across the project queue. It never seeks, changes the playing song, restarts media or operates the switcher. Queue selection remains available while following LTC or armed; editing permissions still apply to text and review changes.

The queue includes missing descriptions, working/default names and explicitly flagged shots. Completion is the fraction of all project shots without any of these reasons. A shot can keep appearing after its description is filled if its name is still generic or it remains flagged. Queue navigation stops at either end. Copy previous uses the nearest strictly earlier **described** shot of the same camera **within the same song**, independent of output route. Earlier blank descriptions are skipped; when no earlier described shot exists, the action reports an error.

### Actions and feedback
| Action ID | Button options and behavior |
| --- | --- |
| description_favorite | Primary selected, first active, next upcoming or UUID in feedback; favorite by camera slot 1-9 or stable UUID. Camera assignment is enforced. |
| description_previous | Same target choices; copies the nearest earlier nonempty same-camera shot description in the song. |
| description_review | Same target choices; explicitly sets or clears the review flag. |
| description_queue | Next/previous whole-project shot to describe; selection only. |

Favorite availability feedback is **description_favorite_available**, with slot 1-9. It follows the primary selected camera and local editing permission. **selected_description_review** reports its explicit review flag; **description_queue_pending** reports remaining queue items. Offline overrides clear all indications. The existing **editing_allowed**, **project_locked** and **cues_selected** remain useful beside these buttons.

| Variable | Meaning |
| --- | --- |
| description_favorite_N_name / description_favorite_N_id | Applicable favorite label/UUID for primary selected camera; N is 1-9. |
| selected_cue_notes / selected_cue_camera / selected_cue_review | Primary selected description, camera ID and explicit review flag 1/0. |
| description_queue_remaining / total / completed | Use full variable IDs description_queue_remaining, description_queue_total and description_queue_completed. Counts cover the whole project. |
| description_queue_progress | Integer completion percentage, 0-100. |

Example button text: `DESC 1` followed by `$(kosaedit:description_favorite_1_name)`. A progress button can show `$(kosaedit:description_queue_completed)/$(kosaedit:description_queue_total)`. Replace `kosaedit` with your connection label.

### Direct HTTP and concurrent edits
All four new actions use authenticated **POST /api/control**. Every request carries `projectID` and `documentSessionID` from current feedback. `apply-description-favorite` also carries `cueID`, `favoriteID` and `expectedNotes`; `copy-previous-description` carries `cueID` and `expectedNotes`. `description-review` carries `cueID`, boolean `review` and boolean `expectedReview`. `description-queue` carries `direction` (`next` or `previous`) and `expectedSelectedCueID` as a UUID or JSON null when nothing is selected.

The application compares the opened document and current cue text/review flag/selection before acting. HTTP 409 asks you to refresh and inspect the current shot; commands are never silently retried. A wrong camera assignment or missing favorite is rejected. Text/review edits retain the local password, ARM live-edit and busy-document guards. These commands do not expose local file dialogs, clipboard, unlock passwords or media imports. Existing 2 MiB request and 64 KiB header budgets remain.

A button that refuses a favorite usually means no favorite is assigned to that slot for the selected camera, the local primary selection changed, feedback is stale, or editing is locked. Check **last_command_error**, **editing_allowed** and the Mac's selection before pressing again. The presets edit one shot; use the Mac's batch editor for an intentional multi-shot change.
