const test = require('node:test')
const assert = require('node:assert/strict')
const { cameraNameMapping, resolveCameraNames } = require('../src/camera-names')
const { actionDefinitions, feedbackDefinitions, variables, presetDefinitions } = require('../src/definitions')

test('camera-name mapping uses stable IDs and resolves variables separately from JSON', async () => {
  const mapping = cameraNameMapping('{"4":"$(atem:input_4_name)","1":"Wide stage"}')
  const names = await resolveCameraNames(mapping, async text => text === '$(atem:input_4_name)' ? '  Vocal "front" · Żółć  ' : text)
  assert.deepEqual(names, [{ sourceID: 1, name: 'Wide stage' }, { sourceID: 4, name: 'Vocal "front" · Żółć' }])
})
test('camera-name mapping rejects ambiguous IDs unsupported types and excessive payloads', () => {
  for (const value of ['[]', 'null', '{', '{"01":"A"}', '{"0":"A"}', '{"-1":"A"}', '{"2147483648":"A"}', '{"1":2}', JSON.stringify(Object.fromEntries(Array.from({ length: 41 }, (_, i) => [i + 1, 'A'])))]) assert.throws(() => cameraNameMapping(value))
})
test('missing variables and invalid names abort the entire resolved mapping', async () => {
  const mapping = cameraNameMapping('{"1":"Good","2":"$(atem:missing)"}')
  for (const bad of ['', ' ', 'A\nB', '$(atem:missing)', 'a'.repeat(257)]) await assert.rejects(resolveCameraNames(mapping, async text => text === 'Good' ? text : bad))
  await assert.rejects(resolveCameraNames([], async text => text))
})
test('extended actions preserve transport and audio value types', async () => {
  const sent = [], instance = { sendCommand: async body => sent.push(body), syncCameraNames: async () => sent.push('sync'), state: { cameraChoices: [{ requestID: 'nonce', primaryCamera: 4, alternativeCamera: 8 }], audioOutputs: [{ uid: 'output-uid', name: 'SSL' }] } }
  const actions = actionDefinitions(instance), context = { parseVariablesInString: async text => text.replace('$(custom:name)', 'Lead "vocal"') }
  await actions.shuttle.callback({ options: { key: 'j' } })
  await actions.playback_speed.callback({ options: { speed: -8 } })
  await actions.rename_camera.callback({ options: { camera: 4, name: '$(custom:name)' } }, context)
  await actions.sync_camera_names.callback()
  await actions.choose_camera.callback({ options: { selection: 'alternative' } })
  await actions.audio_mute.callback({ options: { muted: false } })
  await actions.audio_volume.callback({ options: { volume: 35 } })
  await actions.audio_output.callback({ options: { uid: 'output-uid' } }, context)
  assert.deepEqual(sent, [{ action: 'shuttle', key: 'j' }, { action: 'playback-speed', speed: -8 }, { action: 'rename-camera', sourceID: 4, name: 'Lead "vocal"' }, 'sync', { action: 'choose-camera', requestID: 'nonce', sourceID: 8 }, { action: 'audio-mute', muted: false }, { action: 'audio-volume', volume: 0.35 }, { action: 'audio-output', uid: 'output-uid' }])
  assert.deepEqual(actions.audio_output.options[0].choices, [{ id: '', label: 'System default' }, { id: 'output-uid', label: 'SSL' }])
})
test('one-camera import refuses an unresolved variable without sending a command', async () => {
  const sent = [], errors = [], instance = { sendCommand: body => sent.push(body), commandError: text => errors.push(text) }
  const actions = actionDefinitions(instance)
  await actions.rename_camera.callback({ options: { camera: 4, name: '$(atem:missing)' } }, { parseVariablesInString: async text => text })
  assert.equal(sent.length, 0); assert.match(errors[0], /unavailable/)
})
test('feedback distinguishes reverse muted audio active cues and decisions and clears offline', () => {
  const state = { running: true, playbackSpeed: -6, referenceMedia: { ready: true, effectiveMuted: true }, cues: [{ id: 'cue', camera: 8, active: true }], cameraChoices: [{ requestID: 'nonce' }] }
  const instance = { state, online: true }, f = feedbackDefinitions(instance)
  assert.equal(f.playback_direction.callback({ options: { direction: 'reverse' } }), true)
  assert.equal(f.playback_direction.callback({ options: { direction: 'forward' } }), false)
  assert.equal(f.audio_muted.callback(), true); assert.equal(f.media_ready.callback(), true); assert.equal(f.choice_pending.callback(), true)
  assert.equal(f.camera_active_cue.callback({ options: { camera: 8 } }), true)
  instance.online = false
  assert.equal(f.playback_direction.callback({ options: { direction: 'reverse' } }), false)
  assert.equal(f.audio_muted.callback(), false); assert.equal(f.choice_pending.callback(), false)
})
test('cue marker audio and source-name variables remain independent and clear when unavailable', () => {
  const state = { running: true, playbackSpeed: 8, sources: [{ id: 4, name: 'Lead' }], cues: [{ id: 'active', title: 'Hold', camera: 4, active: true }, { id: 'next', title: 'Wide', camera: 1, remaining: 3, start: '01:00:10:00' }], markers: [{ title: 'Verse', active: true }, { id: 'marker', title: 'Chorus', remaining: 8 }], cameraChoices: [{ requestID: 'nonce', primaryCamera: 4, alternativeCamera: 8 }], referenceMedia: { hasAudio: true, muted: false, effectiveMuted: false, volume: 0.35, outputUID: 'ssl', ready: true } }
  const online = variables(state, true, 20).values
  assert.equal(online.camera_4_name, 'Lead'); assert.equal(online.current_cue_camera, 4); assert.equal(online.next_cue_id, 'next'); assert.equal(online.next_marker_id, 'marker'); assert.equal(online.playback_speed, 8); assert.equal(online.audio_volume, 35); assert.equal(online.choice_request_id, 'nonce')
  const offline = variables(state, false, 4000).values
  for (const key of ['camera_4_name', 'current_cue_camera', 'next_cue_id', 'playback_speed', 'audio_volume', 'choice_request_id']) assert.equal(offline[key], '')
})
test('new presets resolve every action and feedback with an offline override', () => {
  const presets = presetDefinitions(null), actions = actionDefinitions({}), feedbacks = feedbackDefinitions({})
  for (const id of ['shuttle_j', 'shuttle_k', 'shuttle_l', 'sync_names', 'cue', 'marker', 'choice_alternative', 'audio_mute']) {
    const p = presets[id]; assert.ok(p); assert.equal(p.feedbacks.at(-1).feedbackId, 'offline')
    for (const step of p.steps) for (const action of step.down) assert.ok(actions[action.actionId])
    for (const f of p.feedbacks) assert.ok(feedbacks[f.feedbackId])
  }
})
