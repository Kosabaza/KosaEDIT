const test = require('node:test')
const assert = require('node:assert/strict')
const { favoriteEdit, previousEdit, reviewEdit, queueNavigation } = require('../src/description-workflow')
const { actionDefinitions, feedbackDefinitions, variables, presetDefinitions } = require('../src/definitions')
const projectID = '10000000-0000-0000-0000-000000000001', documentSessionID = '10000000-0000-0000-0000-000000000002', cueID = '10000000-0000-0000-0000-000000000003', favoriteID = '10000000-0000-0000-0000-000000000004'
const fixture = () => ({ online: true, state: { apiVersion: '0.7', projectID, documentSessionID, editingAllowed: true, projectLocked: false, selectedCueID: cueID, selectedCueCount: 2, selectedCue: { id: cueID, camera: 4, notes: 'Old note', needsReview: true }, cues: [{ id: cueID, camera: 4, notes: 'Old note', needsReview: true, active: true }], descriptionFavorites: [{ id: favoriteID, name: 'Slow push', slot: 1, cameraIDs: [4], appliesToAllCameras: false }], descriptionQueue: { remaining: 2, total: 8, completed: 6, progress: 0.75 }, outputs: [] } })
const parse = async text => text.replace('$(favorite:id)', favoriteID)
test('favorite slot and UUID are resolved for selected camera with exact cue description comparison', async () => {
  const expected = { action: 'apply-description-favorite', projectID, documentSessionID, cueID, favoriteID, expectedNotes: 'Old note' }
  assert.deepEqual(await favoriteEdit(fixture(), { favorite: 'slot', slot: 1 }, parse), expected)
  assert.deepEqual(await favoriteEdit(fixture(), { target: 'current', favorite: 'id', favoriteID: '$(favorite:id)' }, parse), expected)
  const wrongCamera = fixture(); wrongCamera.state.selectedCue.camera = 5
  await assert.rejects(favoriteEdit(wrongCamera, { slot: 1 }, parse), /applicable/)
  await assert.rejects(favoriteEdit(fixture(), { slot: 0 }, parse), /1 through 9/)
  await assert.rejects(favoriteEdit(fixture(), { favorite: 'id', favoriteID: cueID }, parse), /applicable/)
})
test('description edits refuse stale document asynchronous resolution and unavailable metadata', async () => {
  for (const change of [i => { i.online = false }, i => { i.state.apiVersion = '0.6' }, i => { i.state.editingAllowed = false }, i => { i.state.projectLocked = true }, i => { i.state.selectedCue = null }]) {
    const instance = fixture(); change(instance)
    await assert.rejects(favoriteEdit(instance, { slot: 1 }, parse))
  }
  const instance = fixture()
  await assert.rejects(favoriteEdit(instance, { favorite: 'id', favoriteID }, async text => { instance.state.documentSessionID = cueID; return text }), /Project changed/)
  await assert.rejects(favoriteEdit(fixture(), { favorite: 'id', favoriteID: '$(missing:value)' }, parse), /unavailable/)
})
test('copy previous and review actions target exactly one cue and protect existing values', async () => {
  assert.deepEqual(await previousEdit(fixture(), { target: 'selected' }, parse), { action: 'copy-previous-description', projectID, documentSessionID, cueID, expectedNotes: 'Old note' })
  assert.deepEqual(await reviewEdit(fixture(), { target: 'id', id: cueID, review: false }, parse), { action: 'description-review', projectID, documentSessionID, cueID, review: false, expectedReview: true })
  const missing = fixture(); delete missing.state.selectedCue.needsReview
  await assert.rejects(reviewEdit(missing, { review: true }, parse), /Review status/)
})
test('queue selects without an editing permission and carries selection comparison including empty selection', () => {
  const instance = fixture(); instance.state.editingAllowed = false; instance.state.projectLocked = true
  assert.deepEqual(queueNavigation(instance, { direction: 'next' }), { action: 'description-queue', projectID, documentSessionID, direction: 'next', expectedSelectedCueID: cueID })
  instance.state.selectedCueID = ''
  assert.equal(queueNavigation(instance, { direction: 'previous' }).expectedSelectedCueID, null)
  assert.throws(() => queueNavigation(instance, { direction: 'unknown' }), /next or previous/)
})
test('description actions report errors without a command and presets reference actual actions and feedbacks', async () => {
  const instance = fixture(), sent = [], errors = []
  instance.sendCommand = async value => sent.push(value); instance.commandError = value => errors.push(value)
  const actions = actionDefinitions(instance), context = { parseVariablesInString: parse }
  await actions.description_favorite.callback({ options: { slot: 1 } }, context)
  await actions.description_previous.callback({ options: { target: 'selected' } }, context)
  await actions.description_review.callback({ options: { review: false } }, context)
  await actions.description_queue.callback({ options: { direction: 'next' } })
  assert.equal(sent.length, 4); assert.equal(errors.length, 0)
  instance.state.editingAllowed = false
  await actions.description_favorite.callback({ options: { slot: 1 } }, context)
  assert.equal(sent.length, 4); assert.match(errors[0], /locked/)
  const presets = presetDefinitions(instance.state), feedbacks = feedbackDefinitions(instance)
  for (const [id, preset] of Object.entries(presets).filter(([id]) => id.startsWith('description_'))) {
    assert.equal(preset.feedbacks.at(-1).feedbackId, 'offline', id)
    for (const step of preset.steps) for (const action of step.down) assert.ok(actions[action.actionId], id)
    for (const feedback of preset.feedbacks) assert.ok(feedbacks[feedback.feedbackId], id)
  }
})
test('queue counts favorite labels and review variables / feedback clear when disconnected', () => {
  const instance = fixture(), feedbacks = feedbackDefinitions(instance), values = variables(instance.state, true, 0).values
  assert.equal(values.description_favorite_1_name, 'Slow push'); assert.equal(values.description_favorite_1_id, favoriteID)
  assert.equal(values.description_queue_progress, 75); assert.equal(values.description_queue_remaining, 2); assert.equal(values.selected_cue_review, 1)
  assert.equal(feedbacks.description_queue_pending.callback(), true); assert.equal(feedbacks.selected_description_review.callback(), true)
  assert.equal(feedbacks.description_favorite_available.callback({ options: { slot: 1 } }), true)
  const noSelection = fixture(); noSelection.state.selectedCue = null; noSelection.state.descriptionFavorites[0].appliesToAllCameras = true
  assert.equal(feedbackDefinitions(noSelection).description_favorite_available.callback({ options: { slot: 1 } }), false)
  assert.equal(variables(noSelection.state, true, 0).values.description_favorite_1_name, '')
  instance.online = false
  assert.equal(feedbacks.description_queue_pending.callback(), false); assert.equal(feedbacks.description_favorite_available.callback({ options: { slot: 1 } }), false)
  const offline = variables(instance.state, false, 5000).values
  for (const key of ['description_favorite_1_name', 'description_favorite_1_id', 'description_queue_remaining', 'description_queue_progress', 'selected_cue_notes', 'selected_cue_camera', 'selected_cue_review']) assert.equal(offline[key], '')
})
