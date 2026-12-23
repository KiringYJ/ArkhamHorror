import assert from 'node:assert/strict'
import { writeFileSync } from 'node:fs'
import { test } from 'node:test'
import { fileURLToPath } from 'node:url'
import { createParser } from '@intlify/message-compiler'
import { createServer } from 'vite'
import { createI18n } from 'vue-i18n'

import { coverage, readTrace, wireRows } from './dynamicI18n/replay.mjs'
import { examples } from './dynamicI18n/fixtures.mjs'

const root = fileURLToPath(new URL('../', import.meta.url))

test('replay coverage distinguishes narrative variants and unchosen effects', () => {
  const rows = []
  const key = 'story.body'
  wireRows({ tag: 'Label', label: '$choice', messages: [{ tag: 'I18nEntry', key }] },
    () => ({ key: 'choice', params: {} }), rows)
  assert.deepEqual(coverage([{ key }, { key, variant: true }], [...rows, { key }]),
    { covered: [key], missing: ['olausWormius:' + key] })
  assert.equal(rows.length, 1)
})

async function replay(server, rows, t) {
  const { parseInput } = await server.ssrLoadModule('/src/arkham/i18n.ts')
  const sample = []
  wireRows({
    tag: 'QuestionLabel', label: '$label.test count=i:2',
    question: { tag: 'Read', flavorText: {
      title: '$story.title',
      body: [{ tag: 'I18nEntry', key: 'story.body', variables: { xp: 4 } }],
    } },
  }, parseInput, sample)
  assert.deepEqual(sample, [
    { key: 'label.test', vars: { count: 2 }, entry: false },
    { key: 'story.title', vars: {}, entry: false },
    { key: 'story.body', vars: { xp: 4 }, entry: true },
  ])
  // These trace regressions and the other enemy movement prompts are
  // static keys. Keep them separate from dynamic example and overlap counts.
  const prompts = []
  wireRows({ tag: 'I18nEntry', key: 'addToken', variables: { token: 'elderThing' } }, parseInput, prompts)
  for (const tooltip of ['$elusive.flee', '$hunter.move', '$patrol.move']) {
    wireRows({ tag: 'QuestionWithSource', tooltip }, parseInput, prompts)
  }
  assert.equal(prompts.length, 4)
  for (const row of prompts) rows.push({ ...row, index: 'prompt', variant: false })
  const path = process.env.ARKHAM_TEST_I18N_JSONL
  if (!path) {
    assert.ok(!process.env.ARKHAM_TEST_I18N_REQUIRE_ALL, 'A trace is required for full replay coverage')
    return
  }
  const observed = readTrace(path, parseInput)
  const targets = rows.filter(row => typeof row.index === 'number')
  const report = coverage(targets, observed)
  t.diagnostic(`Trace: ${observed.length} messages, ${report.covered.length} covered, ${report.missing.length} missing`)
  const unique = new Set(observed.map(row => JSON.stringify(row)))
  for (const row of unique) rows.push({ ...JSON.parse(row), index: 'trace' })
  return report
}

// Vue silently interpolates a missing value as the empty string. Check all
// plural arms and links too. Node numbers follow normalize.mjs.
const parser = createParser({ onError(error) { throw error } })
function inspect(message, vars, link) {
  function visit(node) {
    if (node.type === 4 && (!Object.hasOwn(vars, node.key) || vars[node.key] == null)) throw Error('missing {' + node.key + '}')
    if (node.type === 5) assert.fail('unexpected positional interpolation')
    if (node.type === 6) link(node.key.value)
    for (const child of node.cases ?? node.items ?? []) visit(child)
  }
  visit(parser.parse(message).body)
}

test('dynamic interpolation checks include unselected plural arms and linked keys', () => {
  assert.throws(() => inspect('one | {total}', {}, assert.fail), /missing \{total\}/)
  const links = []
  inspect("1{'{'}perPlayer{'}'} @:story.body", {}, key => links.push(key))
  assert.deepEqual(links, ['story.body'])
})

test('dynamic backend messages render with the variables their callers supply', async t => {
  const { rows, groups, total } = await examples()
  const server = await createServer({
    root, appType: 'custom', logLevel: 'silent',
    server: { middlewareMode: true, hmr: false, watch: null },
  })
  t.after(() => server.close())
  const { loadLocaleMessages, normalizeIconPlaceholders, supportedLocales } =
    await server.ssrLoadModule('/src/locales/messages.ts')
  const { narrativeMessages } = await server.ssrLoadModule('/src/locales/narratives.ts')
  const english = (await loadLocaleMessages('en')).messages
  const errors = new Set()
  const skipped = [...groups.values()].filter(Boolean).length
  t.diagnostic(`${total} extractor occurrences, ${groups.size} groups, ${skipped} non-message groups, ${rows.length} examples`)
  const report = await replay(server, rows, t)
  const { renderLogPart } = await server.ssrLoadModule('/src/arkham/logTranscript.ts')
  for (const locale of supportedLocales) {
    const local = locale === 'en' ? english : (await loadLocaleMessages(locale)).messages
    const { global: i18n } = createI18n({
      legacy: false, locale, fallbackLocale: { 'zh-tw': ['en'], default: ['en'] },
      messages: { en: structuredClone(english), [locale]: structuredClone(local) },
      warnHtmlMessage: false, missingWarn: false, fallbackWarn: false,
    })
    let fallbacks = 0
    for (const variant of [false, true]) {
      if (variant) {
        const overrides = narrativeMessages(locale).olausWormius
        if (!overrides) continue
        i18n.mergeLocaleMessage(locale, normalizeIconPlaceholders(overrides))
      }
      for (const row of rows) {
        if (row.variant !== variant) continue
        const { index, key } = row
        const vars = { ...row.vars }
        if (row.parts) {
          for (const [name, part] of Object.entries(row.parts)) {
            vars[name] = renderLogPart(part, { t: i18n.t, dbCards: { getDbCard: () => undefined } })
          }
        }
        if (row.entry) {
          Object.assign(vars, { imgPath: '/img/arkham', setImgPath: '/img/arkham/encounter-sets' })
        }
        const visited = new Set()
        function check(path) {
          if ((locale === 'en' || locale === 'zh-tw') && !i18n.te(path, locale)) {
            throw Error('missing local message ' + path)
          }
          if (visited.has(path)) throw Error('cyclic link to ' + path)
          visited.add(path)
          const message = i18n.tm(path)
          if (typeof message !== 'string') throw Error('missing ' + path)
          inspect(message, vars, check)
          visited.delete(path)
        }
        try {
          if (!i18n.te(key, locale)) fallbacks++
          check(key)
          const text = row.parts?.count?.tag === 'LogNumber'
            ? i18n.t(key, { ...vars }, { plural: row.parts.count.contents })
            : i18n.t(key, { ...vars })
          if (!text.trim() || text === key) throw Error('empty or unresolved output')
        } catch (error) {
          errors.add(`${locale} [${index}] ${key}: ${error.message}`)
        }
      }
    }
    t.diagnostic(`${locale}: ${fallbacks} examples use fallback`)
  }
  assert.equal(errors.size, 0, [...errors].join('\n'))
  if (report && process.env.ARKHAM_TEST_I18N_REPORT) {
    writeFileSync(process.env.ARKHAM_TEST_I18N_REPORT, JSON.stringify(report, null, 2) + '\n')
  }
  if (process.env.ARKHAM_TEST_I18N_REQUIRE_ALL) assert.deepEqual(report.missing, [])
})
