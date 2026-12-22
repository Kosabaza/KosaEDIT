const uuid = value => typeof value === 'string' && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value)
function editContext(instance) {
  const state = instance.state
  if (!instance.online) throw new Error('Feedback unavailable; metadata not sent')
  if (!(Number(state?.apiVersion) >= 0.6)) throw new Error('Metadata editing requires KosaEdit 0.9.9 / API 0.6')
  if (state.editingAllowed !== true || state.projectLocked === true) throw new Error('Project editing is locked; enable editing locally first')
  if (!uuid(state.projectID) || !uuid(state.documentSessionID)) throw new Error('Project identity unavailable; refresh feedback')
  return { state, projectID: state.projectID, documentSessionID: state.documentSessionID }
}
function unchangedContext(instance, captured) {
  const latest = editContext(instance)
  if (latest.projectID !== captured.projectID || latest.documentSessionID !== captured.documentSessionID) throw new Error('Project changed while resolving variables; edit cancelled')
}
async function resolveText(expression, parse, maximum = 65536) {
  const text = await parse(String(expression ?? ''))
  if (typeof text !== 'string' || /\$\([^)]+\)/.test(text)) throw new Error('A Companion variable is unavailable; edit cancelled')
  if (Buffer.byteLength(text, 'utf8') > maximum) throw new Error(`Text exceeds ${maximum} UTF-8 bytes`)
  return text
}
async function cueEdit(instance, options, parse) {
  const captured = editContext(instance), cues = captured.state.cues || []
  const target = options.target || 'current'
  let cue
  if (target === 'current') cue = cues.find(value => value.active === true)
  else if (target === 'next') cue = cues.find(value => value.active !== true && value.remaining > 0)
  else if (target === 'id') {
    const id = await resolveText(options.id, parse, 100)
    if (!uuid(id)) throw new Error('Cue ID must be a UUID')
    cue = cues.find(value => String(value.id).toLowerCase() === id.toLowerCase())
  }
  if (!cue || !uuid(cue.id)) throw new Error('Cue unavailable in current feedback; select an active or upcoming cue')
  if (!['title', 'notes', 'both'].includes(options.fields)) throw new Error('Choose title, description or both')
  const body = { action: 'edit-cue', projectID: captured.projectID, documentSessionID: captured.documentSessionID, cueID: cue.id }
  if (options.fields !== 'notes') { body.title = await resolveText(options.title, parse); body.expectedTitle = cue.title || '' }
  if (options.fields !== 'title') { body.notes = await resolveText(options.notes, parse); body.expectedNotes = cue.notes || '' }
  unchangedContext(instance, captured)
  return body
}
async function cameraDefaultEdit(instance, options, parse) {
  const captured = editContext(instance), sourceID = Number(options.camera)
  const camera = captured.state.sources?.find(source => source.id === sourceID)
  if (!camera || !Number.isInteger(sourceID) || sourceID < 1) throw new Error('Camera unavailable in current feedback')
  const title = await resolveText(options.title, parse, 4096)
  if (/[\x00-\x1f\x7f-\x9f\u2028\u2029]/u.test(title.trim())) throw new Error('Use a single line for the default shot name')
  unchangedContext(instance, captured)
  return { action: 'camera-default-title', projectID: captured.projectID, documentSessionID: captured.documentSessionID, sourceID, title, expectedTitle: camera.defaultShotTitle || '' }
}
module.exports = { cueEdit, cameraDefaultEdit, editContext, unchangedContext, resolveText, uuid }
