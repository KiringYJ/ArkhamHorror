import assert from 'node:assert/strict'
import { existsSync, readdirSync } from 'node:fs'
import { after, before, test } from 'node:test'
import { fileURLToPath } from 'node:url'
import { createServer } from 'vite'

const root = fileURLToPath(new URL('..', import.meta.url))
let server, english, zhTW
before(async () => {
  server = await createServer({
    root, appType: 'custom', logLevel: 'silent',
    server: { middlewareMode: true, hmr: false, watch: null },
  })
  const { loadLocaleMessages } = await server.ssrLoadModule('/src/locales/messages.ts')
  english = (await loadLocaleMessages('en')).messages
  zhTW = (await loadLocaleMessages('zh-tw')).messages
})
after(async () => { await server?.close() })

const links = text => (text.replaceAll("{'{'}", '{').replaceAll("{'}'}", '}')
  .match(/\{[\w$]+\}|@:[\w.]+/g) ?? []).sort()
const images = text => (text.match(/<img\b[^>]*>/gi) ?? [])
  .map(tag => tag.match(/src=['"]([^'"]+)/)?.[1]).sort()

function checkTree(source, translated, path) {
  if (typeof source === 'string') {
    assert.equal(typeof translated, 'string', path)
    assert.deepEqual(links(translated), links(source), path)
    assert.deepEqual(images(translated), images(source), path)
    // Names in credits, the signed byline and a fictional incantation
    // intentionally retain the original alphabet.
    const prose = source.replace(/<[^>]+>|@:[\w.]+|\{[^}]+\}/g, '')
    if (/[a-z]{2}/i.test(prose) && !/\.(names|designer|_provenance|owixa)$/.test(path)
        && !/^[-— ]*Axolotl$/.test(translated)) {
      assert.match(translated, /\p{Script=Han}/u, path)
    }
    return
  }
  if (source === null || typeof source !== 'object') {
    assert.equal(translated, source, path)
    return
  }
  assert.ok(translated && typeof translated === 'object', path)
  assert.equal(Array.isArray(translated), Array.isArray(source), path)
  if (Array.isArray(source)) assert.equal(translated.length, source.length, path)
  for (const [key, value] of Object.entries(source)) checkTree(value, translated[key], path + '.' + key)
}

test('zh-tw loads every campaign, standalone guide and community scenario without English fallback', async () => {
  const campaigns = readdirSync(new URL('../src/locales/en/', import.meta.url), {withFileTypes:true})
    .filter(d => d.isDirectory() && !['gameBoard', 'narratives'].includes(d.name)).map(d => d.name)
  const homebrew = readdirSync(new URL('../homebrew/', import.meta.url))
    .filter(name => existsSync(new URL(`../homebrew/${name}/locales/en`, import.meta.url)))
    .map(name => name.replace(/-([a-z])/g, (_, letter) => letter.toUpperCase()))
  for (const scope of homebrew) assert.ok(english[scope], scope)
  const otherGuides = readdirSync(new URL('../src/locales/zh-tw/guides/', import.meta.url))
    .filter(file => file.endsWith('.json')).map(file => file.slice(0, -5))
  const scopes = new Set([...campaigns, ...otherGuides, ...homebrew])
  for (const scope of scopes) checkTree(english[scope], zhTW[scope], scope)
  assert.deepEqual(zhTW.returnToTheForgottenAge, zhTW.theForgottenAge)
  const table = zhTW.standalone.theBlobThatAteEverything.specialRules[4].body
  const original = english.standalone.theBlobThatAteEverything.specialRules[4].body
  assert.equal(table.match(/<tr>/g).length, original.match(/<tr>/g).length)
  assert.doesNotMatch(table, /<style>/)
})

test('the optional Olaus Wormius rewrites retain their guide structure, credits and return-to titles', async () => {
  const { narrativeMessages } = await server.ssrLoadModule('/src/locales/narratives.ts')
  const { narratives, narrativeTitle, narrativeBlurb } = await server.ssrLoadModule('/src/arkham/composables/useNarrative.ts')
  const entry = narratives.find(n => n.key === 'olausWormius')
  const source = narrativeMessages('en')[entry.key]
  const localized = narrativeMessages('zh-tw')[entry.key]
  checkTree(source, localized, entry.key)
  for (const scope of Object.keys(source)) {
    assert.ok(localized[scope]._provenance.includes(entry.designer))
    assert.equal(narrativeBlurb(entry.key, scope, 'zh-tw'), localized[scope].about.blurb)
    assert.notEqual(zhTW[scope].about?.blurb, localized[scope].about.blurb)
  }
  for (const [id, campaign] of Object.entries(entry.campaigns)) {
    assert.equal(narrativeTitle(entry, id), campaign.name)
    assert.match(narrativeTitle(entry, id, 'zh-tw'), /\p{Script=Han}/u)
  }
})
