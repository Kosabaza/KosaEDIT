const { editContext, unchangedContext, resolveText, uuid } = require('./cue-metadata')
function descriptionContext(instance, editing = true) {
  const captured = editing ? editContext(instance) : { state: instance.state, projectID: instance.state?.projectID, documentSessionID: instance.state?.documentSessionID }
  if (!instance.online || !(Number(captured.state?.apiVersion) >= 0.7)) throw new Error('Description workflow requires KosaEdit 0.10.0 / API 0.7 and current feedback')
  if (!uuid(captured.projectID) || !uuid(captured.documentSessionID)) throw new Error('Project identity unavailable; refresh feedback')
  return captured
}
async function targetCue(captured, options, parse) {
  const cues = captured.state.cues || [], target = options.target || 'selected'
  let cue
  if (target === 'selected') cue = captured.state.selectedCue
  else if (target === 'current') cue = cues.find(value => value.active === true)
  else if (target === 'next') cue = cues.find(value => value.active !== true && value.remaining > 0)
  else if (target === 'id') {
    const id = await resolveText(options.id, parse, 100)
    if (!uuid(id)) throw new Error('Cue ID must be a UUID')
    cue = [...cues, captured.state.selectedCue].filter(Boolean).find(value => String(value.id).toLowerCase() === id.toLowerCase())
  }
  if (!cue || !uuid(cue.id) || typeof cue.notes !== 'string' || Buffer.byteLength(cue.notes, 'utf8') > 65536) throw new Error('Cue unavailable in feedback; select a cue in KosaEdit or choose current / next')
  return cue
}
async function favoriteEdit(instance, options, parse) {
  const captured = descriptionContext(instance), cue = await targetCue(captured, options, parse)
  const favorites = captured.state.descriptionFavorites || []
  const applicable = favorite => favorite.appliesToAllCameras === true || (favorite.cameraIDs || []).includes(Number(cue.camera))
  let favorite
  if (options.favorite === 'id') {
    const id = await resolveText(options.favoriteID, parse, 100)
    if (!uuid(id)) throw new Error('Favorite ID must be a UUID')
    favorite = favorites.find(value => String(value.id).toLowerCase() === id.toLowerCase() && applicable(value))
  } else {
    const slot = Number(options.slot)
    if (!Number.isInteger(slot) || slot < 1 || slot > 9) throw new Error('Choose a favorite slot from 1 through 9')
    const matches = favorites.filter(value => value.slot === slot && applicable(value))
    favorite = matches.find(value => value.appliesToAllCameras !== true) || matches.find(value => value.appliesToAllCameras === true)
  }
  if (!favorite || !uuid(favorite.id)) throw new Error('No applicable description favorite for this cue / camera')
  unchangedContext(instance, captured)
  return { action: 'apply-description-favorite', projectID: captured.projectID, documentSessionID: captured.documentSessionID, cueID: cue.id, favoriteID: favorite.id, expectedNotes: cue.notes }
}
async function previousEdit(instance, options, parse) {
  const captured = descriptionContext(instance), cue = await targetCue(captured, options, parse)
  unchangedContext(instance, captured)
  return { action: 'copy-previous-description', projectID: captured.projectID, documentSessionID: captured.documentSessionID, cueID: cue.id, expectedNotes: cue.notes }
}
async function reviewEdit(instance, options, parse) {
  const captured = descriptionContext(instance), cue = await targetCue(captured, options, parse)
  if (typeof cue.needsReview !== 'boolean') throw new Error('Review status unavailable; refresh feedback')
  unchangedContext(instance, captured)
  return { action: 'description-review', projectID: captured.projectID, documentSessionID: captured.documentSessionID, cueID: cue.id, review: options.review === true, expectedReview: cue.needsReview }
}
function queueNavigation(instance, options) {
  const captured = descriptionContext(instance, false)
  if (!['next', 'previous'].includes(options.direction)) throw new Error('Choose next or previous')
  const selected = captured.state.selectedCueID || null
  if (selected !== null && !uuid(selected)) throw new Error('Selected cue unavailable; refresh feedback')
  return { action: 'description-queue', projectID: captured.projectID, documentSessionID: captured.documentSessionID, direction: options.direction, expectedSelectedCueID: selected }
}
module.exports = { favoriteEdit, previousEdit, reviewEdit, queueNavigation }
