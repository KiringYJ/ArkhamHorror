import assert from 'node:assert/strict'
import { after, before, test } from 'node:test'
import { createPinia } from 'pinia'
import { createServer } from 'vite'
import { createSSRApp } from 'vue'
import { renderToString } from 'vue/server-renderer'
import { createI18n } from 'vue-i18n'

let server
before(async () => {
  Object.defineProperty(globalThis, 'localStorage', { value: { getItem: () => null, setItem() {} }, configurable: true })
  server = await createServer({
    appType: 'custom', logLevel: 'silent',
    server: { middlewareMode: true, watch: null, hmr: false },
  })
})
after(async () => { await server?.close() })

async function render(component, props) {
  const { default: view } = await server.ssrLoadModule(`/src/arkham/components/${component}.vue`)
  const app = createSSRApp(view, props)
  const pinia = createPinia()
  app.use(pinia)
  const { useDbCardStore } = await server.ssrLoadModule('/src/stores/dbCards.ts')
  useDbCardStore(pinia).dbCards = cards.map(card => ({ code: card.art, name: card.name.title }))
  app.use(createI18n({
    legacy: false, locale: 'zh-tw', missingWarn: false, fallbackWarn: false,
    messages: { 'zh-tw': { log: { rune: '[{rune}符文]' } } },
  }))
  app.directive('tooltip', {})
  app.component('font-awesome-icon', () => null)
  const context = {}
  const html = await renderToString(app, context)
  return context.teleports?.body ?? html
}

const cards = [
  ['11549', '海底寄生蟲 [tdc_rune_x]', null],
  ['11550', '黑曜石遺物 [tdc_rune_y]', '謎樣雕像'],
].map(([art, title, subtitle]) => ({
  art, cardCode: 'c' + art, name: { title, subtitle }, cardType: 'EnemyType',
  classSymbols: [], cardTraits: [], skills: [],
}))

for (const selectable of [false, true]) {
  test(`card list renders runes in ${selectable ? 'choices' : 'links'} and preserves subtitles`, async () => {
    const html = await render('CardListView', { cards, selectable })
    assert.match(html, /海底寄生蟲 .*class="rune-X"/)
    assert.match(html, /黑曜石遺物 .*class="rune-Y".*: 謎樣雕像/)
    assert.doesNotMatch(html, /tdc_rune/)
  })
}

test('card details use a glyph in the heading and localized text for accessibility', async () => {
  const html = await render('CardDetailsModal', { card: cards[1] })
  assert.match(html, /<h2[^>]*>.*class="rune-Y"/)
  assert.match(html, /aria-label="黑曜石遺物 \[Y符文\]"/)
  assert.match(html, /謎樣雕像/)
  assert.doesNotMatch(html, /tdc_rune/)
})

test('mixed rune formats preserve ordinary text and escape markup', async () => {
  const html = await render('RuneText', { text: '<b>A</b> {runeM}[tdc_rune_x] [other]' })
  assert.match(html, /&lt;b&gt;A&lt;\/b&gt; .*class="rune-M".*class="rune-X".* \[other\]/)
})
