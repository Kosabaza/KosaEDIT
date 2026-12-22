#!/usr/bin/env node
'use strict'
const fs = require('node:fs')
const vm = require('node:vm')
const assert = require('node:assert/strict')

// Execute the shipped operator-page script with a small DOM and controlled
// fetch/timers. No browser, live application, token or network is involved.
const html = fs.readFileSync('Sources/KosaEdit/Resources/operator.html', 'utf8')
const script = html.match(/<script>([\s\S]*?)<\/script>/)[1].replace('setLanguage(language);poll();', '')
function harness({ control = false, query = '' } = {}) {
  let now = 0, fetchImpl = async () => { throw new Error('Connection failed') }, nextTimer = 1
  const timers = new Map(), elements = new Map(), stored = new Map()
  function element() {
    return { attributes: {}, setAttribute(key,value){this.attributes[key]=String(value)},getAttribute(key){return this.attributes[key]??null}, value: '', textContent: '', hidden: false, disabled: false, className: '', style: {}, dataset: {}, children: [],
      replaceChildren(...children) { this.children = children },
      append(...children) { for (const child of children) { this.children = this.children.filter(existing => existing !== child); this.children.push(child) } },
      classList: { values: new Set(), add(value) { this.values.add(value) }, remove(value) { this.values.delete(value) }, contains(value) { return this.values.has(value) } } }
  }
  function el(id) { if (!elements.has(id)) { const value = element(); value.id = id; elements.set(id, value) }; return elements.get(id) }
  const button = element(), footer = element(), body = element()
  const context = vm.createContext({
    URLSearchParams, URL, AbortController, JSON, Number, Set, Error,
    location: { search: query || (control ? '?control=1&token=private-test' : '?token=private-test'), href: 'http://localhost/' },
    navigator: { language: 'en' }, history: { replaceState() {} },
    localStorage: { getItem(key) { return stored.get(key) || null }, setItem(key, value) { stored.set(key, value) } },
    document: { getElementById: el, body, documentElement: { lang: 'en', style: { setProperty() {} } },
      querySelector() { return footer }, querySelectorAll(selector) { return selector === '#controls button' ? [button] : [] }, createElement: element },
    Option: function Option(text, value) { return { text, value } },
    performance: { now: () => now },
    setTimeout(callback, delay) { const id = nextTimer++; timers.set(id, { callback, delay }); return id },
    clearTimeout(id) { timers.delete(id) },
    fetch: (...args) => fetchImpl(...args)
  })
  vm.runInContext(script, context)
  if (control) vm.runInContext("applyAccess({canControl:true,role:'companion'})", context)
  return {
    context, elements, body, button, timers,
    setFetch(value) { fetchImpl = value },
    advance(value) { now = value },
    run(source) { return vm.runInContext(source, context) },
    deadline() { return [...timers.values()].find(timer => timer.delay === 1800) },
    get(id) { return el(id) }
  }
}
function feedback(publishedAt = 10) {
  return { timecode: '01:00:00:00', publishedAt, switcherConnected: true, switcherStatus: 'Connected',
    sources: [{ id: 1, name: 'Camera One', operator: 'Operator', routesUsed: ['M/E 1 Program'] }],
    setlist: [], cues: [], markers: [], automation: 'Armed', clock: 'Internal', rehearsal: false }
}
const response = data => ({ ok: true, status: 200, json: async () => data })
async function settle() { await Promise.resolve(); await Promise.resolve(); await Promise.resolve() }

;(async () => {
  let passed = 0
  async function test(name, body) {
    await body(); passed++; console.log('PASS ' + name)
  }
  await test('request deadline remains active while a successful response body is stalled', async () => {
    const page = harness()
    page.setFetch(async (_path, options) => ({ ok: true, status: 200,
      json: () => new Promise((_resolve, reject) => options.signal.addEventListener('abort', () => reject(new Error('Aborted body')), { once: true })) }))
    const pending = page.run("request('/api/state')")
    await settle()
    assert.ok(page.deadline(), 'Body consumption must retain the deadline after headers arrive')
    page.deadline().callback()
    await assert.rejects(pending, /Aborted body/)
    assert.equal(page.deadline(), undefined)
  })
  await test('successful JSON body consumption clears the request deadline', async () => {
    const page = harness()
    page.setFetch(async () => response(feedback()))
    const result = await page.run("request('/api/state')")
    assert.equal(result.data.publishedAt, 10)
    assert.equal(page.deadline(), undefined)
  })
  await test('control query cannot promote a read-only monitor', async () => {
    const page = harness({ query: '?control=1&token=private-test' })
    page.setFetch(async () => response({ ...feedback(), access: { role: 'director', canControl: false } }))
    await page.run('poll()')
    assert.equal(page.get('controls').style.display, 'none')
    let dispatched = false
    page.setFetch(async () => { dispatched = true; return response({ accepted: true }) })
    await page.run("command({action:'arm'})")
    assert.equal(dispatched, false)
  })
  await test('server camera scope overrides all-camera URL and disables scope controls', async () => {
    const page = harness({ query: '?control=1&view=all&camera=2&token=private-test' })
    page.setFetch(async () => response({ ...feedback(), monitorViews: { operatorScope: 'allCameras' }, access: { role: 'operatorMonitor', canControl: false, cameraID: 1 } }))
    await page.run('poll()')
    assert.equal(page.run('allCameras()'), false)
    assert.equal(page.get('operator-scope').disabled, true)
    assert.equal(page.get('camera').disabled, true)
    assert.equal(page.get('camera').value, '1')
    assert.equal(page.get('controls').style.display, 'none')
  })
  await test('fresh feedback renders timecode and confirmed camera tally', async () => {
    const page = harness()
    page.setFetch(async () => response(feedback()))
    await page.run('poll()')
    assert.equal(page.get('tc').textContent, '01:00:00:00')
    assert.equal(page.get('camera-outputs').children[0].textContent, 'M/E 1 Program')
    assert.equal(page.body.classList.contains('stale'), false)
  })
  await test('song description is plain text and follows current song feedback', async () => {
    const page = harness()
    const first = { ...feedback(), scene: 'First', sceneDescription: '<script>do not execute</script>\nChorus', sceneColor: '#B199E9' }
    page.setFetch(async () => response(first)); await page.run('poll()')
    assert.equal(page.get('song-description').textContent, first.sceneDescription)
    assert.equal(page.get('song-description').hidden, false)
    assert.equal(page.get('show').style.borderLeft, '5px solid #B199E9')
    page.setFetch(async () => response({ ...feedback(11), scene: 'Second' })); await page.run('poll()')
    assert.equal(page.get('song-description').textContent, '')
    assert.equal(page.get('song-description').hidden, true)
  })
  await test('native project setting can hide song description on tablet', async () => {
    const page = harness()
    page.setFetch(async () => response({ ...feedback(), sceneDescription: 'Hidden instructions', monitorViews: { showSongDescription: false } }))
    await page.run('poll()')
    assert.equal(page.get('song-description').hidden, true)
    assert.equal(page.get('song-description').textContent, 'Hidden instructions')
  })
  await test('song color permits only a plain RGB label and clears invalid styles', async () => {
    const page = harness()
    page.setFetch(async () => response({ ...feedback(), sceneColor: '#74B4EE; background:red' }))
    await page.run('poll()')
    assert.equal(page.get('show').style.borderLeft, '')
  })
  await test('unchanged published snapshots become stale after two monotonic seconds', async () => {
    const page = harness()
    page.setFetch(async () => response(feedback()))
    await page.run('poll()')
    page.advance(2201)
    await page.run('poll()')
    assert.equal(page.body.classList.contains('stale'), true)
    assert.equal(page.get('camera-outputs').children.length, 0)
    assert.match(page.get('status').textContent, /State updates stopped/)
  })
  await test('camera changes after connection loss cannot resurrect an old tally', async () => {
    const page = harness()
    page.setFetch(async () => response(feedback()))
    await page.run('poll()')
    page.setFetch(async () => { throw new Error('Cable disconnected') })
    await page.run('poll()')
    page.get('camera').onchange()
    assert.equal(page.get('camera-outputs').children.length, 0)
    assert.equal(page.body.classList.contains('stale'), true)
  })
  await test('language changes preserve connection-loss status and clear unverified outputs', async () => {
    const page = harness()
    page.setFetch(async () => response(feedback()))
    await page.run('poll()')
    page.setFetch(async () => { throw new Error('Cable disconnected') })
    await page.run('poll()')
    page.run("setLanguage('pl')")
    assert.match(page.get('status').textContent, /UTRACONO POŁĄCZENIE/)
    assert.equal(page.get('status').hidden, false)
    assert.equal(page.get('camera-outputs').children.length, 0)
  })
  await test('advancing publication restores the view after a stale connection', async () => {
    const page = harness()
    page.setFetch(async () => response(feedback()))
    await page.run('poll()')
    page.advance(2201); await page.run('poll()')
    page.setFetch(async () => response(feedback(11)))
    await page.run('poll()')
    assert.equal(page.body.classList.contains('stale'), false)
    assert.equal(page.get('camera-outputs').children[0].textContent, 'M/E 1 Program')
  })
  await test('tablet and Mac wall-clock differences do not invalidate live publications', async () => {
    const page = harness()
    page.setFetch(async () => response(feedback(1)))
    page.advance(900_000); await page.run('poll()')
    page.setFetch(async () => response(feedback(9_999_999_999)))
    page.advance(900_500); await page.run('poll()')
    assert.equal(page.body.classList.contains('stale'), false)
    assert.equal(page.get('camera-outputs').children.length, 1)
  })
  await test('malformed publication identity fails closed instead of showing live tally', async () => {
    const page = harness()
    page.setFetch(async () => response(feedback(NaN)))
    await page.run('poll()')
    assert.equal(page.body.classList.contains('stale'), true)
    assert.equal(page.get('camera-outputs').children.length, 0)
  })
  await test('stalled poll body declares a lost connection and schedules another poll', async () => {
    const page = harness()
    page.setFetch(async () => response(feedback()))
    await page.run('poll()')
    page.setFetch(async (_path, options) => ({ ok: true, status: 200,
      json: () => new Promise((_resolve, reject) => options.signal.addEventListener('abort', () => reject(new Error('Aborted body')), { once: true })) }))
    const pending = page.run('poll()')
    await settle(); page.deadline().callback(); await pending
    assert.equal(page.body.classList.contains('stale'), true)
    assert.equal(page.get('camera-outputs').children.length, 0)
    assert.ok([...page.timers.values()].some(timer => timer.delay === 200))
  })
  await test('a stalled command body releases the sending lock and controls', async () => {
    const page = harness({ control: true })
    page.setFetch(async (_path, options) => ({ ok: true, status: 202,
      json: () => new Promise((_resolve, reject) => options.signal.addEventListener('abort', () => reject(new Error('Aborted body')), { once: true })) }))
    const pending = page.run("command({action:'arm'})")
    await settle()
    assert.equal(page.button.disabled, true)
    page.deadline().callback(); await pending
    assert.equal(page.button.disabled, false)
    assert.equal(page.run('sending'), false)
    assert.match(page.get('command-status').textContent, /Command rejected/)
  })
  await test('successful commands retain feedback ownership and clear their deadline', async () => {
    const page = harness({ control: true })
    page.setFetch(async () => response({ accepted: true }))
    await page.run("command({action:'arm'})")
    assert.equal(page.get('command-status').textContent, 'Command accepted')
    assert.equal(page.button.disabled, false)
    assert.equal(page.deadline(), undefined)
    assert.equal(page.run('stateIsFresh'), false, 'Command acceptance cannot assert a live tally')
  })
  await test('project monitor configuration reorders and hides actual tablet sections', async () => {
    const page = harness(), state = feedback()
    state.monitorViews = { operatorSections: ['cues', 'timecode', 'camera', 'song', 'outputs', 'markers', 'technicalStatus'], hiddenOperatorSections: ['outputs', 'markers', 'technicalStatus'] }
    page.setFetch(async () => response(state)); await page.run('poll()')
    assert.equal(page.get('monitor-sections').children[0].id, 'operator-section-cues')
    assert.equal(page.get('operator-section-outputs').hidden, true)
    assert.equal(page.get('operator-section-timecode').hidden, false)
  })
  await test('all-camera project preset retains cues across cameras and route filtering', async () => {
    const page = harness(), state = feedback()
    state.monitorViews = { operatorScope: 'allCameras' }
    state.sources.push({ id: 2, name: 'Camera Two', routesUsed: ['AUX 3'] })
    state.cues = [{ camera: 1, route: 'Program', title: 'One', source: 'Camera One' }, { camera: 2, route: 'AUX 3', title: 'Two', source: 'Camera Two' }]
    page.setFetch(async () => response(state)); await page.run('poll()')
    assert.equal(page.get('cards').children.length, 2)
    assert.equal(page.get('camera').disabled, true)
    assert.equal(page.get('route').children.length, 3)
    assert.equal(page.get('cards').children[1].children.find(child => child.className === 'cue-camera').textContent, 'CAM 2 · Camera Two')
  })
  await test('explicit all-camera URL works while default remains camera specific', async () => {
    const page = harness({ query: '?camera=0' }), state = feedback()
    state.cues = [{ camera: 1, route: 'Program' }, { camera: 2, route: 'Preview' }]
    page.setFetch(async () => response(state)); await page.run('poll()')
    assert.equal(page.run('allCameras()'), true)
    assert.equal(page.get('cards').children.length, 2)
    assert.equal(harness().run('allCameras()'), false)
  })
  await test('camera URL can explicitly override an all-camera project preset', async () => {
    const page = harness({ query: '?view=camera&camera=1' }), state = feedback()
    state.monitorViews = { operatorScope: 'allCameras' }
    state.cues = [{ camera: 1, route: 'Program' }, { camera: 2, route: 'Preview' }]
    page.setFetch(async () => response(state)); await page.run('poll()')
    assert.equal(page.run('allCameras()'), false)
    assert.equal(page.get('cards').children.length, 1)
  })
  await test('every cue card field follows the project monitor settings', async () => {
    const page = harness(), state = feedback()
    state.monitorViews = { operatorScope: 'allCameras', showCueTitle: false, showCueNotes: false, showCueRoute: false, showCueStartTimecode: false, showCueCountdown: false, showCueProgress: false }
    state.cues = [{ camera: 1, route: 'Program', title: 'HIDDEN TITLE', notes: 'HIDDEN NOTES', start: 'HIDDEN START', source: 'Camera One' }]
    page.setFetch(async () => response(state)); await page.run('poll()')
    assert.equal(page.get('cards').children[0].children.length, 1)
    assert.equal(page.get('cards').children[0].children[0].textContent, 'CAM 1 · Camera One')
  })
  await test('configured cue limit replaces the former fixed sixteen-card truncation', async () => {
    const page = harness(), state = feedback()
    state.monitorViews = { operatorScope: 'allCameras', cueLimit: 80 }
    state.cues = Array.from({ length: 90 }, (_, index) => ({ camera: index % 2 + 1, title: 'Cue ' + index }))
    page.setFetch(async () => response(state)); await page.run('poll()')
    assert.equal(page.get('cards').children.length, 80)
  })
  await test('all-camera mode cannot resurrect tally after stale state even with hidden status sections', async () => {
    const page = harness(), state = feedback()
    state.monitorViews = { operatorScope: 'allCameras', hiddenOperatorSections: ['technicalStatus', 'outputs'] }
    page.setFetch(async () => response(state)); await page.run('poll()')
    page.advance(2201); await page.run('poll()')
    page.run("scopeOverride='allCameras';render(state)")
    assert.equal(page.get('camera-outputs').children.length, 0)
    assert.equal(page.get('status').hidden, false)
    assert.equal(page.body.classList.contains('stale'), true)
  })
  await test('unknown section names are ignored and cannot create arbitrary DOM nodes', async () => {
    const page = harness(), state = feedback()
    state.monitorViews = { operatorSections: ['cues', 'future-section', 'cues'], hiddenOperatorSections: [] }
    page.setFetch(async () => response(state)); await page.run('poll()')
    assert.equal(page.get('monitor-sections').children.length, 7)
    assert.equal(page.get('monitor-sections').children[0].id, 'operator-section-cues')
    assert.equal(page.elements.has('operator-section-future-section'), false)
  })
  await test('operator progress fills toward the cue, pauses and follows reverse speed', async () => {
    const page=harness();let state={...feedback(),running:true,playbackSpeed:1,cues:[{id:'p',camera:1,remaining:10,active:false}],monitorViews:{cueProgressWindowSeconds:20}};
    page.setFetch(async()=>response(state));await page.run('poll()');
    assert.equal(page.run('cueProgressBars.length'),1);
    assert.equal(page.run('cueProgressBars[0].bar.getAttribute("aria-valuenow")'),'50');
    page.advance(500);page.run('updateCueProgress()');
    assert.equal(page.run('cueProgressBars[0].bar.getAttribute("aria-valuenow")'),'53');
    state={...state,publishedAt:11,running:false,cues:[{id:'p',camera:1,remaining:9.5,active:false}]};
    await page.run('poll()');page.advance(1500);page.run('updateCueProgress()');
    assert.equal(page.run('cueProgressBars[0].bar.getAttribute("aria-valuenow")'),'53');
    state={...state,publishedAt:12,running:true,playbackSpeed:-2,cues:[{id:'p',camera:1,remaining:10,active:false}]};
    await page.run('poll()');page.advance(2000);page.run('updateCueProgress()');
    assert.equal(page.run('cueProgressBars[0].bar.getAttribute("aria-valuenow")'),'45');
  });
  await test('operator progress visibility and connection loss preserve honest display', async () => {
    const page=harness();let state={...feedback(),running:true,cues:[{id:'a',camera:1,remaining:0,active:true}]};
    page.setFetch(async()=>response(state));await page.run('poll()');
    assert.equal(page.run('cueProgressBars[0].bar.getAttribute("aria-valuenow")'),'100');
    page.run('stateIsFresh=false;showUnavailableState()');
    assert.equal(page.run('progressAnimation'),null);
    state={...state,publishedAt:11,monitorViews:{showCueProgress:false}};
    await page.run('poll()');assert.equal(page.run('cueProgressBars.length'),0);
    assert.equal(page.run('cueProgressFraction(Infinity,15,false)'),0);
    assert.equal(page.run('cueProgressFraction(200,15,false)'),0);
  });
  console.log('Operator network regressions: ' + passed + ' passed, 0 failed')
})().catch(error => { console.error(error); process.exitCode = 1 })
