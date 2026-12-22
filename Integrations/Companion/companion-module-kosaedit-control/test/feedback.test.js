const test = require('node:test')
const assert = require('node:assert/strict')
const http = require('node:http')
const { feedbackDefinitions, actionDefinitions, variables, presetDefinitions } = require('../src/definitions')
const { KosaEditClient } = require('../src/client')
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms))
const fixture = overrides => ({ feedbackVersion: 1, publishedAt: Date.now() / 1000, armed: true, disarmed: false, paused: false, automation: 'Armed', running: false, recording: false, ltcFollowing: false, ltcSignalPresent: true, ltcMonitoring: true, switcherConnected: true, rehearsal: true, timecode: '01:00:00:00', receivedTimecode: '01:00:00:12', scene: 'First song', captureRecording: { phase: 'recording', active: true }, sources: [{ id: 4, name: 'Camera 4', inputID: '1004' }], outputs: [{ kind: 'program', index: 1, label: 'PROGRAM M/E 1', inputID: '1004', cameraID: 4, cameraName: 'Camera 4', managed: true, record: true }, { kind: 'preview', index: 1, inputID: '1004', cameraID: 4 }, { kind: 'aux', index: 2, inputID: '1004', cameraID: 4 }], ...overrides })

test('ARM and DISARM use observed state, offline clears both', () => {
  const instance = { online: true, state: fixture() }, d = feedbackDefinitions(instance)
  assert.equal(d.armed.callback(), true); assert.equal(d.disarmed.callback(), false)
  instance.state = fixture({ armed: false, disarmed: true, automation: 'Disarmed' })
  assert.equal(d.armed.callback(), false); assert.equal(d.disarmed.callback(), true)
  instance.online = false
  assert.equal(d.armed.callback(), false); assert.equal(d.disarmed.callback(), false); assert.equal(d.offline.callback(), true)
})
test('pause, switch REC and capture REC are independent', () => {
  const instance = { online: true, state: fixture({ armed: false, paused: true }) }, d = feedbackDefinitions(instance)
  assert.equal(d.paused.callback(), true); assert.equal(d.recording.callback(), false); assert.equal(d.capture_recording.callback(), true)
  instance.state.recording = true; instance.state.captureRecording.active = false
  assert.equal(d.recording.callback(), true); assert.equal(d.capture_recording.callback(), false)
})
test('raw LTC signal remains visible while following disabled', () => {
  const instance = { online: true, state: fixture() }, d = feedbackDefinitions(instance)
  assert.equal(d.ltc_signal.callback(), true); assert.equal(d.ltc_following.callback(), false); assert.equal(d.ltc_monitoring.callback(), true)
})
test('one camera simultaneously on Program Preview AUX with one-based indexes', () => {
  const instance = { online: true, state: fixture() }, d = feedbackDefinitions(instance)
  for (const [route, index] of [['program', 1], ['preview', 1], ['aux', 2]]) assert.equal(d.camera_on_output.callback({ options: { camera: 4, route, index } }), true)
  assert.equal(d.camera_on_output.callback({ options: { camera: 4, route: 'aux', index: 1 } }), false)
  assert.equal(d.camera_on_output.callback({ options: { camera: 3, route: 'program', index: 1 } }), false)
  instance.state.switcherConnected = false
  assert.equal(d.camera_on_output.callback({ options: { camera: 4, route: 'program', index: 1 } }), false)
})
test('unavailable input never shows a camera tally', () => {
  const instance = { online: true, state: fixture({ outputs: [{ kind: 'program', index: 1, inputID: '', cameraID: 4 }] }) }, d = feedbackDefinitions(instance)
  assert.equal(d.camera_on_output.callback({ options: { camera: 4, route: 'program', index: 1 } }), false)
})
test('output variables map camera IDs separately from physical inputs', () => {
  const result = variables(fixture(), true, 123)
  assert.equal(result.values.program_1_camera, 4); assert.equal(result.values.program_1_input, '1004')
  assert.equal(result.values.preview_1_camera, 4); assert.equal(result.values.aux_2_camera, 4)
  assert.equal(result.values.program_1_managed, 1); assert.equal(result.values.state_age_ms, 123)
  assert.equal(result.values.received_timecode, '01:00:00:12')
})
test('all stale variables clear, including timecode and output IDs', () => {
  const result = variables(fixture(), false, 2001)
  assert.equal(result.values.online, 0); assert.equal(result.values.armed, '')
  assert.equal(result.values.timecode, ''); assert.equal(result.values.program_1_camera, '')
})
test('actions send explicit commands and preserve index bases', async () => {
  const sent = [], instance = { sendCommand: async body => sent.push(body) }, d = actionDefinitions(instance)
  await d.arm.callback(); await d.disarm.callback(); await d.camera.callback({ options: { camera: 4, route: 'aux', index: 2 } })
  await d.macro.callback({ options: { index: 0 } }); await d.song.callback({ options: { index: 2 } })
  await d.seek.callback({ options: { timecode: '$(custom:tc)' } }, { parseVariablesInString: async () => '01:00:00:00' })
  assert.deepEqual(sent, [{ action: 'arm' }, { action: 'disarm' }, { action: 'camera', argument: 4, route: 'aux', index: 2 }, { action: 'macro', argument: 0 }, { action: 'select-song', argument: 2 }, { action: 'seek', timecode: '01:00:00:00' }])
})
test('preset ARM/REC/LTC connection use feedback and offline overrides', () => {
  const p = presetDefinitions(fixture()), f = feedbackDefinitions({}), a = actionDefinitions({})
  for (const preset of Object.values(p)) {
    assert.equal(preset.feedbacks.at(-1).feedbackId, 'offline')
    for (const entry of preset.feedbacks) assert.ok(f[entry.feedbackId])
    for (const step of preset.steps) for (const action of step.down) assert.ok(a[action.actionId])
  }
  assert.ok(p.arm.feedbacks.some(x => x.feedbackId === 'armed'))
  assert.ok(p.camera_4.feedbacks.some(x => x.feedbackId === 'camera_on_output'))
  assert.ok(p.ltc_signal.style.text.includes('$(this:received_timecode)'))
})
test('40 cameras produce stable ID presets', () => {
  const state = fixture({ sources: Array.from({ length: 40 }, (_, i) => ({ id: i + 10, name: `Camera ${i + 10}` })) })
  const p = presetDefinitions(state)
  assert.equal(Object.keys(p).filter(x => x.startsWith('camera_')).length, 40)
  assert.equal(p.camera_49.steps[0].down[0].options.camera, 49)
})
test('frozen publication invalidates feedback even when HTTP succeeds', async () => {
  let now = 0, online = false; const state = fixture({ publishedAt: 1234 }), seen = []
  const client = new KosaEditClient({ now: () => now, request: async () => state, onState: value => seen.push(value), onConnection: value => { online = value } })
  client.configure({ pollInterval: 200 })
  await sleep(5); assert.equal(online, true)
  clearTimeout(client.timer); now = 2100
  await client.poll(); clearTimeout(client.timer)
  assert.equal(online, false); assert.equal(seen.length, 1)
  state.publishedAt++; now = 2200; await client.poll(); clearTimeout(client.timer)
  assert.equal(online, true); client.stop()
})
test('command acceptance does not optimistically change ARM feedback', async () => {
  const state = fixture({ armed: false, disarmed: true }); let latest
  const client = new KosaEditClient({ request: async method => method === 'POST' ? { accepted: true } : state, onState: value => { latest = value }, onConnection: () => {} })
  client.configure({ pollInterval: 200 }); await sleep(5); clearTimeout(client.timer)
  await client.command({ action: 'arm' })
  assert.equal(latest.armed, false); client.stop()
})
test('queued commands preserve order and never retry', async () => {
  const sent = [], client = new KosaEditClient({ request: async (method, path, body) => { sent.push(body.action); if (body.action === 'arm') throw new Error('offline'); return { accepted: true } } })
  client.online = true; client.lastChangedAt = Date.now()
  const result = await Promise.allSettled([client.command({ action: 'arm' }), client.command({ action: 'disarm' }), client.command({ action: 'play' })])
  assert.equal(result[0].status, 'rejected'); assert.deepEqual(sent, ['arm', 'disarm', 'play']); client.stop()
})
test('old configuration reply cannot overwrite new state', async () => {
  const pending = []; let state
  const client = new KosaEditClient({ request: () => new Promise(resolve => pending.push(resolve)), onState: value => { state = value }, onConnection: () => {} })
  client.configure({ pollInterval: 200 }); client.configure({ pollInterval: 200 })
  pending[1](fixture({ scene: 'New' })); await sleep(5); clearTimeout(client.timer)
  pending[0](fixture({ scene: 'Old' })); await sleep(5)
  assert.equal(state.scene, 'New'); client.stop()
})
test('real HTTP uses Bearer JSON, rejects auth, oversize and malformed payloads', async () => {
  const seen = []; let mode = 'normal'
  const server = http.createServer((req, res) => {
    seen.push({ authorization: req.headers.authorization, method: req.method, path: req.url, type: req.headers['content-type'] })
    if (mode === 'auth') { res.writeHead(401); res.end('unauthorized'); return }
    if (mode === 'oversize') { res.end('x'.repeat(1024 * 1024 + 1)); return }
    if (mode === 'bad') { res.end('[]'); return }
    let body = ''; req.on('data', x => { body += x }); req.on('end', () => { if (body) seen.at(-1).body = JSON.parse(body); res.end(JSON.stringify(req.method === 'POST' ? { accepted: true } : fixture())) })
  })
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve))
  const client = new KosaEditClient({ onState: () => {}, onConnection: () => {} }); client.config = { host: '127.0.0.1', port: server.address().port, token: 'test-secret' }
  try {
    assert.equal((await client.request('GET', '/api/feedback')).feedbackVersion, 1)
    client.online = true; client.lastChangedAt = Date.now()
    await client.command({ action: 'arm' })
    assert.equal(seen[0].authorization, 'Bearer test-secret'); assert.equal(seen[0].path, '/api/feedback')
    assert.equal(seen[1].type, 'application/json'); assert.deepEqual(seen[1].body, { action: 'arm' })
    mode = 'auth'; await assert.rejects(client.request('GET', '/api/feedback'), /token rejected/)
    mode = 'bad'; await assert.rejects(client.request('GET', '/api/feedback'), /Invalid JSON/)
    mode = 'oversize'; await assert.rejects(client.request('GET', '/api/feedback'))
  } finally { client.stop(); await new Promise(resolve => server.close(resolve)) }
})
