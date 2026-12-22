const color = (r, g, b) => (r << 16) | (g << 8) | b
const { resolveCameraNames } = require('./camera-names')
const { cueEdit, cameraDefaultEdit } = require('./cue-metadata')
const { favoriteEdit, previousEdit, reviewEdit, queueNavigation } = require('./description-workflow')
const BLACK = color(0, 0, 0), WHITE = color(255, 255, 255), RED = color(190, 15, 30), GREEN = color(0, 120, 60), AMBER = color(190, 110, 0), GRAY = color(45, 45, 45)
const routeOptions = () => [
  { type: 'dropdown', id: 'route', label: 'Output kind', default: 'program', choices: [{ id: 'program', label: 'Program' }, { id: 'preview', label: 'Preview' }, { id: 'aux', label: 'AUX' }] },
  { type: 'number', id: 'index', label: 'M/E or AUX (starts at 1)', default: 1, min: 1, max: 64 },
]
const cameraOption = () => ({ type: 'number', id: 'camera', label: 'KosaEdit camera ID', default: 1, min: 1, max: 2147483647 })
function feedbackDefinitions(instance) {
  const flags = {
    online: ['KosaEdit feedback available', null, GREEN], offline: ['KosaEdit unavailable / feedback stale', null, RED],
    armed: ['Automation armed', 'armed', RED], disarmed: ['Automation disarmed', 'disarmed', GREEN], paused: ['Automation paused', 'paused', AMBER],
    running: ['Clock running', 'running', GREEN], recording: ['Rehearsal switch recording active', 'recording', RED],
    capture_recording: ['Video/audio capture recording active', null, RED], ltc_following: ['Following LTC', 'ltcFollowing', GREEN],
    ltc_signal: ['LTC signal present (also while not following)', 'ltcSignalPresent', GREEN],
    ltc_monitoring: ['LTC input monitoring active', 'ltcMonitoring', GREEN], switcher_connected: ['Switcher / rehearsal outputs connected', 'switcherConnected', GREEN],
    rehearsal: ['Rehearsal outputs enabled', 'rehearsal', AMBER],
    media_ready: ['Reference video ready', null, GREEN], audio_muted: ['Reference audio effectively muted', null, AMBER],
    choice_pending: ['Alternative camera decision available', null, AMBER],
    editing_allowed: ['Project editing currently allowed', 'editingAllowed', GREEN],
    project_locked: ['Project password lock active', 'projectLocked', AMBER],
    cues_selected: ['One or more timeline cues selected', null, GREEN],
    description_queue_pending: ['Shots remain to describe / review', null, AMBER],
    selected_description_review: ['Selected cue flagged for description review', null, AMBER],
  }
  const definitions = {}
  for (const [id, [name, key, background]] of Object.entries(flags)) definitions[id] = {
    type: 'boolean', name, defaultStyle: { color: WHITE, bgcolor: background }, options: [],
    callback: () => id === 'online' ? instance.online === true : id === 'offline' ? instance.online !== true : instance.online === true && (id === 'capture_recording' ? instance.state?.captureRecording?.active === true : id === 'media_ready' ? instance.state?.referenceMedia?.ready === true : id === 'audio_muted' ? instance.state?.referenceMedia?.effectiveMuted === true : id === 'choice_pending' ? (instance.state?.cameraChoices?.length || 0) > 0 : id === 'cues_selected' ? Number(instance.state?.selectedCueCount) > 0 : id === 'description_queue_pending' ? Number(instance.state?.descriptionQueue?.remaining) > 0 : id === 'selected_description_review' ? instance.state?.selectedCue?.needsReview === true : instance.state?.[key] === true),
  }
  definitions.camera_on_output = {
    type: 'boolean', name: 'Camera currently on a Program / Preview / AUX output', defaultStyle: { color: WHITE, bgcolor: RED }, options: [cameraOption(), ...routeOptions()],
    callback: event => instance.online === true && instance.state?.switcherConnected === true && instance.state.outputs.some(output => output.kind === event.options.route && Number(output.index) === Number(event.options.index) && Number(output.cameraID) === Number(event.options.camera) && output.inputID !== ''),
  }
  definitions.output_managed = {
    type: 'boolean', name: 'Application allowed to control output', defaultStyle: { color: WHITE, bgcolor: GREEN }, options: routeOptions(),
    callback: event => instance.online === true && instance.state.outputs.some(output => output.kind === event.options.route && Number(output.index) === Number(event.options.index) && output.managed === true),
  }
  definitions.camera_active_cue = { type: 'boolean', name: 'Camera used in an active timeline cue', defaultStyle: { color: WHITE, bgcolor: GREEN }, options: [cameraOption()], callback: event => instance.online === true && (instance.state?.cues || []).some(cue => cue.active === true && Number(cue.camera) === Number(event.options.camera)) }
  definitions.playback_direction = { type: 'boolean', name: 'Internal clock playback direction', defaultStyle: { color: WHITE, bgcolor: GREEN }, options: [{ type: 'dropdown', id: 'direction', label: 'Direction', default: 'forward', choices: [{ id: 'forward', label: 'Forward' }, { id: 'reverse', label: 'Reverse' }] }], callback: event => instance.online === true && instance.state?.running === true && (event.options.direction === 'reverse' ? instance.state.playbackSpeed < 0 : instance.state.playbackSpeed > 0) }
  definitions.description_favorite_available = { type: 'boolean', name: 'Description favorite slot available for selected cue camera', defaultStyle: { color: WHITE, bgcolor: GREEN }, options: [{ type: 'number', id: 'slot', label: 'Favorite slot', default: 1, min: 1, max: 9 }], callback: event => instance.online === true && instance.state?.editingAllowed === true && instance.state?.projectLocked !== true && Number.isInteger(instance.state?.selectedCue?.camera) && instance.state.selectedCue.camera > 0 && (instance.state.descriptionFavorites || []).some(favorite => favorite.slot === Number(event.options.slot) && (favorite.appliesToAllCameras === true || (favorite.cameraIDs || []).includes(Number(instance.state?.selectedCue?.camera)))) }
  return definitions
}
const simpleActions = { arm: 'ARM automation', disarm: 'DISARM automation', resume: 'Resume automation', play: 'Start internal clock', stop: 'Stop internal clock / rehearsal recording', next: 'Next song', previous: 'Previous song', 'next-marker': 'Next marker', 'previous-marker': 'Previous marker', 'record-start': 'Start rehearsal switch recording', 'record-stop': 'Stop rehearsal switch recording', 'ltc-start': 'Follow LTC', 'ltc-stop': 'Stop following LTC' }
function actionDefinitions(instance) {
  const definitions = {}
  const sendResolved = async resolve => {
    const context = instance.client?.commandContext()
    return instance.sendCommand(await resolve(), context)
  }
  for (const [id, name] of Object.entries(simpleActions)) definitions[id] = { name, options: [], callback: async () => instance.sendCommand({ action: id }) }
  definitions.camera = { name: 'Route camera', options: [cameraOption(), ...routeOptions()], callback: async event => instance.sendCommand({ action: 'camera', argument: Number(event.options.camera), route: event.options.route, index: Number(event.options.index) }) }
  definitions.macro = { name: 'Run permitted ATEM macro', options: [{ type: 'number', id: 'index', label: 'Macro index (starts at 0)', default: 0, min: 0, max: 2147483647 }], callback: async event => instance.sendCommand({ action: 'macro', argument: Number(event.options.index) }) }
  definitions.song = { name: 'Select song by setlist position', options: [{ type: 'number', id: 'index', label: 'Setlist position (starts at 1)', default: 1, min: 1, max: 2147483647 }], callback: async event => instance.sendCommand({ action: 'select-song', argument: Number(event.options.index) }) }
  definitions.seek = { name: 'Seek to absolute timecode', options: [{ type: 'textinput', id: 'timecode', label: 'HH:MM:SS:FF (project frame rate)', default: '01:00:00:00', useVariables: true }], callback: async (event, context) => sendResolved(async () => ({ action: 'seek', timecode: await context.parseVariablesInString(event.options.timecode) })) }
  const text = (id, label, value = '') => ({ type: 'textinput', id, label, default: value, useVariables: true })
  definitions.shuttle = { name: 'J / K / L timeline transport', options: [{ type: 'dropdown', id: 'key', label: 'Key (same rules as KosaEdit keyboard)', default: 'l', choices: [{ id: 'j', label: 'J — reverse / decelerate forward' }, { id: 'k', label: 'K — pause' }, { id: 'l', label: 'L — forward / decelerate reverse' }] }], callback: async event => instance.sendCommand({ action: 'shuttle', key: event.options.key }) }
  definitions.playback_speed = { name: 'Set timeline speed / direction (does not start clock)', options: [{ type: 'number', id: 'speed', label: 'Signed speed: −8…−0.25 reverse; 0.25…8 forward', default: 1, min: -8, max: 8, step: 0.25 }], callback: async event => instance.sendCommand({ action: 'playback-speed', speed: Number(event.options.speed) }) }
  definitions.seek_frame = { name: 'Seek to absolute frame', options: [{ type: 'number', id: 'frame', label: 'Absolute timecode frame', default: 90000, min: 0, max: 9007199254740991 }], callback: async event => instance.sendCommand({ action: 'seek', frame: Number(event.options.frame) }) }
  definitions.seek_cue = { name: 'Go to cue (UUID / variable)', options: [text('id', 'Cue UUID', '$(this:next_cue_id)')], callback: async (event, context) => sendResolved(async () => ({ action: 'seek-cue', cueID: await context.parseVariablesInString(event.options.id) })) }
  definitions.seek_marker = { name: 'Go to marker (UUID / variable)', options: [text('id', 'Marker UUID', '$(this:next_marker_id)')], callback: async (event, context) => sendResolved(async () => ({ action: 'seek-marker', markerID: await context.parseVariablesInString(event.options.id) })) }
  definitions.rename_camera = { name: 'Import one camera name from Companion', options: [cameraOption(), text('name', 'Camera name or Companion variable', '$(atem:input_1_name)')], callback: async (event, context) => {
    try { return await sendResolved(async () => { const [value] = await resolveCameraNames([{ sourceID: Number(event.options.camera), expression: event.options.name }], expression => context.parseVariablesInString(expression)); return { action: 'rename-camera', ...value } }) }
    catch (error) { return instance.commandError(error.message) }
  } }
  definitions.sync_camera_names = { name: 'Sync configured camera names from Companion variables', options: [], callback: async () => instance.syncCameraNames() }
  definitions.choose_camera = { name: 'Choose scheduled / alternative camera for pending decision', options: [{ type: 'dropdown', id: 'selection', label: 'Camera', default: 'alternative', choices: [{ id: 'primary', label: 'Scheduled camera' }, { id: 'alternative', label: 'Alternative camera' }] }], callback: async event => {
    const decision = instance.state?.cameraChoices?.[0]
    if (!decision) return instance.commandError('No active camera decision')
    return instance.sendCommand({ action: 'choose-camera', requestID: decision.requestID, sourceID: Number(event.options.selection === 'primary' ? decision.primaryCamera : decision.alternativeCamera) })
  } }
  definitions.audio_mute = { name: 'Set reference audio mute', options: [{ type: 'checkbox', id: 'muted', label: 'Muted', default: true }], callback: async event => instance.sendCommand({ action: 'audio-mute', muted: event.options.muted === true }) }
  definitions.audio_volume = { name: 'Set reference audio volume', options: [{ type: 'number', id: 'volume', label: 'Volume percent', default: 100, min: 0, max: 100 }], callback: async event => instance.sendCommand({ action: 'audio-volume', volume: Number(event.options.volume) / 100 }) }
  definitions.audio_output = { name: 'Select reference audio output', options: [{ type: 'dropdown', id: 'uid', label: 'Audio output', default: '', allowCustom: true, choices: [{ id: '', label: 'System default' }, ...(instance.state?.audioOutputs || []).map(output => ({ id: output.uid, label: output.name }))] }], callback: async (event, context) => sendResolved(async () => ({ action: 'audio-output', uid: await context.parseVariablesInString(String(event.options.uid || '')) })) }
  definitions.capture_record_stop = { name: 'Stop active video/audio capture recording', options: [], callback: async () => instance.sendCommand({ action: 'capture-record-stop' }) }
  definitions.navigate = { name: 'Timeline: step one frame / jump to adjacent cut', options: [
    { type: 'dropdown', id: 'direction', label: 'Direction', default: 'next-cut', choices: [{ id: 'previous-frame', label: 'Previous frame (←)' }, { id: 'next-frame', label: 'Next frame (→)' }, { id: 'previous-cut', label: 'Previous cut (↑)' }, { id: 'next-cut', label: 'Next cut (↓)' }] },
    { type: 'checkbox', id: 'wholeSetlist', label: 'Navigate across all songs in setlist order', default: false },
  ], callback: async event => instance.sendCommand({ action: 'navigate', direction: event.options.direction, wholeSetlist: event.options.wholeSetlist === true }) }
  definitions.edit_cue = { name: 'Edit cue name / description from text or variables', options: [
    { type: 'dropdown', id: 'target', label: 'Cue', default: 'current', choices: [{ id: 'current', label: 'First active cue' }, { id: 'next', label: 'Next upcoming cue' }, { id: 'id', label: 'UUID (must be present in feedback)' }] },
    text('id', 'Cue UUID / variable', '$(this:next_cue_id)'),
    { type: 'dropdown', id: 'fields', label: 'Fields to replace (empty text clears the field)', default: 'notes', choices: [{ id: 'title', label: 'Name' }, { id: 'notes', label: 'Description' }, { id: 'both', label: 'Name and description atomically' }] },
    text('title', 'New cue name / variable', '$(this:current_cue)'), text('notes', 'New description / variable'),
  ], callback: async (event, context) => { try { return await sendResolved(() => cueEdit(instance, event.options, value => context.parseVariablesInString(value))) } catch (error) { return instance.commandError(error.message) } } }
  definitions.camera_default_title = { name: 'Set camera default name for newly recorded cues', options: [cameraOption(), text('title', 'Default shot name / variable (empty uses camera name)')],
    callback: async (event, context) => { try { return await sendResolved(() => cameraDefaultEdit(instance, event.options, value => context.parseVariablesInString(value))) } catch (error) { return instance.commandError(error.message) } } }
  const cueTargetOptions = () => [
    { type: 'dropdown', id: 'target', label: 'Cue (primary selection edits one shot)', default: 'selected', choices: [{ id: 'selected', label: 'Primary selected timeline cue' }, { id: 'current', label: 'First active cue' }, { id: 'next', label: 'Next upcoming cue' }, { id: 'id', label: 'UUID present in feedback' }] }, text('id', 'Cue UUID / variable', '$(this:selected_cue_id)'),
  ]
  const descriptionCallback = edit => async (event, context) => { try { return await sendResolved(() => edit(instance, event.options, value => context.parseVariablesInString(value))) } catch (error) { return instance.commandError(error.message) } }
  definitions.description_favorite = { name: 'Apply camera description favorite to cue', options: [...cueTargetOptions(),
    { type: 'dropdown', id: 'favorite', label: 'Choose favorite', default: 'slot', choices: [{ id: 'slot', label: 'Camera favorite slot (1–9)' }, { id: 'id', label: 'Stable favorite UUID / variable' }] },
    { type: 'number', id: 'slot', label: 'Favorite slot (camera assignment enforced)', default: 1, min: 1, max: 9 }, text('favoriteID', 'Favorite UUID / variable'),
  ], callback: descriptionCallback(favoriteEdit) }
  definitions.description_previous = { name: 'Copy description from previous same-camera cue in song', options: cueTargetOptions(), callback: descriptionCallback(previousEdit) }
  definitions.description_review = { name: 'Set cue description review flag', options: [...cueTargetOptions(), { type: 'checkbox', id: 'review', label: 'Needs review', default: true }], callback: descriptionCallback(reviewEdit) }
  definitions.description_queue = { name: 'Select next / previous shot to describe (does not seek)', options: [{ type: 'dropdown', id: 'direction', label: 'Direction', default: 'next', choices: [{ id: 'next', label: 'Next shot to describe' }, { id: 'previous', label: 'Previous shot to describe' }] }], callback: async event => { try { return instance.sendCommand(queueNavigation(instance, event.options)) } catch (error) { return instance.commandError(error.message) } } }
  return definitions
}
const baseVariables = {
  online: 'Feedback available (1/0)', automation: 'Automation state', armed: 'ARM state (1/0)', recording: 'Switch recording state (1/0)', capture_recording: 'Video/audio recording state (1/0)', capture_phase: 'Video/audio recording phase',
  timecode: 'Show clock timecode', received_timecode: 'Received LTC timecode', clock: 'Clock source/status', running: 'Clock running (1/0)', ltc_following: 'Following LTC (1/0)', ltc_signal: 'LTC signal present (1/0)', ltc_monitoring: 'Monitoring LTC (1/0)',
  switcher_connected: 'Switcher / rehearsal connection (1/0)', switcher_status: 'Switcher status', rehearsal: 'Rehearsal outputs (1/0)', show: 'Project name', song: 'Current song', song_id: 'Current song ID', state_age_ms: 'Milliseconds since state update changed', last_command_error: 'Most recent command rejection / error',
  playback_speed: 'Signed timeline playback speed', playback_direction: 'Forward / reverse / paused',
  current_cue_id: 'First active cue UUID', current_cue: 'First active cue title', current_cue_camera: 'First active cue camera ID', next_cue_id: 'Next cue UUID', next_cue: 'Next cue title', next_cue_camera: 'Next cue camera ID', next_cue_timecode: 'Next cue timecode',
  current_cue_notes: 'First active cue description', next_cue_notes: 'Next upcoming cue description',
  project_id: 'Project UUID', document_session_id: 'Opened document session UUID', editing_allowed: 'Project editing currently allowed (1/0)', project_locked: 'Project password lock active (1/0)', selected_cue_id: 'Primary selected cue UUID', selected_cue_count: 'Number of selected timeline cues',
  selected_cue_notes: 'Primary selected cue description', selected_cue_camera: 'Primary selected cue camera ID', selected_cue_review: 'Primary selected cue description review flag (1/0)',
  description_queue_remaining: 'Shots still requiring descriptions / review', description_queue_total: 'Total shots in description queue scope', description_queue_completed: 'Fully described shots in queue scope', description_queue_progress: 'Description completion percent',
  current_marker: 'Current marker title', next_marker_id: 'Next marker UUID', next_marker: 'Next marker title',
  choice_request_id: 'Pending camera decision nonce', choice_primary_camera: 'Decision scheduled camera ID', choice_alternative_camera: 'Decision alternative camera ID',
  media_ready: 'Reference video ready (1/0)', media_has_audio: 'Reference audio track available (1/0/unknown)', audio_muted: 'Requested reference audio mute (1/0)', audio_effective_muted: 'Reference audio effectively muted (1/0)', audio_volume: 'Reference audio volume percent', audio_output_uid: 'Selected reference audio output UID', audio_status: 'Reference audio status',
}
function variables(state, online, age, lastError = '') {
  const definitions = Object.entries(baseVariables).map(([variableId, name]) => ({ variableId, name }))
  const values = Object.fromEntries(Object.keys(baseVariables).map(id => [id, '']))
  Object.assign(values, { online: online ? 1 : 0, state_age_ms: Math.max(0, Math.round(age)), last_command_error: lastError })
  for (const source of state?.sources || []) {
    if (!Number.isInteger(source.id) || source.id < 1) continue
    definitions.push({ variableId: `camera_${source.id}_name`, name: `Camera ${source.id} name` })
    values[`camera_${source.id}_name`] = online ? source.name || '' : ''
    definitions.push({ variableId: `camera_${source.id}_default_shot_name`, name: `Camera ${source.id} default name for new REC cues` })
    values[`camera_${source.id}_default_shot_name`] = online ? source.defaultShotTitle || '' : ''
  }
  for (let slot = 1; slot <= 9; slot++) {
    const matches = (state?.descriptionFavorites || []).filter(favorite => Number.isInteger(state?.selectedCue?.camera) && state.selectedCue.camera > 0 && favorite.slot === slot && (favorite.appliesToAllCameras === true || (favorite.cameraIDs || []).includes(Number(state?.selectedCue?.camera))))
    const favorite = matches.find(value => value.appliesToAllCameras !== true) || matches.find(value => value.appliesToAllCameras === true)
    for (const [suffix, label] of [['name', 'name for selected camera'], ['id', 'UUID for selected camera']]) definitions.push({ variableId: `description_favorite_${slot}_${suffix}`, name: `Description favorite slot ${slot} ${label}` })
    values[`description_favorite_${slot}_name`] = online ? favorite?.name || '' : ''
    values[`description_favorite_${slot}_id`] = online ? favorite?.id || '' : ''
  }
  for (const output of state?.outputs || []) {
    if (!['program', 'preview', 'aux'].includes(output.kind) || !Number.isInteger(output.index) || output.index < 1 || output.index > 64) continue
    const prefix = `${output.kind}_${output.index}`
    for (const [suffix, label] of [['camera','camera ID'],['name','camera name'],['input','physical input ID'],['managed','control allowed (1/0)'],['record','switch recording selected (1/0)']]) definitions.push({ variableId: `${prefix}_${suffix}`, name: `${output.label} ${label}` })
    values[`${prefix}_camera`] = online ? output.cameraID || 0 : ''
    values[`${prefix}_name`] = online ? output.cameraName || '' : ''
    values[`${prefix}_input`] = online ? output.inputID || '' : ''
    values[`${prefix}_managed`] = online ? (output.managed ? 1 : 0) : ''
    values[`${prefix}_record`] = online ? (output.record ? 1 : 0) : ''
  }
  if (online && state) Object.assign(values, {
    selected_cue_notes: state.selectedCue?.notes || '', selected_cue_camera: state.selectedCue?.camera || 0, selected_cue_review: state.selectedCue?.needsReview === true ? 1 : 0,
    description_queue_remaining: state.descriptionQueue?.remaining ?? '', description_queue_total: state.descriptionQueue?.total ?? '', description_queue_completed: state.descriptionQueue?.completed ?? '', description_queue_progress: Number.isFinite(state.descriptionQueue?.progress) ? Math.round(state.descriptionQueue.progress * 100) : '',
    automation: state.automation || '', armed: state.armed ? 1 : 0, recording: state.recording ? 1 : 0,
    capture_recording: state.captureRecording?.active ? 1 : 0, capture_phase: state.captureRecording?.phase || 'idle',
    timecode: state.timecode || '', received_timecode: state.receivedTimecode || '', clock: state.clock || '', running: state.running ? 1 : 0,
    ltc_following: state.ltcFollowing ? 1 : 0, ltc_signal: state.ltcSignalPresent ? 1 : 0, ltc_monitoring: state.ltcMonitoring ? 1 : 0,
    switcher_connected: state.switcherConnected ? 1 : 0, switcher_status: state.switcherStatus || '', rehearsal: state.rehearsal ? 1 : 0,
    show: state.show || '', song: state.scene || '', song_id: state.sceneID || '',
    project_id: state.projectID || '', document_session_id: state.documentSessionID || '', editing_allowed: state.editingAllowed === true ? 1 : 0, project_locked: state.projectLocked === true ? 1 : 0, selected_cue_id: state.selectedCueID || '', selected_cue_count: Number.isInteger(state.selectedCueCount) && state.selectedCueCount >= 0 ? state.selectedCueCount : 0,
    playback_speed: state.playbackSpeed ?? '', playback_direction: !state.running ? 'paused' : state.playbackSpeed < 0 ? 'reverse' : 'forward',
    media_ready: typeof state.referenceMedia?.ready === 'boolean' ? state.referenceMedia.ready ? 1 : 0 : '', media_has_audio: typeof state.referenceMedia?.hasAudio === 'boolean' ? state.referenceMedia.hasAudio ? 1 : 0 : '',
    audio_muted: typeof state.referenceMedia?.muted === 'boolean' ? state.referenceMedia.muted ? 1 : 0 : '', audio_effective_muted: typeof state.referenceMedia?.effectiveMuted === 'boolean' ? state.referenceMedia.effectiveMuted ? 1 : 0 : '', audio_volume: Number.isFinite(state.referenceMedia?.volume) ? Math.round(state.referenceMedia.volume * 100) : '', audio_output_uid: state.referenceMedia?.outputUID || '', audio_status: state.referenceMedia?.audioStatus || '',
  })
  if (online && state) {
    const active = (state.cues || []).find(cue => cue.active), next = (state.cues || []).find(cue => !cue.active && cue.remaining > 0)
    const marker = (state.markers || []).find(marker => marker.active), nextMarker = (state.markers || []).find(marker => marker.remaining > 0)
    const decision = state.cameraChoices?.[0]
    Object.assign(values, { current_cue_id: active?.id || '', current_cue: active?.title || '', current_cue_camera: active?.camera || 0, next_cue_id: next?.id || '', next_cue: next?.title || '', next_cue_camera: next?.camera || 0, next_cue_timecode: next?.start || '', current_marker: marker?.title || '', next_marker_id: nextMarker?.id || '', next_marker: nextMarker?.title || '', choice_request_id: decision?.requestID || '', choice_primary_camera: decision?.primaryCamera || 0, choice_alternative_camera: decision?.alternativeCamera || 0 })
    Object.assign(values, { current_cue_notes: active?.notes || '', next_cue_notes: next?.notes || '' })
  }
  return { definitions, values }
}
function presetDefinitions(state) {
  const result = {}
  const preset = (id, name, text, action, options, feedbacks) => { result[id] = { type: 'button', category: 'KosaEdit', name, style: { text, size: 'auto', color: WHITE, bgcolor: GRAY }, steps: [{ down: action ? [{ actionId: action, options }] : [], up: [] }], feedbacks: [...feedbacks.map(feedbackId => ({ feedbackId, options: {}, style: { color: WHITE, bgcolor: ['armed', 'recording', 'capture_recording'].includes(feedbackId) ? RED : feedbackId === 'rehearsal' || feedbackId === 'paused' ? AMBER : GREEN } })), { feedbackId: 'offline', options: {}, style: { color: WHITE, bgcolor: RED, text: 'OFFLINE' } }] } }
  preset('arm', 'ARM with feedback', 'ARM', 'arm', {}, ['armed', 'paused'])
  preset('disarm', 'DISARM with feedback', 'DISARM', 'disarm', {}, ['disarmed'])
  preset('resume', 'Resume suspended automation', 'RESUME', 'resume', {}, ['paused'])
  preset('record_start', 'Record switch changes', 'REC', 'record-start', {}, ['recording'])
  preset('record_stop', 'Stop recording switch changes', 'REC STOP', 'record-stop', {}, ['recording'])
  preset('capture_recording', 'Video/audio recording indicator', 'CAPTURE\n$(this:capture_phase)', null, {}, ['capture_recording'])
  preset('ltc_start', 'Follow LTC', 'LTC', 'ltc-start', {}, ['ltc_following'])
  preset('ltc_stop', 'Stop following LTC', 'LTC STOP', 'ltc-stop', {}, ['ltc_following'])
  preset('ltc_signal', 'Received LTC indicator', 'LTC IN\n$(this:received_timecode)', null, {}, ['ltc_signal'])
  preset('connection', 'Switcher status', '$(this:switcher_status)', null, {}, ['switcher_connected', 'rehearsal'])
  preset('api_connection', 'KosaEdit API connection', 'KOSAEDIT\nAPI', null, {}, ['online'])
  preset('clock', 'Timecode / clock', '$(this:timecode)', 'play', {}, ['running'])
  preset('stop', 'Stop clock', 'STOP', 'stop', {}, ['running'])
  preset('next', 'Next song', 'NEXT SONG', 'next', {}, [])
  preset('previous', 'Previous song', 'PREV SONG', 'previous', {}, [])
  for (const [key, name] of [['j', 'J reverse / decelerate'], ['k', 'K pause'], ['l', 'L forward / decelerate']]) preset(`shuttle_${key}`, name, key.toUpperCase() + '\n$(this:playback_speed)×', 'shuttle', { key }, key === 'k' ? [] : ['running'])
  preset('sync_names', 'Import Companion camera names', 'SYNC\nCAM NAMES', 'sync_camera_names', {}, [])
  preset('cue', 'Current / next cue', '$(this:current_cue)\nNEXT $(this:next_cue)', 'seek_cue', { id: '$(this:next_cue_id)' }, [])
  preset('marker', 'Current / next marker', '$(this:current_marker)\n$(this:next_marker)', 'next-marker', {}, [])
  preset('choice_primary', 'Keep scheduled camera', 'SCHEDULED\n$(this:choice_primary_camera)', 'choose_camera', { selection: 'primary' }, ['choice_pending'])
  preset('choice_alternative', 'Select alternative camera', 'ALTERNATIVE\n$(this:choice_alternative_camera)', 'choose_camera', { selection: 'alternative' }, ['choice_pending'])
  preset('audio_mute', 'Mute reference audio', 'AUDIO\nMUTE', 'audio_mute', { muted: true }, ['audio_muted'])
  preset('audio_unmute', 'Unmute reference audio', 'AUDIO\nUNMUTE', 'audio_mute', { muted: false }, ['media_ready'])
  for (const [direction, label] of [['previous-frame', 'FRAME −1'], ['next-frame', 'FRAME +1'], ['previous-cut', 'PREV CUT'], ['next-cut', 'NEXT CUT']]) preset(`navigate_${direction}`, label, label, 'navigate', { direction, wholeSetlist: false }, [])
  preset('cue_notes', 'Current cue description', '$(this:current_cue)\n$(this:current_cue_notes)', null, {}, [])
  preset('next_cue_notes', 'Next cue description', 'NEXT $(this:next_cue)\n$(this:next_cue_notes)', null, {}, [])
  preset('editing', 'Project editing / selection status', 'EDIT\n$(this:selected_cue_count) SELECTED', null, {}, ['editing_allowed', 'project_locked'])
  preset('description_queue_next', 'Next shot to describe / review (selection only)', 'DESCRIBE NEXT\n$(this:description_queue_remaining) LEFT', 'description_queue', { direction: 'next' }, ['description_queue_pending'])
  preset('description_queue_previous', 'Previous shot to describe / review (selection only)', 'DESCRIBE PREV', 'description_queue', { direction: 'previous' }, ['description_queue_pending'])
  preset('description_previous', 'Copy previous same-camera description to primary selected cue', 'COPY PREV\nDESCRIPTION', 'description_previous', { target: 'selected' }, ['editing_allowed'])
  preset('description_review', 'Flag primary selected cue for description review', 'REVIEW', 'description_review', { target: 'selected', review: true }, ['selected_description_review'])
  preset('description_review_clear', 'Clear description review flag on primary selected cue', 'REVIEW\nDONE', 'description_review', { target: 'selected', review: false }, ['selected_description_review'])
  preset('description_progress', 'Description queue completion', 'DESCRIPTIONS\n$(this:description_queue_progress)%', null, {}, ['description_queue_pending'])
  for (let slot = 1; slot <= 9; slot++) {
    const id = `description_favorite_${slot}`
    preset(id, `Camera description favorite slot ${slot} to primary selected cue`, `DESC ${slot}\n$(this:description_favorite_${slot}_name)`, 'description_favorite', { target: 'selected', favorite: 'slot', slot }, [])
    result[id].feedbacks.unshift({ feedbackId: 'description_favorite_available', options: { slot }, style: { color: WHITE, bgcolor: GREEN } })
  }
  for (const source of (state?.sources || []).slice(0, 40)) {
    if (!Number.isInteger(source.id) || source.id < 1) continue
    const id = `camera_${source.id}`
    preset(id, `Camera ${source.id} to Program 1`, `${source.id}\n${source.name}`, 'camera', { camera: source.id, route: 'program', index: 1 }, [])
    result[id].feedbacks.unshift({ feedbackId: 'camera_on_output', options: { camera: source.id, route: 'program', index: 1 }, style: { color: WHITE, bgcolor: RED } })
  }
  return result
}
module.exports = { feedbackDefinitions, actionDefinitions, variables, presetDefinitions, colors: { BLACK, WHITE, RED, GREEN, AMBER } }
