# KosaEdit 0.4.0

## Switcher monitoring and control

- Output tiles show the actual Program, Preview and AUX source with separate bus colors, ownership icons and REC indicators. Disconnected readings are dimmed.
- Connection panel includes host/model, input/M/E/AUX/macro counts, readable SDK video format, transition state, connected time, last read age and errors. Connect, Disconnect and Refresh operate the session.
- Output control saves per-route permissions in the project. Monitoring does not grant write access. New and legacy projects enable Program and Preview M/E 1; other routes require explicit selection. Macros default to disabled.
- All Conductor command paths enforce permissions. Revocation invalidates queued commands and disarms automation. Commands for unavailable outputs are rejected.
- Program CUT uses direct SDK Program selection, preserving Preview and the next-transition/keyer selection. AUTO requires both Program and Preview permission and configures the transition on the managed M/E. Macros can change settings outside the selection and require separate explicit consent.

## Recording

- Rehearsal REC observes selected Program, Preview and AUX routes independently, including monitor-only outputs. Each route has its own take boundaries. Punch-in affects that route only.
- Disconnect closes known intervals; reconnect starts new intervals without inventing shots for unknown state. Editing recording routes closes previous intervals. State is polled approximately every 40 ms during REC; faster physical changes may be missed.
- Incoming capture records H.264 video and PCM audio into a new MOV. DeckLink receives embedded stereo 48 kHz with SDK stream timestamps. Mac/USB cameras use an explicitly selected AVFoundation audio device, independent of LTC.
- Recording consumes original samples independently of preview throttling. Input/writer queues are bounded. Missing streams, format changes, timestamp errors, dropped frames, overload and write failures are reported.
- Stop capture finishes the file. App termination waits for recording finalization; a failed finalization keeps the app open with an error. Existing files are not overwritten. Rehearsal REC must stop before project replacement/exit.
- Capture / recording panel and Settings show status, duration and destination. Cmd+Option+R starts/stops media recording. Completed files can be revealed in Finder and imported as reference media.

## Network and documentation

- API 0.4 exposes output ownership/recording selections and capture recording status. Camera/macro commands can return 409 for blocked permissions. Recording destinations and permission edits remain local.
- Reproducible HTTP/OSC smoke harness uses real AppStore, Conductor and server implementations with inert hardware adapters and an isolated project/recovery namespace.
- Both manuals have 13 pages; Companion guides have 6 pages each. All four PDFs are bundled in Documentation.

## Hardware acceptance still required

Physical ATEM switching, full-length capture, A/V sync across separate devices and LTC calibration require testing on the intended hardware. MOV capture does not yet embed project LTC as a file timecode track. Ensure all recorded ATEM input IDs have project source mappings; unmapped inputs are logged and cannot become camera shots.
