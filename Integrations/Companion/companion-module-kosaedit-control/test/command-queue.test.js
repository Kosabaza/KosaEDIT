const test = require('node:test')
const assert = require('node:assert/strict')
const { KosaEditClient } = require('../src/client')
const { actionDefinitions } = require('../src/definitions')
const { KosaEditInstance } = require('../src/main')

const deferred = () => {
  let resolve, reject
  const promise = new Promise((yes, no) => { resolve = yes; reject = no })
  return { promise, resolve, reject }
}
const feedback = publishedAt => ({ feedbackVersion: 1, publishedAt, armed: false, disarmed: true, sources: [], outputs: [] })
function connectedClient(t, options) {
  const client = new KosaEditClient(options)
  client.config = { pollInterval: 200 }
  client.online = true
  client.lastChangedAt = client.now()
  t.after(() => client.stop())
  return client
}

test('STOP/DISARM remove old ordinary work, run next and preserve new presses', async t => {
  const activeReply = deferred(), sent = []
  const client = connectedClient(t, { request: async (method, path, body) => {
    sent.push(body)
    return sent.length === 1 ? activeReply.promise : { accepted: true }
  } })
  const active = client.command({ action: 'camera', argument: 1 })
  const oldArm = client.command({ action: 'arm' }), oldPlay = client.command({ action: 'play' })
  const oldResults = Promise.allSettled([oldArm, oldPlay])
  const stop = client.command({ action: 'stop' }), disarm = client.command({ action: 'disarm' })
  assert.equal(client.command({ action: 'stop' }), stop, 'duplicate waiting STOP shares its result')
  const nextCamera = client.command({ action: 'camera', argument: 2 }), nextPlay = client.command({ action: 'play' })
  assert.deepEqual(sent, [{ action: 'camera', argument: 1 }], 'active request is never interrupted')
  for (const result of await oldResults) {
    assert.equal(result.status, 'rejected'); assert.match(result.reason.message, /superseded by STOP\/DISARM/)
  }
  assert.equal(client.queuedCommands, 5, 'coalescing does not consume an additional slot')
  activeReply.resolve({ accepted: true })
  await Promise.all([active, stop, disarm, nextCamera, nextPlay])
  assert.deepEqual(sent, [{ action: 'camera', argument: 1 }, { action: 'stop' }, { action: 'disarm' }, { action: 'camera', argument: 2 }, { action: 'play' }])
  assert.equal(client.queuedCommands, 0)
})

test('feedback loss rejects pending and new work; active reply remains real and reconnect never replays', async t => {
  const activeReply = deferred(), sent = []; let connected = false, failFeedback = true, publication = 1
  const client = connectedClient(t, { onConnection: value => { connected = value }, request: async (method, path, body) => {
    if (method === 'GET') {
      if (failFeedback) throw new Error('Feedback request failed')
      return feedback(publication++)
    }
    sent.push(body.action)
    return sent.length === 1 ? activeReply.promise : { accepted: true }
  } })
  const active = client.command({ action: 'arm' }), pending = client.command({ action: 'play' })
  const rejected = assert.rejects(pending, /Feedback unavailable/)
  await client.poll(); clearTimeout(client.timer)
  await rejected
  assert.equal(connected, false); assert.equal(client.queuedCommands, 1)
  await assert.rejects(client.command({ action: 'stop' }), /Feedback unavailable/)
  failFeedback = false
  await client.poll(); clearTimeout(client.timer)
  assert.equal(connected, true)
  activeReply.resolve({ accepted: true }); await active
  assert.deepEqual(sent, ['arm'])
  await client.command({ action: 'disarm' })
  assert.deepEqual(sent, ['arm', 'disarm']); assert.equal(client.queuedCommands, 0)
})

test('queued TTL expires while a request is active; the active request can finish after its TTL', async t => {
  const activeReply = deferred(), sent = []
  const client = connectedClient(t, { commandTTL: 30, request: async (method, path, body) => {
    sent.push(body.action); return activeReply.promise
  } })
  const active = client.command({ action: 'arm' }), pending = client.command({ action: 'play' })
  await assert.rejects(pending, /expired before dispatch/)
  assert.equal(client.queuedCommands, 1)
  activeReply.resolve({ accepted: true }); await active
  assert.deepEqual(sent, ['arm']); assert.equal(client.queuedCommands, 0)
})

test('dispatch rechecks feedback freshness before the watchdog runs', async t => {
  let now = 0
  const activeReply = deferred(), sent = []
  const client = connectedClient(t, { now: () => now, request: async (method, path, body) => {
    sent.push(body.action); return activeReply.promise
  } })
  const active = client.command({ action: 'arm' })
  now = 1000
  const pending = client.command({ action: 'play' }), rejected = assert.rejects(pending, /Feedback unavailable/)
  now = 2100
  activeReply.resolve({ accepted: true }); await active; await rejected
  assert.equal(client.online, false); assert.deepEqual(sent, ['arm'])
  await assert.rejects(client.command({ action: 'disarm' }), /Feedback unavailable/)
  assert.equal(client.queuedCommands, 0)
})

test('stop/reconfigure cancels only unsent old work and serializes new-generation commands', async t => {
  const activeReply = deferred(), sent = []
  const client = connectedClient(t, { request: async (method, path, body) => {
    if (method === 'GET') return feedback(1)
    sent.push(body.action); return sent.length === 1 ? activeReply.promise : { accepted: true }
  } })
  const active = client.command({ action: 'arm' }), pending = client.command({ action: 'play' })
  const rejected = assert.rejects(pending, /configuration changed/)
  const oldContext = client.commandContext(), oldGeneration = client.generation
  client.stop(); await rejected
  await assert.rejects(client.command({ action: 'stop' }), /Feedback unavailable/)
  client.configure({ pollInterval: 200 }); await Promise.resolve(); await Promise.resolve(); clearTimeout(client.timer)
  assert.ok(client.generation > oldGeneration); assert.equal(client.online, true)
  await assert.rejects(client.command({ action: 'play' }, oldContext), /Connection changed/)
  const disarm = client.command({ action: 'disarm' })
  assert.deepEqual(sent, ['arm'])
  activeReply.resolve({ accepted: true }); await Promise.all([active, disarm])
  assert.deepEqual(sent, ['arm', 'disarm']); assert.equal(client.queuedCommands, 0)
})

test('stop destroys feedback requests while preserving dispatched POST requests', t => {
  const destroyed = [], client = connectedClient(t, {})
  const get = { destroy: () => destroyed.push('GET') }, post = { destroy: () => destroyed.push('POST') }
  client.activeRequests.set(get, 'GET'); client.activeRequests.set(post, 'POST')
  client.stop()
  assert.deepEqual(destroyed, ['GET'])
  client.activeRequests.clear()
})

test('the 32-command quota rejects overflow, frees cancelled slots and admits urgent work', async t => {
  const activeReply = deferred(), sent = []
  const client = connectedClient(t, { request: async (method, path, body) => {
    sent.push(body.action); return sent.length === 1 ? activeReply.promise : { accepted: true }
  } })
  const active = client.command({ action: 'arm' })
  const pending = Array.from({ length: 31 }, () => client.command({ action: 'play' }))
  const results = Promise.allSettled(pending)
  assert.equal(client.queuedCommands, 32)
  await assert.rejects(client.command({ action: 'next' }), /Too many queued commands/)
  const urgent = client.command({ action: 'stop' })
  assert.equal(client.queuedCommands, 2)
  for (const result of await results) assert.equal(result.status, 'rejected')
  const newPlay = client.command({ action: 'play' })
  activeReply.resolve({ accepted: true }); await Promise.all([active, urgent, newPlay])
  assert.equal(client.queuedCommands, 0); assert.deepEqual(sent, ['arm', 'stop', 'play'])
  await client.command({ action: 'next' }); assert.equal(client.queuedCommands, 0)
})

test('failed and unaccepted active commands settle once, free slots and never retry', async t => {
  const activeReply = deferred(), sent = []
  const client = connectedClient(t, { request: async (method, path, body) => {
    sent.push(body.action)
    if (body.action === 'arm') return activeReply.promise
    return { accepted: body.action !== 'play' }
  } })
  const active = client.command({ action: 'arm' }), pending = client.command({ action: 'play' }), next = client.command({ action: 'next' })
  const results = Promise.allSettled([active, pending, next])
  activeReply.reject(new Error('POST failed'))
  assert.deepEqual((await results).map(result => result.status), ['rejected', 'rejected', 'fulfilled'])
  assert.equal(client.queuedCommands, 0); assert.deepEqual(sent, ['arm', 'play', 'next'])
})

test('coalesced urgent requests retain their original TTL and reject together', async t => {
  let now = 0
  const activeReply = deferred(), sent = []
  const client = connectedClient(t, { now: () => now, request: async (method, path, body) => { sent.push(body.action); return activeReply.promise } })
  const active = client.command({ action: 'arm' }), stop = client.command({ action: 'stop' })
  now = 1900
  const duplicate = client.command({ action: 'stop' })
  assert.equal(duplicate, stop)
  const rejected = assert.rejects(stop, /expired before dispatch/)
  now = 2000; client.expirePending(); await rejected
  activeReply.resolve({ accepted: true }); await active
  assert.deepEqual(sent, ['arm']); assert.equal(client.queuedCommands, 0)
})

test('asynchronous variable actions cannot survive feedback loss/reconnect or exceed their TTL', async t => {
  let now = 0
  const sent = [], client = connectedClient(t, { now: () => now, request: async (method, path, body) => { sent.push(body); return { accepted: true } } })
  const instance = { client, sendCommand: (body, context) => client.command(body, context) }, actions = actionDefinitions(instance)
  const parse = deferred()
  const seek = actions.seek.callback({ options: { timecode: '$(custom:tc)' } }, { parseVariablesInString: () => parse.promise })
  const rejected = assert.rejects(seek, /Connection changed/)
  client.offline('Feedback lost'); client.online = true; client.lastChangedAt = now
  parse.resolve('01:00:00:00'); await rejected
  const delayedParse = deferred()
  const expired = actions.seek.callback({ options: { timecode: '$(custom:tc)' } }, { parseVariablesInString: () => delayedParse.promise })
  const expiredResult = assert.rejects(expired, /expired before dispatch/)
  now = 2000; client.lastChangedAt = now; delayedParse.resolve('01:00:00:00'); await expiredResult
  const offlineParse = deferred()
  client.offline('Feedback lost')
  const offlineSeek = actions.seek.callback({ options: { timecode: '$(custom:tc)' } }, { parseVariablesInString: () => offlineParse.promise })
  const offlineResult = assert.rejects(offlineSeek, /Feedback unavailable/)
  client.online = true; client.lastChangedAt = now; offlineParse.resolve('01:00:00:00'); await offlineResult
  assert.deepEqual(sent, []); assert.equal(client.queuedCommands, 0)
})

test('STOP also cancels an earlier ordinary press still resolving Companion variables', async t => {
  const sent = [], client = connectedClient(t, { request: async (method, path, body) => { sent.push(body.action); return { accepted: true } } })
  const instance = { client, sendCommand: (body, context) => client.command(body, context) }, actions = actionDefinitions(instance), parse = deferred()
  const seek = actions.seek.callback({ options: { timecode: '$(custom:tc)' } }, { parseVariablesInString: () => parse.promise })
  const rejected = assert.rejects(seek, /superseded by STOP\/DISARM/)
  await client.command({ action: 'stop' })
  parse.resolve('01:00:00:00'); await rejected
  await client.command({ action: 'play' })
  assert.deepEqual(sent, ['stop', 'play']); assert.equal(client.queuedCommands, 0)
})

test('an old active command reply does not overwrite errors in the new instance configuration', async () => {
  const reply = deferred(), errors = [], client = { generation: 1, command: () => reply.promise }
  const instance = { online: true, client, lastError: '', log: (...args) => errors.push(args), updateFeedback: () => {} }
  const command = KosaEditInstance.prototype.sendCommand.call(instance, { action: 'arm' })
  client.generation++; instance.lastError = 'Current configuration error'
  reply.resolve(); await command
  assert.equal(instance.lastError, 'Current configuration error'); assert.deepEqual(errors, [])
})
