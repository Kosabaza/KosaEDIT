const test = require('node:test')
const assert = require('node:assert/strict')
const { cueEdit, cameraDefaultEdit } = require('../src/cue-metadata')
const { actionDefinitions, feedbackDefinitions, variables, presetDefinitions } = require('../src/definitions')
const projectID = '00000000-0000-0000-0000-000000000001', documentSessionID = '00000000-0000-0000-0000-000000000002', cueID = '00000000-0000-0000-0000-000000000003'
const fixture = () => ({ online: true, state: { apiVersion: '0.6', projectID, documentSessionID, editingAllowed: true, projectLocked: false,
  selectedCueCount: 3, selectedCueID: cueID, cues: [{ id: cueID, title: 'Wide', notes: 'Hold\nthen push', active: true, camera: 4 }, { id: '00000000-0000-0000-0000-000000000004', title: 'Close', notes: 'Next note', remaining: 5 }], sources: [{ id: 4, name: 'Lead', defaultShotTitle: 'Vocal' }], outputs: [] } })
const parse = async text => text.replace('$(custom:text)', 'Żółć "lead"\nSlow push')

test('cue edit resolves variables and sends only chosen fields with document identity and old values', async () => {
  const instance = fixture()
  assert.deepEqual(await cueEdit(instance, { target: 'current', fields: 'both', title: 'New', notes: '$(custom:text)' }, parse), {
    action: 'edit-cue', projectID, documentSessionID, cueID, title: 'New', expectedTitle: 'Wide', notes: 'Żółć "lead"\nSlow push', expectedNotes: 'Hold\nthen push',
  })
  const next = await cueEdit(instance, { target: 'next', fields: 'notes', notes: '' }, parse)
  assert.equal(next.cueID, instance.state.cues[1].id); assert.equal(next.notes, ''); assert.equal(next.expectedNotes, 'Next note'); assert.equal('title' in next, false)
  const explicit = await cueEdit(instance, { target: 'id', id: cueID, fields: 'title', title: 'Manual' }, parse)
  assert.equal(explicit.cueID, cueID)
})
test('metadata refuses offline old API locked missing cue and unresolved variables without sending', async () => {
  for (const change of [instance => { instance.online = false }, instance => { instance.state.apiVersion = '0.5' }, instance => { instance.state.editingAllowed = false }, instance => { instance.state.projectLocked = true }, instance => { instance.state.documentSessionID = '' }, instance => { instance.state.cues = [] }]) {
    const instance = fixture(); change(instance)
    await assert.rejects(cueEdit(instance, { target: 'current', fields: 'notes', notes: 'A' }, parse))
  }
  await assert.rejects(cueEdit(fixture(), { target: 'current', fields: 'notes', notes: '$(missing:value)' }, parse), /unavailable/)
  await assert.rejects(cueEdit(fixture(), { target: 'id', id: 'bad', fields: 'notes', notes: 'A' }, parse), /UUID/)
  await assert.rejects(cueEdit(fixture(), { target: 'current', fields: 'unknown', notes: 'A' }, parse), /Choose/)
})
test('document changes during asynchronous variable expansion cancel metadata edits', async () => {
  for (const edit of [instance => cueEdit(instance, { target: 'current', fields: 'notes', notes: 'A' }, async text => { instance.state = { ...instance.state, documentSessionID: cueID }; return text }),
    instance => cameraDefaultEdit(instance, { camera: 4, title: 'New' }, async text => { instance.state = { ...instance.state, projectID: cueID }; return text })]) await assert.rejects(edit(fixture()), /Project changed/)
})
test('metadata bounds count UTF8 bytes and camera defaults allow empty fallback', async () => {
  const instance = fixture()
  assert.equal((await cueEdit(instance, { target: 'current', fields: 'notes', notes: 'ą'.repeat(32768) }, async text => text)).notes.length, 32768)
  await assert.rejects(cueEdit(instance, { target: 'current', fields: 'notes', notes: 'ą'.repeat(32769) }, async text => text), /65536/)
  assert.deepEqual(await cameraDefaultEdit(instance, { camera: 4, title: '' }, parse), { action: 'camera-default-title', projectID, documentSessionID, sourceID: 4, title: '', expectedTitle: 'Vocal' })
  assert.equal((await cameraDefaultEdit(instance, { camera: 4, title: 'ą'.repeat(2048) }, parse)).title.length, 2048)
  await assert.rejects(cameraDefaultEdit(instance, { camera: 4, title: 'ą'.repeat(2049) }, parse), /4096/)
  await assert.rejects(cameraDefaultEdit(instance, { camera: 4, title: 'A\nB' }, parse), /single line/)
})
test('Companion navigation actions and metadata callbacks send typed payloads', async () => {
  const instance = fixture(), sent = [], errors = []
  instance.sendCommand = async body => sent.push(body); instance.commandError = message => errors.push(message)
  const actions = actionDefinitions(instance), context = { parseVariablesInString: parse }
  await actions.navigate.callback({ options: { direction: 'previous-cut', wholeSetlist: true } })
  await actions.edit_cue.callback({ options: { target: 'current', fields: 'notes', notes: '$(custom:text)' } }, context)
  await actions.camera_default_title.callback({ options: { camera: 4, title: 'Default' } }, context)
  assert.equal(sent.length, 3); assert.deepEqual(sent[0], { action: 'navigate', direction: 'previous-cut', wholeSetlist: true })
  assert.equal(sent[1].expectedNotes, 'Hold\nthen push'); assert.equal(sent[2].expectedTitle, 'Vocal')
  instance.state.editingAllowed = false
  await actions.edit_cue.callback({ options: { fields: 'notes', notes: 'Cannot save' } }, context)
  assert.equal(sent.length, 3); assert.match(errors[0], /locked/)
})
test('editing feedback and cue-description default-title identity selection variables clear offline', () => {
  const instance = fixture(), feedback = feedbackDefinitions(instance)
  assert.equal(feedback.editing_allowed.callback(), true); assert.equal(feedback.cues_selected.callback(), true); assert.equal(feedback.project_locked.callback(), false)
  const online = variables(instance.state, true, 0).values
  assert.equal(online.current_cue_notes, 'Hold\nthen push'); assert.equal(online.next_cue_notes, 'Next note'); assert.equal(online.camera_4_default_shot_name, 'Vocal')
  assert.equal(online.project_id, projectID); assert.equal(online.document_session_id, documentSessionID); assert.equal(online.selected_cue_count, 3); assert.equal(online.selected_cue_id, cueID)
  instance.online = false
  assert.equal(feedback.editing_allowed.callback(), false); assert.equal(feedback.cues_selected.callback(), false)
  const offline = variables(instance.state, false, 4000).values
  for (const key of ['current_cue_notes', 'next_cue_notes', 'camera_4_default_shot_name', 'project_id', 'document_session_id', 'selected_cue_count', 'selected_cue_id', 'editing_allowed', 'project_locked']) assert.equal(offline[key], '')
})
test('timeline navigation and note status presets reference valid definitions and always show offline override', () => {
  const presets = presetDefinitions(fixture().state), actions = actionDefinitions({}), feedbacks = feedbackDefinitions({})
  for (const id of ['navigate_previous-frame', 'navigate_next-frame', 'navigate_previous-cut', 'navigate_next-cut', 'cue_notes', 'next_cue_notes', 'editing']) {
    const preset = presets[id]; assert.ok(preset); assert.equal(preset.feedbacks.at(-1).feedbackId, 'offline')
    for (const step of preset.steps) for (const action of step.down) assert.ok(actions[action.actionId])
    for (const feedback of preset.feedbacks) assert.ok(feedbacks[feedback.feedbackId])
  }
})
