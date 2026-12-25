import assert from 'node:assert/strict'
import test from 'node:test'
import { createPinia } from 'pinia'
import { createServer } from 'vite'
import { createSSRApp } from 'vue'
import { renderToString } from 'vue/server-renderer'
import { createI18n } from 'vue-i18n'
import { createMemoryHistory, createRouter } from 'vue-router'

test('navigation hides redundant guest links and shows invitations for players with a grant', async t => {
  const server = await createServer({
    appType: 'custom', logLevel: 'silent',
    server: { middlewareMode: true, watch: null, hmr: false, ws: false },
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
  const { default: arkhamRoutes } = await server.ssrLoadModule('/src/arkham/routes/index.ts')
  const { useUserStore } = await server.ssrLoadModule('/src/stores/user.ts')
  const router = createRouter({ history: createMemoryHistory(), routes: [...routes, ...arkhamRoutes] })
  for (const path of ['/about', '/about?support']) {
    await router.push(path)
    assert.equal(router.currentRoute.value.fullPath, '/', path)
  }
  for (const locale of ['en', 'zh-tw']) {
    const messages = await startupMessages(locale, true)
    function renderNav(user = null) {
      const nav = {
        ...NavBar,
        setup(props, context) {
          const state = NavBar.setup(props, context)
          state.expanded.value = true
          return state
        },
      }
      const app = createSSRApp(nav)
      const pinia = createPinia()
      app.component('font-awesome-icon', () => null)
      app.use(pinia)
      useUserStore(pinia).currentUser = user
      app.use(router)
      app.use(createI18n({ legacy: false, locale, messages, fallbackLocale: false }))
      return renderToString(app)
    }
    const nextUrl = '/games/abc/join?event=example'
    await router.push({ path: '/sign-in', query: { nextUrl } })
    const html = await renderNav()
    assert.match(html, /href="\/"/)
    assert.doesNotMatch(html, /href="\/sign-(in|up)/)
    for (const path of ['/sign-up', '/password-reset']) {
      await router.push({ path, query: { nextUrl, invite: 'private' } })
      const links = await renderNav()
      assert.doesNotMatch(links, /href="\/sign-up/)
      const [, href, label] = links.match(/href="(\/sign-in[^"]*)"[^>]*>([^<]+)<\/a>/)
      assert.equal(label, messages[locale].logIn)
      assert.deepEqual(router.resolve(href).query, { nextUrl })
    }
    const player = { username: 'player', email: 'player@example.com', admin: false, beta: false }
    const playerNav = await renderNav(player)
    assert.doesNotMatch(playerNav, /href="\/about/)
    assert.doesNotMatch(playerNav, /href="\/registration-invitations"/)
    const inviter = await renderNav({ ...player, features: ['registrationInvites'] })
    assert.match(inviter, /href="\/registration-invitations"/)
    assert.match(inviter, new RegExp(messages[locale].registrationInvites.title))
  }
})
