# KosaEdit 0.4.0 - software test report

Date: 2026-10-12. Apple Silicon, local macOS development build.

## Result

All software checks passed: **213** checks across the following runners. This is not a physical hardware acceptance report.

| Runner | Passed | Scope |
| --- | ---: | --- |
| Swift Testing | 95 | Core clocks, timeline, project I/O, metadata, parsers, permissions, hardware adapter error paths |
| Conductor regressions | 28 | Queued command cancellation, route permissions, independent Program/Preview/AUX takes, reconnect boundaries, LTC monitoring |
| AppStore regressions | 31 | Real project mutations, punch-in preservation, remote validation, Undo and source mapping |
| OSC parser | 12 | Authenticated commands, padding and malformed message rejection |
| Media inspection | 5 | Real MOV playback/timecode and production FFmpeg proxy conversion |
| Capture recording | 7 | Real H.264/PCM MOV, decoded video/audio, shared clock offset, overwrite refusal, missing audio, timestamp failures, concurrent finish |
| HTTP API smoke | 35 | Real AppStore/Conductor/server implementations with an isolated virtual switcher, permissions, routes, authentication and controls |

`zsh Scripts/test.sh` completed with exit code 0. It includes the first six groups (178 checks). `zsh Scripts/test-api.sh` runs the isolated HTTP/OSC server and the remaining 35 HTTP checks.

## Recording evidence

The recorder wrote and decoded a two-second MOV containing all 50 input video frames and 96,000 stereo PCM sample frames. Audio RMS was nonzero. A separate recording preserved a supplied 120 ms audio delay, measured at the first audible PCM sample rather than the track range's silence-padded start. Concurrent Stop calls completed the same single file. Missing initial audio failed explicitly after the input timeout.

Actual recording code consumed generated CMSampleBuffers. No camera, DeckLink device or audio interface was opened by these tests.

## UI, documentation and packaging

- Opened a separate `KosaEdit-QA04.app` with its own bundle/recovery namespace; inspected Output control layout and initial per-route defaults. Paused further UI actions when the computer-use tool reported a user-side application change. Existing user sessions were not reset or closed.
- EN/PL localization keys have parity, with no missing literal translation lookups in the application sources.
- Four PDFs were generated and visually checked: 13 pages per manual and 6 pages per Companion guide, 38 pages total. Updated chapter text, page numbering and tables fit without clipping.
- Production release build, local ad-hoc signature, app version/build and bundled PDF identity were checked separately after the final build.

## Pending physical acceptance

Connect the intended ATEM model and verify direct Program CUT preserves Preview/key selection, AUTO behavior, managed/unmanaged M/E/AUX isolation and physical panel recording. Polling during REC is approximately 40 ms; faster changes can be missed and recording timing must be measured.

Verify embedded DeckLink stereo audio, Mac/USB audio selection, A/V synchronization and drift during a long recording, dropped frames, format/cable changes, disk exhaustion and closing the app. Full generator-to-ATEM LTC timing calibration remains pending. Capture MOV does not yet embed the project's LTC in a timecode track. Use docs/ACCEPTANCE.md for the physical protocol.
