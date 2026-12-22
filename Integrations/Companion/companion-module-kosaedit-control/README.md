# KosaEdit

Module **0.4.1** prioritizes STOP/DISARM, expires unsent commands after two seconds and discards pending work when feedback is lost. It retains camera description favorites, same-camera copying, review flags and selection-only writing-queue navigation for KosaEdit **0.10.0 / API 0.7**. Existing timeline navigation and cue metadata editing require KosaEdit **0.9.9 / API 0.6**; earlier commands and continuous feedback remain supported. Existing 0.1.0 actions remain compatible with KosaEdit 0.6.0–0.7.3; the module reports an explicit update message if an extended action is used on an older app. It uses the authenticated local HTTP API; start the KosaEdit network server first.

## Connection

Enter the Mac hostname/IP, HTTP port and the **Companion control token** copied from KosaEdit Preferences > Network control. From KosaEdit 0.11.0, director/operator links are read-only and cannot supply Companion feedback or commands (HTTP 403). The old control token remains compatible while Allow existing HTTP / OSC control token is enabled; rotate/revoke credentials in the same settings. Camera-scoped operator links filter state on the server. Module 0.4.1 retains API 0.7 / Feedback 1 compatibility. Default polling is 200 ms (five requests per second). The Companion connection becomes green when valid, fresh feedback is received. An HTTP error or stale publication clears ARM, REC and camera tallies; every supplied preset has an OFFLINE override. Missing network data never means DISARMED.

The feedback availability indicator describes KosaEdit API connectivity. **Switcher connected** is a separate feedback; **Rehearsal outputs** is amber and must not be mistaken for physical ATEM confirmation.

Po polsku: od KosaEdit 0.11.0 wpisz w Companion **Token sterowania Companion**, a nie token linku operatora/reżysera. Linki podglądu nie wykonują poleceń i nie pobierają feedbacku Companion. Dotychczasowy token działa do wyłączenia zgodności; zmiana tokenu wymaga aktualizacji połączenia.

## Presets and feedback

Drop the provided ARM, DISARM, RESUME, REC, LTC, LTC IN, switcher, clock and song buttons from Presets onto your page. Camera presets are populated from the project (up to 40). They send to M/E 1 Program by default; edit the action and `Camera currently on output` feedback to target another M/E or AUX. M/E and AUX numbers start at 1. One camera may tally simultaneously on Program, Preview and AUX.

New presets include **J / K / L**, camera-name synchronization, current/next cue and marker, scheduled/alternative camera choice, and reference-audio mute/unmute. New actions also set signed playback speed, seek to an absolute frame or cue/marker UUID, select an audio output, set volume, and stop an already active capture recording. The audio-output dropdown is populated from the Mac's available devices; an empty UID means the system default.

J/L accelerate through 1, 1.25, 1.5, 2, 3, 4, 6 and 8×. Opposite-direction presses first decelerate accelerated playback by one step; at 1× they change direction. K pauses while retaining ARM. A signed speed command changes speed/direction without starting a paused clock. J/K/L and speed commands respect LTC-following and switch-recording locks. Reverse reference playback is muted.

Boolean feedbacks: API available/unavailable, ARM/DISARM/PAUSED, clock running, switch-change recording, video/audio capture recording, LTC following/monitoring/signal, switcher connected, rehearsal, camera on selected output, and output control permission. Assign your own colors in a button's Feedbacks tab. Standard presets turn red/green/amber according to state and show OFFLINE when data is unavailable.

`REC` commands start/stop **rehearsal switch-change recording**. Video/audio capture recording starts locally so the operator can choose its destination; **Stop active video/audio capture recording** can finish it remotely. The action never opens a Save dialog or starts another recording.

## Import camera names from Companion / ATEM

1. Open your ATEM connection's variable browser in Companion and copy the actual variable references for its input names. The connection label and variable IDs depend on your Companion setup.
2. On the KosaEdit connection, fill **Camera-name mapping** with a JSON object whose keys are KosaEdit camera IDs, for example `{"1":"$(atem:input_1_name)","2":"$(atem:input_2_name)"}`. These are example references; substitute the variables available on your connection. Literal names can be mixed with variables.
3. Place the **Sync camera names** preset on the Stream Deck, or add the corresponding action to a button. Press it to import all mapped names in one undoable project edit. Save the project in KosaEdit to retain them.

Alternatively, **Import one camera name from Companion** accepts one camera ID and any text/variable expression. Quotes and Polish characters in an ATEM label are preserved. The module expands every mapping value separately, then sends one atomic command. An empty/unresolved variable, duplicate/missing camera, invalid name, or excessive payload rejects the import without partially changing names. Stable input IDs and timeline routing are untouched; metadata imports can be used while armed.

**Automatically sync after connection / reconnect** is opt-in and disabled by default. When enabled, the configured mapping is applied once after fresh feedback is received, including a reconnect; it is not applied on every poll. This intentionally can replace manual names, so use the explicit button when you want operator control. Failed imports are not retried until another explicit press or a new opted-in connection.

Po polsku: w konfiguracji połączenia KosaEdit wpisz mapę `ID kamery → zmienna Companion`, korzystając ze zmiennych nazw wejść z połączenia ATEM. Następnie naciśnij preset **SYNC CAM NAMES**. Wszystkie nazwy zmieniają się razem, można je cofnąć w KosaEdit i zapisać w projekcie. Automatyczne pobieranie po ponownym połączeniu jest domyślnie wyłączone.

## Timeline editing and cue descriptions (0.3.0)

**Timeline: step one frame / jump to adjacent cut** provides the same four destinations as the local arrow keys. Choose previous/next frame or previous/next cut. Enable **Navigate across all songs** to follow adjacent setlist order; otherwise the action stays within the selected song. It uses the project's existing armed seek behavior, including operator confirmation where configured. Following LTC and switch-change REC block navigation.

**Edit cue name / description from text or variables** edits the first active cue, the next upcoming cue, or a cue UUID present in the current feedback window. Choose name, description or both. Text fields accept Companion variables; a saved button with literal text can quickly assign your own shot-name or description phrase. Empty text clears the chosen field. The app keeps camera, route and cue timing unchanged and records both fields as one Undo step.

The module captures the project UUID, opened-document session UUID and old text from feedback before resolving variables. The app compares these values before committing an atomic edit. A changed/reopened project or conflicting text returns HTTP 409 instead of overwriting newer work. Refresh feedback and press again after checking the current cue. Unresolved variables cancel the edit. Editing must be enabled locally; a password lock and the ARM live-edit setting apply. These actions do not start playback or change physical outputs.

**Set camera default name for newly recorded cues** accepts a KosaEdit camera ID and text/variable. It changes only the name used for future recorded switcher cues. Empty text restores the current camera name as the default; existing tiles keep their names.

New presets are **FRAME −1**, **FRAME +1**, **PREV CUT**, **NEXT CUT**, two read-only current/next cue description buttons, and an editing/selection indicator. New feedback IDs are `editing_allowed`, `project_locked` and `cues_selected`. New variables are `current_cue_notes`, `next_cue_notes`, `project_id`, `document_session_id`, `editing_allowed`, `project_locked`, `selected_cue_id`, `selected_cue_count` and `camera_N_default_shot_name`. Selection status describes the Mac's current timeline selection. All values clear when feedback becomes stale or offline. The module does not download entire project phrase catalogs or access the Mac clipboard; 0.4.0 reads bounded favorite summaries separately.

The new actions require API 0.6. Existing action and feedback IDs remain compatible with previous supported app releases; newer actions report an update message on older APIs. Cue metadata fields are limited to 65,536 UTF-8 bytes each; camera defaults use the existing 4,096-byte single-line limit. The HTTP server accepts an **entire request, including headers and JSON, of up to 2 MiB (2,097,152 bytes)**, with a separate **64 KiB (65,536-byte) header limit**. This bounded envelope accommodates all four maximum-size new/expected name and description fields even with worst-case JSON escaping. Oversize bodies or headers return HTTP 413 before dispatch.

Po polsku: akcja **Edit cue name / description** przypisuje nazwę, opis albo oba pola razem, bez zmiany czasu, kamery i wyjścia. Własne przyciski z tekstem lub zmiennymi Companion mogą służyć jako szybkie frazy. Nowe przyciski nawigacji działają jak strzałki na timeline. Uprawnienia edycji, blokada hasłem i zasady skoków przy ARM obowiązują tak samo jak na Macu.

## Description workflow (0.4.0 / API 0.7)

On the Mac, **Cmd+Shift+D** opens the searchable camera palette; **Cmd+Shift+E** opens all seven writing tools: quick palette, consecutive-shot Enter/Shift+Enter editing, atomic batch editing, Subject/Shot size/Movement/Additional notes composer, camera favorites (default **Cmd+Control+1–9**), previous described same-camera copying (**Cmd+Shift+P**) and a filtered review queue with progress. Individual timeline/description/favorite shortcuts and the description-shortcut enable state are configurable in Preferences > Keyboard shortcuts. Open the shot description workspace and save favorites with names, full descriptions, camera assignments and optional slots 1–9. Save the project. A slot can be reused for disjoint cameras; overlapping assignments are rejected. Favorites, recent descriptions, composer banks and explicit review flags are project data.

New actions: **Apply camera description favorite to cue**, **Copy description from previous same-camera cue in song**, **Set cue description review flag**, and **Select next / previous shot to describe**. Editing targets the primary selected cue (one shot, even with a multiple selection), the first active cue, the next upcoming cue or an explicit UUID available in feedback. Favorites use a slot or stable UUID; camera assignments are enforced. Each action captures the opened project/session and old notes or review flag before dispatch. Concurrent edits or a reopened project return an explicit conflict. Password/ARM editing/busy-document guards apply.

Use **DESC 1** through **DESC 9** presets; their labels follow the favorite applicable to the primary selected camera. **COPY PREV DESCRIPTION** copies the nearest strictly earlier described same-camera cue within the same song, regardless of route. Blank descriptions are skipped; no earlier described cue reports an error. **REVIEW / REVIEW DONE** set or clear the explicit flag.

**DESCRIBE NEXT / PREV** selects a queue item across the project without seeking, changing the playing song, reloading reference media or controlling outputs. It works while armed/following LTC because it only changes editor selection. The queue includes missing descriptions, working/default names and explicit review flags; a completed description can still need a better name. Navigation stops at its ends.

New feedback IDs: `description_favorite_available` (slot 1–9, selected camera and editing permission), `selected_description_review`, and `description_queue_pending`. New variables: `description_favorite_N_name`, `description_favorite_N_id` (N=1–9), `selected_cue_notes`, `selected_cue_camera`, `selected_cue_review`, `description_queue_remaining`, `description_queue_total`, `description_queue_completed`, and `description_queue_progress` (integer percent). Offline feedback clears them. The feedback sends favorite UUID/label/slot/camera summaries without their full text; project-sized queue work is cached by revision rather than clock/camera updates.

Direct HTTP actions use `apply-description-favorite` with cueID/favoriteID/expectedNotes, `copy-previous-description` with cueID/expectedNotes, `description-review` with cueID/review/expectedReview booleans, and `description-queue` with direction next|previous plus expectedSelectedCueID UUID or JSON null. All require projectID/documentSessionID and authenticated POST. Existing 2 MiB request / 64 KiB header limits remain. No new action imports media, opens local dialogs or accesses the clipboard.

Po polsku: ulubione opisy i sloty 1–9 przypisujesz do kamer lokalnie i zapisujesz w projekcie. Presety DESC stosują opis do jednego głównego zaznaczonego ujęcia. COPY PREV kopiuje opis poprzedniego ujęcia tej kamery w utworze; REVIEW ustawia flagę, a DESCRIBE NEXT/PREV wybiera pozycję kolejki bez przewijania zegara. Blokada i uprawnienia edycji obowiązują, a OFFLINE usuwa wskazania.

## Variables

Use `$(YOUR_CONNECTION_LABEL:armed)`, `automation`, `timecode`, `received_timecode`, `song`, `clock`, `switcher_status`, `recording`, `capture_recording`, `ltc_signal`, `online`, `state_age_ms` and `last_command_error` in button text or Companion triggers. Output variables are generated for available routes: `program_1_camera`, `program_1_name`, `program_1_input`, `program_1_managed`, `program_1_record`; equivalent `preview_N_*` and `aux_N_*` names use one-based route numbers. Camera IDs are KosaEdit project IDs; input IDs are physical switcher IDs.

Extended variables: `camera_N_name`, `playback_speed`, `playback_direction`, `current_cue`, `current_cue_id`, `current_cue_camera`, `next_cue`, `next_cue_id`, `next_cue_camera`, `next_cue_timecode`, `current_marker`, `next_marker`, `next_marker_id`, `choice_request_id`, `choice_primary_camera`, `choice_alternative_camera`, `media_ready`, `media_has_audio`, `audio_muted`, `audio_effective_muted`, `audio_volume`, `audio_output_uid`, and `audio_status`. Multiple outputs can have simultaneous active cues; the current-cue variables describe the first visible active cue, while **Camera used in an active timeline cue** feedback checks all active cues. `audio_muted` is the requested setting, whereas `audio_effective_muted` also accounts for reverse playback or an unavailable output.

Unknown/disconnected values are cleared. Feedback is refreshed at approximately five times per second and is suitable for indicators, not frame-accurate show triggering.

## Command behavior

Commands use POST `/api/control` and a Bearer token. They are explicit rather than state toggles. Camera/manual takeover matches KosaEdit. Output control and macro permissions are set locally in KosaEdit; monitor-only routes reject writes. At most 32 commands are retained, including the one active request. Ordinary commands run in order. **STOP and DISARM discard earlier unsent ordinary commands and run immediately after the active request**; ordinary presses made afterwards can run normally. Repeated identical waiting STOP/DISARM presses share one result without extending their expiry.

Every unsent command expires two seconds after the button press, including time spent resolving variables. Lost or stale feedback immediately rejects all pending commands and blocks new dispatch; commands and variable resolutions from the old connection are never replayed after reconnect. Changing configuration or removing the connection also rejects unsent work. **An already dispatched request is allowed to finish**: losing feedback, expiry or reconfiguration cannot recall it or undo its effects. `202 Accepted` means application dispatch; actual output tally is read from subsequent feedback.

The module uses `/api/feedback` schema 1. It detects frozen server publications using elapsed time on the Companion machine, avoiding false staleness due to the Mac's clock offset. The stale threshold is the larger of two seconds or four configured poll intervals; a request failure invalidates feedback immediately. Default HTTP request deadline is 1.5 seconds.

## Install

Use Companion 4.1.4 or newer with its Node 22 module runtime. In Companion's Modules page choose **Import module package**, select the provided `companion-module-kosaedit-control-0.4.1.tgz`, then add **KosaEdit** on Connections. No online module-store entry is required. A manual .tgz package install changes Companion only when you perform that step. Existing action and feedback IDs are retained when upgrading from 0.1.0.

For development, point the Companion launcher's Developer modules path at the parent folder `Integrations/Companion`, then enable developer modules. Source dependencies need Node 22.18+ and `pnpm install`; tests are `node --test test/*.test.js`, manifest validation is `pnpm check`, packaging is `pnpm package`.

Official references: [Module packages](https://companion.free/user-guide/v4.1/modules/), [Module development](https://companion.free/for-developers/module-development/module-development-101/). This module is a private integration distributed with KosaEdit; it is not listed or certified by Bitfocus.

Test in Rehearsal outputs first, then validate with the intended Companion version and physical Stream Deck/ATEM. Local software and IPC tests do not verify USB hardware or production network latency.
