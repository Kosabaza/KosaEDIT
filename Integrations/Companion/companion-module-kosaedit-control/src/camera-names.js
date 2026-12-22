// Mapping values are expanded separately so quotes in an ATEM input label
// cannot corrupt the JSON structure or change a camera's stable ID.
function cameraNameMapping(json) {
  let object
  try { object = JSON.parse(String(json || '{}')) } catch { throw new Error('Camera-name mapping must be a JSON object: {"1":"$(atem:input_1_name)"}') }
  if (!object || typeof object !== 'object' || Array.isArray(object)) throw new Error('Camera-name mapping must be an object keyed by KosaEdit camera ID')
  const entries = Object.entries(object)
  if (entries.length > 40) throw new Error('Camera-name mapping supports up to 40 cameras')
  return entries.map(([key, name]) => {
    const sourceID = Number(key)
    if (!/^[1-9][0-9]*$/.test(key) || !Number.isInteger(sourceID) || sourceID > 2147483647 || typeof name !== 'string' || name.length > 2048) throw new Error('Each mapping key must be a positive camera ID and its value a name or Companion variable')
    return { sourceID, expression: name }
  }).sort((a, b) => a.sourceID - b.sourceID)
}
async function resolveCameraNames(mapping, parseVariables) {
  if (!mapping.length) throw new Error('Configure the camera-name mapping on the KosaEdit connection first')
  const result = []
  for (const { sourceID, expression } of mapping) {
    const name = String(await parseVariables(expression)).trim()
    if (!name || [...name].length > 256 || /[\x00-\x1f\x7f-\x9f\u2028\u2029]/.test(name) || /\$\([^)]+\)/.test(name)) throw new Error(`Camera ${sourceID}: Companion variable is unavailable or the name is invalid`)
    result.push({ sourceID, name })
  }
  return result
}
module.exports = { cameraNameMapping, resolveCameraNames }
