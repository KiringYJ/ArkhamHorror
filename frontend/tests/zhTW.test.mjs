import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { lstatSync, mkdirSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { dirname, join } from 'node:path'
import test from 'node:test'
import { createServer } from 'vite'
import { analyze, checkPrimary, compareCoverage, editionHash } from '../scripts/zh-tw.mjs'
import { auditPlayText, scopes } from '../scripts/zh-tw-play.mjs'

const card = { code: '01044', pack_code: 'test', name: 'Sample', position: 44, xp: 0, text: 'Sample text' }
const zh = { ...card, name: '既有名稱', real_name: 'Sample' }
const contribution = { code: card.code, edition: editionHash(card), reference: 'test edition',
  kind: 'contributor', fields: { text: '補譯' } }

function temporary(t) {
  const parent = realpathSync(tmpdir())
  const root = mkdtempSync(join(parent, 'tw-check-'))
  const created = lstatSync(root, { bigint: true })
  t.after(() => {
    const current = lstatSync(root, { bigint: true })
    assert.ok(current.isDirectory() && !current.isSymbolicLink())
    assert.equal(realpathSync(root), root)
    assert.equal(dirname(root), parent)
    assert.equal(current.dev, created.dev)
    assert.equal(current.ino, created.ino)
    rmSync(root, { recursive: true })
  })
  return root
}

test('a leftover translation file cannot add web messages or change a card', async t => {
  const root = temporary(t)
  const legacy = join(root, 'translation-private')
  mkdirSync(legacy)
  writeFileSync(join(legacy, 'zh-tw.generated.json'), JSON.stringify({
    campaigns: { legacyOnly: '舊譯' },
    cards: { '06132': { text: '舊譯' } },
  }))
  // Resolve root-relative imports against the fixture and use the real client modules.
  const server = await createServer({
    root, configFile: join(import.meta.dirname, '../vite.config.js'),
    appType: 'custom', logLevel: 'silent', optimizeDeps: { noDiscovery: true },
    server: { middlewareMode: true, hmr: false, watch: null },
  })
  try {
    const { startupMessages } = await server.ssrLoadModule('@/startupMessages.ts')
    const { applyZhTWCards } = await server.ssrLoadModule('@/arkham/zhTW.ts')
    const messages = await startupMessages('zh-tw', false)
    assert.equal(messages['zh-tw'].legacyOnly, undefined)
    const cards = [{ code: '06132', text: '已有譯文' }]
    await applyZhTWCards(cards)
    assert.equal(cards[0].text, '已有譯文')
  } finally {
    await server.close()
  }
})

test('the build audit succeeds with read-only access to the tracked translations', () => {
  const summary = execFileSync(process.execPath, [
    '--permission', '--allow-fs-read=*', 'scripts/zh-tw.mjs', '--check-primary', '--fail-on-missing',
  ], { cwd: join(import.meta.dirname, '..'), encoding: 'utf8' })
  assert.equal(JSON.parse(summary).missingMessages, 0)
})

test('comparison lists only missing fields on matching printings and never imports prose', () => {
  const report = analyze([card], [zh])
  const other = { ...zh, text: '外部翻譯' }
  assert.deepEqual(compareCoverage([card], report.rows, [other]),
    { mismatches: [], gaps: [{ code: card.code, fields: ['text'] }] })
  for (const change of [{ xp: 2 }, { real_name: 'Another' }, { double_sided: true }]) {
    assert.deepEqual(compareCoverage([card], report.rows, [{ ...other, ...change }]),
      { mismatches: [card.code], gaps: [] })
  }
  assert.throws(() => compareCoverage([card], report.rows, [other, other]), /duplicate/)
})

test('the audit counts a tracked contribution only while the shared field needs it', () => {
  const audited = row => analyze([card], [row], [contribution]).rows[0]
  assert.equal(audited(zh).fields.text, 'zh-tw-contributor')
  assert.equal(audited(zh).bundledReference, contribution.reference)
  assert.equal(audited({ ...zh, text: '已有譯文' }).fields.text, 'repo-zh-unverified')
  assert.equal(zh.text, card.text)
})

test('the audit rejects mismatched printings, duplicate cards and invalid contributions', () => {
  assert.throws(() => analyze([card], [{ ...zh, xp: 1 }]), /identity/)
  assert.throws(() => analyze([card, card], [zh]), /duplicate/)
  assert.throws(() => analyze([{ ...card, text: 'Revised' }], [zh], [contribution]), /edition/)
  assert.throws(() => analyze([card], [zh], [{ ...contribution, reference: '' }]), /classification/)
  assert.throws(() => analyze([card], [zh], [{ ...contribution, fields: { name: '<img>名稱' } }]), /Invalid/)
})

test('gameplay coverage reports gaps even for brands, symbolic text and other locales', t => {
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
  const report = auditPlayText(root)
  assert.deepEqual(report.gaps, ['theForgottenAge.title', 'game.play', 'game.empty', 'slashOr', 'site', 'link'])
  assert.deepEqual(report.counts.ui, { source: 6, ready: 1, missing: 5 })
  assert.deepEqual(report.simplifiedWarnings, ['game.investigator'])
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
