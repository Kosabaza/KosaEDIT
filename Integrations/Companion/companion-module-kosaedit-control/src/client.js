const http = require('node:http')
const COMMAND_TTL_MS = 2000
const COMMAND_LIMIT = 32
const urgentActions = new Set(['stop', 'disarm'])

class KosaEditClient {
  constructor({ onState = () => {}, onConnection = () => {}, onError, now = () => Date.now(), request = null, commandTTL = COMMAND_TTL_MS }) {
    Object.assign(this, { onState, onConnection, onError, now, commandTTL })
    this.requestOverride = request
    this.generation = 0
    this.commandEpoch = 0
    this.commandSequence = 0
    this.latestUrgentSequence = 0
    this.activeRequests = new Map()
    this.pendingCommands = []
    this.activeCommand = null
    this.online = false
  }
  configure(config) {
    this.stop()
    this.config = config
    this.online = false
    this.onConnection(false)
    this.lastPublishedAt = null
    this.lastChangedAt = this.now()
    const generation = this.generation
    this.watchdog = setInterval(() => {
      if (generation === this.generation && this.online && this.now() - this.lastChangedAt > this.staleLimit) this.offline('State updates stopped')
    }, 200)
    this.poll(generation)
  }
  get staleLimit() { return Math.max(2000, (this.config?.pollInterval || 200) * 4) }
  get queuedCommands() { return this.pendingCommands.length + (this.activeCommand ? 1 : 0) }
  offline(reason) {
    this.online = false
    this.commandEpoch++
    this.cancelPending(() => true, 'Feedback unavailable; queued command cancelled')
    this.onConnection(false, reason)
  }
  async poll(generation = this.generation) {
    if (generation !== this.generation || this.polling) return
    this.polling = true
    try {
      const state = await this.request('GET', '/api/feedback')
      if (generation !== this.generation) return
      if (state.feedbackVersion !== 1 || !Array.isArray(state.outputs) || !Array.isArray(state.sources) || !Number.isFinite(state.publishedAt) || state.publishedAt <= 0 || typeof state.armed !== 'boolean' || typeof state.disarmed !== 'boolean') throw new Error('Unsupported KosaEdit feedback; update the application')
      if (state.publishedAt !== this.lastPublishedAt) {
        this.lastPublishedAt = state.publishedAt
        this.lastChangedAt = this.now()
      }
      if (this.now() - this.lastChangedAt > this.staleLimit) throw new Error('State updates stopped')
      this.online = true
      this.onConnection(true)
      this.onState(state)
    } catch (error) {
      if (generation === this.generation) this.offline(error.safeMessage || error.message)
    } finally {
      if (generation === this.generation) {
        this.polling = false
        this.timer = setTimeout(() => this.poll(generation), this.config.pollInterval)
      }
    }
  }
  hasFreshFeedback() {
    if (this.online && (!Number.isFinite(this.lastChangedAt) || this.now() - this.lastChangedAt > this.staleLimit)) this.offline('State updates stopped')
    return this.online
  }
  commandContext() {
    // Capture before resolving Companion variables as well as before enqueueing.
    // A reconnect cannot turn an old button press into a new command.
    const online = this.hasFreshFeedback()
    return { generation: this.generation, epoch: this.commandEpoch, sequence: ++this.commandSequence, createdAt: this.now(), online }
  }
  command(body, context = this.commandContext()) {
    if (!this.hasFreshFeedback() || !context.online) return Promise.reject(new Error('Feedback unavailable; command not sent'))
    if (context.generation !== this.generation || context.epoch !== this.commandEpoch) return Promise.reject(new Error('Connection changed while preparing command; command cancelled'))
    const expiresAt = context.createdAt + this.commandTTL
    if (this.now() >= expiresAt) return Promise.reject(new Error('Command expired before dispatch'))
    this.expirePending()
    const urgent = urgentActions.has(body.action)
    if (urgent) {
      this.latestUrgentSequence = Math.max(this.latestUrgentSequence, context.sequence)
      // Old ARM/PLAY/camera requests must not run immediately after STOP/DISARM.
      // Keep other urgent requests and allow new ordinary presses afterwards.
      this.cancelPending(entry => !entry.urgent, 'Queued command superseded by STOP/DISARM')
      const duplicate = this.pendingCommands.find(entry => entry.body.action === body.action)
      if (duplicate) return duplicate.promise
    }
    else if (context.sequence < this.latestUrgentSequence) return Promise.reject(new Error('Queued command superseded by STOP/DISARM'))
    if (this.queuedCommands >= COMMAND_LIMIT) return Promise.reject(new Error('Too many queued commands'))
    const entry = { body, urgent, generation: context.generation, epoch: context.epoch, expiresAt }
    entry.promise = new Promise((resolve, reject) => { entry.resolve = resolve; entry.reject = reject })
    const nextOrdinary = urgent ? this.pendingCommands.findIndex(value => !value.urgent) : -1
    if (nextOrdinary < 0) this.pendingCommands.push(entry)
    else this.pendingCommands.splice(nextOrdinary, 0, entry)
    this.dispatchCommands()
    return entry.promise
  }
  cancelPending(predicate, reason) {
    const discarded = this.pendingCommands.filter(predicate)
    this.pendingCommands = this.pendingCommands.filter(entry => !predicate(entry))
    for (const entry of discarded) entry.reject(new Error(reason))
    this.scheduleQueueExpiry()
  }
  expirePending() {
    const now = this.now()
    this.cancelPending(entry => now >= entry.expiresAt, 'Command expired before dispatch')
  }
  scheduleQueueExpiry() {
    clearTimeout(this.queueTimer)
    if (!this.pendingCommands.length) return
    const expiresAt = Math.min(...this.pendingCommands.map(entry => entry.expiresAt))
    this.queueTimer = setTimeout(() => { this.expirePending(); this.dispatchCommands() }, Math.max(0, expiresAt - this.now()))
  }
  dispatchCommands() {
    this.expirePending()
    if (this.activeCommand || !this.pendingCommands.length) return
    if (!this.hasFreshFeedback()) {
      this.cancelPending(() => true, 'Feedback unavailable; queued command cancelled')
      return
    }
    const entry = this.pendingCommands.shift()
    this.scheduleQueueExpiry()
    if (entry.generation !== this.generation || entry.epoch !== this.commandEpoch) {
      entry.reject(new Error('Connection configuration changed; command cancelled'))
      this.dispatchCommands()
      return
    }
    this.activeCommand = entry
    this.executeCommand(entry)
  }
  async executeCommand(entry) {
    try {
      const response = await this.request('POST', '/api/control', entry.body)
      if (response.accepted !== true) throw new Error('KosaEdit did not accept the command')
      // A dispatched POST may already have changed the application. Feedback loss,
      // TTL and reconfiguration only cancel unsent work, never undo this request.
      // Accepted commands still do not imply observed ARM/tally state.
      entry.resolve()
    } catch (error) { entry.reject(error) }
    finally { this.activeCommand = null; this.dispatchCommands() }
  }
  request(method, path, body) {
    if (this.requestOverride) return this.requestOverride(method, path, body)
    return new Promise((resolve, reject) => {
      const data = body ? Buffer.from(JSON.stringify(body)) : null
      let deadline
      const request = http.request({ hostname: this.config.host, port: this.config.port, path, method, headers: { Authorization: `Bearer ${this.config.token}`, ...(data ? { 'Content-Type': 'application/json', 'Content-Length': data.length } : {}) } }, response => {
        const chunks = []; let size = 0
        response.on('data', chunk => {
          size += chunk.length
          if (size > 1024 * 1024) request.destroy(new Error('Response too large'))
          else chunks.push(chunk)
        })
        response.on('error', reject)
        response.on('end', () => {
          clearTimeout(deadline)
          this.activeRequests.delete(request)
          if (response.statusCode === 401) return reject(new Error('Access token rejected'))
          if (response.statusCode < 200 || response.statusCode >= 300) {
            let reason = 'check command permissions and application state'
            try { const error = JSON.parse(Buffer.concat(chunks).toString('utf8')); if (typeof error.error === 'string') reason = error.error.replace(/[\r\n]/g, ' ').slice(0, 500) } catch {}
            return reject(new Error(`KosaEdit HTTP ${response.statusCode}: ${reason}`))
          }
          try { const value = JSON.parse(Buffer.concat(chunks).toString('utf8')); if (!value || typeof value !== 'object' || Array.isArray(value)) throw new Error(); resolve(value) } catch { reject(new Error('Invalid JSON response')) }
        })
      })
      this.activeRequests.set(request, method)
      request.on('error', () => { clearTimeout(deadline); this.activeRequests.delete(request); reject(new Error('KosaEdit connection failed')) })
      deadline = setTimeout(() => request.destroy(new Error('KosaEdit request timed out')), 1500)
      request.setTimeout(1500, () => request.destroy(new Error('KosaEdit request timed out')))
      if (data) request.write(data)
      request.end()
    })
  }
  stop() {
    this.generation++
    this.commandEpoch++
    clearTimeout(this.timer)
    clearInterval(this.watchdog)
    this.cancelPending(() => true, 'Connection configuration changed; command cancelled')
    for (const [request, method] of this.activeRequests) if (method !== 'POST') request.destroy()
    this.polling = false
    this.online = false
  }
}
module.exports = { KosaEditClient }
