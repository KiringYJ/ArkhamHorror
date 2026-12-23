import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { fileURLToPath } from 'node:url'
import { createServer } from 'vite'
import { analyze, editionHash } from '../scripts/zh-tw.mjs'

const read = path => JSON.parse(readFileSync(new URL('../' + path, import.meta.url), 'utf8'))
const contributions = read('src/locales/taiwan-cards.json')
const markup = s => (s.match(/<[^>]+>|(?<!\[)\[[a-z_0-9]+\](?!\])|\[\[|\]\]|\{\w+\}|\{'\{'\}\w+\{'\}'\}/g) ?? []).sort()
const coverage = read('tests/fixtures/taiwan-coverage.json')
const numbers = s => (s.replace(/(\d)[–-](?=\d)/g, '$1 ').replaceAll('−', '-')
  .replace(/\+ +(?=\d)/g, '+').match(/[+-]?\d+/g) ?? []).sort()

test('Taiwan card supplements preserve printing, symbols, traits and markup on each face', () => {
  const source = new Map(read('public/cards_en.json').map(card => [card.code, card]))
  for (const {code, edition, fields} of contributions) {
    const card = source.get(code)
    assert.equal(edition, editionHash(card), code)
    for (const [key, value] of Object.entries(fields)) {
      const sourceText = code === '10503' && key === 'back_text'
        ? card[key].replace('[[Ally] asset', '[[Ally]] asset') : card[key]
      assert.deepEqual(markup(value), markup(sourceText), code + '/' + key)
    }
  }
})

test('Taiwan coverage includes every matched field with its own signed values and line breaks', () => {
  const english = read('public/cards_en.json')
  const source = new Map(english.map(card => [card.code, card]))
  const bundled = new Map(contributions.map(row => [row.code, row.fields]))
  const {report} = analyze(english, read('public/cards_zh.json'), null, [], contributions)
  const rows = new Map(report.rows.map(row => [row.code, row]))
  assert.equal(new Set(Object.values(coverage).flat()).size, 768)
  for (const [field, codes] of Object.entries(coverage)) {
    for (const code of codes) {
      const id = code + '/' + field
      assert.notEqual(rows.get(code).fields[field], 'missing', id)
      const translated = bundled.get(code)[field]
      const original = source.get(code)[field]
      assert.match(translated, /\p{Script=Han}/u, id)
      assert.equal(translated.split('\n').length, original.split('\n').length, id)
      const expected = numbers(original)
      // The engine's Scrape By erratum defines the success margin.
      if (id === '12082/text') expected.unshift('0')
      assert.deepEqual(numbers(translated), expected, id)
    }
  }
})

test('Taiwan web cards fill untranslated fields without replacing a newer translation or another printing', async t => {
  const server = await createServer({
    root: fileURLToPath(new URL('..', import.meta.url)), appType: 'custom', logLevel: 'silent',
    server: {middlewareMode: true, hmr: false},
  })
  t.after(() => server.close())
  const {applyTaiwanCards, loadWebLocaleMessages} = await server.ssrLoadModule('/src/arkham/taiwan.ts')
  const shipped = read('public/cards/cards_zh.json')
  await applyTaiwanCards(shipped)
  const index = new Map(shipped.map(card => [card.code, card]))
  for (const [field, codes] of Object.entries(coverage)) {
    for (const code of codes) assert.match(index.get(code)[field], /\p{Script=Han}/u, code + '/' + field)
  }
  const cards = [{code:'12001', name:'已有譯名'}, {code:'other', name:'Daniela Reyes'}]
  await applyTaiwanCards(cards)
  assert.equal(cards[0].name, '已有譯名')
  assert.match(cards[0].text, /\[reaction\]/)
  assert.match(cards[0].back_text, /\[guardian\]/)
  assert.deepEqual(cards[1], {code:'other', name:'Daniela Reyes'})

  const {messages} = await loadWebLocaleMessages('zh-tw')
  const board = file => read('src/locales/en/gameBoard/' + file + '.json')
  function checkKeys(english, localized, path) {
    if (typeof english === 'string') {
      assert.equal(typeof localized, 'string', path)
      assert.deepEqual(markup(localized), markup(english), path)
    } else {
      for (const [key, value] of Object.entries(english)) checkKeys(value, localized?.[key], path + '.' + key)
    }
  }
  for (const [key, file] of Object.entries({
    catalogNames: 'catalogNames', upgrade: 'upgrade', historyPanel: 'history_panel', skillTest: 'skill_test',
    ultimatumsAndBoons: 'ultimatumsAndBoons',
  })) checkKeys(board(file), messages[key], key)
})
