const { InstanceBase, InstanceStatus, runEntrypoint } = require('@companion-module/base')
const { KosaEditClient } = require('./client')
const { actionDefinitions, feedbackDefinitions, variables, presetDefinitions } = require('./definitions')
const { cameraNameMapping, resolveCameraNames } = require('./camera-names')
const extendedActions = new Set(['shuttle', 'playback-speed', 'seek-cue', 'seek-marker', 'rename-camera', 'sync-camera-names', 'choose-camera', 'audio-mute', 'audio-volume', 'audio-output', 'capture-record-stop'])
const descriptionActions = new Set(['apply-description-favorite', 'copy-previous-description', 'description-review', 'description-queue'])
const timelineEditingActions = new Set(['navigate', 'edit-cue', 'camera-default-title'])

class KosaEditInstance extends InstanceBase {
  async init(config) {
    this.state = null; this.online = false; this.lastError = ''; this.variableIDs = new Set()
    this.setActionDefinitions(actionDefinitions(this))
    this.setFeedbackDefinitions(feedbackDefinitions(this))
    this.setPresetDefinitions(presetDefinitions(null))
    this.client = new KosaEditClient({
      onState: state => { this.state = state; this.updateFeedback(); if (this.syncOnNextState) { this.syncOnNextState = false; this.syncCameraNames() } },
      onConnection: (online, reason) => { if (online && !this.online && this.config?.autoSyncNames === true) this.syncOnNextState = true; if (!online) this.syncOnNextState = false; this.online = online; this.updateStatus(online ? InstanceStatus.Ok : reason?.includes('token') ? InstanceStatus.AuthenticationFailure : InstanceStatus.Disconnected, reason); this.updateFeedback() },
    })
    await this.configUpdated(config)
  }
  getConfigFields() {
    return [
      { type: 'static-text', id: 'info', label: 'KosaEdit 0.10.0+ for description workflow; timeline editing 0.9.9+', value: 'Start the KosaEdit network server and copy its token. Description favorites / review / queue require API 0.7; metadata edits require API 0.6 and editing permission. Feedback is polled; rejected/offline commands are never replayed.' },
      { type: 'textinput', id: 'host', label: 'Mac host/IP (no http:// or path)', width: 8, default: '127.0.0.1' },
      { type: 'number', id: 'port', label: 'HTTP port', width: 4, default: 8088, min: 1, max: 65535 },
      { type: 'textinput', id: 'token', label: 'Access token', width: 12, default: '' },
      { type: 'number', id: 'pollInterval', label: 'Poll interval (milliseconds)', width: 6, default: 200, min: 200, max: 2000 },
      { type: 'static-text', id: 'namesInfo', label: 'Import camera names from Companion variables', value: 'Map KosaEdit camera IDs to names / variables, e.g. {"1":"$(atem:input_1_name)","2":"$(atem:input_2_name)"}. Use the real variables from your ATEM connection. Press the Sync camera names action to apply all names in one undoable project edit.' },
      { type: 'textinput', id: 'cameraNames', label: 'Camera-name mapping (JSON object)', width: 12, default: '{}', useVariables: true },
      { type: 'checkbox', id: 'autoSyncNames', label: 'Automatically sync these names after connection / reconnect', width: 12, default: false },
    ]
  }
  async configUpdated(config) {
    this.config = config; this.nameSyncGeneration = (this.nameSyncGeneration || 0) + 1; this.syncOnNextState = false
    this.client.stop(); this.state = null; this.online = false; this.lastError = ''; this.updateFeedback()
    const host = String(config.host || '').trim()
    const port = Number(config.port ?? 8088), pollInterval = Number(config.pollInterval ?? 200)
    try { this.nameMapping = cameraNameMapping(config.cameraNames) } catch (error) { this.updateStatus(InstanceStatus.BadConfig, error.message); return }
    if (!host || !/^[a-zA-Z0-9.:-]+$/.test(host) || !Number.isInteger(port) || port < 1 || port > 65535 || !config.token || /[\r\n]/.test(config.token) || !Number.isInteger(pollInterval) || pollInterval < 200 || pollInterval > 2000) {
      this.updateStatus(InstanceStatus.BadConfig, 'Set a host, valid HTTP port, token and 200–2000 ms poll interval'); return
    }
    this.updateStatus(InstanceStatus.Connecting)
    this.client.configure({ host, port, token: String(config.token), pollInterval })
  }
  updateFeedback() {
    const age = this.client ? Date.now() - this.client.lastChangedAt : 0
    const data = variables(this.state, this.online, Number.isFinite(age) ? age : 0, this.lastError)
    const signature = JSON.stringify(data.definitions)
    if (this.definitionSignature !== signature) { this.definitionSignature = signature; this.setVariableDefinitions(data.definitions) }
    // Clear removed outputs and stale tallies; a disconnected ARM indication
    // must not retain its last green/red value on an operator's Stream Deck.
    for (const id of this.variableIDs) if (!(id in data.values)) data.values[id] = ''
    this.variableIDs = new Set(Object.keys(data.values))
    this.setVariableValues(data.values)
    const actionSignature = JSON.stringify(this.state?.audioOutputs || [])
    if (this.actionSignature !== actionSignature) { this.actionSignature = actionSignature; this.setActionDefinitions(actionDefinitions(this)) }
    const presetSignature = JSON.stringify(this.state?.sources || [])
    if (this.presetSignature !== presetSignature) { this.presetSignature = presetSignature; this.setPresetDefinitions(presetDefinitions(this.state)) }
    this.checkFeedbacks()
  }
  async sendCommand(body, context) {
    if (!this.online) { this.lastError = 'Feedback unavailable; command not sent'; this.updateFeedback(); return }
    if (descriptionActions.has(body.action) && !(Number(this.state?.apiVersion) >= 0.7)) return this.commandError('This action requires KosaEdit 0.10.0 / API 0.7; update the application')
    if (timelineEditingActions.has(body.action) && !(Number(this.state?.apiVersion) >= 0.6)) return this.commandError('This action requires KosaEdit 0.9.9 / API 0.6; update the application')
    if (extendedActions.has(body.action) && !(Number(this.state?.apiVersion) >= 0.5)) return this.commandError('This action requires KosaEdit 0.8.0 / API 0.5; update the application')
    const generation = this.client.generation
    try { await this.client.command(body, context); if (generation !== this.client.generation) return; this.lastError = ''; }
    catch (error) { if (generation !== this.client.generation) return; this.lastError = error.message; this.log('warn', this.lastError) }
    this.updateFeedback()
  }
  commandError(message) { this.lastError = String(message); this.log('warn', this.lastError); this.updateFeedback() }
  async syncCameraNames() {
    if (!this.online) return this.commandError('Feedback unavailable; camera names not sent')
    const generation = this.nameSyncGeneration
    const context = this.client.commandContext()
    try {
      const names = await resolveCameraNames(this.nameMapping || [], text => this.parseVariablesInString(text))
      if (generation !== this.nameSyncGeneration) return
      if (!this.online) return this.commandError('Connection changed while resolving names; synchronization cancelled')
      return this.sendCommand({ action: 'sync-camera-names', names }, context)
    } catch (error) { this.commandError(error.message) }
  }
  async destroy() { this.nameSyncGeneration++; this.client?.stop() }
}
if (require.main === module) runEntrypoint(KosaEditInstance, [])
module.exports = { KosaEditInstance }
