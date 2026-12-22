const test = require('node:test')
const assert = require('node:assert/strict')
const path = require('node:path')
const { fork } = require('node:child_process')
const http = require('node:http')
const ejson = require(require.resolve('ejson', { paths: [require.resolve('@companion-module/base')] }))

// This exercises the real Companion base IPC lifecycle, definitions, variable
// and feedback managers. The host is disposable; no installed Companion
// connection, Stream Deck or user project is accessed.
test('real Companion IPC delivers ARM feedback, commands and offline clearing', { timeout: 8000 }, async () => {
  let armed = false, publishedAt = 1, apiVersion = '0.5'
  const sent = []
  const server = http.createServer((req, res) => {
    if (req.headers.authorization !== 'Bearer ipc-disposable-token') { res.writeHead(401); res.end(); return }
    let body = ''; req.on('data', data => { body += data }); req.on('end', () => {
      if (req.method === 'POST') { const command = JSON.parse(body); sent.push(command); if (command.action === 'arm') armed = true; if (command.action === 'disarm') armed = false; res.writeHead(202); res.end('{"accepted":true}'); return }
      res.end(JSON.stringify({ apiVersion, feedbackVersion: 1, publishedAt: publishedAt++, armed, disarmed: !armed, paused: false, timecode: '01:00:00:00', sources: [{ id: 4, inputID: '4', name: 'CAM4', defaultShotTitle: 'Wide' }], outputs: [{ kind: 'program', index: 1, inputID: '4', cameraID: 4, cameraName: 'CAM4' }], switcherConnected: true,
        projectID: '00000000-0000-0000-0000-000000000001', documentSessionID: '00000000-0000-0000-0000-000000000002', editingAllowed: true, projectLocked: false, selectedCueCount: 2,
        selectedCueID: '00000000-0000-0000-0000-000000000003', selectedCue: { id: '00000000-0000-0000-0000-000000000003', camera: 4, notes: 'Hold', needsReview: true },
        descriptionFavorites: [{ id: '00000000-0000-0000-0000-000000000004', name: 'Slow push', slot: 1, cameraIDs: [4], appliesToAllCameras: false }], descriptionQueue: { remaining: 2, total: 8, completed: 6, progress: 0.75 },
        cues: [{ id: '00000000-0000-0000-0000-000000000003', title: 'Active', notes: 'Hold', active: true }] }))
    })
  })
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve))
  const root = path.resolve(__dirname, '..')
  const entrypoint = process.env.KOSA_MODULE_ENTRYPOINT || path.join(root, 'src/main.js')
  const manifest = process.env.KOSA_MODULE_MANIFEST || path.join(root, 'companion/manifest.json')
  const child = fork(entrypoint, [], { env: { ...process.env, MODULE_MANIFEST: manifest, CONNECTION_ID: 'test-kosa', VERIFICATION_TOKEN: 'ipc-test-token' }, stdio: ['ignore', 'pipe', 'pipe', 'ipc'] })
  const events = [], pending = new Map(); let nextID = 100
  let output = ''; child.stdout.on('data', data => { output += data }); child.stderr.on('data', data => { output += data })
  const response = (message, payload) => child.send({ direction: 'response', callbackId: message.callbackId, success: true, payload: ejson.stringify(payload) })
  const call = (name, payload) => new Promise((resolve, reject) => {
    const callbackId = nextID++; pending.set(callbackId, { resolve, reject }); child.send({ direction: 'call', name, callbackId, payload: ejson.stringify(payload) })
  })
  child.on('message', message => {
    if (message.direction === 'response') {
      const entry = pending.get(message.callbackId); if (entry) { pending.delete(message.callbackId); (message.success ? entry.resolve : entry.reject)(message.payload ? ejson.parse(message.payload) : undefined) }
    } else {
      const payload = ejson.parse(message.payload); events.push({ name: message.name, payload })
      if (message.callbackId) response(message, message.name === 'parseVariablesInString' ? { text: payload.text.replace('$(atem:input_4_name)', 'Lead "vocal" · Żółć'), variableIds: [] } : {})
    }
  })
  const waitFor = async predicate => { for (let i = 0; i < 100; i++) { if (predicate()) return; if (child.exitCode !== null) throw new Error(output); await new Promise(resolve => setTimeout(resolve, 20)) } throw new Error('IPC condition timeout: '+output) }
  const feedback = id => ({ id, controlId: 'bank:1-1', upgradeIndex: -1, disabled: false, feedbackId: id, options: {}, isInverted: false })
  const action = { id: 'arm-action', controlId: 'bank:1-1', upgradeIndex: -1, disabled: false, actionId: 'arm', options: {} }
  const valueSeen = (id, value) => events.some(e => e.name === 'updateFeedbackValues' && e.payload.values.some(v => v.id === id && v.value === value))
  try {
    await waitFor(() => events.some(e => e.name === 'register'))
    const config = { host: '127.0.0.1', port: server.address().port, token: 'ipc-disposable-token', pollInterval: 200, cameraNames: '{"4":"$(atem:input_4_name)"}', autoSyncNames: false }
    await call('init', { label: 'kosa-test', isFirstInit: false, config, lastUpgradeIndex: -1, feedbacks: { armed: feedback('armed'), offline: feedback('offline') }, actions: { 'arm-action': action } })
    await waitFor(() => valueSeen('armed', false))
    assert.ok(events.some(e => e.name === 'setFeedbackDefinitions' && e.payload.feedbacks.some(x => x.id === 'camera_on_output' && x.type === 'boolean')))
    assert.ok(events.some(e => e.name === 'setVariableDefinitions' && e.payload.variables.some(x => x.id === 'program_1_camera')))
    assert.ok(events.some(e => e.name === 'setPresetDefinitions' && e.payload.presets.some(x => x.id === 'arm')))
    assert.equal(sent.length, 0, 'camera-name autosync must default off')
    await call('executeAction', { action })
    await waitFor(() => valueSeen('armed', true))
    assert.equal(armed, true)
    assert.ok(events.some(e => e.name === 'setVariableValues' && e.payload.newValues.some(v => v.id === 'armed' && v.value === 1)))
    const syncAction = { ...action, id: 'sync-action', actionId: 'sync_camera_names' }
    await call('executeAction', { action: syncAction })
    await waitFor(() => sent.some(command => command.action === 'sync-camera-names'))
    assert.deepEqual(sent.at(-1), { action: 'sync-camera-names', names: [{ sourceID: 4, name: 'Lead "vocal" · Żółć' }] })
    assert.equal(armed, true)
    await call('updateConfigAndLabel', { label: 'kosa-test', config: { ...config, autoSyncNames: true } })
    await waitFor(() => sent.filter(command => command.action === 'sync-camera-names').length === 2)
    await new Promise(resolve => setTimeout(resolve, 450))
    assert.equal(sent.filter(command => command.action === 'sync-camera-names').length, 2, 'opt-in sync occurs once per connection, not every feedback poll')
    apiVersion = '0.4'
    await new Promise(resolve => setTimeout(resolve, 300))
    const shuttleAction = { ...action, id: 'shuttle-action', actionId: 'shuttle', options: { key: 'l' } }
    const sentBefore = sent.length
    await call('executeAction', { action: shuttleAction })
    assert.equal(sent.length, sentBefore, 'extended actions are not sent to a legacy app')
    assert.ok(events.some(e => e.name === 'setVariableValues' && e.payload.newValues.some(v => v.id === 'last_command_error' && String(v.value).includes('requires KosaEdit 0.8.0'))))
    apiVersion = '0.5'
    await new Promise(resolve => setTimeout(resolve, 300))
    await call('executeAction', { action: shuttleAction })
    await waitFor(() => sent.some(command => command.action === 'shuttle'))
    assert.deepEqual(sent.at(-1), { action: 'shuttle', key: 'l' })
    const navigateAction = { ...action, id: 'navigate-action', actionId: 'navigate', options: { direction: 'next-cut', wholeSetlist: true } }
    const beforeNavigate = sent.length
    await call('executeAction', { action: navigateAction })
    assert.equal(sent.length, beforeNavigate, 'API 0.6 navigation is not sent to API 0.5')
    apiVersion = '0.6'
    await new Promise(resolve => setTimeout(resolve, 300))
    await call('executeAction', { action: navigateAction })
    await waitFor(() => sent.some(command => command.action === 'navigate'))
    assert.deepEqual(sent.at(-1), { action: 'navigate', direction: 'next-cut', wholeSetlist: true })
    const editAction = { ...action, id: 'edit-action', actionId: 'edit_cue', options: { target: 'current', fields: 'both', title: 'New', notes: '$(atem:input_4_name)' } }
    await call('executeAction', { action: editAction })
    await waitFor(() => sent.some(command => command.action === 'edit-cue'))
    assert.deepEqual(sent.at(-1), { action: 'edit-cue', projectID: '00000000-0000-0000-0000-000000000001', documentSessionID: '00000000-0000-0000-0000-000000000002', cueID: '00000000-0000-0000-0000-000000000003', title: 'New', expectedTitle: 'Active', notes: 'Lead "vocal" · Żółć', expectedNotes: 'Hold' })
    assert.ok(events.some(e => e.name === 'setVariableValues' && e.payload.newValues.some(v => v.id === 'current_cue_notes' && v.value === 'Hold')))
    const favoriteAction = { ...action, id: 'favorite-action', actionId: 'description_favorite', options: { target: 'selected', favorite: 'slot', slot: 1 } }
    const beforeFavorite = sent.length
    await call('executeAction', { action: favoriteAction })
    assert.equal(sent.length, beforeFavorite, 'API 0.7 favorite is not sent to API 0.6')
    apiVersion = '0.7'
    await new Promise(resolve => setTimeout(resolve, 300))
    await call('executeAction', { action: favoriteAction })
    await waitFor(() => sent.some(command => command.action === 'apply-description-favorite'))
    assert.deepEqual(sent.at(-1), { action: 'apply-description-favorite', projectID: '00000000-0000-0000-0000-000000000001', documentSessionID: '00000000-0000-0000-0000-000000000002', cueID: '00000000-0000-0000-0000-000000000003', favoriteID: '00000000-0000-0000-0000-000000000004', expectedNotes: 'Hold' })
    assert.ok(events.some(e => e.name === 'setVariableValues' && e.payload.newValues.some(v => v.id === 'description_favorite_1_name' && v.value === 'Slow push')))
    assert.ok(events.some(e => e.name === 'setVariableValues' && e.payload.newValues.some(v => v.id === 'description_queue_progress' && v.value === 75)))
    events.length = 0
    await new Promise(resolve => server.close(resolve))
    await waitFor(() => valueSeen('offline', true))
    await waitFor(() => valueSeen('armed', false))
    assert.ok(events.some(e => e.name === 'setVariableValues' && e.payload.newValues.some(v => v.id === 'program_1_camera' && v.value === '')))
    assert.ok(events.some(e => e.name === 'setVariableValues' && e.payload.newValues.some(v => v.id === 'current_cue_notes' && v.value === '')))
    assert.ok(events.some(e => e.name === 'setVariableValues' && e.payload.newValues.some(v => v.id === 'description_favorite_1_name' && v.value === '')))
    await call('destroy', {})
  } finally {
    child.kill(); await new Promise(resolve => server.close(resolve));
  }
})
