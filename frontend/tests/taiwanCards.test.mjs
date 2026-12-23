import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { fileURLToPath } from 'node:url'
import { createServer } from 'vite'
import { editionHash } from '../scripts/zh-tw.mjs'

const read = path => JSON.parse(readFileSync(new URL('../' + path, import.meta.url), 'utf8'))
const contributions = read('src/locales/taiwan-cards.json')
const markup = s => (s.match(/<[^>]+>|(?<!\[)\[[a-z_]+\](?!\])|\[\[|\]\]|\{\w+\}|\{'\{'\}\w+\{'\}'\}/g) ?? []).sort()

test('Taiwan card supplements preserve printing, symbols, traits and markup on each face', () => {
  const source = new Map(read('public/cards_en.json').map(card => [card.code, card]))
  for (const {code, edition, fields} of contributions) {
    const card = source.get(code)
    assert.equal(edition, editionHash(card), code)
    for (const [key, value] of Object.entries(fields)) {
      assert.deepEqual(markup(value), markup(card[key]), code + '/' + key)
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
