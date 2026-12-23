// Offline by design. This command never fetches text or changes existing cards.
// Point --data at a separate checkout of Kamalisk/arkhamdb-json-data.
import { createHash } from 'node:crypto'
import { mkdirSync, readFileSync, readdirSync, renameSync, writeFileSync, existsSync } from 'node:fs'
import { dirname, join, relative, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { fillPlayText, scopes } from './zh-tw-play.mjs'
import { parseArgs } from 'node:util'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const fields = ['name', 'text', 'back_text', 'customization_text', 'subname',
  'traits', 'back_traits', 'back_name', 'flavor', 'back_flavor', 'pack_name']
const main = new Set(['text', 'back_text', 'customization_text'])
const descriptions = new Set(['flavor', 'back_flavor', 'subname', 'traits', 'back_traits', 'back_name'])
const identity = ['pack_code', 'position', 'duplicate_of_code', 'alternate_of_code', 'type_code']
const dig = bytes => createHash('sha256').update(bytes).digest('hex')
const read = file => JSON.parse(readFileSync(file, 'utf8'))
const clean = s => s.replaceAll('\r\n', '\n')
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
// Byte-identical to the five files merged in PR 1943 after LF normalization.
// Attribution is a statement by the transcriber, NOT a publisher grant.
const decks = {
  and: 'c4bea6f67030d89d0250f840e5417e76e8164015e640018cf30a4f0619a6f8e7',
  car: '4dae377781327ff55c7a67a4e5d4cb872180b5df35c661b0542f07a601993fb7',
  mar: '81b38d18bb65e30cbaf64cdbc1f8c97303867f1c86300e5f321fa381e0e6154d',
  mig: '1a613618e67c016fe082e1f16fd231a6f87b3e650cad534860779c3cb6106196',
  tom: '4e6b19be586efab9a7a43f1162eba70486a2da1a57d5742dc53e2d7b82a75380',
}
const packsHash = '79a32376ef142bb0b83b93999b15b723367185883488aac014d3d7d00606328c'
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
function jsonPaths(dir) {
  return readdirSync(dir, {withFileTypes:true}).flatMap(entry => {
    const path = join(dir, entry.name)
    if (entry.isDirectory()) return jsonPaths(path)
    return entry.isFile() && path.endsWith('.json') ? [path] : []
  }).sort()
}

export function readDatabase(db) {
  const hashes = {}, versions = new Map(), translations = new Map()
  function open(path) {
    const s = clean(readFileSync(join(db, path), 'utf8'))
    hashes[path] = dig(s)
    return JSON.parse(s)
  }
  for (const path of jsonPaths(join(db, 'pack'))) {
    const file = relative(db, path).replaceAll('\\', '/')
    for (const c of open(file)) {
      if (!safeId(c.code) || versions.has(c.code)) throw Error('Ambiguous English ID in ' + file)
      versions.set(c.code, {file, c})
    }
  }
  for (const path of jsonPaths(join(db, 'translations/zh/pack'))) {
    const file = relative(db, path).replaceAll('\\', '/')
    for (const c of open(file)) {
      if (!safeId(c.code)) throw Error('Invalid ID in ' + file)
      if (!translations.has(c.code)) translations.set(c.code, [])
      translations.get(c.code).push({file, c})
    }
  }
  const packs = unique(open('translations/zh/packs.json'), 'packs')
  const attested = Object.keys(decks).filter(pack =>
    hashes['translations/zh/pack/investigator_decks_ch2/' + pack + '.json'] === decks[pack])
  return {versions, translations, packs, hashes, attested}
}

function selectSource(card, db, warnings) {
  if (!db) return {}
  const code = card.code
  const origin = db.versions.get(code)
  const candidates = db.translations.get(code) ?? []
  const reject = reason => { warnings.push({code, reason}); return {} }
  if (!origin) return reject('missing-external-edition')
  const c = origin.c
  const check = {pack_code:c.pack_code, position:c.position, duplicate_of_code:c.duplicate_of,
    alternate_of_code:c.alternate_of}
  for (const [key,v] of Object.entries(check)) if (!equal(card[key],v)) return reject('version:' + key)
  for (const key of ['type_code','xp','name']) {
    if (c[key] != null && !equal(card[key],c[key])) return reject('version:' + key)
  }
  if (candidates.length > 1) {
    const conflict = candidates.some(d => fields.some(f => !equal(d.c[f],candidates[0].c[f])))
    warnings.push({code,reason:conflict ? 'conflicting-translations' : 'duplicate-equivalent',
      paths:candidates.map(d => d.file)})
    if (conflict) return {}
  }
  const exact = candidates.find(d => d.file === 'translations/zh/' + origin.file)
  if (!exact) return candidates.length ? reject('wrong-pack-path') : {}
  const pack = card.pack_code
  const attested = db.attested.includes(pack) &&
    exact.file === 'translations/zh/pack/investigator_decks_ch2/' + pack + '.json'
  if (Object.hasOwn(decks,pack) && !attested) return reject('review-updated-1943')
  return { row: {...exact.c, pack_name:db.packs.get(pack)?.name}, path:exact.file, attested }
}

// The app renders card text as HTML. Permit only the small static typography
// vocabulary. Block attributes, URLs in tags and executable markup.
function safeText(text) {
  return typeof text === 'string' && text.trim() && text.length < 64000 &&
    !/[<>]/.test(text.replace(/<span class='tsk-glyphs'>|<\/span>|<\/?(?:b|i|u|cite|blockquote|strong|em|p|hr|br|h[1-6])\s*\/?>/gi, ''))
}
const placeholders = text => JSON.stringify((text.match(/\{[\w$]+\}/g) ?? []).sort())
function reviewed(x) {
  if (!['official-reviewed','community-reviewed','contributor'].includes(x.kind) ||
      typeof x.reference !== 'string' || !x.reference.trim()) throw Error('Missing source classification or reference')
}
function reviewIndex(list, raw) {
  const m = unique(list, 'review')
  for (const [code,r] of m) {
    const c = raw.get(code)
    reviewed(r)
    if (!c || r.edition !== editionHash(c)) throw Error('Review edition changed: ' + code)
    for (const [f,s] of Object.entries(r.fields)) {
      if (!fields.includes(f) || !hasHan(s) || !safeText(s)) throw Error('Invalid review field: ' + code + '/' + f)
    }
  }
  return m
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

export function analyze(english, chinese, db, reviews = [], bundled = []) {
  const raw = unique(english, 'cards_en'), old = unique(chinese, 'cards_zh')
  if (raw.size !== old.size || raw.size === 0) throw Error('English/zh card sets differ')
  const edits = reviewIndex(reviews, raw)
  const defaults = reviewIndex(bundled, raw)
  const cards = {}, rows = [], warnings = []
  const counters = {names:{}, rules:{}, descriptions:{}, byPack:{}, pr1943:0, changes:0}
  const count = (where,k) => { where[k] = (where[k] ?? 0) + 1 }
  for (const [code,c] of raw) {
    const z = old.get(code)
    if (!z || [...identity,'xp'].some(k => !equal(c[k],z[k])) || (z.real_name && z.real_name !== c.name)) {
      throw Error('Local English/zh identity mismatch: ' + code)
    }
    const {row, path, attested} = selectSource(c,db,warnings)
    const review = edits.get(code)
    const fallback = defaults.get(code)
    const record = {code, pack:c.pack_code, position:c.position, edition:editionHash(c),
      reprintOf:c.duplicate_of_code ?? null, alternateOf:c.alternate_of_code ?? null,
      path, reference:review?.reference, fields:{}, differs:[]}
    if (attested) counters.pr1943++
    for (const f of fields) {
      const prior = z[f], value = row?.[f], manual = review?.fields?.[f]
      if (f !== 'name' && !c[f] && !prior && !value && !manual) continue
      let text = prior, kind = hasHan(prior) ? 'repo-zh-unverified' : 'missing'
      if (descriptions.has(f) && isSymbolic(code, f, c[f], prior)) kind = 'symbolic'
      if (fallback?.replaceIfContains && prior?.includes(fallback.replaceIfContains)) kind = 'missing'
      // Reject only the reviewed, stale wording. A corrected edition can
      // become the preferred translation without removing a code-wide ban.
      if (f === 'text' && fallback?.excludedTextSha256 && hasHan(value) &&
          dig(value) === fallback.excludedTextSha256) {
        record.excludedTextSha256 = fallback.excludedTextSha256
      } else if (hasHan(value) && !(fallback?.replaceIfContains && value.includes(fallback.replaceIfContains))) {
        const print = attested && (f !== 'pack_name' || db.hashes['translations/zh/packs.json'] === packsHash)
        if (hasHan(prior) && prior !== value) record.differs.push(f)
        if (print || kind === 'missing') {
          if (safeText(value)) {
            text = value
            kind = print ? 'print-transcription-1943' : 'db-zh-community'
          } else warnings.push({code, reason:'unsupported-markup', field:f})
        }
      }
      // The reviewed, single-sided 06132 export puts its translated front
      // in back_text. A change to either side requires a new human check.
      if (code === '06132' && f === 'text' && kind === 'missing' && !z.double_sided &&
          z.pack_code === 'sfk' && z.position === 132 &&
          dig(z.text ?? '') === 'cd5600794d768ad8098d7bf80509d57148c06d5294d633763f5460f48161af65' &&
          dig(z.back_text ?? '') === '23976b0d6fff822eeacf39a231c675dc9569b92388bde597dde6b2e5eca8324c') {
        text = z.back_text
        kind = 'repo-zh-face-reviewed'
      }
      if (manual) {
        if (review.kind !== 'official-reviewed' && kind !== 'missing' && text !== manual) {
          throw Error('A new translation conflicts with a saved supplement: ' + code + '/' + f)
        }
        if (review.kind === 'official-reviewed' || kind === 'missing') {
          text = manual
          kind = review.kind
        }
      }
      if (kind === 'missing' && fallback?.fields[f]) {
        text = fallback.fields[f]
        kind = 'taiwan-contributor'
        record.bundledReference = fallback.reference
        if (fallback.descriptionSources?.[f]) {
          (record.descriptionSources ??= {})[f] = fallback.descriptionSources[f]
        }
      }
      if (text !== prior && kind !== 'taiwan-contributor') {
        if (!cards[code]) cards[code] = {}
        cards[code][f] = text
        counters.changes++
      }
      record.fields[f] = kind
      if (f === 'name') {
        count(counters.names, kind)
        const p = counters.byPack[c.pack_code] ??= {}
        count(p,kind)
      }
      if (main.has(f) && c[f]) count(counters.rules,kind)
      if (descriptions.has(f) && c[f]) count(counters.descriptions,kind)
    }
    rows.push(record)
  }
  const extraExternalCodes = db ? [...db.versions.keys()].filter(k=>!raw.has(k)).sort() : []
  return {cards, report:{total:raw.size,counters,warnings,extraExternalCodes,rows}}
}

// A guide is a separate editorial input. An exact key and English source
// fingerprint are required for each approved leaf. Missing keys fall back to en.
export function guides(list, frontend = root) {
  const campaigns = {}, report = []
  for (const entry of list) {
    reviewed(entry)
    const {file, key, text} = entry
    const match = /^([a-zA-Z][a-zA-Z0-9]*)\/(?:base|scenarios\/([a-zA-Z0-9]+))\.json$/.exec(file)
    const keys = key.split('.')
    if (!match || !safeId(match[1]) || (match[2] && !safeId(match[2])) ||
        !keys.every(safeId) || !safeText(text) || !hasHan(text)) throw Error('Invalid campaign entry')
    const original = keys.reduce((x,k)=>x && Object.hasOwn(x,k) ? x[k] : undefined,
      read(join(frontend, 'src/locales/en', file)))
    if (typeof original !== 'string' || dig(original) !== entry.englishSha256 ||
        placeholders(original) !== placeholders(text)) throw Error('Guide source or variables changed: ' + file + '/' + key)
    const route = [match[1], ...(match[2] ? [match[2]] : []), ...keys]
    const leaf = route.pop()
    let at = campaigns
    for (const k of route) {
      if (!Object.hasOwn(at,k)) at[k] = {}
      if (!at[k] || typeof at[k] !== 'object') throw Error('Overlapping paths')
      at = at[k]
    }
    if (Object.hasOwn(at,leaf)) throw Error('Duplicate campaign key: ' + key)
    at[leaf] = text
    report.push({file,key,kind:entry.kind,reference:entry.reference,englishSha256:entry.englishSha256})
  }
  return {campaigns, report}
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
  if (!report.play) throw Error('Use --dictionary to check priority gameplay messages')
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
    dictionary:{type:'string'}, data:{type:'string'}, review:{type:'string'}, report:{type:'string'},
    apply:{type:'boolean'}, check:{type:'boolean'}, 'fail-on-missing':{type:'boolean'},
    'check-primary':{type:'boolean'}, 'compare-zh':{type:'string'},
  }})
  if (v.check && v.apply) throw Error('Select either --apply or --check')
  const local = join(root,'translation-private')
  const output = join(local,'zh-tw.generated.json')
  const review = v.review ? read(v.review) : {}
  const db = v.data ? readDatabase(v.data) : null
  const files = ['cards_en.json','cards_zh.json'].map(p=>join(root,'public',p))
  const chinese = read(files[1])
  const english = read(files[0])
  const bundled = join(root,'src/locales/taiwan-cards.json')
  const {cards,report} = analyze(english,chinese,db,review.cards,read(bundled))
  const story = guides(review.guides ?? [])
  if (v.dictionary) report.play = fillPlayText(root,v.dictionary,story.campaigns,chinese,cards)
  report.guides = story.report
  report.sources = {english:dig(readFileSync(files[0])), zh:dig(readFileSync(files[1])), bundled:dig(readFileSync(bundled)),
    external:db?.hashes, matched1943:db?.attested, review:v.review ? dig(readFileSync(v.review)) : undefined}
  const body = JSON.stringify({cards, campaigns:story.campaigns, audit:dig(JSON.stringify(report))}) + '\n'
  if (v['compare-zh']) {
    const bytes = readFileSync(v['compare-zh'])
    report.comparison = {sha256:dig(bytes), ...compareCoverage(english,report.rows,JSON.parse(bytes.toString('utf8')))}
    console.log(JSON.stringify({comparison:report.comparison.sha256, gaps:report.comparison.gaps.length,
      mismatches:report.comparison.mismatches.length}))
  }
  if (v.report) {
    const filename = resolve(v.report)
    const protectedDirs = ['public','src','scripts',...(v.data ? [resolve(v.data)] : []),
      ...(v.dictionary ? [resolve(v.dictionary)] : [])].map(p=>resolve(root,p))
    if (protectedDirs.some(p => filename.startsWith(join(p,'/'))) ||
        [output,...[v.review,v['compare-zh']].filter(Boolean).map(p => resolve(p))].includes(filename)) throw Error('Unsafe report path')
    atomic(filename,JSON.stringify(report,null,2)+'\n')
  }
  const {names,rules,descriptions:details,changes,pr1943} = report.counters
  console.log(JSON.stringify({total:report.total,names,rules,descriptions:details,pr1943,changes,
    warnings:report.warnings.length,extra:report.extraExternalCodes.length,guides:report.guides.length}))
  if (v['fail-on-missing'] && (names.missing || rules.missing || details.missing)) throw Error('Untranslated cards remain')
  if (v['check-primary']) checkPrimary(report)
  if (v.apply) {
    if (!v.dictionary && !v.review && !v.data) throw Error('No data or review input. Nothing was overwritten.')
    atomic(output,body)
  }
  if (v.check && (!existsSync(output) || clean(readFileSync(output,'utf8')) !== body)) throw Error('Outdated local translations')
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) cli()
