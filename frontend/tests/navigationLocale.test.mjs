import assert from 'node:assert/strict'
import test from 'node:test'
import { createPinia } from 'pinia'
import { createServer } from 'vite'
import { createSSRApp } from 'vue'
import { renderToString } from 'vue/server-renderer'
import { createI18n } from 'vue-i18n'
import { createMemoryHistory, createRouter } from 'vue-router'

test('guest navigation resolves both account links using the startup messages', async t => {
  const server = await createServer({
    appType: 'custom', logLevel: 'silent',
    server: { middlewareMode: true, watch: null, hmr: false },
  })
  t.after(() => server.close())
  const storage = Object.getOwnPropertyDescriptor(globalThis, 'localStorage')
  Object.defineProperty(globalThis, 'localStorage', { configurable: true, value: { getItem: () => null } })
  t.after(() => {
    if (storage) Object.defineProperty(globalThis, 'localStorage', storage)
    else delete globalThis.localStorage
  })
  const { startupMessages } = await server.ssrLoadModule('/src/startupMessages.ts')
  const { default: NavBar } = await server.ssrLoadModule('/src/components/NavBar.vue')
  const { default: routes } = await server.ssrLoadModule('/src/routes/index.ts')
  for (const locale of ['en', 'zh-tw']) {
    const messages = await startupMessages(locale, true)
    const router = createRouter({ history: createMemoryHistory(), routes })
    function renderNav() {
      const app = createSSRApp(NavBar)
      app.component('font-awesome-icon', () => null)
      app.use(createPinia())
      app.use(router)
      app.use(createI18n({ legacy: false, locale, messages, fallbackLocale: false }))
      return renderToString(app)
    }
    const html = await renderNav()
    for (const [path, key] of [['/sign-in', 'logIn'], ['/sign-up', 'register']]) {
      const label = messages[locale][key]
      assert.ok(label)
      assert.match(html, new RegExp('href="' + path + '"[^>]*>' + label + '</a>'))
    }
    const nextUrl = '/games/abc/join?event=example'
    for (const [from, to] of [['/sign-in', '/sign-up'], ['/sign-up', '/sign-in']]) {
      await router.push({ path: from, query: { nextUrl, unrelated: 'discard' } })
      const links = await renderNav()
      const href = links.match(new RegExp('href="(' + to + '[^"]*)"'))[1]
      assert.deepEqual(router.resolve(href).query, { nextUrl })
    }
  }
})
