import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

// Accept only the synthetic TestImport JSONL or rawQuestion from the
// campaign bot. Do not treat $amount identifiers or raw card data as labels.
export function wireRows(value, parseInput, rows) {
  if (!value || typeof value !== 'object') return
  function token(text) {
    if (typeof text !== 'string' || !text.startsWith('$')) return
    const { key, params } = parseInput(text)
    rows.push({ key, vars: params, entry: false })
  }
  if (value.tag === 'I18nEntry' || value.tag === 'HeaderEntry') {
    rows.push({ key: value.key, vars: value.variables ?? {}, entry: value.tag === 'I18nEntry' })
  }
  if (value.tag?.endsWith?.('Label') || value.tag === 'Done' || value.tag === 'ChooseAmounts') token(value.label)
  if (value.tag === 'DropDown') {
    for (const [label] of value.options) token(label)
    return
  }
  if (value.tag === 'ImportantToScenario') token(value.contents)
  if (value.tag === 'AdditionalActions') token(value.contents[0])
  token(value.tooltip)
  if (Array.isArray(value.body)) token(value.title)
  if (value.tag === 'LogI18n') {
    const [key, parts] = value.contents
    rows.push({ key, parts, entry: false })
  }
  if (value.sourceName && value.amount != null) token(value.sourceName)
  // Messages parked behind a choice are not displayed until it is picked.
  // Inspect the label itself but wait for the next engine output for its effects.
  for (const [field, child] of Object.entries(value)) {
    if (['messages', 'before', 'continuation'].includes(field)) continue
    wireRows(child, parseInput, rows)
  }
}

export function coverage(targets, observed) {
  const id = ({ key, variant }) => (variant ? 'olausWormius:' : '') + key
  const wanted = [...new Set(targets.map(id))].sort()
  const seen = new Set(observed.map(id))
  return {
    covered: wanted.filter(key => seen.has(key)),
    missing: wanted.filter(key => !seen.has(key)),
  }
}

export function readTrace(path, parseInput) {
  const observed = []
  for (const line of readFileSync(path, 'utf8').split(/\r?\n/)) {
    if (!line.trim()) continue
    const q = JSON.parse(line)
    const batch = []
    wireRows(q.i18nReplay ? q.output : q.rawQuestion ?? q, parseInput, batch)
    for (const row of batch) observed.push({ ...row, variant: q.i18nReplay === 'olausWormius' })
  }
  assert.ok(observed.length > 0, 'No messages in the supplied trace')
  return observed
}
