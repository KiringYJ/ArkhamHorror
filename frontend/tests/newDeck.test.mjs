import assert from 'node:assert/strict'
import { after, test } from 'node:test'
import { setImmediate as settle } from 'node:timers/promises'
import { createPinia } from 'pinia'
import { createServer } from 'vite'
import { createRenderer, h, Suspense } from 'vue'
import { createI18n } from 'vue-i18n'

// Compile the client template so v-model, input events and the Save button
// run together. The in-memory renderer only needs a few DOM operations.
const server = await createServer({
  appType: 'custom', logLevel: 'silent',
  server: { middlewareMode: true, watch: null, hmr: false, ws: false },
  plugins: [{
    name: 'deck-client',
    configResolved(config) {
      const hook = config.plugins.find(p => p.name === 'vite:vue').transform
      const transform = hook.handler
      hook.handler = function (code, id, options) {
        return transform.call(this, code, id, { ...options, ssr: false })
      }
    },
  }],
})
after(() => server.close())
const { default: NewDeck } = await server.ssrLoadModule('/src/arkham/components/NewDeck.vue')
const { default: api } = await server.ssrLoadModule('/src/api.ts')

globalThis.Document = class {}
globalThis.ShadowRoot = class {}
function element(tag) {
  return {
    tag, children: [], props: {}, events: {},
    getRootNode() { return this },
    addEventListener(name, fn) { this.events[name] = fn },
  }
}
const renderer = createRenderer({
  createElement: element, createComment: element, createText: element,
  patchProp(el, key, _, value) { el.props[key] = value },
  setElementText(el, text) { el.text = text },
  setText(el, text) { el.text = text },
  insert(el, parent, anchor) {
    el.parent = parent
    parent.children.splice(anchor ? parent.children.indexOf(anchor) : parent.children.length, 0, el)
  },
  remove(el) { el.parent.children = el.parent.children.filter(c => c !== el) },
  parentNode: el => el.parent,
  nextSibling: el => el.parent.children[el.parent.children.indexOf(el) + 1],
})

async function mount(t, onNewDeck = () => {}) {
  const root = element('root')
  const app = renderer.createApp({
    render: () => h(Suspense, null, { default: () => h(NewDeck, { alwaysSave: true, onNewDeck }) }),
  })
  app.use(createPinia())
  app.component('router-link', () => null)
  app.use(createI18n({ legacy: false, locale: 'en', missingWarn: false, fallbackWarn: false }))
  app.mount(root)
  t.after(() => app.unmount())
  function *nodes(el = root) {
    yield el
    for (const child of el.children) yield *nodes(child)
  }
  const find = predicate => [...nodes()].find(predicate)
  await settle()
  return {
    input: type => find(el => el.props.type === type),
    paste: text => find(el => el.props.type === 'url').props.onPaste({
      preventDefault() {}, clipboardData: { getData: () => text },
    }),
    save: () => find(el => el.props.class === 'primary-action'),
    hasText: key => !!find(el => el.text === key),
    async files() {
      find(el => el.tag.trim() === 'newDeck.sourceFile').parent.props.onClick({ preventDefault() {} })
      await settle()
    },
  }
}

const deck = { id: 1, name: 'Starter', investigator_code: '01001', slots: { '01016': 2 } }
function mockApi(t) {
  const requests = []
  const original = api.defaults.adapter
  t.after(() => { api.defaults.adapter = original })
  api.defaults.adapter = async config => {
    requests.push(config.url)
    return { data: config.url === 'arkham/investigators' ? ['01001'] : { connection: null } }
  }
  return requests
}

test('clearing the link invalidates the previous deck immediately', async t => {
  const requests = mockApi(t)
  t.mock.method(globalThis, 'fetch', async () => Response.json(deck))
  const ui = await mount(t)
  const input = ui.input('url')
  await ui.paste('https://arkhamdb.com/decklist/view/1')
  await settle()
  assert.equal(ui.save().props.disabled, false)
  input.value = ''
  input.events.input({ target: input })
  await settle()
  assert.equal(ui.save().props.disabled, true)
  await ui.save().props.onClick({ preventDefault() {} })
  assert.ok(!requests.includes('arkham/decks'))
})

test('a deck with an unknown investigator cannot be saved after card validation succeeds', async t => {
  const requests = mockApi(t)
  const { useDbCardStore } = await server.ssrLoadModule('/src/stores/dbCards.ts')
  t.mock.method(globalThis, 'fetch', async () => Response.json({ ...deck, investigator_code: '99999' }))
  const ui = await mount(t)
  t.mock.method(useDbCardStore(), 'getDbCard', () => null)
  await ui.paste('https://arkhamdb.com/decklist/view/1')
  await settle()
  assert.ok(requests.includes('arkham/decks/validate'))
  assert.equal(ui.save().props.disabled, true)
  await ui.save().props.onClick({ preventDefault() {} })
  assert.ok(!requests.includes('arkham/decks'))
})

test('invalid links and failed downloads give feedback without validation', async t => {
  const requests = mockApi(t)
  const fetch = t.mock.method(globalThis, 'fetch', async () => new Response('', { status: 404 }))
  const ui = await mount(t)
  await ui.paste('https://example.org/deck/123')
  assert.ok(ui.hasText('upgrade.unrecognizedUrl'))
  assert.equal(fetch.mock.callCount(), 0)
  await ui.paste('https://arkhamdb.com/deck/view/123')
  assert.ok(ui.hasText('upgrade.fetchFailed'))
  assert.equal(ui.save().props.disabled, true)
  assert.ok(!requests.includes('arkham/decks/validate'))
})

test('a late arkham.build download cannot restore a cleared link', async t => {
  const requests = mockApi(t)
  const pending = Promise.withResolvers()
  const fetch = t.mock.method(globalThis, 'fetch', () => pending.promise)
  const ui = await mount(t)
  const loading = ui.paste('https://arkham.build/decklist/view/2')
  assert.equal(fetch.mock.calls[0].arguments[0], 'https://api.arkham.build/v1/public/share/2?type=decklist')
  await ui.paste('')
  pending.resolve(Response.json(deck))
  await loading
  await settle()
  assert.equal(ui.save().props.disabled, true)
  assert.ok(!requests.includes('arkham/decks/validate'))
})

test('file import validates once and rejects malformed replacements', async t => {
  const requests = mockApi(t)
  const ui = await mount(t)
  await ui.files()
  const input = ui.input('file')
  async function upload(text) {
    input.files = [new File([text], 'deck.json')]
    await input.props.onChange({ target: input })
    await settle()
  }
  await upload(JSON.stringify(deck))
  assert.equal(ui.save().props.disabled, false)
  await upload('{')
  assert.ok(ui.hasText('upgrade.uploadInvalidJson'))
  assert.equal(ui.save().props.disabled, true)
  await upload('{}')
  assert.ok(ui.hasText('upgrade.uploadNotADecklist'))
  assert.equal(requests.filter(url => url === 'arkham/decks/validate').length, 1)
})
