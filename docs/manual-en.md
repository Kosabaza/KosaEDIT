# KosaEdit
User manual and operation reference
EN | 0.12.1 (38) | 2026-10-20

This book describes KosaEdit 0.12.1. It is an operating reference, with keyboard exercises, project configuration and production acceptance procedures. English control names identify the EN interface; Polish translations explain the same operations. The screenshots show private test fixtures and do not demonstrate a live hardware connection.

[page]
[toc]

## 1. Getting started
### Requirements and quick start
Apple Silicon and macOS 14 or later. Hardware control uses an installed ATEM Switchers runtime. UltraStudio preview requires Desktop Video. The manufacturer's runtime libraries are not bundled with the application.

1. Open `build/KosaEdit.app`. A fresh project contains **10 cameras, no songs and enabled Rehearsal outputs**, the virtual switcher. Later launches can reopen the last saved project; its clock and automation remain stopped. Startup preferences are described in this manual.
2. Open **Setlist manager**, use **Add song** or **Import songs from LTC WAV…**, and prepare its shots. Select the song, press **ARM**, then **Play**. Watch Program and the upcoming shots.
3. Choose Camera lanes, Edit track or Cue list. Select a shot and change its description and route in Inspector. Save your own copy with Save As.
4. Before connecting hardware, check frame rate, timecode ranges, input mapping and manual takeover policies.

### A first rehearsal in ten minutes
1. Open KosaEdit. Keep **Rehearsal outputs** enabled while preparing the production.
2. Add a song in **Setlist manager**, then select it, choose **Camera lanes**, press **Fit timeline**, and click a track to give it keyboard focus.
3. Use **Cmd+N** to add a shot. Choose the camera and output, enter instructions, and save. Double-click its body for the small quick editor beside the block; drag either edge to trim.
4. Press **L** to play, **K** to pause, and **J** to review backwards. Use arrows for exact frames and cut positions. These transport commands do not arm the switcher.
5. Configure **Output control**, choose the intended M/E and AUX ownership, then use **ARM** for virtual switching. Compare active timeline cues with the actual output tiles.
6. Open **Preferences > Operator and director views**, choose who sees the instructions, and prepare the display order. Save your project with **Cmd+S**.

### Five things to keep separate
| Indicator | Meaning |
| --- | --- |
| Selected shot | The item being inspected or edited. Ordinary timeline selection does not seek; Queue / Sequential navigation can follow the selected shot. |
| Active cue | A scheduled shot covering the current show frame. Several outputs may have active cues together. |
| Actual output | The source read from the switcher or virtual bus. A planned shot is not hardware confirmation. |
| ARM | Permission to execute automation. Playback and incoming LTC do not automatically arm it. |
| LTC LOCK | Enabled clock following. ON can include waiting or holdover; use LTC input to confirm the received signal. |

[note:Recommended reading order|Prepare files and cameras first, practise the keyboard workflows in chapter 7, then configure LTC, output permissions and the operator displays. Run the physical acceptance procedure before a production.]


[image:docs/assets/v0.9.0/main-timeline.png|Main editing workspace in the English interface. Panel sizes and arrangement are configurable.]

## 2. Projects, saving and interchange
### Projects and recovery
`.kosaedit` is an atomically saved schema-1 JSON file. It contains sources, songs, shots, markers, policies, media links/ranges, reusable `shotNameLists` and optional versioned `applicationSettings`. These settings retain device selections, network configuration and interface arrangement. The file may include file TC metadata and a proxy link; it does not contain video/audio files or the switcher's firmware configuration. Older projects without `applicationSettings`, including projects containing only videoPath, still load; video defaults to the song's start. Projects without `shotNameLists` open with an empty catalog; CSV and EDL do not transfer the catalog.

Save writes the current file, including the latest interface and configuration values. Save As creates a chosen copy. Temporary recovery retains recent edits and configuration but does not replace saving your own project. Closing or opening another project offers Save, Discard or Cancel. Configuration changes and workspace resizing participate in the unsaved-change indication; use Cmd+S after arranging the workstation.

The project banner identifies the **filename**, song/camera/shot counts and **Opening project / Project loaded / Saving project / Project saved** status. Its information button opens **Project file details**, including the path, summary and **Show project in Finder**. The main window title includes the show and filename, making the loaded project explicit.

Reading and normal saving run in the background. **Cancel** during opening keeps the current project. Project replacement and quitting wait for the accepted save before finishing. Failed or stale reads leave current data unchanged. **Project loaded** confirms show data and settings; **Loading reference media** or proxy preparation can continue separately. Check file details rather than interpreting unavailable video as an incomplete load. Newer edits made during saving retain **Unsaved changes** until you save them too.

### Verify a replaced project
After **Project loaded**, the timeline is rebuilt for the new document, including when two files carry the same show ID or matching song geometry. The previous project's blocks, labels and pending recorded intervals do not carry over. Check the filename and counts, then select a song or Whole setlist. A new empty project deliberately shows camera lanes without any song content.

Finish **audio/LTC recording and pending placement** before New/Open; the application blocks replacement while either is active. A replaced document clears previous waveform work. Finish switch-change REC before Quit. Normal quit disarms/stops the clock, finalizes WAV and permitted timeline placement before offering Save. A password lock preserves pending placement as project data without editing its timeline.

### Autosave health and recovery versions
In **Preferences > Project > Recovery and version history**, check **Last successful autosave** and any write error. Recovery writes are debounced and performed on a background queue. A failed recovery write remains retryable; ordinary Cmd+S is still the deliberate save of the accepted show.

Each project UUID has a separate durable history retaining up to **30 versions**. While edits continue, history snapshots are spaced at least **30 seconds** apart; a pending shutdown/document-replacement flush can also retain a version. This is a bounded edit history, not a full recording of every keystroke.

Use **Refresh history**, select a timestamp and inspect its show/song/shot-count preview. **Restore selected version as unsaved changes** restores project content with one Undo step, preserving the current file destination, connection configuration and editing protection. It requires editing permission and stopped switch REC. Inspect the restored timeline, then Save or Save As. **Show history in Finder** reveals the retained files, which include project credentials and linked media paths but do not copy the media itself.

### Opening, startup and recovery in the background
**Open**, **Open recent**, automatic reopening at startup and **Recover last edit** share a background project reader. A large JSON document is decoded outside the interface thread. The activity strip reports opening or **Reading recovery…**; **Cancel** in the activity strip also cancels startup and recovery reads. A cancelled, failed or superseded read cannot replace the current document. Wait for **Project loaded**, check the name and content, then continue editing.

Startup still respects **Reopen last project at startup** and **Restore song and playhead position**. Successful reopening restores the remembered selection/position while transport and automation remain stopped/disarmed. Reading a file does not connect hardware, start REC or enable LTC following. A failed read preserves the current project. Recovery versions remain bounded history, not a substitute for deliberate Save / Save As.

### CSV and EDL
KosaEdit CSV preserves sources, routes, timing, titles, notes, Enabled and macro index. Import replaces shots in the selected song. Media and markers remain project data. Check frame rate and input IDs when moving between systems.

CSV also preserves `alternative_source_id`, `alternative_input_id`, `alternative_source_name` and `camera_choice_lead_seconds`. Older CSV without these columns loads with no alternative and a 5-second default. Verify both primary and alternative input mappings when transferring a project.

CMX3600 EDL supports a limited subset: Program M/E 1, CUT and MIX, without macros or alternative cameras. Export rejects enabled shots with alternatives instead of losing the choice; use CSV or the project file. Other routes and transitions are also explicitly rejected. Verify files from Premiere/Resolve on a copy.

### What Save retains
**Cmd+S** stores the current show and a versioned configuration snapshot in `applicationSettings`, using ordinary JSON values. Save includes the latest typed configuration values and current window geometry, including a token edit or panel resize immediately before saving.

| Configuration | Retained with the project |
| --- | --- |
| Switcher | Host/IP and rehearsal-output selection. |
| Network | Director/Companion credentials, camera-scoped operator access list, optional legacy control token, HTTP/OSC ports. |
| LTC / audio file recording | LTC device identity/name/channel; independent WAV input identity/name, Mono/Stereo and last recording directory. |
| Capture | Source and audio-device selection, DeckLink connection and video mode. |
| Reference playback | Per-song music links and listening source; mute, audio output selection and volume. |
| Workspace | Panel placement, dimensions, collapsed/floating state and window geometry. |
| Views | Timeline layout/zoom, follow/snap options, Director and Operator presentation, Cue list filters. |
| Preferences and position | User preferences, selected song/camera and playhead position. |

Saving a configuration change does not send switcher commands or change the physical input IDs. Camera definitions, control permissions and show timing remain project data. A project copy includes its access token; provide it only to people authorized to use the show's network controls. Workspace and user-preference exports remain separate tools and omit that token.

The project also retains custom **FFmpeg and ffprobe** paths. Only tools previously selected and trusted on this Mac can run. Paths from another workstation remain project hints; bundled or default tools are used until you select **Choose FFmpeg** again.

**Audio file recording** additionally saves the independent audio device identity/name, first input channel, Mono/Stereo choice, automatic placement preference and last recording directory. Pending placement coordinates and the latest completed recording source are also saved; media files remain separate. File paths are destinations, not embedded media. Opening a project restores these choices with recording stopped; an unavailable saved interface is reported instead of silently choosing an unrelated input.

### Opening on this or another Mac
Opening a project restores its saved settings and fits window positions to available displays. Playback starts stopped at 1x, automation is disarmed and LTC following is off. The network server, capture and MIDI require explicit start actions. If input monitoring resumes, it displays incoming LTC only; it does not start the show clock.

Device restoration uses saved identities. If an audio or capture device is unavailable, choose an available device explicitly; a missing stable device ID does not select an unrelated interface. Check LTC channel, capture format, audio output and switcher host before starting services. Restart the network server and update Companion's port/token or tablet links when the restored project uses different values.

New projects receive a fresh access token. Older schema-1 projects without application settings still open. Temporary recovery includes configuration changes, while normal Save remains the way to preserve an accepted project. Files with a future settings version report that a newer KosaEdit is required.

### Last project and working position
In **Workspace > User preferences**, **Reopen last project at startup** loads the last saved `.kosaedit`. **Restore song and playhead position** restores its selection/cursor. Disable position restore for the first song, or reopening to start with a blank 10-camera project. The show stays stopped, disarmed and at 1x.

**File > Open recent** retains up to 12 projects. Clearing history leaves files. macOS bookmarks can locate moved files; otherwise use Open. **Recover last edit** restores unsaved edits; reopening uses the saved project.


## 3. Workspace, panels and windows
### Customizing the main window
Open **Workspace > Customize workspace**. Setlist, Cameras, Inspector, Switcher status, LTC input, Network server, Capture / recording, Event log and Reference media are independent panels. Place each panel on the left, right, top or bottom, in a separate window, or choose Hidden. The timeline remains the central working area. A header menu changes location, order and visibility. Drag its grip or title onto another panel, into a dock or onto the **Float panel** target. Separate windows are described in this manual.

Drag the handles beside the docks to change their width or height. Handles between panels change one panel's preferred size. The settings window also provides numeric fields, steppers and sliders: side docks use a width, top and bottom docks use a height. A panel's preferred size means its height in a side dock or its width in a top or bottom dock. Use the arrows in settings to change order within a dock.

**Fit panels to available space** expands or reduces expanded panels to fill their dock. Turn it off to use their preferred sizes and scroll the dock. A small main window temporarily limits dock sizes to keep the timeline usable; enlarging the window restores the preferred sizes. Panel content can scroll when it does not fit, so reducing a panel does not remove its controls. Long forms and text wrap or scroll within the panel.

**Lock resize handles** prevents accidental resizing and panel dragging by mouse in the main window. Numeric settings, location menus and collapse buttons remain available. Show live cues and Show status bar independently control the main window's additional strips. These changes affect the interface; saving the project also retains its arrangement. They do not change timecode or switcher outputs.

**Editing preset**, **Live preset** and **Compact preset** apply starting arrangements. To keep your own arrangement, enter a name and choose **Save current layout**. Saved layouts include panel positions, order, preferred sizes, collapse states, dock sizes and display options. Select one and choose Apply to restore it. Saving a name that already exists updates that layout; the settings window shows this before saving. The trash button asks for confirmation and deletes the saved entry without changing the current arrangement. **Reset layout** restores the defaults and keeps your saved layouts. Named layout presets remain on this Mac; the current workspace arrangement is also saved with the project.

### Shallow LTC and network panels
**LTC input** and **Network server** adapt to the actual available panel width. At 430 pt or wider, or in a shallow panel at least 320 pt wide and at most 180 pt high, status is on the left and compact controls/settings are on the right. This fits Bottom/Top docks and wide floating windows: controls sit alongside the clock or status. A narrow or tall side panel keeps a vertical layout and its own scrolling. Moving the panel does not require a different preset.

LTC keeps incoming code, status and signal level together; the right side holds the device, channel, Monitor/Follow and collapsed Audio file recording section. Network places its status and HTTP/OSC beside start/stop. In the tightest horizontal LTC layout, the link icon controls Follow and the waveform icon controls monitoring; green indicates enabled. Tight Network uses play/stop symbols for starting/stopping, plus symbols for copying the link and opening the page. Settings, Companion and compact controls have full tooltips and VoiceOver names. If expanded audio recording or a long status needs more room, scroll the content or increase dock height.

### Collapsing panels and maximizing the timeline
The enlarged minus button in a panel header collapses it to its title; the arrow expands it. Both have a 30 × 28 pt click target, including compact headers. A collapsed panel keeps its preferred size for the next expansion. Collapse state is stored locally, in saved layouts and in the saved project's workspace. Expand all panels in workspace settings restores every panel.

**Focus timeline** or **Cmd+Shift+F** hides panels and the other sections of the main window, keeping the timeline visible. Restore workspace or the same shortcut restores the layout. Full screen timeline additionally enters macOS full screen. Leaving full screen and restoring the panels are separate actions; neither stops show control.

### Minimizing
Use **Workspace > Minimize**, **Cmd+M**, or the standard macOS window button. Minimizing does not stop the clock or automation. Use Stop or Disarm when you intend to pause production.

The main header also provides larger **Minimize** and **Maximize / restore window** buttons. The latter toggles the available desktop working area and the previous size; **Cmd+Option+Return** invokes it. This is separate from macOS full screen and Focus timeline. The main window's Lock/Unlock button manages project editing protection, described in chapter 16.

### When a panel is too small
The title bar stays visible while the content has its own scroll range. Scroll inside the panel to reach controls below the visible area. To reserve more room, increase that panel's preferred height or width, or enlarge its dock. If you want the preferred dimensions to remain exact, disable Fit panels to available space; the dock can then scroll instead of reducing its panels. An expanded panel has a minimum height of 90 pt in a side dock or a minimum width of 180 pt in a top or bottom dock. On a small display, start with Compact preset and keep less frequently used panels collapsed or hidden.

| Situation | Action |
| --- | --- |
| A form's lower controls are outside the panel | Scroll inside that panel, expand it or increase its preferred size. |
| A dock has more panels than will fit | Scroll the dock, collapse a panel or move it to another dock. |
| The numeric size differs from the visible size | Check Fit panels to available space and the main window's available area. Preferred dimensions return when space allows. |
| A handle or header cannot be dragged | Disable Lock resize handles or Lock workspace. Settings and panel menus still work while locked. |
| A panel has been hidden | Use Workspace > Show panels or change Hidden to a dock in Customize workspace. |

Before trying a different arrangement, save the current one under a descriptive name. Applying a saved layout is immediate; it does not reload the production project or interrupt playback. Reset layout restores default placement and dimensions while keeping your saved entries.

### Accurate panel insertion
Drop in the first or second half of a panel to insert before or after it. In horizontal floating splits and tab groups the insertion order follows the left/right halves. Empty docks remain valid drop targets; occupied panels receive the drop directly. Releasing outside a valid target cancels the move. Loading another project or restoring a layout cancels the previous drag, so its delayed drop cannot rearrange the replacement workspace.

### Several panels in one window
In **Workspace > Customize workspace > Window groups**, enter New window group name, select panels and choose **Create window group**. The selected panels share one separate window. A panel header's **Join window group** menu can attach it to an existing group or create New window group.

| Group layout | Presentation |
| --- | --- |
| Tabs | One visible panel, selected by its tab. |
| Vertical split | Panels above one another, with adjustable heights. |
| Horizontal split | Panels side by side, with adjustable widths. |

Drag another panel's grip onto the group header to add it. Dropping at a tab determines order. The window menu provides **Add panel**, layout selection, **Separate all panels**, **Dock group panels** and **Hide window group**. Separate panel from group detaches one panel. Closing a group hides it; restore it with Show window group in settings or Window groups in the Workspace menu. This does not stop the clock.

Edit the group name and commit with Enter. Its membership, order, layout, dimensions and position are saved with the project, named layouts and Workspace export. Positions fit available displays when a monitor changes. Lock workspace protects drag/resize grips; explicit menu actions remain available.

### Settings opens the appropriate section
The **gear button** in a panel header opens that panel's Settings section, including separate windows and groups. Switcher status opens Switcher, LTC input opens LTC input, Network server opens Network control, and Capture / recording opens Capture. Cameras, Inspector, Reference media and Event log have their own sections; Setlist opens Project. Select another section in the Settings sidebar. Navigating settings alone does not change project configuration or switcher outputs.

### Moving panels and fitting the workstation
Drag the **grip or title in a panel header**. Buttons, menus and form controls retain their own actions. Dock targets and **Float panel** appear while dragging. Dropping on another panel changes order; an area target moves the panel into that dock. Float panel opens a separate resizable window. Its header menu provides the same actions.

Move a separate window by its title bar and resize it using macOS edges. The internal grip lets you dock it again. **Dock panel** restores that panel's default location; choose Left, Right, Top or Bottom explicitly for another destination. Minus collapses content while retaining the expanded size. Closing the window hides the panel; Workspace > Show panels restores it.

In Customize workspace choose **Compact panel headers** or **Comfortable panel headers**, and the collapsed horizontal panel width. Separate-window size, position and collapse state are retained on this Mac, in saved layouts and in the project's configuration. Panels hide when the main window is minimized or Focus timeline is enabled; restoring the workspace brings them back without stopping the clock.

**Export workspace** writes the current layout as separate versioned JSON. Import workspace applies it and marks the project configuration as changed, while preserving shots and switcher permissions. Export retains window sizes and resets screen coordinates; on another Mac, panels open on an available display. Saved positions are also fitted after disconnecting a monitor. Save named layouts independently with Save current layout.

## 4. Cameras and alternate takes
### Sources and deleting a camera
The Cameras panel contains each camera's identifier, name, operator and manual CUT button for Program M/E 1. A project camera number is a label; its input ID identifies the physical switcher input. Include graphics, playback and other sources in your mapping.

Right-click a camera and choose **Delete camera**, or use the delete button in the camera's Inspector. The application checks primary and alternative assignments in every song, including disabled shots. If the camera is in use, it shows the shot count, songs and routes. Choose a replacement camera or delete the camera together with its shots. Removing a camera deletes its primary shots and clears its alternative assignments; shots using other planned cameras remain. Reassignment updates both roles and clears an alternative that becomes identical to the primary. Cancel preserves the project. Undo restores the entire change. Deleting the project label does not remove a physical ATEM input. Stop REC before deleting a camera so the current take is closed.

### Quick camera-name editing
Double-click a camera name or press its pencil in Cameras or the camera Inspector. Enter saves, Escape cancels, and leaving the field commits a valid name. **Rename camera...** is available in camera context menus, including timeline labels. Empty names are rejected and surrounding spaces removed.

Renaming preserves camera IDs, input mapping and all shots and alternatives. One commit creates one Undo step; Undo/Redo also work while armed, without reconfiguring outputs. Routing and timing edit locks remain in force. Removing a camera or changing projects during editing cannot apply the draft to another camera.

### Default shot name for switch-change REC
Each camera has a **Default shot name** for switch-change recording. Set it in **Preferences > Cameras** or **Output control > Recorded shot names**. In the compact **Cameras** panel, enable **Default shot names** to show the fields without opening Settings. Type manually or select a title from global project lists and lists assigned to that camera. For example, the camera display name can be **CAM 4 - Drums** while its recorded shot title is **Drums - close-up**.

**Enter or Save** commits the complete entry; **Escape** discards the draft. Typing does not publish partial text into recording. Committing an empty entry restores the current camera display name. You can prepare that empty draft with **Use camera name** in the list menu; later display-name edits then affect new recorded titles. A custom title is independent of the camera name, including names imported from Companion. Saving trims surrounding whitespace; the title is a single line with a **4096 UTF-8 byte** limit.

The default is saved with the camera in `.kosaedit`; press **Cmd+S** to retain it. Older projects without the field use the camera name. One commit creates one Undo step and remains available during ARM or REC while the project is unlocked. It does not change input mapping, routes, the clock or reference playback. Reopen a stale draft if its default title changed in another window, the camera was removed, or another project was loaded.

[image:docs/assets/v0.9.2/camera-default-shot-titles-en.png|Native REC title panel: the first camera has a custom title; the second follows its camera name. REC title below the field shows the committed result. The adjacent menu provides catalog titles.|280]

REC copies the title into a new block when an observed interval closes, including the final interval closed by Stop REC. This applies to all selected **Program, Preview and AUX** routes. A title committed during REC can therefore apply to the still-open interval; already created blocks retain their earlier titles. Editing a reusable name list leaves the camera default as its copied text. CSV and EDL transfer existing shot titles, not this camera default. It does not choose the MOV filename in Capture.

### Choosing an alternative camera before a take
For Program, the double-click quick editor also provides **Alternative camera** and **Ask before transition · seconds**, default **5 s**. Enter/Save shot commits the draft; if the operator does not answer, the scheduled camera is used. Preview and AUX omit these fields.

For a **Program** shot, choose **Alternative camera** in Inspector. The alternative must be mapped and differ from the planned camera. **Ask before transition · seconds** sets the advance notice: initially **5 seconds**, adjustable from 0 to 120. Choose None to disable the prompt. Preview and AUX shots do not offer this choice.

While automation is armed, **Choose camera before transition** appears as a floating, nonmodal window before the shot starts. It shows the destination M/E, transition, scheduled timecode and countdown. Choose **Planned camera** or **Alternative camera**. If several outputs have pending choices, the window shows each separately; **Keep all planned cameras** accepts their planned cameras together.

Choosing a camera prepares that scheduled take; it does not issue an immediate CUT or change the shot saved in the project. The original start, duration, transition and macro remain. Without an answer, or if you close the window, the planned camera is used. The clock continues while the window is open. Changes of song, seek, disarm and a new timeline pass invalidate pending decisions. Confirm the physical result in Switcher status.

## 5. Project shot-name and description catalogs
### Build a reusable title catalog
Open **Timeline > Manage shot name lists…**, **Preferences > Project**, or the manager icon beside **Shot title**. Lists belong to the current project. A camera can use several lists; for example, separate framing and performance instructions.

Choose **Add list**, enter **List name**, and paste titles into **Shot names · one per line**. Move lists up/down to set their menu order; edit line order to reorder titles. Delete list removes the draft entry. **Save lists** commits all changes as one Undo step; **Cancel** discards the draft.

### Assign cameras
**Available for all cameras** includes cameras added later. Turn it off to assign one or several cameras individually. An unassigned list remains saved but is hidden from camera title menus. Removing a camera clears its list assignments; they are not transferred to a replacement camera or converted to an all-camera list.

On saving, whitespace is normalized and blank lines and exact repeated titles are removed. Original case and first-occurrence order are retained. Limits: **128 lists per project**, **512 titles per list**, **80 characters per list name**, and **256 per catalog title**.

### Choose or type a title
In Add/Edit shot or Inspector, type **Shot title** normally or choose a title from its list menu. Changing the shot's camera updates available lists. Cue list also provides **Assign title** and **Edit title…**.

Choosing a title copies text into the shot; renaming or deleting the list does not change existing shots. Naming changes and Undo/Redo preserve the clock and outputs without reloading reference video. Manual entry remains available without a catalog. Saving titles and lists respects the usual armed editing lock: disarm or enable live editing in Settings. If another editor changes the shot, title or camera, or another project is loaded while the editor is open, close and reopen the stale editor.

**Cmd+S** retains the catalog in the full `.kosaedit` file. Older projects without lists open with an empty catalog. CSV and EDL transfer shot titles, not the reusable catalog.

[page]

### Reusable shot-description lists
**Timeline > Manage shot description lists…** opens a separate project library for operator instructions. The same manager is available in **Preferences > Project**, **Preferences > Cameras**, and beside a shot's description field. It works alongside the existing shot-name catalogs.

[image:docs/assets/v0.9.8/description-lists-en.png|Description-list manager: separate entries preserve internal paragraphs and camera assignments. Private native fixture; Save lists accepts the local draft.|380]

1. Choose **Add list** and enter **List name**, for example **Vocal close-ups**.
2. Use **Add description** for each reusable instruction. Select its entry and type or paste the full text below it. **Line breaks belong to that one description**; they do not create additional entries. For example: “Hold a medium close-up” followed by “Prepare to widen on the chorus.”
3. Move lists or descriptions up/down to set menu order. **Duplicate list** creates another editable list; Delete list and the entry's trash button remove draft items.
4. Enable **Available for all cameras**, including cameras added later, or assign one or several cameras. A camera can use several lists. An unassigned list remains saved and is hidden from camera description menus.
5. Choose **Save lists** to accept the entire draft as one Undo step, then **Cmd+S** to save the project. **Cancel** discards all manager changes.

[page]

### Assign a description and keep the text
In **Add/Edit shot**, the double-click **Quick edit shot** popup and **Inspector**, open the list menu beside **Shot notes / description** and choose an entry. Changing the camera updates the offered lists. Menu labels abbreviate long or multiline entries; selection copies the **complete text**, including paragraphs. Continue editing manually if needed. In a shot editor, accept the whole draft with Save shot; Escape/Cancel discards it.

In **Cue list**, right-click a cue and choose **Assign description** for immediate assignment or **Edit description…** for a manual draft with a list selector. A description being edited inline also offers **Choose description** in its right-click menu. Use the normal confirmation/cancellation controls of that editor.

The selected text becomes the shot's notes. Later list edits or deletion preserve descriptions already assigned to shots. Operators, Companion feedback and exports use those ordinary notes. CSV retains quoted multiline descriptions; CSV/EDL do not transfer the reusable library. Opening an older project without the library starts with no description lists.

On saving, blank entries and exact repeated descriptions are removed; internal paragraphs and spacing remain. Limits: **128 lists**, **512 descriptions per list**, **80 characters per list name**, and **4096 characters / 65,536 UTF-8 bytes per description**. Protected projects and the armed editing policy still apply. If the lists, shot or document session changes in another window, reopen a stale editor before saving.

## 6. Timeline and cue editing
### Concurrent routes
One source may appear on Program, Preview and AUX at the same time. Each use is a separate shot with its own route and range. Camera lanes use subrows for camera plus route. Edit track groups shots by output. Overlap on different routes is allowed; blocks on the same route must remain separate.

Inspector sets the camera, start, frame duration, title, notes, Enabled, route and M/E/AUX index. Program supports transitions available on the switcher. Preview and AUX use CUT. Prepare WIPE patterns, DVE settings and STINGER media on the ATEM. An optional macro runs at the shot's start; entering the middle of the block does not repeat the side effect.

### Dragging and snapping
Drag the body to move a shot; drag either edge to change its start or end. A preview shows the result before release; the gesture commits one change for Undo. Timing is rounded to complete project frames.

The magnet attracts the start or end of a moving block to a neighboring boundary within 8 pixels. During resizing it attracts the edited edge and considers the playhead too. This threshold corresponds to a different number of frames at different zoom levels. Collision prevention constrains moves and trims to available space on the same route, across all cameras. Snap to beat additionally uses the song's BPM. Check the resulting boundaries and Project check after editing.

Click or drag the ruler to scrub the playhead. Hold it near the visible timeline's left or right edge to scroll automatically, even without further mouse movement. Moving away from the edge or releasing the button ends autoscroll. Song markers can be dragged on their own track; double-click opens the editor described in chapter 12. Moving a marker does not move shots.

Clicking a shot selects it for Inspector without seeking, including across automatic song changes. Click a track, ruler, shot or camera label to focus J/K/L and arrows immediately; the focus frame and hint confirm the target. Text fields retain their normal keyboard handling.

### Quick editor beside the shot
**Double-click a shot block** to open **Quick edit shot**, a small editor anchored beside it without seeking. This also works on an edge or a shot selected from the dense overview. Change the title, notes, camera, output/M/E/AUX index, start timecode and duration in frames. Select a ready-made title or description from the camera’s project lists (chapter 5), or type your own. The editor starts with a local draft: the project stays unchanged until **Save shot** or **Enter** accepts all fields together. **Shift+Enter or Option+Enter** in notes adds a line. One accepted edit creates one Undo entry.

**Escape**, **Cancel**, the X button or clicking outside dismisses the editor and discards unsaved changes. Leaving a field does not save. **Full editor…** carries the draft into the full window without saving it; use that window for transition, Enabled, macro and advanced placement options, then choose Save shot or Cancel.

The small editor uses exact placement: a same-output overlap is rejected. Valid long durations can extend only the owning song, within its normal next-song/timecode-day limits. It respects project lock and armed editing permission. A changed/deleted original or a project replacement closes the stale draft; reopen it against current data. Selecting an editable block in another song on Whole setlist does not move the live clock or change the live song. Inspector's quick fields remain available.

[image:docs/assets/v0.9.7/quick-editor-alternative-en.png|The native quick editor includes Alternative camera and its advance notice. Enter accepts the draft; Full editor… carries it into the full window without committing.|340]

**Double-click an empty track** to open **Add shot** with that position's camera, output and time. The timeline's add menu offers:

- **New shot... / Cmd+N** opens the editor at the playhead.
- **Quick add at playhead / Cmd+Option+N** creates a shot using defaults.
- **Add after selected shot...** prepares the selected block's end with the same camera and route.

### Handling occupied time ranges
| Placement | Result |
| --- | --- |
| Keep requested position | Keeps the start; an overlapping shot on this output must be resolved before saving. |
| Move to nearest free gap | Searches inside the current song; extends it only when the shot is longer than that entire song. |
| Replace this time range | Replaces that output's range, trimming or splitting earlier blocks; Undo restores the whole edit. |

When a new range is occupied, the editor proposes Replace this time range. Check Placement before committing. Replacement preserves other outputs and cannot replace another song's content. The start must fit the song; exact duration may extend its end. Cameras must still exist. Preview and AUX use CUT.

**Until next cut or song end** calculates duration to the next block start on that output or the song end. **Keep adding consecutive shots** leaves the window open: the next start is the accepted shot's end. Choose another camera and continue; each accepted addition has its own Undo. If the project or original shot changed while editing, reopen the editor rather than applying a stale draft. Armed editing locks remain in force.


### Long shots
**Duration · frames** accepts whole frame counts, such as **10000**, without separators: **1853**, not 1.853 or 1,853. Its caption shows seconds. In Inspector, typing edits a draft; **Enter** or leaving the field commits the complete number without clipping while typing. Add/Edit shot saves the same exact duration.

If a shot ends after its song, a successful save extends only that song. With Auto scene, the next song's start is the limit; no shot may pass the TC day end. Later songs do not move. A same-output collision or exceeded boundary reports an error and preserves previous timing; explicit Replace this time range still trims/splits blocks. One Undo restores the shot and song together.

**Until next cut or song end** and **Set duration to song end** use the existing song end. In **User preferences > New shot duration · seconds**, the default remains up to **86400 seconds (24 h)**. Quick add retains its placement rules and TC-day limit.

### Moving a block to another camera
In **Camera lanes**, grab the body and drag it vertically onto another camera row. The destination camera changes; **Program, Preview or AUX and its index remain unchanged**. A diagonal drag also changes start time. Release to commit both changes together as one Undo entry. Camera order is the displayed lane order, not a calculation from contiguous camera numbers.

The enabled editing surface uses the same native pointer capture for body and edges. Drag the left edge to change the start while retaining the end; drag the right edge to change the end. A minimum of one frame and collision prevention remain in force. The preview shows the proposed block until release. Escape cancels the gesture. Sparse, readable blocks remain draggable at very small zoom and Fit; dense overviews can require selecting the shot first or zooming in to expose an individual edge.

### Snapping to the playhead
The magnet considers neighboring shot boundaries **and the visible playhead**. A moving block can align either edge; a trim aligns the edited edge. Snapping uses the screen-distance tolerance, then rounds to a project frame. It cannot override a same-output collision or the valid song/timecode range. Beat snapping is an additional choice, not a replacement for output collision checks.

### Quick title and description editing
In Inspector, the shot editor and the Cue list's title/description cells, **double-click the text** to start a draft. **Enter** commits, **Escape** cancels. In multiline Inspector descriptions, **Shift+Enter or Option+Enter** inserts a paragraph without committing. An accepted change creates one Undo step and does not seek, reload the reference player or reconfigure the switcher. A draft belonging to a removed shot or replaced project cannot change its successor.

Catalog menus are available beside titles and descriptions. Manual text and reusable entries work together; chapter 5 describes both libraries. Timing, camera and routing still use the normal Inspector controls or full shot editor. Editing is unavailable while the project is password-locked; the ordinary armed editing policy also applies to shot edits.


### Copy names and descriptions with the context menu
Right-click the source shot and choose **Copy shot name**, **Copy shot description** or **Copy name and description**. Right-click the destination and use the corresponding Paste command. This edits **only the shot you clicked**, even when several shots are selected. Camera, output, start, duration and the other shot parameters remain unchanged. A combined paste replaces both fields together in one Undo step.

Individual fields use plain text, so you can paste a name or description from another text application. The paired command uses a typed KosaEdit name/description payload; it requires a paired copy. Unicode, paragraphs and empty fields are preserved. An empty description can therefore clear the destination. Paste requires project editing permission and rejects a stale shot or replaced document. Copy remains read-only.

These field-only context commands remain separate from **Cmd+C / Cmd+V**. With timeline focus, Cmd+C copies the selected complete shot or group; Cmd+V inserts it at the playhead with new shot identities and the original internal spacing.

### Select and delete several shots
In **Camera lanes** or **Edit track**, drag from **empty shot-lane space** to draw a selection rectangle. Every shot intersecting the rectangle is selected. **Shift+drag** adds the intersecting shots to the previous selection. **Shift+left-click** adds or removes one shot; an ordinary shot click returns to a single selection. The selected outlines remain visible in dense overviews and Whole setlist. The primary shot remains the target for Inspector and single-shot commands.

A marquee starts in an empty shot lane, not on a shot, header, marker or reference-video strip. Shot bodies and edges retain move/trim gestures. **Escape** cancels the rectangle and restores the previous selection. Dragging an already selected shot body preserves the group and moves the selection together in time; camera/output assignments remain fixed for a group. Single-shot body dragging retains vertical camera reassignment.

With timeline keyboard focus, press **Delete or Backspace** to remove the selection. **Cmd+Delete** and **Delete selected shots** in a selected shot's context menu use the same selection. Right-clicking an unselected shot and choosing Delete targets that shot. One Undo restores the complete batch; song durations, markers and media retain their timing. Password lock and the project's armed-editing policy apply to deletion. Selecting shots alone does not move the playhead or switch a camera.

[diagram:selection|Drag empty lane space to select, use Shift to refine the selection, then delete once. Undo restores the batch.]

### Keep track of hidden selected shots
The timeline toolbar shows **selected · hidden · songs** counts for the complete editing selection. Hidden means a hidden lane, another song outside the displayed scope, or a shot outside the displayed song segment. This count concerns display scope; a block merely outside the horizontal viewport is not automatically a hidden selection.

Open **Selection > Show selected** to reveal selected lanes and scroll the timeline to the selection. If the selection includes a shot from another song, the display switches to **Whole setlist**. The current/live song remains selected; only viewport/zoom and lane visibility change. This is display navigation: it **does not seek the show clock**, change shot times or switch outputs.

**Remove hidden from selection** keeps the visible selection and removes only hidden selection membership; it does not delete any shot. A shot wholly outside its own song segment remains hidden: Show selected does not repair timing or extend song boundaries. Check the counts before group Delete, drag, paste or batch text operations. Hidden shots stay selected until explicitly removed, and editing locks still reject prohibited edits.

[diagram:hiddenSelection|Selection membership and display scope are separate. Show selected reveals the chosen blocks without seeking the show clock.]

### Move and reuse a group
Select shots with Shift+click or a marquee, then drag the body of an already selected shot. All selected shots receive one common horizontal offset; group dragging keeps their cameras and output routes. Preview the result before releasing. Collision prevention and snapping constrain the complete group, and one Undo restores it.

Use **Cmd+C** to copy the group and **Cmd+V** to place its earliest start at the playhead. Relative time offsets, durations, camera assignments, outputs and metadata are preserved; every pasted shot receives a new ID. In manual-song mode all pasted shots must fit the selected song. With Auto scene, each shot must fit one unambiguous destination song. A collision, missing camera, song/timecode boundary or locked destination rejects the complete operation, so a group is never pasted only partly.

### Roll a cut, split and nudge
Hold **Option** while dragging the shared edge of two immediately adjoining shots on the same output and in the same song. Rolling lengthens one shot while shortening the other, keeping the outer range and later cues unchanged. Both sides retain at least one frame. A normal edge drag remains an independent trim.

Select the left shot and use **Option+Left/Right** to move its shared end by one frame, or **Option+Shift+Left/Right** by five. The next shot must meet that end exactly on the same output/song; the command does not bridge a gap. These are edits, while ordinary arrows remain playhead navigation.

**Cmd+B** splits the primary selected shot at the playhead, inside its range. The right continuation preserves camera, route, title and notes, starts with CUT, and clears the macro and alternative-camera request so those start effects are not repeated. Each roll, nudge or split commits one Undo operation and respects editing permissions.

[diagram:rolling|Rolling moves a shared cut while retaining the combined duration; ordinary arrows still navigate the playhead.]

### Hide and protect individual lanes
Open **Timeline Options > Timeline lanes**, or **Preferences > Timeline and playback > Timeline lane visibility and editing locks**. Set Visible and Locked for an entire output or a camera/output lane. The lane label's context menu also offers Hide/Lock. **Show all lanes** and **Unlock all lanes** restore the complete editable workspace.

Visibility changes the editor only; hidden lanes continue automation and switch recording. An editing lock protects that lane's shots from moves, trims, deletion, paste and other edits. It does not disable its physical output or replace the separate M/E/AUX control permissions. The project saves these choices. A group touching a locked lane must be unlocked or adjusted before an atomic edit can succeed.

### Zoom in and out
In **Camera lanes** or **Edit track**, click a track, ruler, shot or camera label. The frame confirms timeline keyboard focus. **+** or **=** zooms in; **-** zooms out. Numeric-pad keys and the Polish keyboard layout work too. Each press changes the scale by a factor of 1.25. The main window and Director also provide magnifier buttons and a **Zoom** slider.

Text fields, dialogs and other controls retain their keys. Zoom remains available during **ARM, Follow LTC and REC**: it changes the view while preserving playhead position, speed and output control. Manual transport guards remain in force.

**Program/Preview alignment when zooming (0.12.1):** long shot blocks retain the same horizontal time reference across rows, including a block wider than the prepared visible slice. Earlier builds could visually offset those rows by different amounts. This patch fixes display geometry without moving shot starts/ends, changing output routes or seeking the clock. Existing projects need no timing conversion.

### Follow stays visible
**Follow** remains in the timeline toolbar even in narrow windows; its enabled state has a highlighted background/border. It controls only the view following the playhead. Preferences > Timeline and playback > Follow playhead uses the same setting. Turning Follow off does not stop the clock, automation or HyperDeck playback.

### See the entire song or setlist
1. Choose **Selected song** for the current song, or **Whole setlist** for all songs arranged consecutively.
2. Press **Fit timeline** beside the magnifier buttons. The app uses the available track width, allowing for camera labels and an end margin.
3. Press Fit again after resizing the window. Use + or the slider to inspect a smaller range.

The logarithmic slider covers shot detail, shows lasting many hours and very long setlists. Ruler labels retain readable spacing even when fitting a full day. Fit is unavailable for an empty range.

At a very small scale, shots form a colored overview, with separate selected/active highlighting. Clicking selects the actual shot at that time and output. Double-click a shot to edit it, or an empty location to add a shot. Markers appear as thin lines; clicking a line opens the relevant marker. Zoom in to read detailed instructions. Sparse editable blocks and the selected shot retain drag handles at low zoom; dense overviews can require selecting a block first.

Director retains independent zoom and scope. Projects save both views, including a very small overview scale. Fitting preserves absolute song timecodes, markers, media and playback position.

### Readable shot list
**Cue list** highlights the complete active row and labels it **ACTIVE**. Concurrent shots on different outputs can be active together. Editing selection and show activity have separate indications. The list identifies the scheduled shot; use Switcher status to confirm the physical output.

Choose Selected song or Whole setlist. Search checks song, camera, shot title/notes and timecode; Route filters Program, Preview or AUX. A filter can hide the active row. Follow the active cue scrolls to newly active shots, preferring Program. Turn it off when reviewing other entries.

In User preferences choose row height, text size and Strong active row highlighting. Optional columns can be hidden; Status and Timecode remain available. Drag column headers to reorder them, and their edges to resize. Order and widths are retained locally, with the project and in exported preferences. A click selects a shot in Inspector without seeking. Double-click a title or description cell to edit that text; use the timeline navigation commands for seeking.

Right-click a cue and open **Assign title**. List sections offer titles available for that shot's camera. **Edit title…** opens an editable dropdown: choose a catalog title or type your own, then **Save** or **Cancel**. One accepted change creates one Undo step. It preserves timing, routing and the playhead; armed editing locks still apply. If the project, shot, title or camera changed while the editor was open, reopen it before saving.

[image:docs/assets/v0.9.0/shot-editor.png|The full shot editor keeps timing, route, camera choice and reusable instructions together.]

## 7. Keyboard workflows for timeline
### Customize the timeline keyboard map
The tables in this chapter show **default bindings**. Open **Preferences > Keyboard shortcuts > Custom timeline shortcuts** to change any of the **36 timeline actions**: shuttle, frame/cut navigation, zoom, creating/copying/pasting/deleting/splitting shots, ripple/ordinary trims, shared-cut nudges and description/favorite commands.

1. Click the current binding beside an action. Choose **Key** and any combination of **Control, Option, Shift and Command**. The editor shows the resulting binding.
2. A conflict names the action already using that combination. Reserved macOS/application commands are rejected. Choose another combination before **Save** becomes available; a rejected draft does not replace the active map.
3. **Default** restores that action's default in the editor, then Save accepts it. **Reset timeline shortcuts** resets the complete custom timeline map. Application menu commands, such as Save, Minimize and ARM/DISARM, remain listed separately.
4. Save the project to retain its configuration snapshot. **Export user preferences…** includes the map; **Import user preferences…** restores it. Older projects/preferences use the established defaults. Invalid/conflicting imported overrides fall back to valid defaults. Check imported bindings before rehearsal.

Custom commands require timeline keyboard focus. Text fields, tables, dialogs and other windows keep native typing/shortcuts. The large video preview uses the custom reverse/pause/forward bindings when its picture owns keyboard focus. Remapping does not grant editing permission or bypass Follow LTC, holdover, REC or project/lane locks. The description-shortcuts enable switch still controls description/favorite commands. To swap two occupied keys, temporarily move one action to an unused valid combination, then assign the other.

[image:docs/assets/v0.12.0/shortcut-conflict-en.png|Shortcut editor: choosing L for Reverse shuttle conflicts with the current Forward shuttle key. Save stays disabled; Default prepares the original binding. Native private EN fixture.|190]

[diagram:customShortcuts|Set a key and modifiers, resolve conflicts/reservations, then save. Default bindings remain available for each action.]

### Give the timeline keyboard focus
Click a track, ruler, shot or camera label in Camera lanes or Edit track. The focus frame and hint confirm the target. Clicking a text field transfers typing to that field; complete or cancel its draft before returning to editing shortcuts. Modal dialogs and other windows retain their own keys. Cmd+C/V copy and paste text when a text editor has focus, and shot data when the timeline responder has focus.

### Navigation, zoom and adding shots
| Key | Action | Practical use |
| --- | --- | --- |
| Left / Right | One frame backwards / forwards | Align a cut to a musical hit. Holding the key repeats steps. |
| Up / Down | Previous / next enabled shot start | Review the cut sequence. Simultaneous output starts count as one position. |
| + or = / - | Zoom in / out by 1.25 | Inspect edges or overview. Numeric keypad is supported. |
| Fit timeline button | Fit selected song or whole setlist | Inspect the complete visible scope, then zoom in around work. |
| Double-click shot | Open Quick edit shot beside the block | Change common fields; Enter saves all, Escape cancels. |
| Cmd+N | Open Add shot at the playhead | Choose camera, route and instructions before saving. |
| Cmd+Option+N | Quick add with defaults | Build simple consecutive cuts quickly. |
| Cmd+D | Duplicate the selected shot | Use normal duplicate placement rather than the exact clipboard paste. |

### Selection, clipboard and cut editing
| Key | Action | Practical use |
| --- | --- | --- |
| Shift+click / Shift+drag | Refine / add to the shot selection | Start a rectangle in empty shot-lane space. |
| Delete / Backspace / Cmd+Delete | Delete selected shots | One Undo restores the whole batch; timeline focus keeps text editing separate. |
| Cmd+C / Cmd+V | Copy shot/group; paste earliest start at playhead | Retain offsets, cameras and routes; one atomic Undo. |
| Cmd+B | Split primary shot at playhead | New right continuation uses CUT and clears macro/alternative side effects. |
| Option+Left / Right | Move the adjoining cut by -1 / +1 frame | Shorten one shot and lengthen its adjacent partner. |
| Option+Shift+Left / Right | Move the adjoining cut by -5 / +5 frames | Faster cut correction; later timing stays fixed. |
| Cmd+Z / Cmd+Shift+Z | Undo / Redo | A drag, trim or accepted edit is one step. |

Up/Down are **transport navigation**, not a camera reassignment. Vertical mouse dragging changes the camera. Cut navigation is strictly before/after the current frame, skips disabled blocks and uses shot starts rather than shot ends. Selected-song navigation stays in that song; whole-setlist navigation crosses into the previous/next horizontal song and keeps its absolute timecode, including repeated ranges.

### Copy, place, paste
1. Select the original shot and click its timeline surface; use Cmd+C.
2. Select the destination song, move the playhead to a free start position, and use Cmd+V.
3. Verify camera, output and the whole pasted duration. Paste keeps title, notes, enabled state, alternative, transition and macro, but assigns a new shot UUID and start frame.

[diagram:clipboard|Copy preserves cue parameters. Paste uses the current song and absolute playhead; its route is preserved.]

The clipboard is a typed KosaEdit shot payload. It is accepted only in the same project and frame rate, while its cameras still exist. An occupied range rejects the whole paste; it does not silently overwrite or move other cues. Use the full Add/Edit editor's explicit Replace this time range for a punch-in. Copy is read-only and can remain available under ARM or project lock; Paste requires editing permission.

### Q/W: ripple trim to the playhead
The behavior follows the [Adobe Premiere Pro ripple-trim workflow](https://helpx.adobe.com/ph_fil/premiere-pro/how-to/dynamic-trimming.html). **Q** removes the interval from the nearest previous edit to the playhead; **W** removes the interval from the playhead to the nearest next edit. A successful command closes that interval by shifting downstream cues earlier. The nearest edit considers starts and ends on the affected output scope, including disabled cues and the song boundaries.

| Scope | What changes |
| --- | --- |
| All outputs in this song - default | All Program, Preview and AUX shot ranges in the current song are trimmed/shifted together. Markers after the removed interval move earlier; markers inside it move to the joined boundary. With assigned reference video, the song's start and duration stay fixed. Without video, the song becomes shorter. Other songs keep their absolute timecodes. |
| Selected output only | Select a shot to choose its route. Only that output's shots ripple. Other outputs, song length, markers and reference media stay at their existing times. |

[diagram:ripple|Orange is the removed interval. Q shortens the beginning of the shot before the playhead; W shortens its end after the playhead. The following blocks close the gap.]

**Example at 25 fps:** a camera block runs from 00:00:10:00 to 00:00:20:00 and the playhead is 00:00:12:00. Q removes 50 frames from its beginning and shifts downstream affected cues back by 50; W removes 200 frames to its end and closes that larger interval. Use Cmd+Z to compare the previous cut sequence. At an exact boundary, Q/W uses a strictly previous/next edit.

### Q/W with reference video: edit cues, retain the media
**Reference video never blocks Q/W merely because it crosses the edit.** Q/W ignores the video track when finding cue boundaries. It does not cut, move, remove or relink the file, its proxy, metadata, source In/Out or timeline placement. A video segment can cross the removed cue interval unchanged. Both modern video segments and older `videoPath` assignments receive this behavior, even if a file is currently missing, unplayable or an MXF has no readable file timecode. Normal project-data validation still applies.

With reference video assigned, all-output ripple **keeps the song's start and duration**. Downstream cue blocks and markers move earlier while the video and its soundtrack stay at their original times. The retained song may therefore have a longer unused cue area at its end. If the song also links a separate audio file, its assignment stays unchanged and does not prevent the edit.

[diagram:referenceRipple|Q removes two seconds from cue timing in this example. The video row and 30-second song range stay fixed. W follows the same media-preservation rule.]

**Example:** assign a continuous concert reference from 00:00:00:00, put the playhead at 00:00:12:00 inside the 10-20-second camera block and press Q. At 25 fps, 50 frames of cue time close up; the video's In, Out and placement, the song end and all later songs remain unchanged. Review the new cuts against the fixed recording with L/K and arrows.

For a song **without video**, all-output ripple still shortens its duration. A standalone audio-only assignment still prevents that mode; choose Selected output only or Option+Q/W. Route-only ripple always preserves other outputs, markers, song duration and media.

### Option+Q / Option+W: trim without closing time
Select a shot, then place the playhead strictly inside it. **Option+Q** moves its start to the playhead while keeping its end. **Option+W** moves its end to the playhead while keeping its start. Neither operation shifts downstream cues, other outputs, song boundaries, markers or media. Use this when you want a deliberate gap or when LTC/video timing must remain fixed.

### Editing session: a short concert workflow
1. Click the timeline, press Fit, then L to watch at 1x.
2. K pauses near the intended cut. Left/Right chooses the exact frame.
3. Cmd+N opens the new shot; choose the planned camera and a catalog instruction.
4. Drag a body vertically to reassign the camera while preserving its output. Drag an edge toward the playhead for a snapped length.
5. Copy a useful shot, seek with Down or the ruler, then paste into a free range.
6. Use Option+Q/W for local trims. Choose the ripple scope deliberately before Q/W changes timing on additional outputs.
7. Run Project check, review with J/L, then Save. Use ARM after confirming the selected live output permissions.

### Availability during a show
| Operation | ARM | Follow LTC / holdover | Rehearsal REC | Password lock |
| --- | --- | --- | --- | --- |
| Zoom / Fit / view controls | Available | Available | Available | Available as viewing controls |
| J/K/L / frame-cut seeking | Available; seek policy applies | Blocked | Blocked | Operational transport remains available |
| Drag / new / paste / ripple trim | Only if armed editing is allowed | Ripple/trim navigation blocked | Ripple/trim navigation blocked | Blocked |
| Copy shot / name / description | Read-only | Read-only | Read-only | Read-only |
| Marquee / Shift selection | Available | Available | Available | Available as a viewing selection |
| Delete selection / paste text | Only if armed editing is allowed | Editing permission applies | Editing permission applies | Blocked |

Successful keyboard trims validate first, then pause the internal clock and commit once. Invalid operations leave the timing untouched. Q/W and Cmd+N/C/V do not repeat while held; arrows and zoom can repeat. Stop following LTC or switch REC before manual navigation. Input monitoring alone permits transport.

Mouse edits, Add shot and Paste follow project editing permission; they do not share every keyboard-transport restriction. With **Allow editing while armed** enabled and the project unlocked, editing may remain available during LTC or switch recording. Q/W, Option+Q/W, arrows and J/K/L still require manual clock navigation. Finish switch REC before restructuring its songs or sources.

### Global command reference
| Shortcut | Action |
| --- | --- |
| Cmd+, | Unified Preferences with search |
| Cmd+Shift+N / Cmd+O | New show / Open project |
| Cmd+S / Cmd+Shift+S | Save / Save As |
| Cmd+Shift+Space / Cmd+. | ARM-DISARM / DISARM |
| Space / Cmd+Shift+R | Play-stop internal clock / Resume automation |
| Cmd+R / Cmd+Option+R | Switch-change REC / captured MOV recording |
| Cmd+1 through Cmd+9 | Manual Program M/E 1 CUT for camera IDs 1-9 |
| Cmd+Shift+M / Cmd+Shift+L | Add marker / Setlist manager |
| Cmd+Shift+F | Focus timeline / restore workspace |
| Cmd+M / Cmd+Option+Return | Minimize / maximize-restore main window |
| Cmd+Option+L | Lock project / open password unlock |

[note:Window controls and project safety|Minimizing, maximizing and Focus timeline keep the show clock and automation running. K pauses the internal clock while preserving ARM; DISARM stops future automatic commands. Choose the control that matches the intended operation.]


### Keyboard shuttle playback
Click a track, ruler, shot or camera label in **Camera lanes** or **Edit track**; the frame and hint confirm keyboard focus. **L** starts forward at 1x, and successive presses increase speed through **1x, 1.25x, 1.5x, 2x, 3x, 4x, 6x, 8x**. **J** uses the same ladder in reverse. Further presses at 8x keep that limit. A minus sign indicates reverse.

**The opposite key decelerates first:** from +4x, J presses select +3x, +2x, +1.5x, +1.25x and +1x; only the following J changes direction to -1x. L does the equivalent during reverse. At 1x the opposite key changes direction at 1x.

**K** pauses at the current position while retaining fractional frame phase and ARM; while armed, it aligns outputs to the pause position. The first J or L after K starts at 1x. Reverse automatically pauses at zero TC instead of wrapping to the end of the day.

Holding J or L does not accelerate through macOS key repeat. Each step needs a separate press. Clicking another area releases timeline focus. Text fields, buttons, sliders, scrollbars, video controls, Cue list, dialogs and other windows retain their own keyboard handling. Follow LTC, holdover and rehearsal switch REC block J/K/L; input monitoring alone does not.

### Reverse playback and switcher control
**J/K/L preserves the armed state.** While armed, reverse playback sets the scheduled camera on assigned Program, Preview, additional M/E and AUX outputs. Each active-shot change uses CUT rather than reversing a transition, and does not run macros. Output control permissions remain in force. Gaps retain the configured Hold or BLACK behavior; BLACK issues a single CUT on entering a gap. Automatic pause at zero timecode also preserves ARM.

A direction change cancels queued commands and aligns outputs to the current position with one CUT, without a macro. Subsequent forward playback uses ordinary transitions and macros at the next boundaries. J and L do not arm or resume automation when it was disarmed or paused by the operator: use ARM or Resume. With resume-at-next-cue takeover, reverse playback waits until entering the previous shot, independently for each overridden route. Waiting does not force BLACK in a gap on an overridden route.

Reference video uses the timeline's direction and chosen speed when native playback is supported. Reverse preview audio is muted; returning forward restores the operator's Mute reference audio choice. If the codec cannot play continuously in reverse, preview follows through seeks to the clock position. Image smoothness in this mode depends on the codec, material and computer. Holding the + or - buttons in Show control preserves reverse direction while temporarily adjusting its speed.

[diagram:shuttle|One J/L step needs a separate press. K pauses; the first J/L after K starts at 1x.]

### Catch up or slow down the internal clock
On the transport bar or in **Show control > Playback speed**, choose **0.25x, 0.5x, 0.75x, 1x, 1.25x, 1.5x, 2x, 3x, 4x, 6x or 8x**. Press 1x for normal speed. Changes preserve position and fractional frame phase; they do not seek or start a stopped clock. Timecode, the smooth playhead and timeline following use this speed. Reference video uses the chosen speed when native playback is supported.

Hold the **+ or - button in Show control** to temporarily increase or decrease the selected speed by the preference percentage. At 1x, the default 5% gives 1.05x or 0.95x, bounded to 0.25-8x while retaining direction. Release, window focus loss or a dialog ends the temporary adjustment. Stop and seek cancel it too. Song-start/end buttons prepare a manual position; timeline arrows continue to move by frame or cut.

Speed controls are unavailable during Follow LTC, holdover and rehearsal switch REC. Monitoring LTC alone permits them. Loading a project, changing frame rate, entering LTC follow or starting REC restores 1x. A physical MIX retains the transition-frame duration configured in the shot; live A/V recording retains its sample timing.

### Fast shot descriptions: seven connected tools
Open **Timeline > Shot description workspace…** or use the text/checkmark button on the timeline toolbar. The workspace brings together **Queue**, **Sequential**, **Batch**, **Favorites** and **Composer**. A shot's context menu also offers **Describe shot**. Saving names and descriptions preserves shot timing and output routing. Explicit shot navigation in Queue / Sequential can seek the timeline as described below.

| Default shortcut with timeline focus | Action |
| --- | --- |
| Cmd+Shift+D | Quick shot description beside the selected block. |
| Cmd+Shift+E | Shot description workspace. |
| Cmd+Shift+P | Copy the preceding same-camera description in this song. |
| Cmd+Control+1 through 9 | Apply the favorite assigned to this slot and camera. |
| Up / Down inside the palette | Choose a search result. |
| Enter inside the description workflow | Apply; in Sequential mode continue to the next shot. |
| Shift+Enter in the multiline description field | Insert a line break. |
| Escape inside the palette | Close without applying the draft. |

Configure individual D/E/P and favorite bindings in **Preferences > Keyboard shortcuts > Custom timeline shortcuts**, or disable description shortcuts in the description section. Older **Cmd+Shift**, **Cmd+Option**, **Cmd+Control** and **Control+Option** modifier preferences remain compatible, while the current editor allows a separate key/modifier combination for each action. The map is saved locally, in project configuration and portable preference export; favorite text, slots and camera assignments are direct project data. These are timeline-focus commands: a text field keeps typing, selection and native shortcuts. Cmd+C/V copy/paste the selected complete shot or group on the timeline. J/K/L, arrows and Q/W retain their existing transport/edit meanings outside description fields.

[diagram:descriptionWorkflow|Search assigned instructions, save the draft and navigate between shots; navigation follows the selected shot when manual seeking is allowed.]

[image:docs/assets/v0.11.1/description-queue.png|Shot description workspace 0.11.1: visible camera title/description lists, a multiline draft and navigation guidance. Native private EN fixture; hardware controls are inert.|340]

### Search the camera's descriptions
Select a block and press **Cmd+Shift+D**, or use **Describe shot > Quick shot description…**. Search the assigned camera lists, favorites and recent descriptions, choose a result with the arrows and press Enter. The palette copies the complete text into that shot; it does not create a live link to a catalog. You can also type your own description. Empty text deliberately clears the description. Escape abandons the current draft.

Favorites and recent choices respect the camera assignment; a global favorite is available to every camera. Recent entries are bounded project data. Renaming a favorite or editing a list never rewrites descriptions already assigned to shots. Full editors and the Inspector continue to allow manual text and library choices. While a new search is pending, wait for the matching results before applying one; manual text remains available.

[image:docs/assets/v0.10.0/description-palette.png|Quick palette searches camera-assigned favorites, recent descriptions and lists. Complete text can also be entered manually. Native private fixture.|430]

### Select a title or description from camera lists
In **Queue** and **Sequential**, use the visible **Choose a shot name** and **Choose a shot description** menus beside the draft fields. They show the project lists assigned to the selected shot's camera, including global lists. Choosing a title fills the title draft; choosing a description copies its complete text, including paragraph breaks. You can still type or amend either field manually. **Save / Enter** accepts the draft; selecting a list entry alone does not save, advance or seek. To change the library or its camera assignments, use **Timeline > Manage shot name lists…** or **Timeline > Manage shot description lists…**. The workspace also retains its **Description lists…** button for the description library.

In **Batch**, title and description menus show only lists available to **every camera** represented in the captured selection. A list assigned to only one of several selected cameras is excluded. Choose the text, enable the fields you intend to replace and apply the batch. Empty or unavailable menus are not a lost library: check the project lists and camera assignments. Favorites and Composer keep their own workflows.

### Describe consecutive shots with the playhead following
Open **Describe consecutive shots…**, choose the song/camera scope and select a shot. In **Queue / Sequential**, selecting a row, **Previous / Next**, or the next shot after **Apply and next** places the timeline playhead at that shot's **start timecode in its owning song**. This also works across songs in the queue. **Apply and next** first saves the current draft, then navigates; focus stays in the description editor. Save before navigating away from an unsaved draft.

The navigation uses normal manual-seek rules: **Follow LTC / holdover, switch-change REC and editing locks** can block it. It does not stop LTC following, end recording, grant armed editing or turn **Follow** on. Under ARM, existing seek policy still applies; an allowed seek may affect controlled outputs. Check the live state before navigating during a show. The Follow toggle keeps its current setting, so a disabled viewport-follow setting stays disabled.

**Saving text alone does not seek.** Batch apply, favorites, Composer and **Copy previous camera description** likewise retain the current clock position. Only explicit shot-navigation actions above request a seek. Playback speed is retained by the normal manual-seek behavior.

[image:docs/assets/v0.11.1/description-sequential.png|Sequential 0.11.1: choose a title and complete description from camera lists, save and advance. The playhead follows when navigation is permitted. Native private EN fixture.|340]

Use **Copy previous camera description** when a camera repeats a setup. It finds the preceding described shot of that camera in the same song, independently of other cameras' intervening shots. It copies only the description. There is no wrap to the end of the song and no change to the previous shot.

### Batch changes with one Undo
Use Shift+click or a marquee to select shots, then **Edit selected shot texts…**. Alternatively, a shot's context menu offers **Select this camera's shots in song**. Choose whether to replace the name, description, or both; unchecked fields stay as they were. Applying the batch changes all captured targets atomically and creates one Undo step. An empty enabled field intentionally clears it.

The batch keeps the selected targets even when the live playhead advances. If the project, document session or a captured target has changed, reopen the editor and review the selection instead of overwriting newer work. Editing is subject to password protection and **Allow editing while armed**. Cmd+Z restores the complete batch; Cmd+Shift+Z reapplies it.

[image:docs/assets/v0.10.0/description-batch.png|Batch edit retains the captured multi-shot selection. Enable only the fields to replace; Apply creates one Undo. Native private fixture.|340]

### Build and reuse an instruction
**Composer** combines **Subject > Shot size > Movement > Notes** into ordinary editable text, for example: `Vocalist · Close-up · Slow push · Hold until the phrase ends`. Edit the project-specific phrase banks to match the production's vocabulary. Empty components are omitted. Review the resulting text, then apply it to the intended shot/selection or save it as a favorite.

**Favorites** gives each reusable instruction a name, text, camera assignment and optional slot 1-9. A slot may serve different cameras when assignments do not overlap. A global assignment occupies that slot for all cameras. Assignments that would make one shortcut ambiguous are rejected. The shortcut applies to the current shot selection; a mixed-camera selection requires a shared matching favorite. Stream Deck buttons can use the corresponding Companion favorite action.

Each project supports **128 favorites**, with names of 1-80 characters and descriptions of 1-4096 characters / at most 65,536 UTF-8 bytes. Recent history keeps up to **12 descriptions per camera**, capped at **512** project entries. Each of the four composer banks accepts **128 phrases**, each up to **256 characters / 4096 UTF-8 bytes**. Enter one phrase per line in the bank editor. Favorites and recents preserve paragraph breaks; choosing a phrase produces ordinary editable shot text.

[image:docs/assets/v0.10.0/description-favorites.png|Camera-scoped favorites and reusable shortcut slots. Save the library, then save the project. Native private fixture.|340]

[image:docs/assets/v0.10.0/description-composer.png|Composer: editable phrase components produce ordinary shot text. Expand Edit project phrase banks to configure the project vocabulary.|340]

### Finish the shots that still need work
**Queue** filters shots with an empty description, a generic/working name, or a manual **Flag description for review** mark. Combine reasons and choose a song/camera scope. A shot matching several reasons appears once. Counts show completed and remaining work within the selected scope; disabling a filter changes the queue, not the shot.

Select an item to inspect/edit it and navigate to its start when manual seeking is permitted. Use Previous/Next or enter Sequential mode to work through the results. Applying a completed description can clear its review flag; the context menu can also set or clear the flag explicitly. Favorites, recents, phrase banks and review flags are saved/recovered with `.kosaedit`; legacy files receive empty/default workspace data. Transient searches and unsaved editor drafts are not project content.

[note:Keep a rehearsal moving|Prepare favorites and camera lists before the show. Select all shots for one camera, use Batch for shared instructions, then use Queue and Sequential to finish exceptions. Saving description text does not reconfigure the conductor or reload reference media. Explicit Queue / Sequential navigation follows the selected shot through the guarded seek path. This is a workflow rule, not a measured FPS or physical-switcher latency claim.]


## 8. Setlist and song timecodes
### Start timecode, length and tempo
Open **Timeline > Setlist manager** or **Cmd+Shift+L**. Select a song in the left list. Edit Song name, Start timecode, Duration or End timecode, and Tempo · BPM. The length selector retains the corresponding end/duration value. Save song commits; Revert fields reloads stored values. **Go to song**, or **double-click a song in either setlist**, selects it and seeks to its start. During internal manual playback this keeps playback running at the current J/K/L speed. Follow LTC/holdover, switch-change REC and a pending project operation block manual navigation.

**When changing start timecode** offers two behaviors:

- **Move shots, markers and media with song** shifts shots, markers and video placement by the same number of frames. Moving a 01:00:00:00 song to 01:01:00:00 changes its 01:00:05:00 shot to 01:01:05:00. Source In/Out inside the file stays unchanged. This is the default behavior.
- **Change song boundaries only** changes the song range while preserving the absolute times of its content. Use it to fit boundaries around recorded cuts. Correct shots and markers outside the new range before saving the project or arming.

An older audioPath-only assignment follows the song's start. A positioned audio clip has an independent timeline start and source In/Out: **Move contents** shifts its start with the song; **Change song boundaries only** preserves its absolute placement. Both preserve the source range. LTC-WAV provenance retains the original decoded file timing.

**Use this timing behavior by default** retains the chosen behavior for later edits. A song needs positive duration within one timecode day. Retiming does not stretch shot durations or recalculate positions for the new BPM. Song checks shows content outside the song and overlapping song ranges; also review Project check.

### Song descriptions and color labels
In **Setlist manager**, enter **Song description** and choose **Song color label**, then **Save song**. A description supports paragraphs and up to 10000 characters. Choose No color label or Red, Orange, Yellow, Green, Teal, Blue, Purple or Pink. These values are stored with the song in `.kosaedit`, copied when duplicating and restored by Undo.

A color dot identifies the song in the setlists; Whole setlist uses its color in the song header and underline. This is a visual segment label and does not create gaps or change timecode. The timeline song-header tooltip includes its description. The current description appears in native Operator and Director and tablet operator when their relevant song section and **Show song descriptions** are enabled. Each display can hide it independently through the project monitor settings.

[image:docs/assets/v0.9.5/setlist-780-en.png|Setlist manager: song description, color label and separate music source. Scroll the form for timing controls. Private fixture.|340]

### Add, copy, delete and reorder
Add song creates a song after the latest used timecode. Duplicate song copies shots, markers and media links into a new song with new identifiers, starting after the end of the setlist. Original media remains shared by link. Delete song asks before removing the song and its data; original audio/video files remain on disk.

Drag a song before another in Setlist or Setlist manager. The bottom drop target moves it to the end; arrow buttons move it one position. Reordering changes order only, preserving all timecodes. **Arrange songs** explicitly places them in that order from First song start timecode with the chosen Gap between songs, shifting their content together. Each operation participates in Undo. Armed editing locks still apply; finish rehearsal REC before restructuring the setlist.

### All songs on one timeline
**Whole setlist** places songs horizontally, directly after one another in setlist order, on common camera or output lanes. Gaps between absolute timecode addresses do not create empty display space. Each song has its own header and ruler showing its actual timecode. Clicking, scrubbing and editing refer to that song's absolute TC; this presentation does not shift or retime the project.

**Waveforms** show every linked song recording in Whole setlist, including songs that are not selected. Reading happens on a background queue, with a shared bounded peak cache and reused results for the same file. The waveform uses the saved source In/Out and placement, clipped to that song's range; LTC provenance WAV files are excluded. A waveform is a visual overview, not a second audio player. Changing projects cancels obsolete reads.

For repeated LTC ranges, select the song manually and disable Auto scene. **Follow** smoothly tracks the playhead; manual scrolling briefly suspends following. The 60 Hz display updates/interpolation improve readability, without changing switcher dispatch timing or hardware accuracy.


### Add songs from WAV files containing LTC
Choose **File > Import songs from LTC WAV…** or the same button in **Setlist manager** to create entries from prerecorded LTC. Import supports up to **128 files at a time**. The supported timing files are PCM or floating-point `.wav` in RIFF or RF64 containers, with 1-64 channels and a sample rate of 8-384 kHz. These WAV files contain a timecode signal in their audio samples. The import does not rely on BWF/iXML metadata and does not listen through an audio interface.

1. Confirm **Project frame rate**; change the project's format first if necessary. Select **LTC channel > Auto-detect** or a specific channel.
2. Press **Choose WAV files…** and select one or several files. The filename without its extension becomes the proposed **Song name**; decoding starts automatically.
3. Wait for background progress or use **Cancel analysis**. After the complete analysis finishes, successfully decoded files are listed from the earliest to the latest read LTC. Equal read values retain file-selection order; error rows remain visible. The list does not jump while analysis is running. After changing LTC channel, use **Analyze again**; the earlier scan result is invalidated. Cancel or Close exits without adding songs.
4. Review decoded TC, full-file seconds, channel, sample rate and decoded-frame count. Edit **Song name** (nonempty, up to 200 characters), **Start timecode** and **Duration · frames** if needed. Enter whole frame counts without separators. Resolve an invalid file or explicitly remove its row with the trash button.
5. Press **Import songs**. The validated remaining batch is appended in ascending **final Start timecode**, including your manual edits, as **one Undo step**. Existing setlist order, song timecodes, mappings and shots remain unchanged; each new song starts with no shots. Overlapping ranges must be resolved first.
6. Save with **Cmd+S**. Rename a song later or adjust its timing in **Setlist manager**.

The first usable decoded frame is located within the WAV's sample timeline. Its sample position is used to infer the timecode at file start, including leading audio before lock. Decoder processing latency is not added to the song timecode. Duration comes from the complete audio file and is converted to the project frame grid. Confirm the decoded address against the generator before using the setlist in a show.

[note:LTC is a timing reference, not rehearsal sound|The imported WAV is saved as a song's LTC provenance, separate from its audio recording. It is not assigned to reference playback and is never played by this import. Add music or a rehearsal recording separately, as described in chapter 11.]

[diagram:ltcSongs|Two independent file roles: LTC establishes song timing; the music recording supplies optional reference listening. Neither starts live LTC following or arms outputs.]

### An import must be valid as a complete batch
Review errors before committing. Missing, unreadable, truncated or still-changing files, absent or incompatible LTC, ambiguous channels, discontinuous code, overlaps with the existing setlist or within the new batch, and a range crossing the timecode day end must be resolved. The decoder needs at least three consecutive valid frames. Automatic detection refuses multiple channels containing valid LTC, including duplicated signals: select the intended channel explicitly. Jumps, repeated frames and an internal gap are rejected; the signal must continue to the recording end. The operation does not silently insert a successful subset or move existing songs to make space.

Import uses the project and frame rate against which the scan was prepared. Loading another project, changing frame rate or losing editing permission invalidates the preview: reopen or rescan against the current project. Existing song ranges are rechecked at acceptance, so another timing edit can introduce an overlap that must be resolved. Finish switch-change REC before changing the setlist. Armed editing and password protection continue to apply. Cancelling a scan or a failed validation leaves the setlist and Undo history unchanged.

For example, select files with decoded starts 01:30:00:00, 01:10:00:00 and 01:20:00:00: the ready preview lists 01:10, 01:20, 01:30. If you edit 01:30 to 01:05 before accepting, the imported batch is appended as 01:05, 01:10, 01:20. Existing manually arranged songs are not sorted. Changing the proposed start changes placement, without changing the recorded LTC provenance. Equal final starts still fail overlap validation; sorting does not permit overlapping songs.

The saved project retains the source WAV's path and original decoded timing information; it does not embed the audio file. Manually changing the proposed start/duration changes the new song bounds, leaving its original LTC provenance intact. Moving or deleting the original later does not erase the already accepted song bounds. Keep original timing files with the production materials for traceability.

## 9. LTC, show clock and policies
### Monitoring input and following the clock
In the **LTC input** panel or Settings, choose an interface and input channel: SSL 2+, Focusrite 2i2 or another macOS audio input. The application does not change the system default device. Connect the generator to a line input and select the matching project format.

**Enable monitor** starts input decoding and requests macOS microphone permission. On reopening a project, monitoring can resume only when the saved input is available and microphone permission was already granted. Received LTC displays incoming code even when clock following is off. Monitoring does not move the show clock or arm automation.

**Follow LTC** switches clock control to LTC and disarms automation; verify the position before pressing ARM. **Stop following LTC** ends synchronization and disarms, while continuing to display incoming code. **Stop monitor** stops input reception. Stop following before changing the interface or channel; monitoring restarts on the selected input. Refresh devices updates the interface list.

[image:docs/assets/v0.9.6/ltc-en-active-680x120.png|LTC input in a wide bottom panel: code/status on the left, compact controls on the right. Native private fixture; no hardware input was opened.|110]

### Starting Follow reliably on USB audio interfaces
Confirm the input device and channel, allow microphone access, and check **Received LTC**. Press **Follow LTC** or **LTC LOCK** once. If the same validated monitor is already receiving that format/channel, KosaEdit reuses it and the recent decoded address rather than opening the interface again. Device startup runs away from the UI thread. Benign USB notifications do not reset a healthy input; actual disconnection or rate/channel changes are still reported.

With a newly attached Scarlett Solo/2i2 4th generation, refresh devices and select its real LTC input. Waiting for LTC means following is enabled but a valid code has not yet arrived; repeatedly toggling Follow turns that mode off and on. Check the signal, fps/DF, channel and permission first. These changes address the reported startup race; acceptance on the physical Scarlett remains necessary.

### LTC LOCK beside ARM
The main transport's **LTC LOCK** button operates the same Follow LTC mode as the input panel. **ON** has a closed lock and green background; **OFF** has an open lock and dark bordered background. The indication reflects enabled following, not signal quality. It stays ON while waiting for the first valid timecode or using Internal holdover. Its tooltip also shows the current detailed LTC status. Check **Received LTC** and the input status before ARM.

Switching ON restores 1x, disarms automation and waits for the first accepted code on the selected device/channel. Switching OFF pauses the show clock and disarms, while input monitoring and received timecode remain available. With no audio input available, starting LTC LOCK is disabled; stopping active following remains available. J/K/L, arrows and Q/W retain their existing Follow LTC/holdover restrictions. Input monitoring alone does not block them.

[image:docs/assets/v0.9.4/transport-ltc-en.png|Main transport in a private fixture: green LTC LOCK ON while automation remains disarmed (ARM). The indication means following is enabled; confirm the received signal separately in LTC input.|100]

Project formats: 24, 25, 29.97 NDF, 29.97 DF and 30 fps. DF changes numbering, not frame duration. Changing format stops following and automation and converts positions while preserving elapsed time. Video file timecode is separate metadata, not a substitute for the LTC input.

### Status and signal loss
| State | Meaning and action |
| --- | --- |
| Monitoring / LTC received | Input monitoring only: code is displayed while the show clock remains independent. |
| Waiting for LTC | Input is active but no accepted code is available. Check channel, level and fps. |
| LTC locked | The clock follows received LTC. Detection alone does not arm automation. |
| Internal holdover | After the timeout, an internal clock continues. A limit of 0 is unlimited. |
| Relock pending | Returning to LTC needs an operator decision under the selected policy. |
| Holdover expired | The continuation limit was reached. Check the situation and resume deliberately. |

### Behavior settings
Manual switch: Pause automation, Resume at next cue or Follow timeline. Seek: Require operator or Chase timeline. Relock: Require operator, Return to LTC or Keep internal clock. Gap: Hold current source or BLACK. Configure reconnect and editing while armed separately.

**ARM** explicitly enables automation after project validation. **DISARM** stops future automated commands. **RESUME** applies the state at the current position. A positive Dispatch offset sends commands earlier; calibrate against recorded physical Program and LTC for each setup.



## 10. Switcher control and rehearsal recording
### Working with virtual outputs
In **Rehearsal outputs**, commands change a virtual switcher state. You can practice ARM, manual takeover, jumps and setlist operation without controlling physical outputs. The Inspector selection, active block and actual Program are separate pieces of information; use the dedicated Switcher status panel.

### Recording a rehearsal
1. Prepare the song and position. Enable **REC** and run the internal clock or valid LTC. Choose Record changes for Program, Preview and AUX in Output control. Each selected route has an independent recording.
2. Select cameras in KosaEdit or on the physical ATEM panel. A source change closes the previous recorded segment and starts the next.
3. Stop REC to close the final block. CAM 1 > CAM 2 > CAM 1 should produce three segments.
4. Review the result. Recording a range again replaces earlier blocks on that route, trimming or splitting them. Other routes remain. Undo restores the previous content; Save preserves the accepted rehearsal.

REC records output changes and timing. Record video + audio saves a separate MOV file (chapter 13). Shots receive the camera's default title or display name and working notes; add meaningful operator descriptions. Recording changes from a physical ATEM panel must be verified on that switcher.

### Automatically include SuperSource and other recorded inputs
Switch-change **REC automatically adds a missing project camera** when it records a valid switcher input reported by the connected SDK. This includes SuperSource 1/2, media players, color generators, Color Bars, BLACK (physical input ID 0), M/E/internal sources and physical inputs available on that model. The camera number is a new project label; its physical input ID remains the switcher's actual ID. No model-specific SuperSource numbers need to be entered.

1. Connect the switcher and confirm its inputs and actual output tiles. Prepare a song covering the recording timecode.
2. In **Output control > Record changes**, select the Program, Preview and/or AUX routes to observe. Their record selection is independent of control permission.
3. Start REC, then select SuperSource on one of those mixer outputs during the song. Switch away, or choose Stop REC to close that interval.
4. The **completed interval** creates its cue block and, if no project camera already maps that input ID, a new camera named from the switcher. Review it in Cameras and the timeline, then Save.

A camera appears when a completed take overlaps a song, **not immediately when REC starts**. For example, with 40 physical cameras already mapped, a recorded SuperSource take creates the first unused positive project camera ID, such as CAM 41, and a correctly mapped cue. Another take of that same input on Program, Preview or AUX reuses that camera. Automatic registration has no 40-camera count limit; the manual Add camera command retains its 40-camera limit. An input already mapped keeps its camera label and custom default REC title.

The switcher's valid long name is used, limited to 256 characters and 4096 UTF-8 bytes. If unavailable or invalid, KosaEdit tries its short name, then **Input <input ID>**. You can later rename the camera, choose a default recorded-shot title and assign title/description lists normally. A new default is initially empty, so its recorded title uses the new camera's display name. The captured input identity travels with the recorded interval; a delayed UI refresh or final interval flush does not need to guess a source from a newer state.

The new camera and its cue are one Undo edit and are stored by Save/recovery in the existing `.kosaedit` format. Inputs never used in an accepted take are not bulk imported. Empty/invalid intervals, material outside songs, a locked project, a replaced document or an unknown input without a valid SDK description do not create an orphan camera. An unknown source is reported for diagnosis. Registration does not write input names, SuperSource configuration or routing to the switcher.

**SuperSource recording stores selection of its composited output.** It does not record its individual boxes, keyer parameters or their animation. Available inputs and routing still depend on the actual switcher model. Check the completed cues and mappings before automated playback; test on your hardware as part of the rehearsal.

Existing **Companion module 0.4.1 / API 0.7 / Feedback 1** also sees accepted new sources. Automatic Program presets cover only the first 40 project sources; configure Route camera and matching output feedback manually for a higher project camera ID, such as 41. The separate Companion guide gives the complete workflow.

[diagram:recordedSources|A reported switcher input becomes a project camera only with an accepted completed take. Repeated uses share one mapping; SuperSource represents its composed output.]

### REC status in the main transport
**REC ON** is red; **REC OFF** is dark with a border. The indicator refers to recording selected switcher changes as timeline shots, independently of Capture MOV recording. **Pending** with the circular-arrow clock means the internal recording engine has not yet confirmed the newest command. Starting stays dark until confirmation; stopping stays red until confirmation. A delayed update from before that command cannot replace its accepted state. REC remains clickable while Pending: another click reverses the requested state, and the indicator waits for the newest confirmation.

Starting switch-change REC requires at least one song; a fresh empty show reports **Add a song before recording switcher changes**. Independent audio recording can still run and create songs by TC. Starting switch-change REC disarms automation and restores 1x. At least one **Record changes** route must be selected and the project must be unlocked. If no internal playback or LTC following is running, REC also starts the internal clock. Stopping closes the final intervals without stopping the running show clock. Confirm the actual Program/Preview/AUX tiles and inspect the recorded blocks after the rehearsal; REC ON confirms the local recorder, not a physical switching-frame measurement.

[image:docs/assets/v0.9.4/transport-rec-en.png|Confirmed switch-change REC ON in red, with LTC LOCK OFF. The recorder creates timeline shots; Capture MOV recording has a separate status.|100]

### Connecting physical hardware
In Preferences > Switcher, enter IP/hostname, press Connect and check the model, inputs, M/E blocks and AUX outputs. Connection selects hardware mode and disarms automation. Check every source mapping, generator format, route and Project check before ARM. Manual CUT and macro invocation can operate independently of automation being armed.

The **Switcher status** panel shows rehearsal, connecting, connected or disconnected, the switcher name and host, and current Program/Preview/AUX. Use it to confirm the result rather than relying only on the active block.

### Output tiles and connection status
At **366 pt or wider**, **Switcher status** places connection controls/diagnostics in the left column and **Program, Preview and AUX tiles beside them** in the right; each column scrolls vertically. Below 366 pt, controls appear above the output grid in one vertical scroll area, keeping actions reachable without horizontal overflow. Widen or float the panel to restore the two-column view.

All Program, Preview and AUX tiles share an **84 pt height**, regardless of names, REC or transitions. Names occupy up to two lines; hover to read the complete name in its tooltip. The icon row reserves its space, so activating a status does not change tile height.

Switcher status shows the actual source on every output: red Program tiles, green Preview and blue AUX. The eye means monitor-only; an open lock means control permission. Filter tiles by output type. Disconnected state is dimmed. The panel shows host, model, input/M/E/AUX/macro counts, video format, last successful read age and last error. Refresh outputs requests a read; Connect and Disconnect manage the session.

### Control permission and rehearsal recording selection
Open Output control. Control grants access to a specific route; Record changes independently chooses routes for REC. Monitoring includes outputs the app does not control. New and legacy projects grant Program and Preview M/E 1 by default; other M/E and all AUX require explicit selection. REC defaults to Program M/E 1. The choices are saved in the project.

Permission edits disarm automation and invalidate queued commands. Connecting does not rebuild switcher routing. Manual choices, timeline, HTTP, OSC and MIDI respect permissions. AUTO requires Program and Preview of the same M/E because it sets and swaps Preview. Program CUT does not require Preview permission. Allow macro commands defaults to off: a macro may change any setting, including an output outside the selection.

REC creates independent blocks for the observed routes and closes each block when stopped. Each new block uses that camera's default shot title, falling back to its current display name when the setting is empty. Chapter 4 explains how to set these titles. It does not create shots for unknown state during a disconnection. Editing the recording route list closes existing intervals. During REC, SDK Program/Preview/AUX events use host reception timestamps; approximately 40 ms status polling remains a fallback. Overflow is reported. Confirm timing accuracy with physical hardware.

### Virtual topology and display filters
In Preferences > Switcher > **Virtual switcher configuration**, choose **1-4 M/E** and **0-64 AUX**, defaults 4 and 8. Every M/E has independent Program and Preview. These counts apply to rehearsal snapshot, manual commands, availability checks and switch-change recording. Physical ATEM configuration is read from the switcher and is not overwritten by these controls.

Disarm and stop switch-change REC before changing counts. Surviving virtual outputs retain their sources; new outputs begin at BLACK. Removed routes remain in the project if used by shots or permissions, but unavailable routes cannot execute or produce recorded takes. A replacement project begins virtual routing at BLACK. Camera label edits refresh the virtual snapshot without changing its bus sources.

**Displayed outputs** in Switcher status, or Preferences > Switcher > Displayed switcher outputs, selects individual Program/Preview/AUX tiles. Show all outputs follows newly available outputs; Hide all outputs retains an empty selection. This display filter is independent of **Control** ownership and **Record changes** selections. Hide a tile to simplify a screen, not to revoke its automation permission.


[diagram:routes|The same camera can be used simultaneously on different outputs. Same-output blocks cannot overlap.]

[image:docs/assets/v0.9.6/switcher-equal-tiles-en-900.png|Program, Preview and AUX tiles share an 84 pt height and reserved REC/transition row. Native output fixture, with no physical switcher connection.|320]

## 11. Reference video, audio and Sony MXF
### A video file and song segment
Select a song, open the Reference media panel and choose **Import video** from its menu. The file is linked rather than copied. Keep it accessible at that location. Each song has one video segment, and the same file may be used in multiple songs.

| Field | Purpose |
| --- | --- |
| Source In / Out · seconds | Start and end within the file, in seconds. Out must be later than In. |
| Place at timecode | Absolute project timecode where the selected segment begins. |
| Place at playhead | Prepares the position from the playhead; Apply commits it. |
| File end | Uses the loaded file duration as Out. |
| Apply video segment | Saves the current In, Out and timeline placement. |

Playback responds to starting, scrubbing and jumps in the internal clock, LTC or holdover. The song range and actual file end also limit playback. Outside the segment, the player pauses and shows Outside video segment. The VIDEO track displays the filename and source range. Use KosaEdit transport buttons or J/K/L in the focused timeline or large preview to control reference playback.

**Assign this file to song** copies the file link and selected range to another song, placed at that song's start. Select that song and adjust In/Out. **Relink video** selects the file again. **Remove video** removes the assignment without deleting the disk file. Reference audio is muted initially; choose **Unmute reference audio** deliberately when you want to listen.

### Attach music or a rehearsal audio recording to a song
Select the target song in **Setlist manager** or **Reference media > Song audio recording** before choosing **Attach audio recording…**. Choose a WAV or another audio file that macOS can play. An ordinary attachment defaults to file zero at the **song's start timecode**. The audio clip can then use its own placement and source In/Out, independently of reference video. Completed KosaEdit recordings can also be assigned automatically by TC, as described in chapter 13. Adding audio does not rename the song, move shots or markers, or change song boundaries. It does not create a second song.

1. Select the song in Setlist or Setlist manager.
2. Use its audio controls to add a recorded music file. Check the displayed filename and waveform.
3. Choose the listening source below. Leave reference playback muted until the intended music source and output are confirmed.
4. Use **L** or Play at 1x; **K** pauses. Scrubbing and seeking align the reference to the show clock. Normal forward playback retains the continuous audio behavior described below.
5. Save with **Cmd+S**. **Replace / relink audio…** replaces a moved or changed file link. **Remove song audio** clears the assignment while leaving the disk file intact.

Playback is clipped to the audio's saved source range, available file duration and song boundaries. It is silent outside that intersection. A shorter recording does not shorten the song; a longer one does not extend it. To change the production's timing, use Setlist manager deliberately.

### Audio source range and timeline placement
In **Song audio recording**, edit **Audio timeline start TC**, **Audio Source In (s)** and **Audio Source Out (s, optional)**. Start is an absolute project address; In/Out are seconds inside the original audio file. Leave Out empty to use the file end, constrained by song boundaries. Press **Apply audio placement** or Enter to validate and commit all fields as one Undo step.

For example, a file starts five seconds before the song: set the clip start to the song's TC and Source In to 5. Or retain the file's earlier timeline start and In = 0; playback uses only the intersection with the song. Source Out must follow In and fit the known file duration. Edits preserve song duration, video placement, shots and the original WAV. Invalid fields or stale document/clip context are rejected. Save the accepted range.

Older audioPath-only projects keep their original behavior: file zero at song start. Current `.kosaedit` data stores optional audioClip placement/ranges; recordings spanning several songs reuse one original file with different offsets. Waveforms and listening use the same mapping.

### Choose exactly one listening source
**Listening source** is stored per song. Older schema-1 projects without this field use Automatic, which now prefers their linked song audio when present. Keeping both a music file and video does not mix their soundtracks together. The video remains available for picture while the selected source alone supplies reference audio.

| Choice | Audio used for listening |
| --- | --- |
| Automatic - song audio if attached | The assigned song audio when present; otherwise the video's soundtrack. |
| Song audio recording | Only the song's recorded audio file. Add or relink it if missing. |
| Reference video audio | Only the reference video's soundtrack, using its assigned source range. |

[note:Check the selected source|An LTC WAV imported to create a song is not its music recording. It remains outside these playback choices. For listening, add a separate recording containing music rather than selecting a signal-only timing file.]

[diagram:songAudio|Picture and listening are independent: the video can remain visible while exactly one reference audio source uses the selected output, mute and volume.]

The same path saved as this song's LTC-only source is refused as a music attachment. If song audio is assigned but missing, Automatic keeps that source selected and does not silently fall back to video sound. A missing file or an explicit source with no available audio needs attention in the reference status. Relink the intended recording or select another source deliberately. A project stores file paths and source selection, not copies of media. Keep the original files accessible on this Mac or relink them after moving the project.

Audio attachment and removal create ordinary project edits and respect editing locks, rehearsal REC and stale-song checks. Loading another project or deleting/changing the target song while choosing a file cannot attach the result to a different song. Cancel preserves the existing assignment. Undo restores the prior link and source choice.

### Output, mute and volume
In Reference media or the large video window, choose **Audio output** for reference playback. **System default** uses the Mac's default output; choosing a specific device sends this player's audio there without changing the system default or LTC input. **Refresh audio outputs** updates the list after connecting an interface. **Selected output unavailable** identifies a saved device that is missing; playback remains muted until you explicitly select an available output or System default.

| Control or message | Meaning |
| --- | --- |
| Unmute reference audio | Allows forward reference playback to be heard. |
| Mute reference audio | Silences reference playback. This is the initial setting. |
| Volume | Reference playback level, 0-100%; 0% is silent. |
| Reverse playback is muted | Reverse preview remains silent even when forward playback is unmuted. |
| No audio track in playback media | The current playback file has no audio track; check the original/proxy. |

The project saves mute, output selection and volume. Returning from reverse to forward restores the chosen forward mute setting. These controls affect the reference player; capture audio, the LTC decoder and the switcher's audio settings have separate controls.

During continuous native playback, reference audio keeps the exact selected speed, such as 1x. Drift alone does not change speed or trigger periodic seeking. Buffering does not repeat the same start command; audio tracks and processing are prepared once when media is loaded for playback. Starting, reversing direction, explicit scrubbing and real TC jumps still align position. Above 2x, unsupported native fast playback uses silent frame preview: **Fast video preview is muted for this codec**. The timeline retains its selected speed up to 8x; audible playback at that speed depends on codec support.

For media with several audio tracks, playback enables every track and combines them at equal gain: each receives 1/N, where N is the track count, to leave summing headroom. The Sony FX6 sample has four mono tracks at 48 kHz. This is a combined reference listen; separate track selection and a channel mixer are not provided in this version.

### Listening check before rehearsal
1. Load the song, confirm its Listening source and seek inside the song audio or assigned video segment.
2. Confirm the intended Audio output is available. Choose Unmute reference audio and set Volume above 0%.
3. Press L for forward playback and check sound on the selected output. Confirm the LTC input and Mac's default output have not changed.
4. Press J: reverse preview is silent. Return with L and verify the chosen forward mute/volume settings.
5. If an older proxy has no sound while the original contains audio, recreate the proxy as described in chapter 11 and repeat this check. Save the accepted settings with Cmd+S.

### Preview status
Audio controls in Reference media and the large preview show synchronization status. During continuous native playback, the player keeps the selected speed; differences between its clock and the show clock do not automatically change speed or trigger repeated seeks. **Reference offset** shows that difference. The show clock, timeline and switcher control operate independently of the reference player.

| Message or action | Meaning |
| --- | --- |
| Reference preview is buffering | Waiting for data; playback can resume when it becomes available. |
| Reference offset · +N.N s | Difference from the show clock. Positive offset means delayed preview; negative means ahead. |
| Resync reference | Explicitly aligns reference picture and sound without moving the timeline or commanding the switcher. |

### If preview remains out of step
1. Check media readiness, the assigned segment and Audio output. For forward listening, use 1x, Unmute reference audio and Volume above 0%.
2. Allow buffering to finish and playback to resume. The show clock and camera decisions continue independently.
3. Use **Resync reference** for a persistent offset. This explicitly seeks only reference media; the clock, shots, ARM and switcher retain their state. It is available for ready media within the assigned segment.
4. After alignment, listen for several minutes at 1x, then check pause and manual seeking. Repeat separately on the outputs you use, such as SSL 2+ and the MacBook output. Record the device, file, speed and timing of any interruption.

Explicit scrubbing and real TC jumps still align position; K pauses even during a pending seek. Reverse and fast preview without native codec support remain muted. Software synchronization and decoding tests do not confirm listening through physical output devices.

### Import and metadata
Import video also accepts MXF. The Reference media panel displays container metadata and **File timecode** independently of project format. A song without reference video does not show a missing-video message on the timeline; an assigned clip outside its usable segment still shows its range status. Recognizing MXF and its TC does not mean macOS can play its codec. Missing or ambiguous metadata is reported; placement can be set manually.

The tested Sony file `961_0004.MXF` contains 50 fps NDF with start TC **01:09:07:00**. AVFoundation could not play this particular file. This is a result for one sample, not verification of every FX6 codec and recording mode.

### Placement from file TC
**Use file timecode** sets Place at timecode from source code plus Source In. Compatible clock families can have different frame rates; the address is converted to the nearest project frame while preserving hours, minutes, seconds and the fractional frame. For example, 50 fps NDF 01:09:07:00 maps to frame 103675 at 25 fps; In = 2 s maps to 103725.

Incompatible clock families, such as 29.97 versus 25 or DF versus NDF, require manual placement. DF also requires matching file and project frame rates. The segment must also fit the selected song. Reading metadata alone does not move the timeline; applying it is an explicit button action.

### Playback proxy
1. If native playback is unavailable, choose **Create playback proxy**.
2. Choose a new `.mov` file and a disk with free space. The application creates a separate ProRes Proxy video using FFmpeg bundled with the packaged build. It preserves all audio tracks as separate PCM 16-bit tracks; the Sony FX6 sample's four mono 48 kHz tracks remain four tracks. Choose FFmpeg can select another installation, for example when working from source.
3. Wait for completion. Cancel proxy interrupts the task. An existing file is not overwritten; the original remains unchanged.
4. Check image, audio and segment boundaries. Playback uses the proxy while retaining Source In/Out in seconds and project placement. Use original video removes the proxy assignment, not the disk file.

**Link playback proxy** assigns an existing proxy that must start at the original file's beginning, retain its starting TC and cover the selected Source In/Out range.

**Recreate playback proxy…** creates a new file when an earlier proxy is missing audio or needs regeneration. It does not overwrite the previous proxy or the original. After conversion, verify sound, image and source-range boundaries before using the new proxy in rehearsal.

Conversion processes the whole file and may take a long time. ProRes can use substantial disk space; prepare capacity before rehearsal. The project retains links to original and proxy files without packaging them. Keep both locations accessible.

### Project-wide media manager and portable copy
Open **Preferences > Project media manager**. Each linked physical path appears once, with its Video, Audio, Proxy, LTC or Recorded audio roles, using songs, full path and availability indicator. Pending recorded-audio placements and the last recording archive are included in relink/collection, preserving their coordinates. **Refresh** updates availability; **Finder** reveals a readable source.

For an individual replacement use **Relink…**. To search a moved collection use **Find missing media in folder…**. Folder matching proposes only unique filenames; duplicate names remain unresolved. Review **Review proposed relinks** and confirm **Apply relinks** after checking that these are the same recordings. Filename matching does not prove matching duration, codec or content. Applying changes updates every song using the old path together, preserves source In/Out and timeline TC, and supports Undo. A changed document/revision invalidates the proposal instead of applying stale paths.

**Collect portable project…** creates a new folder containing **Project.kosaedit** and **Media/**. Shared concert recordings are copied only once; video, music, proxies and LTC reference links use relative paths in the collected project. Keep that complete folder together when moving it, then open its Project.kosaedit on the destination Mac and verify devices, external tools and output permissions. The open original project and its source files remain in place. An existing destination is not overwritten; a missing/unreadable linked source stops collection with an error. Finish pending recording/placement before making a delivery copy. The collected folder is not encrypted and includes project configuration/credentials.

### Cancel media work and read its progress
Media inspection is bounded to **two concurrent workers**, a **24-source cache**, a **20 s overall deadline** and a **15 s ffprobe inspection deadline**. These are inspection limits; a long video conversion or soundtrack analysis has its own progress and can take longer. Shared inspection requests reuse work; cancelling the final requester cancels/removes obsolete queued work. A timeout/cancellation is reported instead of silently waiting indefinitely. Refresh or retry after correcting the file/device problem.

**Find missing media in folder…** and **Collect portable project…** have an explicit **Cancel** button. During collection, the manager reports completed/total files, copied/total bytes and the current filename. Files copy in chunks on a background worker. Available capacity is checked before copying when macOS can report it reliably; changing free space or source contents can still fail the operation.

The destination becomes a complete published folder only after all copying and final cancellation checks succeed. Cancel or failure cleans the partial staging copy and leaves an existing destination untouched. The open project and original files remain in place. Do not treat a partly copied temporary folder as a delivery; wait for **Portable project ready** and move the complete published folder.

### Find the song in a long video by its soundtrack
Open **Timeline > Match video by audio…**, the matching button at the top of **Reference media** or the large video preview, or **Preferences > Match video by audio**. This module compares music audio with a long video of the same performance. It helps locate the appropriate concert segment without manually searching the whole file. LTC is excluded as a listening reference; independently recorded soundtracks need not sound identical.

1. Select a song and stop switch-change REC. Preferences opens **Audio reference matching** expanded. **Use selected song** loads its files and audio source start. Folder buttons select **Reference audio** and **Long reference video**. Choosing a different audio file is for analysis; it does not automatically replace the song's assigned listening audio.
2. **Audio In (s)** chooses the reference section's start in its file; for an existing clip it must stay within source In/Out. Set **Analyse (s)** to **4-90 s**, default 60 s. Prefer distinctive music or speech over silence and repetitive material.
3. Press **Analyse soundtracks**. Decoding and comparison run in the background with progress; **Cancel analysis** interrupts them. The first video audio track is analysed, up to six hours. Missing or undecodable sound is reported; audio-only conversion through available FFmpeg can provide a decoding fallback.
4. Select a suggested video start. **Similarity** is a comparison score, not a probability or guarantee. **Tentative · verify manually** marks a tentative result. Repeated choruses can yield several candidates; if no reliable match is found, choose a different longer section of the same performance.
5. **Preview candidate** is required before Apply. It opens a separate initially muted player at that position. Use Play/Pause, its position slider, ±5-second seeking and mute controls to verify the picture and synchronization; it does not move the project playhead. Selecting another candidate requires previewing it again.
6. Only **Apply matched segment** assigns the video segment. It has Undo; use **Cmd+S** to retain it. Audio, song timecode, shots and markers stay unchanged. Project, song, media or editing-lock changes invalidate the analysis context; analyse again before applying.

**Example:** the audio source starts at 0 s and the analysis section starts at 60 s. If it matches 300 s in the video, the assigned video begins at 240 s. It aligns to the existing audio TC without moving the song. Its end is bounded by the audio/song range and video duration. If matching would require a position before the video file begins, choose a later audio section or adjust the segment manually.

[diagram:audioMatch|Analysis proposes candidates. Muted preview and explicit Apply separate searching from changing the assigned video.]

Analysis uses a 32 ms step. Microphone delay, reverberation and independent-clock drift can require manual In/Out trimming; the result does not certify one-frame accuracy. Original files are not trimmed or overwritten. Analysis results are transient; the project retains the accepted video assignment.

### Match one concert video to several songs
From **Reference media** or **Preferences > Match video by audio**, choose **Match video to whole setlist…**. The **Match video to setlist** window analyses one long concert soundtrack once, then compares selected songs against that shared result. Each song must already have a listening-audio clip; missing audio and LTC-only provenance are excluded. This tool does not create songs or assign a music source.

1. Choose **Long reference video**. Optionally choose **Playback proxy…**: use a full-length proxy aligned to the original, not an excerpt with a different origin. The first audio track of the chosen playback source is analysed.
2. Enable **Include song** for the intended rows. Set **Offset from song audio In (s)** and **Analyse (s)**, **4-90 s**, default 60 s. The offset is relative to each clip's saved audio In, so verify that every selected song contains enough usable audio. **Reload setlist** discards stale results and reloads current song/media assignments.
3. Press **Analyse selected songs**. Progress covers the shared concert read and successive song comparisons. **Cancel analysis** stops analysis without changing project assignments. A failed song reports its own problem while other songs can still produce candidates.
4. Select a row and a candidate. **Similarity** is a comparison score, not a probability. **Preview candidate** is mandatory for each song/candidate; the preview starts muted and does not move the project playhead. Changing the candidate clears its reviewed state. Check picture, musical phrase and any microphone/clock offset.
5. Reviewed rows offer **Apply**. Keep only the reviewed songs you want to update, then choose **Apply reviewed selection**. The whole accepted selection commits as **one Undo step**; Cmd+Z restores it together. Already applied rows are marked **Applied** and cannot be accidentally applied again from the same results.

[image:docs/assets/v0.12.0/batch-match-en-1100.png|Batch matching: two songs have candidates and one reports missing/undecodable reference audio. Preview candidate must be used before Apply reviewed selection becomes available. Native private EN fixture with generated media.|340]

Only the accepted songs' video assignments change. Song TC/boundaries, shots, markers and listening audio stay unchanged; original files are neither trimmed nor overwritten. The matching offset accounts for the chosen analysis section relative to the saved audio In. The assigned range is bounded by source/song audio coverage and video duration. A 32 ms analysis step does not certify frame accuracy.

The app checks project/document session, song timing, frame rate, existing audio/video assignments and file identities again before committing. A changed context, missing/changed file, switch REC or editing lock rejects the selected batch as a whole. Reanalyse against the current project instead of applying old results. Results and review state are temporary; save the accepted project with **Cmd+S**.

[diagram:batchMatch|One concert decode supplies per-song candidates. Preview each intended candidate before one atomic Apply; song TC and listening audio stay unchanged.]

### Window-sized reference video
Use **Workspace > Open large video preview**, the button in Reference media or double-click the small preview. Move, resize or make the separate window full screen. It shares the small preview's player, so opening a second window does not start another file decoder.

Click the **picture** in the large preview to use **J/K/L** without returning to the timeline. The frame and **Video keyboard active · J K L** confirm focus; otherwise the hint says Click video to use J K L. The same 8x ladder, opposite-key deceleration and pause apply; custom reverse/pause/forward keys from Keyboard shortcuts replace the J/K/L defaults here too. This view does not claim arrow keys. Controls, fields and other windows keep their own keyboard behavior. Follow LTC, holdover and switch-recording REC block transport; monitoring LTC alone does not.

**Fill** covers the window while cropping edges; turning it off shows the complete frame with preserved proportions. User preferences separately enables large timecode and the current Program M/E 1 camera plus the next shot. Mute reference audio remains available. Transport controls the show clock; Outside video segment indicates stopped playback outside the assigned source segment.

## 12. Markers and operator/director displays
### Editing markers
Open **Timeline > Marker editor** or the timeline editor button. Double-clicking a marker opens the same window. Select a song, then a marker in the table. Edit its title and absolute timecode, then press Save marker. Time must be within the song range; armed editing locks still apply.

Add marker at playhead creates an entry at the current position, constrained to the song. Go to marker selects its song and seeks to the marker. Delete marker removes it. Saved edits participate in Undo and project saving. Operators receive changed names and times without a separate export.

### Native operator window
**Operator** opens a separate window. Select the camera assigned to that operator. The view emphasizes its large timecode, camera name, current and upcoming shot instructions, notes and Program/Preview/M/E/AUX labels. The Text size slider adjusts scale. Output badges refer to the selected camera; shot cards show its timeline plan. Plan and output may differ during manual takeover.

The standard view also shows the song's description, markers and countdowns. **Show song descriptions** can hide only the description while retaining the current-song section. It omits the general camera bank; Technical status is hidden by default and can be enabled in monitor settings. **All upcoming cameras** retains a complete queue when the production needs it. Move the window to a second display if available. Use Director or the main application for production-wide monitoring and show control.

### Director window
**Director** opens another window with current/next shot state and a timeline. Choose Camera lanes or Output lanes, Selected song or Whole setlist, Compact/Standard/Large track height and zoom. Director presentation changes do not change the editor layout or zoom. Full screen expands this window. It uses the same project and ARM commands, not an independent show copy.

### Tablet operator
Open a read-only link created in Preferences > Network control on the same LAN. A camera-specific operator link is fixed to its assigned camera; the director link permits all-camera monitoring. The page provides large TC, the selected camera's actual/planned outputs, shot instructions and markers according to the project monitor configuration. Choose Selected camera or All upcoming cameras in Settings. The general camera-status bank is omitted. English and Polish are available. `&camera=2` preselects CAM 2. Only a Companion or enabled legacy control token can enable the additional show controls with `&control=1`. Adding that parameter to an operator/director link grants no control; the server rejects control calls with HTTP 403.

### Configure what each operator sees
Open **Preferences > Operator and director views**, then choose **Operator** or **Director**. This presentation is saved with the project, separately from panel docking and output control permissions. The native operator and tablet operator use the same operator section order, visibility, field choices and defaults.

| Operator setting | Choices and purpose |
| --- | --- |
| Instructions | **Selected camera** for one camera's own and alternative cues; **All upcoming cameras** for the complete cue queue across cameras. The full-queue view remains available. |
| Text size | 80-200%, default 100%. Use the viewing distance to choose readability. |
| Upcoming cue count | 1-100, default 25. A longer queue is useful for rehearsal; fewer cards fit a small monitor. |
| Cue card fields | Independently show title, description, output route, start TC and countdown. |
| Visible sections and order | Timecode, camera identity, current song, actual camera outputs, current/upcoming shots, markers and technical status. Toggle a section; arrow buttons move it up/down. |
| Presets | Camera operator, All cameras, Minimal. Applying an operator preset does not rewrite Director settings. |

Technical status is hidden by default to keep the operator screen focused. The general camera-status bank is absent. If a production needs technical context, show Technical status explicitly. **Actual camera outputs** refers only to the selected camera and can be hidden too. Hiding a section preserves its configured position for later restoration.

### Progress toward the next cue
In **Preferences > Operator and director views > Operator > Cue card fields**, enable **Cue countdown progress bar**. **Progress look-ahead · seconds** sets **1-120 s**, default **15 s**. Visibility is independent from the numeric Countdown. Both settings are saved with the project and apply to the native operator and tablet.

An upcoming cue fills green as its start approaches. With a 15-second window, 15 s remaining is empty, 7.5 s is half full and the cue start is full. An active cue shows a full red bar: this means NOW, rather than elapsed or remaining shot duration. Pause freezes countdown. Reverse and speed changes follow the show-clock position. When connection is lost, the tablet dims stale state and stops animating it.

Choose a window for the operator's preparation, such as 5 s for fast cuts or 30 s for a planned move. **All upcoming cameras** retains the complete queue; **Selected camera** keeps that camera's instructions and alternatives. Progress is not physical Program feedback and does not switch the mixer.

[image:docs/assets/v0.9.7/operator-cue-progress-en.png|Operator preparation bars: full red marks the active cue; green approaches the next start. Private native fixture with no hardware connection.|360]

### Director workspace
Director has its own section order: Timecode and song, Timeline view controls, Current shot, Next shot, Timeline, Project and automation status. Choose **Camera lanes** or **Output lanes**, Selected song or Whole setlist, and track height **36-120 pt**, default 62. **Show song descriptions** controls the description in Timecode and song without changing the Operator configuration. Its zoom and follow controls remain independent from the editor. **Timeline zoom** in Preferences > Operator and director views > Director shares the director window's zoom value. Director preset restores the standard layout; Timeline focus preset reduces surrounding cue/status sections.

[diagram:monitor|One project holds the presentation choices. The tablet follows operator configuration; Director retains its own section order and timeline style.]

### Prepare a camera briefing display
Choose Selected camera and its camera selector, enable Timecode, Camera identity, Cues and Markers, hide Technical status, and raise text size. For the director's complete rehearsal queue, switch to All upcoming cameras and increase the card count. Test both on the actual display size; concurrent outputs and alternative cameras may have several valid instructions at one time.

For an unrestricted read-only link, `camera=2` preselects CAM 2. A camera-scoped link overrides camera/view URL changes and disables those selectors. Language remains local; the project defines the common content layout. A stale connection clears confirmed tallies rather than preserving the last apparent on-air state.


[image:docs/assets/v0.9.5/operator-native-song-description-pl.png|Native Operator in Polish: song instructions above the selected camera's current and upcoming cues. Private fixture; no live hardware.|300]

[image:docs/assets/v0.9.0/monitor-settings.png|Project monitor settings: scope, card fields, visibility and section order.]

[image:docs/assets/v0.9.0/operator-all-cameras.png|Native All upcoming cameras view retains the full cross-camera queue.]

[image:docs/assets/v0.9.0/director.png|Director view can choose camera/output lanes and its own visible sections.]

## 13. Capture and audiovisual recording
### Start the capture source first
Preferences > Capture lists **DeckLink / UltraStudio** and **AVFoundation** sources, including the Mac camera, Continuity Camera and USB devices exposed by macOS. Refresh devices after connection. DeckLink needs Desktop Video and an SDI/HDMI connection/format; camera sources request macOS camera permission. Device discovery alone does not request camera access.

DeckLink selection uses the enumerated device index. After changing device connection order, confirm its displayed name and input format before starting. AVFoundation cameras use their macOS device identity.

DeckLink defaults to embedded stereo audio at 48 kHz. For a camera/USB source choose **Capture audio input** separately; it can differ from the LTC interface. Grant microphone permission when recording that input. Reference-player audio output and the ATEM audio mixer remain separate.

**No audio · video only** under Recorded audio channels deliberately omits the audio track, including with DeckLink. A camera/USB source without a selected Capture audio input can also record picture only. The button becomes **Record video…**, with **Waiting for video / Recording video** status. Selected or embedded audio remains required in A/V mode: losing it never silently turns the take into a mute recording.

The **Video only** diagnostic confirms there is no audio track. To include sound, change Recorded audio channels from No audio · video only to the required layout; for a camera/USB source also assign Capture audio input.

Recording Start requires active capture. Capture startup/shutdown, file selection and an active/finalizing recording block a second Start. Stop remains available during recording; finalization blocks repeated Stop. A delayed save dialog or callback from a previous document cannot start recording in its replacement, even with the same project UUID.

[image:docs/assets/v0.9.6/capture-en-video-only-ready.png|Capture: active video without assigned audio enables Record video. Controls in a private native test window; no camera or hardware recording was started.|155]

### Record received LTC as a WAV
Open **Audio file recording** in LTC input or Capture / recording. Start input monitoring on the intended LTC device/channel. **Record received LTC…** asks for a new `.wav` path. This writes the actual received samples from that monitored channel; it does not generate or play an LTC tone and does not require LTC LOCK or ARM.

Check **Waiting for audio samples**, then **Recording audio**. The status reports elapsed recorded time, filename, channels, sample rate and bytes. LTC timecode remains encoded in the recorded signal; this raw file has no BWF clock anchor. **Stop LTC recording** finalizes the take independently of switch-change REC. Stopping/changing the input monitor closes the LTC file. Before replacing the project, stop file recording and finish any music placement. Wait for **Recording saved** and use **Show recording in Finder**. Existing files are not overwritten.

### Record music with timecode metadata
1. In **Audio file recording**, select **Audio recording input**, **First channel** and **Mono** or **Stereo**. This input can differ from the LTC source; the reference audio output is separate. The choices are saved with the project. If one interface carries both music and LTC, choose the music channel as Mono; Stereo records the selected channel and the next one.
2. Set the intended show position and run forward at **1x**, or enable Follow LTC for the external generator. Paused pre-roll is recorded, but automatic clips use the later forward 1x portions. The BWF origin follows the show clock, including its configured offset; monitoring LTC alone leaves the show on its internal clock.
3. Press **Record audio + timecode…**, grant microphone access if requested, and choose a new `.wav` path. The input is opened in the background without changing the Mac's default audio device or forcing a different hardware sample rate.
4. Confirm Recording audio and the displayed first-sample TC/clock. You can start this before or after **REC** for switch changes. It has its own start and stop; toggling switcher REC does not toggle audio recording.
5. Press **Stop audio recording**, wait for Recording saved and inspect the saved WAV. With **Automatically place finished audio by timecode** enabled (default), the completed recording is prepared for matching song ranges. If placement is waiting, stop switcher REC or remove the editing lock; inspect the result and save with Cmd+S.

**Timeline placement:** the completed independent recording retains TC/sample coordinates and places its usable fragments according to them. The WAV is linked, with source In/Out for each song; the original is neither trimmed nor copied. Raw LTC WAV is excluded. A manually attached external file initially starts at the song's beginning; use the chapter 11 audio placement fields for another origin.

[diagram:fileRecording|Three independent recordings: raw received LTC, audio with the show clock's TC metadata, and observed switcher changes as timeline shots.]

[image:docs/assets/v0.9.5/audio-recording-en-680.png|Audio file recording: separate input/channel and Start/Stop, with elapsed time and first-sample TC. The Scarlett/device/recording state is an inert test fixture, not a physical recording.|350]

### Automatic placement after recording
**Automatically place finished audio by timecode** defaults to ON and is saved with the project. OFF keeps the WAV/BWF metadata without automatic edits; **Place recorded audio** can apply the completed source later. Placement runs in the background and commits the accepted project change as one Undo operation. Save with Cmd+S after inspecting it.

With existing songs, KosaEdit intersects each usable recorded interval with their absolute TC ranges and saves per-song source In/Out. One file can cover several songs; gaps or material outside the setlist remain in the original WAV without creating extra songs. Existing song audio is preserved. **Replace audio in selected song** explicitly assigns the latest completed recording to just that song. This replaces its link/range, never the disk file. A previously selected Reference video audio listening policy remains selected; choose Song audio recording or Automatic to hear the newly linked music.

If the setlist is empty, usable intervals create songs named from the recording filename. Rename them in Setlist manager. Normal timing is split at the end of the timecode day, so a recording through midnight can create separate ranges on either side. Clips include only complete project frames; fractional boundary samples remain in the WAV.

**Example at 25 fps:** music begins at 00:59:55:00 and lasts 70 seconds. Song A starts 01:00:00:00 for 30 seconds; Song B starts 01:00:40:00 for 20 seconds. Their assigned source ranges are **5-35 s** and **45-65 s** in the same file. Whole setlist still displays songs consecutively; it does not retime them or remove the original gap audio.

### Clock events and placement notices
Automatic clips use sample-mapped **forward 1x** intervals. Paused, reverse and other-speed portions are saved in the WAV but reported for manual placement. If several intervals intersect one song, the first usable interval is assigned and later ones are reported; each song currently has one audio range. Edit its Source In/Out to choose another take. An unknown sample coordinate for a clock event prevents automatic placement of that recording; mismatched fps or sub-frame-only portions are also reported rather than guessed.

The result shows the placed-song count, up to six notices with source seconds and the count of additional notices; Event log retains the summary/path. No notice deletes the recording. Confirm source readiness and the audio segment before listening.

### Pending placement, saving and quitting
An editing lock, including ARM when live editing is disabled, switch-change REC or a busy document operation defers placement. The panel shows **Recordings waiting for timeline placement**. Requests retain FIFO order and retry when editing becomes available; stop REC, disarm or unlock as required. Current pending requests and the latest completed recording's TC/sample coordinates are retained in project Save/recovery. Reopening a password-protected project keeps pending work until unlock.

New/Open waits for you to stop WAV recording and finish placement. Finish switch-change REC before Quit. For file recording or queued placement, normal quit stops/disarms the clock and waits for WAV/sidecar plus permitted placement before the Save prompt. If the password lock blocks editing, saving retains the pending request without altering timeline content. After reopening, the latest completed source remains available for Place/Replace. Keep the linked WAV/sidecar accessible.

### WAV format, clock changes and finalization
Both WAV modes retain **24-bit PCM at the input device's native sample rate**. The following BWF metadata and clock sidecar describe the independent music/audio recording; the raw LTC WAV carries its timecode in the signal. The writer uses RIFF and promotes long files to RF64 when needed. BWF **bext TimeReference** stores the first sample's address as a sample count since midnight; iXML carries fps/DF and clock details; the BWF description includes project/song names. It captures the hardware callback's time against the control clock, rather than a later UI update. If no samples arrive, the recording remains waiting; a failed take is not a complete rehearsal.

A continuous WAV has one starting TC. Later seeks, clock source/rate changes or LTC discontinuities are recorded in the companion **`.wav.clock-events.json`** file; they do not rewrite the first sample's BWF origin or insert silence to remap the file. Keep the sidecar with the WAV. The displayed TC is metadata, not an audible LTC channel in a music recording.

Recording uses a bounded write queue. An overloaded writer, unavailable/changed input or disk error is reported and closes the accepted prefix; inspect the failure rather than treating it as a complete take. Stop drains pending samples and finalizes the headers and sidecar. Normal app exit waits for this completion. Starting a new take requires a new filename.

### Capture recording options
| Option | Meaning / default |
| --- | --- |
| Camera / USB capture resolution | Device default, 720p (legacy default), 1080p. Restart capture to apply. Unsupported presets are explained; DeckLink retains the detected source format. |
| Video codec | H.264 (default), HEVC, ProRes 422 in a MOV file. The current Mac's writer checks support. |
| Video quality | Standard or High target bitrate for H.264/HEVC; ProRes quality is determined by the codec. |
| Recorded audio channels | No audio · video only saves picture alone. All source channels (default, up to 32), Stereo and Mono save configured/embedded audio. Stereo downmixes larger layouts and retains a mono source as mono. |
| Free disk safety limit · MB | 0-102400 MB, default 1024. 0 disables the threshold. The folder and free capacity are checked before writing; a two-second watchdog checks during recording. |
| Signal timeout · seconds | 1-30, default 3. Initial missing video or required audio fails explicitly; video-only does not wait for audio. Later signal loss saves the healthy prefix. |
| Automatic stop · seconds | 0/unlimited by default, up to 86400. Evaluates recorded media time; finalization may pass the requested duration by watchdog/callback latency and a packet. |

Options belong to the project. Finish A/V recording before changing them. Resolution applies when capture restarts; other encoding options are captured when a recording begins.

### Record and finish a MOV
1. Start capture and confirm live picture. For A/V choose the intended audio input; for picture only choose No audio · video only or leave a camera/USB source without an assigned audio input.
2. Choose **Record video…** for picture alone or **Record video + audio…** for A/V; **Cmd+Option+R** also works. Select a new local MOV filename; existing files are never overwritten.
3. Confirm **Recording video** or **Recording video + audio**. The panel shows elapsed media time, dimensions, codec, audio channels/rate in A/V mode, written bytes, free disk and encoding backlog when it exceeds 8 MB.
4. **Stop video recording** finalizes the file. Wait for Recording saved, then Show recording in Finder. Import the finished MOV as a song's reference video when required.

Stopping capture or quitting also finalizes active recording. Loss/disconnection of the source, a dropped recording frame, disk threshold or automatic duration stop saves the accepted prefix and leaves its reason visible. A preview-only dropped frame does not stop capture. Initial missing video or required A/V audio, invalid/repeated/backward timestamps, format changes and encoder overload still fail explicitly; do not treat a failed file as a complete take.

The writer retains bounded original samples separately from the throttled preview. Original capture timestamps preserve A/V offset; display frame rate is not recording frame rate. A/V MOV uses 16-bit PCM; video-only has no audio track. MOV does not yet embed the show's LTC in a timecode track. Finalization has a 10-second limit. Companion can finish an active recording, but selecting its file and starting it are local operations.

[note:Independent recording modes|Cmd+R records switcher changes as timeline shots. Cmd+Option+R records captured picture/audio to MOV. Record received LTC saves a raw WAV; Record audio + timecode saves independent WAV/BWF audio. Each has its own status and stopping rules. Project lock blocks new switch/WAV recording; an existing file recording can still be stopped.]


[image:docs/assets/v0.9.0/capture-options.png|Native configuration sections for capture recording, virtual topology and tile selection; these sections are grouped here for reference.|540]

## 14. Network, Companion and MIDI
### Starting and actual status
Move or collapse **Network server** like other panels. Its adaptive horizontal/vertical layout follows chapter 3, with tooltips for settings and Companion symbols. Start network server starts HTTP and OSC; Stop network server stops both. Starting means listeners are pending; Running confirms both are ready. Separate HTTP/OSC indicators identify problems. A failure, including a busy port, is reported and stops the server.

In Preferences > Network control, choose ports and a token of at least 16 characters. Defaults are HTTP 8088 and OSC UDP 9000. Copy operator link copies the complete address with token. Open operator page opens it. Use the Mac's current address on the same network; copy the link again after an IP change.

The project saves ports, credentials and operator grants. Reopening stops the server; check settings and start it explicitly. New projects receive fresh credentials. Update Companion and tablet links when their credential changes.

[image:docs/assets/v0.9.6/network-en-active-680x120.png|Network server as a shallow wide panel: status and ports alongside Start/Stop and settings. Native fixture with no real listener started.|110]

### Read-only operator links and control credentials
**Network access roles** separates monitoring from commands:

| Access | Scope |
| --- | --- |
| Director link | Read-only monitoring of all cameras; no control or Companion feedback endpoint. |
| Operator link | Read-only all-upcoming-cameras view or one assigned camera, including its pending alternatives. |
| Companion control token | Commands, full state and Companion feedback. Use this credential in the Companion connection. |
| Existing HTTP / OSC control token | Compatible old control credential only while Allow existing HTTP / OSC control token is enabled. |

Enter an Operator link name, choose Camera access, then **Create operator link** and **Copy link**. The director row also has Copy link. A camera grant filters the returned state on the server, so changing `camera`, `view` or `control` in a browser address cannot reveal another camera's full queue or execute commands. The existing all-upcoming-cameras operator view remains available with an unrestricted monitor grant.

**Revoke link** invalidates a director/operator link immediately. **Revoke all monitor links** rotates the director and all operator credentials, retaining the operator labels/assignments so replacement links can be copied. **Rotate control token** changes the dedicated Companion credential; update Companion afterwards. Disabling legacy access revokes that older credential for HTTP and OSC without disabling the dedicated Companion token. Previously dispatched commands cannot be undone by revocation.

`GET /api/session` reports role, camera scope and canControl. Read-only `/api/state` omits controller-only edit/media/device fields; `/api/control` and `/api/feedback` require control permission. Credentials are saved in the project and its recovery versions; those files are not encrypted. Do not substitute the director/operator link token for Companion's control token.

[diagram:networkAccess|Monitor links and controller credentials are authorized independently on the server.]

### Bitfocus Companion / Stream Deck
The supplied **KosaEdit Control** module provides actions, live feedback and button presets. In Companion **4.1.4 or newer**, open Modules > Import module package and select `output/companion/companion-module-kosaedit-control-0.4.1.tgz`. Add a KosaEdit connection, then enter Mac host/IP, HTTP port and access token. Start KosaEdit's network server and leave polling at **200 ms** initially.

Drag presets such as ARM, DISARM, REC, LTC and switcher status onto the Stream Deck page. Feedback shows received automation, clock, recording, LTC and output states; the same camera may light several route buttons. Edit both action and feedback when assigning another M/E or AUX. OFFLINE clears stale indications; API availability and physical switcher connection are separate. Feedback is operator information and does not measure the physical switching frame.

For an individual command, **Generic HTTP Requests** remains available: base URL `http://MAC_IP:8088`, POST `/api/control`, Content-Type `application/json` and `Authorization: Bearer TOKEN`. Command examples are in the separate Companion guide.

Camera arguments are project IDs; output indexes and setlist positions start at 1, macro indexes at 0. Actions include ARM/DISARM/RESUME, PLAY/STOP, cameras on Program/Preview/AUX, macros, next/previous and selected songs, seeking, markers, and explicit recording/LTC-follow start and stop.

HTTP 202 confirms validation and dispatch to application logic, not a physical ATEM frame. GET `/api/state` gives the operator state; `/api/feedback` supplies feedback schema 1 and `/api/capabilities` describes actions. Use the same authorization header. Invalid commands are rejected. State publication runs approximately five times per second.

### Guides, OSC and MIDI
Open the separate Companion PL or EN PDF from **Documentation**. Sources `docs/companion-pl.md`, `companion-en.md` and `companion-actions.json` contain configuration, commands and responses. The JSON is a recipe collection, not a Companion import file.

OSC `/kosa/arm` uses `,s` and a token; `/kosa/camera` uses `,si`, token and camera ID on M/E 1 Program. Use HTTP for other routes. MIDI notes 0-39 select cameras 1-40; 60 ARM, 61 DISARM, 62 PLAY, 63 STOP, 64 RESUME, 65 next song. Velocity 0 is ignored. MIDI uses local CoreMIDI sources and KosaEdit Input; these mappings are fixed. HTTP/OSC serve the LAN without Internet hosting or TLS.

Module **0.4.1** and **API 0.7** include J/K/L up to 8x, signed speed, cue/marker seeking, alternative-camera decisions, reference audio and stopping active capture recording. Existing action and feedback IDs remain stable when upgrading the module.

### Companion 0.4.1: text editing and timeline steps
Import the **0.4.1** package when updating from 0.2.0; existing action and feedback IDs are retained. The new **Timeline: step one frame / jump to adjacent cut** action mirrors arrows, with an optional Whole setlist scope. It requires manual clock navigation, so Follow LTC/holdover and switch-change REC block it. It seeks while retaining internal playback if already running; ARM and the normal seek policy remain in force.

**Edit cue name / description from text or variables** replaces the current, next or feedback-visible UUID cue's name, notes or both. **Set camera default name for newly recorded cues** changes the camera default for future recorder blocks, leaving existing shots unchanged; an empty default uses the camera display name. Both accept Companion variables, use a fresh document/expected-text snapshot and reject stale edits. Project lock and armed-editing permission apply. They do not seek or reload media. Local Save persists accepted changes.

Add the read-only editing/selection preset and current/next description presets. New variables include **editing_allowed**, **project_locked**, **selected_cue_count**, **selected_cue_id**, **current_cue_notes**, **next_cue_notes** and **camera_N_default_shot_name**. Companion feedback confirms edit permission and selection separately from ARM. The integration guide gives exact actions, HTTP recipes and limits. Catalog managers, local media import and WAV recording controls remain local.

### Companion command priority and expiry
Install module **0.4.1** to receive its command-queue improvements; **API 0.7 / Feedback 1** and action IDs remain compatible. **STOP / DISARM** discard earlier unsent ordinary commands and go immediately after the active HTTP request. Ordinary commands pressed afterwards can run normally. Repeated identical waiting STOP/DISARM presses share one result without extending expiry.

Every unsent command has **TTL 2 s** from the button press, including variable resolution. Lost/stale feedback rejects pending work and prevents new dispatch; old commands are not replayed after reconnect. Configuration changes/removal also invalidate pending work. An already dispatched request can finish and cannot be recalled by TTL, reconnect or STOP. At most 32 commands are retained, including the active request; `202 Accepted` still means app dispatch, not physical confirmation. Check the next feedback publication for actual state.

### Names from an ATEM connection
In Companion, open your ATEM connection's variable browser and copy its actual input-name variables. In the KosaEdit connection, enter **Camera-name mapping (JSON object)**, for example:

```json
{"1":"$(atem:input_1_name)","2":"$(atem:input_2_name)"}
```

This is an example: `atem` and variable IDs must match your connection. Keys are **KosaEdit camera IDs**, not physical input IDs. Literal names and variable expressions can be mixed.

Press the **SYNC CAM NAMES** preset or **Sync configured camera names from Companion variables** action. All mapped names, up to 40, are committed together with one Undo. Import is allowed while armed and preserves input IDs and shots. An empty or unresolved variable rejects the whole import. **Import one camera name from Companion** changes one label. Save the project to retain the result.

**Automatically sync these names after connection / reconnect** defaults to off. If explicitly enabled, import runs once after fresh connection/reconnect feedback, not on every poll. It can replace manual labels; use the explicit Sync button when an operator must decide.

### Controls and confirmation
| Feature | Use |
| --- | --- |
| J/K/L and Set timeline speed / direction | Ladder up to 8x; signed speed does not start a paused clock. |
| Go to cue / marker | Seek to a stable UUID, including next_cue_id or next_marker_id variables. |
| Scheduled / alternative camera | Answer a current pending request; an old decision cannot be replayed. |
| Reference audio | Explicit mute, volume and an output from the Mac's device list. |
| Stop active video/audio capture recording | Finish an existing recording; start and file selection remain local. |

New feedback covers video readiness, effective mute, pending camera choice, a camera's active cue and clock direction. Variables expose speed, camera names, current/next cues and markers, and reference audio. Detailed commands and variables are in the Companion PDF. Output permissions, seek policies and Follow LTC/REC locks remain in force; HTTP acceptance is not physical switching confirmation.

## 15. User preferences and configuration reference
### One preferences window and search
Open **KosaEdit > Preferences…**, **Workspace > Preferences…** or **Cmd+,**. Application, project, device and display settings share one window. References to Settings elsewhere in this manual identify the corresponding section here; panel gears still jump directly to it. Selecting a section does not start devices or automation.

**Search preferences** filters 19 sections by name, translation and keywords such as LTC, audio, JKL, panels or HyperDeck. A multiword search requires every word. Clear it to restore the full list. Four groups organize the sections:

| Group | Sections |
| --- | --- |
| Application | User preferences; Timeline and playback; Workspace; Keyboard shortcuts. |
| Project and show | Project; Cameras; Inspector; Reference media; Match video by audio; Project media manager; Project protection; Policies. |
| Devices and network | Switcher; HyperDeck; LTC input; Capture; Network control. |
| Views and diagnostics | Operator and director views; Event log. |

**Timeline and playback** collects layout, Whole setlist, Follow playhead, Focus timeline, track height **36-120 pt**, logarithmic zoom, neighbor/playhead snapping, Beat grid/Snap, Ripple scope, Auto scene and manual playback speed **0.25x-8x**. These are the same values used by the timeline toolbar. Save the project after changes. Follow LTC and switcher REC retain manual-speed restrictions.

**Workspace** embeds complete dock, size, layout and window-group management. **Keyboard shortcuts** configures all 36 timeline key/modifier bindings with conflict/reserved-key validation, Default/Reset and the description-shortcut enable switch, alongside fixed application commands. Chapter 7 provides the editing exercises and defaults.

[image:docs/assets/v0.9.7/preferences-timeline-en.png|Preferences: one settings list and Timeline and playback controls shared with the timeline toolbar. Private native fixture.|440]

### Operator preferences
User preferences stores language, startup behavior, default song retiming, new-shot duration, temporary speed percentage, Cue list appearance and large-video options. The Mac retains preferences for normal use, and saving a project also stores its preference snapshot. Opening a configured project restores that project's preferences; older projects without settings retain compatible defaults.

| Setting | Range / meaning |
| --- | --- |
| New shot duration · seconds | 0.04 s-24 h; exact edits can extend the song within Auto scene and TC-day limits. |
| Temporary speed adjustment · percent | 1-50%; default 5%. |
| Cue row height / Cue text size | 24-80 pt / 10-24 pt; row height accommodates text. |
| Follow the active cue | Scrolls to a newly active shot. |
| Video preview | Fill and separate timecode/camera overlays. |

**Export user preferences** writes versioned JSON. **Import user preferences** applies its configuration; Reset user preferences restores defaults. The export excludes projects, recent paths, network tokens and switcher permissions. Use the separate Workspace export for panel layout.

### Saved configuration and local presets
Save retains a snapshot of current workspace and user preferences with the production. Named workspace layouts and recent-file history remain on this Mac. Preference and Workspace exports are independent configuration files without the project token. A device path from another workstation does not silently authorize a new external tool or select an unrelated interface.

[page]

### Where to configure a function
The Settings sidebar opens one function at a time; a panel's gear jumps directly to its related section. The following reference complements the detailed procedures above.

| Section | Configuration |
| --- | --- |
| Project | Show name/fps, selected song TC/duration/BPM, title and description catalogs, project files/import/export. |
| Switcher | Rehearsal/live mode, host/connect/readback, virtual topology, displayed output selection. Its Output control button opens M/E/AUX ownership, recording routes and macro permission separately. |
| LTC input | Device/channel, monitor/follow/status, project format, dispatch offset, loss timeout/holdover. |
| Policies | Manual takeover, jumps, relock, gap, reconnect, armed editing and automatic song selection. |
| Network control | HTTP/OSC ports, project token, start/stop, operator links and MIDI. |
| Capture | Source, SDI/HDMI/format or camera/audio input, preview, resolution, MOV encoding/disk/duration options. |
| Reference media | Video links/segments, song audio and listening source, TC/metadata/proxy, trusted tools, audio output/mute/volume. |
| Cameras | Source mapping, names/operators, default REC shot titles, description-list access, creation/removal. |
| Operator and director views | Display scope, sections/order, text/track size and cue fields. |
| Project protection | Set/change/remove password; editing lock and unlock. |
| Inspector | Current camera/shot details and exact timing. |
| Event log | Operational messages and workspace customization. |
| User preferences | Startup, default duration/retiming, Cue list appearance and large video overlays. |
| Timeline and playback | Layout, 36-120 pt tracks, zoom, snapping, beat, ripple and speed. |
| Workspace | Full panel/dock/window-group management and saved layouts. |
| Keyboard shortcuts | 36 timeline bindings, conflicts/reserved keys, Default/Reset; description enable switch and fixed application commands. |
| HyperDeck | Separate Ethernet connection, transport/REC and explicit playback following. |
| Match video by audio | Soundtrack analysis, candidates, separate preview and video-segment approval. |

## 16. Password editing protection
### Set, lock and unlock
Open **Preferences > Project protection**. Enter a new password of at least **8 characters**, repeat it, and choose **Set project password**. Save the project so its password verifier is retained. The session stays unlocked until you use **Lock project**, the main-window lock button, Workspace > Lock project or **Cmd+Option+L**.

A protected project reopens **locked**. Use the lock button, the same shortcut or Project protection settings to open the password form; enter the password and choose Unlock project. Incorrect passwords leave it locked. Password verification runs away from the UI/control clocks; a result from a replaced project cannot unlock the next project.

### What continues while locked
| Activity | Behavior |
| --- | --- |
| Timeline/project edits | New, paste, drag, trim, camera names, descriptions, setlist, catalogs and edit Undo are blocked. |
| Clock and show control | Playback, J/K/L where otherwise allowed, LTC and switcher control continue. Locking does not disarm or stop the show. |
| Operator and network displays | Viewing and feedback continue; this is an editing guard, not a server shutdown. |
| Rehearsal switch REC | Cannot start; finish it before locking because it edits timeline shots. |
| Captured video/audio MOV | Operational recording can continue because it writes a separate media file. |

### Change or remove the password
Unlock first. Expand **Change or remove password**, enter the current password, then a new password twice and choose Change password; or choose Remove password. Save the accepted change. New-password mismatches and incorrect current passwords are explained without replacing the existing verifier.

[warning:Editing protection is not encryption|The JSON project, media links and network token remain readable outside KosaEdit. This password prevents edits through the app; it does not protect the file from a person who can modify it directly. There is no password recovery in the application. Retain the password and a controlled backup.]

Network control uses the separately saved access token, not the project-editing password. Share the token only with authorized production operators. Unlocking does not grant new output permissions; the project's M/E/AUX ownership still applies.


[image:docs/assets/v0.9.0/project-protection.png|Project editing protection: playback and operational control remain separate.]

## 17. Troubleshooting and physical acceptance
### Export an actionable diagnostic report
After a visible hitch, delayed cut or connection problem, open **Preferences > Event log > Export diagnostic report…** and choose a new folder. The export contains **session.json** (build, platform, counts and mode), **session.log** and retained rotated logs, **performance.json** (bounded show-control trace), and **interface.json** (main-loop availability samples). Media is not copied and active access credentials are redacted from the journal. Other operational log text can contain filenames or device messages; review it before sharing.

The show trace retains up to **8192 events** and reports overwritten entries, queue p95/p99, observed p95, pending-command count/age, clock gaps above 20 ms and delayed-command counts. A command still unconfirmed after 250 ms records commandDelayed; it is not automatically replayed. Scheduled, enqueued, sent, observed, failed/cancelled and routing-overflow stages separate a busy adapter from a display hitch. An observation timestamps host receipt of switcher state; it is not the exact physical output frame. A field without enough observations is empty rather than a certified zero-delay result.

Interface sampling runs every **100 ms**, retaining up to 3600 samples. It reports extra delay p95/p99/maximum and counts gaps exceeding 60 ms beyond the scheduled pulse. This measures main-loop availability, not rendered FPS. The background journal rotates bounded 2 MB files and does not block show control on disk errors.

For a repeatable comparison, record project size, view/zoom, playback source/speed and action sequence; reproduce the same operation, then export before the bounded trace rolls over. An accelerated two-hour virtual replay covers 1,440,000 clock pulses and 21,600 Program/Preview/AUX intervals with per-output totals. It tests logic at accelerated speed, not two hours of wall-clock hardware endurance. Full ATEM/LTC/audio/capture acceptance still requires the intended setup.

### Common situations
| Symptom | What to check |
| --- | --- |
| ATEM does not connect | IP, subnet, Ethernet, installed ATEM Switchers; compare with ATEM Software Control. |
| Waiting for LTC with a signal | Device/channel, microphone permission, unclipped input level and matching fps/DF. |
| Automation does not switch | ARM, pause/relock state, Project check, selected song/route and input availability on that M/E/AUX. |
| A shot will not move | Armed editing lock, song boundaries or a collision on the same route. Check other cameras' subrows. |
| Missing video / MXF | Original/proxy availability, In/Out and timecode inside the segment; create ProRes for codecs unavailable to macOS. |
| Reference has no sound | Confirm Listening source/file, forward playback, Unmute reference audio, nonzero Volume and available Audio output. For video, verify proxy audio or recreate it from the original. |
| Tablet stops updating | Server running, correct link/token, common LAN, available port and current Mac address. |
| No capture image | AVFoundation camera permission; Desktop Video, cable and format for DeckLink; device availability in the list. |
| Capture cannot start recording | Start capture first. For video-only select No audio · video only; for A/V check the selected input, microphone permission and sample reception. Also check active/finalizing recordings and the MOV destination. |

### Native playhead-drag crash fixed in 0.10.1
Use **KosaEdit 0.12.1 (38)** or newer if the application closes while dragging the playhead near the timeline viewport edge, particularly on a wide or zoomed timeline. Earlier builds could repeatedly re-enter scrubbing from a synchronous clock update. The patch separates visual clock refreshes from mouse/timer input and blocks nested seek dispatch. Edge autoscroll, timeline follow and J/K/L remain available. Reopen the last saved project or its recovery copy and verify the intended position before resuming the show. The confirmed reports concern playhead dragging; they do not establish a separate wheel-only scrolling fault.

### WAV and project checks
| Symptom | Check |
| --- | --- |
| Old timeline after Open | Confirm Project loaded, the new filename/counts and selected song. Compare a distinctive shot in two saved projects; a replacement rebuilds the native timeline. |
| Audio file remains Waiting for audio samples | Selected input/channel, microphone access and live sample reception. LTC decoding is not required for ordinary audio capture. |
| Music WAV TC differs from generator | Confirm clock source, Follow LTC and its offset. With input monitoring only, the anchor uses the internal show clock. |
| WAV has one TC despite a later seek | Keep `.wav.clock-events.json`; BWF stores the first-sample origin while the sidecar records later clock events. |
| Follow appears to need repeated presses | Select the correct Scarlett input/channel; wait for signal/permission. One press enables following, the next disables it. |



### Acceptance on the production setup
Record the application version, Mac/macOS, switcher model/firmware, ATEM SDK, video mode, generator/fps, audio device/channel, network, Desktop Video and policies. Mark each test not run, passed, failed or not applicable, with a log and recording.

- Verify every source, M/E, Preview and AUX, including one camera on three concurrent routes.
- Test LTC through SSL and Focusrite. Verify loss, return, forward/backward jumps and DF/NDF formats.
- Exercise ARM/DISARM/RESUME, manual takeover and Ethernet reconnection, including during a transition.
- Record CAM 1 > CAM 2 > CAM 1 and repeat a section. Check durations, absence of collisions and Undo.
- Check LTC monitoring without clock following, then Follow/Stop following without automatic ARM.
- Check Sony MXF, 50-to-25 TC, proxy and boundaries; horizontal setlist, markers, Director, tablet, Companion and minimizing.
- Record physical Program and LTC on a common timeline. Measure at least 100 CUTs for calibration, then 1000 for acceptance. Record each error against the planned frame; the target is ±1 frame with no missing or duplicate switches.
- Start raw LTC WAV and independent music WAV at different times from switcher REC. Check saved samples, BWF first-sample TC, the jump sidecar and a clean normal quit.
- Save two projects with visibly different shots but matching song ranges, switch between them and verify no blocks/labels remain. Check all song waveforms, colors, notes, double-click seeking and panel drag/collapse on the intended screen.
- Run a full 60-120 minute rehearsal with capture and operator devices. Retain project, settings, logs and measurements.



## 18. HyperDeck over Ethernet
### Connecting and reading state
**Preferences > HyperDeck** provides control for HyperDeck Extreme and models implementing the [HyperDeck Ethernet Protocol](https://documents.blackmagicdesign.com/DeveloperManuals/HyperDeckEthernetProtocol.pdf?_v=1734940810000). Enter **HyperDeck IP address or hostname**, TCP port, default **9993**, and press **Connect**. Commands depend on model, firmware and advertised capabilities. Protocol support still requires acceptance with the actual hardware.

Opening a project restores configuration but never connects, enables following or starts recording. This connection is independent from ATEM and KosaEdit HTTP/OSC. State includes model/firmware, deck TC, transport/speed, storage slot/volume, remaining recording time, clips and errors. **Refresh** updates it after media changes or recording. **Status refresh interval** is 0.25-5 s, default 0.5 s; change it before connecting.

Enable remote control on the device or explicitly **Enable session override** for this connection. **Release session override** releases it. The application does not persistently enable hardware remote control. After a timeout/error, reconnect before retrying; transport commands are not automatically replayed on recovery.

### Manual playback and recording
| Control | Behavior |
| --- | --- |
| Play, Speed | Playback at the selected speed, up to 8x forward or reverse when supported. |
| Pause | Holds position using the protocol Stop operation; no invented pause command is sent. |
| Stop | Stops playback or ends an active recording. |
| Loop / Single clip | Loop and single-clip options applied to Play. |
| -1f / +1f, Jog backward / forward | Frame stepping when the deck supports the command. |
| Shuttle | Shuttle at the selected speed. |
| Go to timecode | Go to the entered HH:MM:SS:FF address. |
| Clips on deck / Cue selected clip | Choose a clip by ID/name/duration, then cue it for playback. |
| Record | Starts recording on mounted unblocked writable storage; an optional name is supported. |

Before Record, check input, format and storage on the HyperDeck. KosaEdit does not configure input, codec or record trigger. **Waiting for recording confirmation…** represents a request; red **REC** requires confirmed deck record state. An ACK alone is insufficient. Input/storage errors are reported. Stop recording before changing playback or position.

**Disconnect does not stop a hardware recording.** Deliberately use Stop and verify the deck state. HyperDeck recording is separate from switch-change REC, Capture MOV and WAV/BWF. The module does not expose formatting/deleting, reboot, playlist mutation or persistent hardware-configuration commands.

STOP is prioritized after the currently outstanding HyperDeck reply and cancels unsent transport/record requests. Rejected queue admission does not leave a false recording-request indicator. Consecutive unsent absolute seeks or speed changes can be coalesced; relative frame steps and recording operations retain their semantics. Confirm the actual deck state after Stop.

### Explicit timeline following
**Follow application timeline** maps the show clock to HyperDeck playback. Connect, enable remote control and stop recording first. Configure the mapping, then press **Enable timeline follow**. ARM alone does not enable it; its enabled state is not saved and must be chosen again after each connection.

| Field | Meaning |
| --- | --- |
| Deck target | Deck timeline uses an absolute deck timeline frame; Frame inside clip uses a position within the selected Clip ID. |
| Application anchor frame | Project frame corresponding to the deck anchor; project TC appears beneath the field. |
| Deck anchor frame | Deck position corresponding to the application anchor; clip-relative in clip mode. |
| Offset in frames | Additional signed frame offset. |
| Drift tolerance | Allowed error of 1-250 frames; default 8. |
| Minimum correction interval | Correction spacing of 0.5-30 s; default 2 s. |

**Example at 25 fps:** Application anchor frame = 90000, Deck anchor frame = 0 and Offset = 0. Project 01:00:00:00 maps to deck frame 0. At the same fps, another 250 application frames target deck frame 250. Clip mode interprets these positions inside Clip ID, rather than camera-recording TC.

Following sends start/stop, speed, manual seeks and LTC jumps; stable playback does not seek every frame. Occasional drift correction requires fresh telemetry and respects tolerance/interval. Before the mapped range it sends Stop and waits. Known fps mismatch or an out-of-range target disables following. Compound clip mapping requires advertised command support.

Follow **never sends Record**. Manual transport, hardware recording, disconnection and project replacement disable it. **Disable timeline follow** stops it explicitly. Distinguish it from timeline-display **Follow** and **Follow LTC / LTC LOCK**, which select the application clock source. Verify mapping and actual picture in rehearsal before production.

## 19. Technical reference and implementation limits
### Technical format references
The input implementation follows [Apple TN2091: Device Input Using the HAL Output Audio Unit](https://developer.apple.com/library/archive/technotes/tn2091/_index.html). BWF TimeReference is described in [EBU Tech 3285: Broadcast Wave Format](https://tech.ebu.ch/docs/tech/tech3285.pdf). These specify capture and metadata conventions, not proof of measured ATEM or interface accuracy.

### Application layers
| Layer | Responsibility |
| --- | --- |
| KosaCore | Models, TC, timeline, validation, editing and media metadata. |
| Conductor | Clock/control queue, LTC, holdover, takeover and rehearsal recording. |
| KosaHardware | LTC, ATEM adapter and DeckLink/AVFoundation capture. |
| CATEM / CDeckLink | C++ bridges to dynamically loaded manufacturer libraries. |
| AppStore / SwiftUI | Project, Undo/Redo, saving, playback, proxies and views. |
| RemoteControl | HTTP, OSC and CoreMIDI through shared control logic. |

Conductor sends timeline intentions to the adapter, which checks available inputs, outputs and transitions. ATEM uses the manufacturer's SDK over Ethernet. HTTP/OSC control KosaEdit. The status panel confirms switcher readback; planned shots do not replace that readback.

### Building and testing
`zsh Scripts/release-gate.sh` runs the complete regression gate and records SHA-256 inputs in build/release-validation.json. `zsh Scripts/test.sh` runs its suites without packaging. By default, `zsh Scripts/build-app.sh` requires that gate, assembles a fresh bundle, checks all six PDFs/module/media tools and signs before publishing. `--validated` accepts only a matching successful manifest; changed sources or resources require fresh validation. `Scripts/test-network.py` checks the server with a virtual demo project. Record software results separately from physical acceptance.

### Timeline refresh and background work
Active highlighting refreshes separately from geometry preparation, and resizing reuses prepared data. Geometry, labels and media have separate revisions: names, descriptions and library edits refresh labels without rebuilding unchanged shot geometry or restarting waveform work. A language revision invalidates text when translations change rather than hashing them during drawing. HyperDeck has isolated observed state and a network worker; its TC does not rebuild the whole timeline. Operator bars repaint a small region and stop animating a hidden window.

Audio matching streams samples into a fingerprint on a background worker without decoding picture or opening audio output. A bounded cache retains recent unchanged-file fingerprints; later analyses of the same concert can avoid decoding again. Results and Apply are still checked against document/file identity. This does not promise a fixed speed across codecs or recording lengths.

### ATEM command priority and switch recording
Pending control commands have priority over queued background status reads. An SDK call already running must finish; it is not interrupted, and SDK calls remain serialized. Macro/AUTO operations are not replayed or merged. This reduces avoidable queue waits without promising a fixed latency for a busy or disconnected device.

ATEM Program, Preview and AUX callbacks capture host monotonic reception times in a bounded **4096-event** queue. The show-clock worker drains events and maps REC changes into recent clock history. Status polling remains a fallback, including the approximately 40 ms recording poll. A short change-and-return between snapshots can therefore be retained by callbacks; event overflow is reported in diagnostics. Receipt timing is not a physical frame-accuracy guarantee.

### Clock and preview smoothness
Timecode and the playhead use the exact clock position, including fractional frames. Visible timecode formatting is shared; Cue list refreshes changed rows, and timeline following retains stable labels. Network state is prepared off the main thread with a bounded queue. Explicit video positioning uses the show clock and coalesces pending seeks; continuous playback keeps the chosen speed without automatic clock chasing. Checks while stopped run at most 10 times per second. These changes reduce redundant work; image smoothness and physical output latency also depend on material, the Mac and the switcher.

### Current limits
This private release follows earlier user ATEM trials; changed timing, REC and recording behavior still requires acceptance on the intended ATEM/LTC/UltraStudio setup. Frame accuracy requires full-path measurement and recalibration after hardware, firmware or format changes. DISARM cannot reverse a received switcher command. The 60 Hz update rate concerns the interface.

One MXF sample does not certify every FX6 codec; some need a proxy. REC captures selected Program/Preview/AUX routes. Video has one segment per song and linked files. MIDI maps are fixed. HTTP/OSC use project-specific read-only/control roles over LAN; they do not provide Internet hosting or TLS. Some technical messages may remain in English.

The complete scenarios are in `docs/ACCEPTANCE.md`. This manual is an operation and acceptance plan, not proof of completed hardware testing.

[diagram:clock|Receiving LTC, following it and arming outputs are separate operator decisions.]

### Capability status
| Capability | This release |
| --- | --- |
| macOS editor, timeline, catalogs and workspace | Implemented with project save/restore and Undo. |
| Virtual M/E/Preview/AUX, clocks and operator views | Implemented; useful for isolated rehearsal without switcher hardware. |
| Physical ATEM network control and LTC/audio input | Implemented adapters; production accuracy still requires measured hardware acceptance. |
| DeckLink/AVFoundation picture/audio recording | Implemented; codecs were encoded/decoded in synthetic tests, physical long-take acceptance remains separate. |
| HyperDeck TCP and playback following | Implemented with capability discovery; physical HyperDeck Extreme acceptance remains separate. |
| Soundtrack video matching | Implemented candidates with Preview/Apply; tentative results require review, with no one-frame guarantee. |
| PTZ camera movement | Not implemented; choosing a source does not move a PTZ camera. |
| Other switcher brands, full keyer/SuperSource/audio mixer editing | Not implemented in the current interface. Prepare complex ATEM settings on the switcher and use deliberately permitted macros where appropriate. |
| Internet hosting, online collaboration, encrypted project media packages | Not implemented. The network server is a local LAN control/view service; reference files remain linked, optionally collected into a portable project folder. |

The ±1-frame figure in the acceptance procedure is a measurement target, not a software certification. Dispatch offset needs calibration after any relevant hardware, firmware or format change. Keep a verified project backup and record hardware results separately from automated software results.

