import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import test from 'node:test'
import { analyze, checkPrimary, compareCoverage, editionHash, guides } from '../scripts/zh-tw.mjs'
import { fillPlayText, scopes } from '../scripts/zh-tw-play.mjs'

const card = { code: '01044', pack_code: 'test', name: 'Sample', position: 44, xp: 0, text: 'Sample text' }
const zh = { ...card, name: '既有名稱', real_name: 'Sample' }
const review = { code: card.code, edition: editionHash(card), reference: 'test edition',
  kind: 'contributor', fields: { text: '補譯' } }
function db(c = card) {
  const file = 'pack/test.json'
  return {
    versions: new Map([[c.code, { file, c }]]), packs: new Map(), attested: [],
    translations: new Map([[c.code, [
      { file: 'translations/zh/' + file, c: { name: '社群版本', text: '社群測試' } },
    ]]]),
  }
}
function temporary(t) {
  const root = mkdtempSync(join(tmpdir(), 'tw-check-'))
  t.after(() => rmSync(root, { recursive: true, force: true }))
  return root
}

test('comparison lists only missing fields on matching printings and never imports prose', () => {
  const { report, cards } = analyze([card], [zh])
  const other = { ...zh, text: '外部翻譯' }
  assert.deepEqual(compareCoverage([card], report.rows, [other]),
    { mismatches: [], gaps: [{ code: card.code, fields: ['text'] }] })
  for (const change of [{ xp: 2 }, { real_name: 'Another' }, { double_sided: true }]) {
    assert.deepEqual(compareCoverage([card], report.rows, [{ ...other, ...change }]),
      { mismatches: [card.code], gaps: [] })
  }
  assert.throws(() => compareCoverage([card], report.rows, [other, other]), /duplicate/)
  assert.deepEqual(cards, {})
})

test('bundled text counts toward coverage without overriding private or community translations', () => {
  const result = analyze([card], [zh], null, [], [review])
  assert.deepEqual(result.cards, {})
  assert.equal(result.report.rows[0].fields.text, 'taiwan-contributor')
  assert.equal(result.report.rows[0].bundledReference, review.reference)
  assert.equal(analyze([card], [zh], db(), [], [review]).cards[card.code].text, '社群測試')
  const privateReview = { ...review, fields: { text: '人工校訂' } }
  assert.equal(analyze([card], [zh], null, [privateReview], [review]).cards[card.code].text, '人工校訂')
})

test('known translation errors fall back by exact field digest and accept later corrections', () => {
  const source = db()
  const entry = source.translations.get(card.code)[0].c
  const excludedTextSha256 = createHash('sha256').update(entry.text).digest('hex')
  const bundled = [{ ...review, excludedTextSha256 }]
  const first = analyze([card], [zh], source, [], bundled)
  assert.equal(first.report.rows[0].excludedTextSha256, excludedTextSha256)
  assert.equal(first.report.rows[0].fields.text, 'taiwan-contributor')
  assert.deepEqual(first.cards, {})
  entry.text = '修訂譯文'
  assert.equal(analyze([card], [zh], source, [], bundled).cards[card.code].text, entry.text)
})

test('exact community match fills holes without mutating either source', () => {
  const { cards, report } = analyze([card], [zh], db())
  assert.deepEqual(cards[card.code], { text: '社群測試' })
  assert.equal(zh.text, 'Sample text')
  assert.equal(report.rows[0].fields.name, 'repo-zh-unverified')
  assert.equal(report.rows[0].fields.text, 'db-zh-community')
  assert.deepEqual(report.rows[0].differs, ['name'])
  assert.equal(JSON.stringify(report).includes('社群測試'), false)
})

test('wrong printing, xp, duplicate or conflicting data does not fill the field', () => {
  for (const change of [{ position: 45 }, { xp: 2 }, { pack_code: 'other' }, { duplicate_of: '01000' }]) {
    const { cards, report } = analyze([card], [zh], db({ ...card, ...change }))
    assert.deepEqual(cards, {})
    assert.match(report.warnings[0].reason, /^version:/)
  }
  assert.throws(() => analyze([card], [{ ...zh, xp: 1 }]), /identity/)
  assert.throws(() => analyze([card, card], [zh]), /duplicate/)
  const more = db()
  more.translations.get(card.code).push({ file: 'other', c: { name: '其他' } })
  assert.equal(analyze([card], [zh], more).report.warnings[0].reason, 'conflicting-translations')
})

test('previously transcribed pack needs matching file fingerprint', () => {
  const c = { ...card, pack_code: 'and' }
  const source = db(c)
  const path = 'pack/investigator_decks_ch2/and.json'
  source.versions.get(c.code).file = path
  source.translations.get(c.code)[0].file = 'translations/zh/' + path
  const local = { ...zh, pack_code: c.pack_code }
  assert.equal(analyze([c], [local], source).report.warnings[0].reason, 'review-updated-1943')
  source.attested.push('and')
  const result = analyze([c], [local], source)
  assert.equal(result.report.counters.pr1943, 1)
  assert.equal(result.report.rows[0].fields.name, 'print-transcription-1943')
})

test('reviews preserve provenance, stop on edition drift and never silently discard supplements', () => {
  assert.deepEqual(analyze([card], [zh], null, [review]).cards[card.code], review.fields)
  assert.throws(() => analyze([card], [zh], db(), [review]), /conflicts/)
  const paper = { ...review, kind: 'official-reviewed', fields: { name: '經核對的名稱' } }
  assert.equal(analyze([card], [zh], db(), [paper]).cards[card.code].name, paper.fields.name)
  assert.throws(() => analyze([{ ...card, text: 'Revised' }], [zh], null, [review]), /edition/)
  assert.throws(() => analyze([card], [zh], null, [{ ...review, reference: '' }]), /classification/)
  assert.throws(() => analyze([card], [zh], null, [{ ...review, fields: { name: '<img>名稱' } }]), /Invalid/)
})

test('guide import requires known file, unchanged English, unique key and matching parameters', t => {
  const root = temporary(t)
  const dir = join(root, 'src/locales/en/sample/scenarios')
  mkdirSync(dir, { recursive: true })
  const english = 'Choose {n}'
  writeFileSync(join(dir, 'sample.json'), JSON.stringify({ label: { select: english } }))
  const entry = { kind: 'community-reviewed', reference: 'fixture', file: 'sample/scenarios/sample.json',
    key: 'label.select', text: '選擇 {n}', englishSha256: createHash('sha256').update(english).digest('hex') }
  assert.equal(guides([entry], root).campaigns.sample.sample.label.select, entry.text)
  assert.throws(() => guides([entry, entry], root), /Duplicate/)
  assert.throws(() => guides([{ ...entry, file: '../sample.json' }], root), /Invalid/)
  assert.throws(() => guides([{ ...entry, text: '選擇' }], root), /variables/)
  assert.throws(() => guides([{ ...entry, englishSha256: 'old' }], root), /source/)
})

test('gameplay coverage reports untranslated UI without importing other Chinese locales', t => {
  const root = temporary(t)
  const locales = join(root, 'src/locales')
  for (const scope of scopes) mkdirSync(join(locales, 'en', scope, 'scenarios'), { recursive: true })
  mkdirSync(join(locales, 'zh-tw/guides'), { recursive: true })
  const save = (file, data) => writeFileSync(join(locales, file + '.json'), JSON.stringify(data))
  save('en/base', { game: { play: 'Play', investigator: 'Investigator', empty: 'Start' },
    slashOr: '{0}/{1}', site: 'ArkhamDB', link: '@:game.play' })
  for (const lang of ['zh', 'zh-cn']) {
    mkdirSync(join(locales, lang))
    save(lang + '/base', { game: { play: '遊玩' } })
  }
  save('zh-tw/base', { game: { investigator: '调查员', empty: '  ' } })
  save('zh-tw/campaigns', { campaignNames: { '01': '戰役' }, scenarioNames: { '01104': '劇本' } })
  save('en/theForgottenAge/base', { title: 'Title' })
  const overlay = { theForgottenAge: { title: '審訂標題' } }
  const report = fillPlayText(root, overlay, [
    { type_code: 'scenario', code: '01104', name: '卡牌名稱' },
    { type_code: 'scenario', code: '04205', name: '久遠腹地' },
  ], {})
  assert.deepEqual(report.gaps, ['game.play', 'game.empty'])
  assert.deepEqual(report.counts.ui, { source: 6, ready: 4, missing: 2 })
  assert.deepEqual(report.simplifiedWarnings, ['game.investigator'])
  assert.equal(overlay.game, undefined)
  assert.equal(overlay.slashOr, '{0}/{1}')
  assert.equal(overlay.site, 'ArkhamDB')
  assert.equal(overlay.link, '@:game.play')
  assert.equal(overlay.returnToTheForgottenAge.title, '審訂標題')
  assert.equal(overlay.catalogNames.campaigns['01'].name, '戰役')
  assert.equal(overlay.catalogNames.scenarios['01104'].name, '劇本')
  assert.equal(overlay.scenarioNames['04205a'], '久遠腹地，第一章')
  assert.equal(overlay.scenarioNames['04205b'], '久遠腹地，第二章')
})

test('release gate ignores later cycles but fails on priority message or front/back rule holes', () => {
  const counts = Object.fromEntries(['ui',...scopes].map(key => [key, { source: 1, missing: 0 }]))
  counts.theDreamEaters.missing = 1
  const rows = [1,2,3,4,5,6].map(i => ({ code: '0' + i + '003', fields: { name: 'repo-zh-unverified' } }))
  rows[5].fields.name = 'missing'
  const report = { rows, play: { counts } }
  checkPrimary(report)
  counts.theCircleUndone.missing++
  assert.throws(() => checkPrimary(report), /messages/)
  counts.theCircleUndone.missing--
  rows[0].fields.back_text = 'missing'
  assert.throws(() => checkPrimary(report), /01003/)
})
