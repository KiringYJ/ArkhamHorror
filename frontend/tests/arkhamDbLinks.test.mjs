import assert from 'node:assert/strict'
import test from 'node:test'
import { createServer } from 'vite'

test('Both languages use the main ArkhamDB site for cards and saved decks', async t => {
  const server = await createServer({
    appType: 'custom', logLevel: 'silent',
    server: { middlewareMode: true, watch: null, hmr: false, ws: false },
  })
  t.after(() => server.close())
  const { arkhamDBBaseUrl, normalizeDeckUrl, deckUrlToPage } =
    await server.ssrLoadModule('/src/arkham/helpers.ts')
  assert.equal(arkhamDBBaseUrl, 'https://arkhamdb.com')
  const saved = 'https://zh.arkhamdb.com/api/public/deck/123'
  assert.equal(normalizeDeckUrl(saved), 'https://arkhamdb.com/api/public/deck/123')
  assert.equal(deckUrlToPage(saved), 'https://arkhamdb.com/deck/view/123')
  assert.equal(deckUrlToPage('https://zh.arkhamdb.com/api/public/decklist/42?x=1'),
    'https://arkhamdb.com/decklist/view/42?x=1')
  const build = 'https://api.arkham.build/v1/public/share/123?type=decklist'
  assert.equal(deckUrlToPage(build), build)
  assert.equal(deckUrlToPage('https://fr.arkhamdb.com/api/public/deck/123'),
    'https://arkhamdb.com/deck/view/123')
})
