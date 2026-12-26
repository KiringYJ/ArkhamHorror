// Audit the same card data and corrections the web client ships.
import { createHash } from 'node:crypto'
import { mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { parseArgs } from 'node:util'
import { auditPlayText, scopes } from './zh-tw-play.mjs'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const fields = ['name', 'text', 'back_text', 'customization_text', 'subname',
  'traits', 'back_traits', 'back_name', 'flavor', 'back_flavor', 'pack_name']
const main = new Set(['text', 'back_text', 'customization_text'])
const descriptions = new Set(['flavor', 'back_flavor', 'subname', 'traits', 'back_traits', 'back_name'])
const identity = ['pack_code', 'position', 'duplicate_of_code', 'alternate_of_code', 'type_code']
const dig = bytes => createHash('sha256').update(bytes).digest('hex')
const read = file => JSON.parse(readFileSync(file, 'utf8'))
const equal = (a, b) => (a ?? null) === (b ?? null)
const hasHan = s => typeof s === 'string' && /\p{Script=Han}/u.test(s)
function isSymbolic(code, field, source, value) {
  if (!source || !value) return false
  if (/^[\p{P}\s]+$/u.test(source) && /^[\p{P}\s]+$/u.test(value)) return true
  if (field !== 'flavor') return false
  // The alphabet on Eixodolon's Note and the rune inscriptions are puzzles.
  return (code === '70039' || /^(?:\[tdc_rune_[a-z]\]|[\s·])+$/u.test(source)) &&
    source.replaceAll(/\s/g, '') === value.replaceAll(/\s/g, '')
}
const safeId = s => typeof s === 'string' && /^[0-9A-Za-z_:-]+$/.test(s)
  && !['constructor','prototype','__proto__'].includes(s)
export function editionHash(c) {
  return dig(JSON.stringify([c.code, ...identity.map(k => c[k]), c.xp, ...fields.map(k => c[k])]))
}
function unique(rows, file) {
  const result = new Map()
  for (const c of rows) {
    if (!safeId(c.code) || result.has(c.code)) throw Error(file + ': invalid or duplicate code ' + c.code)
    result.set(c.code, c)
  }
  return result
}
// The app renders card text as HTML. Permit only the small static typography
// vocabulary. Block attributes, URLs in tags and executable markup.
function safeText(text) {
  return typeof text === 'string' && text.trim() && text.length < 64000 &&
    !/[<>]/.test(text.replace(/<span class='tsk-glyphs'>|<\/span>|<\/?(?:b|i|u|cite|blockquote|strong|em|p|hr|br|h[1-6])\s*\/?>/gi, ''))
}
function contributionIndex(list, raw) {
  const contributions = unique(list, 'card contributions')
  for (const [code, entry] of contributions) {
    const card = raw.get(code)
    if (entry.kind !== 'contributor' || typeof entry.reference !== 'string' || !entry.reference.trim()) {
      throw Error('Missing source classification or reference: ' + code)
    }
    if (!card || entry.edition !== editionHash(card)) throw Error('Card edition changed: ' + code)
    for (const [field, text] of Object.entries(entry.fields)) {
      if (!fields.includes(field) || !hasHan(text) || !safeText(text)) {
        throw Error('Invalid contribution field: ' + code + '/' + field)
      }
    }
  }
  return contributions
}

// Compare coverage only. External prose never enters the build or the report.
export function compareCoverage(english, rows, comparison) {
  const candidates = unique(comparison, 'comparison')
  const mismatches = [], gaps = []
  for (const [i, card] of english.entries()) {
    const other = candidates.get(card.code)
    if (!other) continue
    if (other.real_name !== card.name ||
        [...identity, 'xp', 'double_sided'].some(k => !equal(card[k], other[k]))) {
      mismatches.push(card.code)
      continue
    }
    const missing = ['name', 'text', 'back_text', 'customization_text'].filter(f =>
      card[f] && rows[i].fields[f] === 'missing' && hasHan(other[f]))
    if (missing.length) gaps.push({ code: card.code, fields: missing })
  }
  return { mismatches, gaps }
}

export function analyze(english, chinese, bundled = []) {
  const raw = unique(english, 'cards_en'), old = unique(chinese, 'cards_zh')
  if (raw.size !== old.size || raw.size === 0) throw Error('English/zh card sets differ')
  const defaults = contributionIndex(bundled, raw)
  const rows = []
  const counters = {names:{}, rules:{}, descriptions:{}, byPack:{}}
  const count = (where,k) => { where[k] = (where[k] ?? 0) + 1 }
  for (const [code,c] of raw) {
    const z = old.get(code)
    if (!z || [...identity,'xp'].some(k => !equal(c[k],z[k])) || (z.real_name && z.real_name !== c.name)) {
      throw Error('Local English/zh identity mismatch: ' + code)
    }
    const fallback = defaults.get(code)
    const record = {code, pack:c.pack_code, position:c.position, edition:editionHash(c),
      reprintOf:c.duplicate_of_code ?? null, alternateOf:c.alternate_of_code ?? null, fields:{}}
    for (const f of fields) {
      const prior = z[f]
      // A bundled subtitle can be separate even when the export folds it into the name.
      if (f !== 'name' && !c[f] && !prior && !fallback?.fields[f]) continue
      let kind = hasHan(prior) ? 'repo-zh-unverified' : 'missing'
      if (descriptions.has(f) && isSymbolic(code, f, c[f], prior)) kind = 'symbolic'
      if (fallback?.replaceIfContains && prior?.includes(fallback.replaceIfContains)) kind = 'missing'
      if (kind === 'missing' && fallback?.fields[f]) {
        kind = 'zh-tw-contributor'
        record.bundledReference = fallback.reference
        if (fallback.descriptionSources?.[f]) {
          (record.descriptionSources ??= {})[f] = fallback.descriptionSources[f]
        }
      }
      record.fields[f] = kind
      if (f === 'name') {
        count(counters.names, kind)
        const p = counters.byPack[c.pack_code] ??= {}
        count(p,kind)
      }
      if (main.has(f) && c[f]) count(counters.rules,kind)
      if (descriptions.has(f) && (c[f] || fallback?.fields[f])) count(counters.descriptions,kind)
    }
    rows.push(record)
  }
  return {total:raw.size, counters, rows}
}

function atomic(path, data) {
  mkdirSync(dirname(path), {recursive:true})
  const temp = path + '.' + process.pid + '.tmp'
  writeFileSync(temp, data, {flag:'wx'})
  renameSync(temp, path)
}

// Scope the first playable release by printed set number. Check each face
// with rules in the English source. Subtitles and flavor stay in the audit.
export function checkPrimary(report) {
  if (!report.play) throw Error('Missing gameplay coverage report')
  const priority = report.rows.filter(row => /^0[1-5]/.test(row.code))
  for (const prefix of ['01','02','03','04','05']) {
    if (!priority.some(row => row.code.startsWith(prefix))) throw Error('Missing card set ' + prefix)
  }
  const gaps = priority.filter(row => ['name', ...main].some(key => row.fields[key] === 'missing'))
  if (gaps.length) throw Error('Missing priority names or rules: ' + gaps.map(row => row.code).join(', '))
  for (const area of ['ui', ...scopes.slice(0,5)]) {
    const count = report.play.counts[area]
    if (!count?.source || count.missing) throw Error('Missing priority messages in ' + area)
  }
}

function cli() {
  const {values:v} = parseArgs({options:{
    report:{type:'string'}, 'fail-on-missing':{type:'boolean'},
    'check-primary':{type:'boolean'}, 'compare-zh':{type:'string'},
  }})
  const files = ['cards_en.json','cards_zh.json'].map(p=>join(root,'public',p))
  const english = read(files[0])
  const bundled = join(root,'src/locales/zh-tw-cards.json')
  const report = analyze(english, read(files[1]), read(bundled))
  report.play = auditPlayText(root)
  report.sources = {english:dig(readFileSync(files[0])), zh:dig(readFileSync(files[1])), bundled:dig(readFileSync(bundled))}
  if (v['compare-zh']) {
    const bytes = readFileSync(v['compare-zh'])
    report.comparison = {sha256:dig(bytes), ...compareCoverage(english,report.rows,JSON.parse(bytes.toString('utf8')))}
    console.log(JSON.stringify({comparison:report.comparison.sha256, gaps:report.comparison.gaps.length,
      mismatches:report.comparison.mismatches.length}))
  }
  if (v.report) {
    const filename = resolve(v.report)
    const protectedDirs = ['public','src','scripts'].map(p=>resolve(root,p))
    if (protectedDirs.some(p => filename.startsWith(join(p,'/'))) ||
        (v['compare-zh'] && filename === resolve(v['compare-zh']))) throw Error('Unsafe report path')
    atomic(filename,JSON.stringify(report,null,2)+'\n')
  }
  const {names, rules, descriptions:details} = report.counters
  console.log(JSON.stringify({total:report.total, names, rules, descriptions:details,
    missingMessages:report.play.gaps.length, simplifiedWarnings:report.play.simplifiedWarnings.length}))
  if (v['fail-on-missing'] && (names.missing || rules.missing || details.missing)) throw Error('Untranslated cards remain')
  if (v['check-primary']) checkPrimary(report)
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) cli()
