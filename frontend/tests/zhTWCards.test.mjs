import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { fileURLToPath } from 'node:url'
import { createServer } from 'vite'
import { analyze, editionHash } from '../scripts/zh-tw.mjs'

const read = path => JSON.parse(readFileSync(new URL('../' + path, import.meta.url), 'utf8'))
const contributions = read('src/locales/zh-tw-cards.json')
const markup = s => (s.match(/<[^>]+>|(?<!\[)\[[a-z_0-9]+\](?!\])|\[\[|\]\]|\{\w+\}|\{'\{'\}\w+\{'\}'\}/g) ?? []).sort()
const coverage = read('tests/fixtures/zh-tw-coverage.json')
const numbers = s => (s.replace(/(\d)[–-](?=\d)/g, '$1 ').replaceAll('−', '-')
  .replace(/\+ +(?=\d)/g, '+').match(/[+-]?\d+/g) ?? []).sort()

test('zh-tw card supplements preserve printing, symbols, traits and markup on each face', () => {
  const source = new Map(read('public/cards_en.json').map(card => [card.code, card]))
  for (const {code, edition, fields} of contributions) {
    const card = source.get(code)
    assert.equal(edition, editionHash(card), code)
    for (const [key, value] of Object.entries(fields)) {
      const id = code + '/' + key
      let sourceText = card[key]
      // The engine splits Leading Lady into two fields. The export combines them.
      if (/^900(?:8[89]|9[0-2])$/.test(code) && (key === 'name' || key === 'subname')) {
        const [, title, subtitle] = card.name.match(/^(Leading Lady) \((.+)\)$/)
        sourceText = key === 'name' ? title : subtitle
      }
      // Repair known source delimiters and distinguish editorial brackets from icons.
      if (id === '10503/back_text') sourceText = sourceText.replace('[[Ally] asset', '[[Ally]] asset')
      if (id === '12134/back_text') sourceText += ')</i>'
      if (id === '12173/text') sourceText = sourceText.replace('Objective/b>', 'Objective</b>')
      if (id === '12167/flavor' || id === '12185/flavor') sourceText = sourceText.replace('</I>', '</i>')
      if (id === '60468/flavor') sourceText = sourceText.replace('[shuddered]', '[不寒而慄]')
      assert.deepEqual(markup(value), markup(sourceText), code + '/' + key)
      assert.equal(value.split('\n').length, sourceText.split('\n').length, id)
      const expected = numbers(sourceText)
      // These investigators spell out the extra action as a numeral in Chinese.
      if (['12007/text', '60351/text', '60551/text'].includes(id)) {
        assert.match(sourceText, /an additional action/)
        expected.push('1')
        expected.sort()
      }
      if (id === '12082/text') expected.unshift('0') // Scrape By erratum
      assert.deepEqual(numbers(value), expected, id)
    }
  }
})

test('the zh-tw audit covers every card name and every English rules field without private inputs', () => {
  const english = read('public/cards_en.json')
  const report = analyze(english, read('public/cards_zh.json'), contributions)
  assert.equal(report.total, english.length)
  assert.equal(report.counters.names.missing ?? 0, 0)
  assert.equal(report.counters.rules.missing ?? 0, 0)
  assert.equal(report.counters.descriptions.missing ?? 0, 0)
  const rows = new Map(report.rows.map(row => [row.code, row]))
  assert.equal(rows.get('06132').fields.text, 'zh-tw-contributor')
  for (const code of ['90088', '90089', '90090', '90091', '90092']) {
    assert.equal(rows.get(code).fields.subname, 'zh-tw-contributor', code)
  }
  assert.equal(new Set(Object.values(coverage).flat()).size, 768)
  for (const [field, codes] of Object.entries(coverage)) {
    for (const code of codes) {
      const id = code + '/' + field
      assert.ok(rows.get(code)?.fields[field] && rows.get(code).fields[field] !== 'missing', id)
    }
  }
})

test('zh-tw web cards fill untranslated fields without replacing a newer translation or another printing', async t => {
  const server = await createServer({
    root: fileURLToPath(new URL('..', import.meta.url)), appType: 'custom', logLevel: 'silent',
    server: {middlewareMode: true, hmr: false},
  })
  t.after(() => server.close())
  const {applyZhTWCards} = await server.ssrLoadModule('/src/arkham/zhTW.ts')
  const {startupMessages} = await server.ssrLoadModule('/src/startupMessages.ts')
  const shipped = read('public/cards/cards_zh.json')
  await applyZhTWCards(shipped)
  const index = new Map(shipped.map(card => [card.code, card]))
  assert.equal(index.get('06132').text, contributions.find(row => row.code === '06132').fields.text)
  for (const codes of [['90088', '90089', '90090', '90091', '90092'], ['06319', '06320', '06321']]) {
    const variants = codes.map(code => index.get(code))
    assert.equal(new Set(variants.map(card => card.name)).size, 1)
    assert.equal(new Set(variants.map(card => card.subname)).size, variants.length)
    for (const card of variants) assert.match(card.subname ?? '', /\p{Script=Han}/u, card.code)
  }
  for (const {code, name, subname} of shipped) {
    if (subname) assert.ok(!name.includes('（' + subname + '）') && !name.includes('(' + subname + ')'), code)
  }
  for (const card of read('public/cards_en.json')) {
    for (const field of ['name', 'text', 'back_text', 'customization_text', 'subname', 'traits', 'back_traits', 'back_name', 'flavor', 'back_flavor']) {
      if (!card[field]) continue
      const actual = index.get(card.code)?.[field] ?? ''
      const id = card.code + '/' + field
      if (/^[\p{P}\s]+$/u.test(card[field])) assert.match(actual, /^[\p{P}\s]+$/u, id)
      else if (id === '70039/flavor' || /^(?:\[tdc_rune_[a-z]\]|[\s·])+$/u.test(card[field])) {
        assert.equal(actual.replaceAll(/\s/g, ''), card[field].replaceAll(/\s/g, ''), id)
      } else assert.match(actual, /\p{Script=Han}/u, id)
    }
  }
  const cards = [{code:'12001', name:'已有譯名'}, {code:'other', name:'Daniela Reyes'}]
  await applyZhTWCards(cards)
  assert.equal(cards[0].name, '已有譯名')
  assert.match(cards[0].text, /\[reaction\]/)
  assert.match(cards[0].back_text, /\[guardian\]/)
  assert.deepEqual(cards[1], {code:'other', name:'Daniela Reyes'})

  const messages = (await startupMessages('zh-tw', false))['zh-tw']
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
