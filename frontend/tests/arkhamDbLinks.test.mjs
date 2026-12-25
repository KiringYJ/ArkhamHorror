import assert from 'node:assert/strict'
import test from 'node:test'
import { createServer } from 'vite'

test('Traditional Chinese uses the main ArkhamDB site for cards and saved decks', async t => {
  const server = await createServer({
    appType: 'custom', logLevel: 'silent',
    server: { middlewareMode: true, watch: null, hmr: false, ws: false },
  })
  t.after(() => server.close())
  let language = 'zh-tw'
  const storage = Object.getOwnPropertyDescriptor(globalThis, 'localStorage')
  Object.defineProperty(globalThis, 'localStorage', {
    configurable: true, value: { getItem: key => key === 'language' ? language : null },
  })
  t.after(() => {
    if (storage) Object.defineProperty(globalThis, 'localStorage', storage)
    else delete globalThis.localStorage
  })
  const { localizeArkhamDBBaseUrl, normalizeDeckUrl, deckUrlToPage } =
    await server.ssrLoadModule('/src/arkham/helpers.ts')
  assert.equal(localizeArkhamDBBaseUrl(), 'https://arkhamdb.com')
  const saved = 'https://zh.arkhamdb.com/api/public/deck/123'
  assert.equal(normalizeDeckUrl(saved), 'https://arkhamdb.com/api/public/deck/123')
  assert.equal(deckUrlToPage(saved), 'https://arkhamdb.com/deck/view/123')
  assert.equal(deckUrlToPage('https://zh.arkhamdb.com/api/public/decklist/42?x=1'),
    'https://arkhamdb.com/decklist/view/42?x=1')
  const build = 'https://api.arkham.build/v1/public/share/123?type=decklist'
  assert.equal(deckUrlToPage(build), build)
  language = 'fr'
  assert.equal(deckUrlToPage('https://arkhamdb.com/api/public/deck/123'),
    'https://fr.arkhamdb.com/deck/view/123')
  language = 'zh'
  assert.equal(localizeArkhamDBBaseUrl(), 'https://zh.arkhamdb.com')
})
