import assert from 'node:assert/strict'
import { after, beforeEach, test } from 'node:test'
import { fileURLToPath } from 'node:url'
import vue from '@vitejs/plugin-vue'
import { AxiosError } from 'axios'
import { createPinia, setActivePinia } from 'pinia'
import { createServer } from 'vite'
import { createSSRApp, h } from 'vue'
import { renderToString } from 'vue/server-renderer'
import { createMemoryHistory, createRouter, RouterView } from 'vue-router'

const server = await createServer({
  configFile: false,
  optimizeDeps: { noDiscovery: true },
  resolve: { alias: { '@': fileURLToPath(new URL('../src', import.meta.url)) } },
  plugins: [vue()],
  server: { middlewareMode: true, hmr: false, watch: null },
  appType: 'custom',
})
after(() => server.close())
const { default: api } = await server.ssrLoadModule('/src/api.ts')
const { useUserStore } = await server.ssrLoadModule('/src/stores/user.ts')
const { authErrorKey } = await server.ssrLoadModule('/src/authErrors.ts')
const { verificationRequired, checkGameHealth } = await server.ssrLoadModule('/src/tunnelAccess.ts')
const profile = { username: 'player', email: 'player@example.com', admin: false, beta: false }
const failure = (status, data) => new AxiosError('request failed', undefined, {}, {},
  status ? { status, data } : undefined)

beforeEach(() => {
  verificationRequired.value = false
  setActivePinia(createPinia())
  Object.defineProperty(globalThis, 'localStorage', { configurable: true, value: { setItem() {} } })
  globalThis.document = { cookie: '' }
  globalThis.window = { location: { protocol: 'https:', hostname: 'example.com' } }
  delete api.defaults.headers.common.Authorization
})

test('a Quick Tunnel redirect prompts for email verification without dropping the game login', async t => {
  window.location.hostname = 'test.trycloudflare.com'
  const store = useUserStore()
  api.defaults.adapter = async config => ({
    data: config.url === 'whoami' ? profile : { token: 'valid-game-token' },
  })
  await store.authenticate({})
  const health = t.mock.method(globalThis, 'fetch', async () => ({ type: 'opaqueredirect', ok: false }))
  api.defaults.adapter = async () => { throw failure(401) }
  await store.setCurrentUser()
  assert.equal(health.mock.calls[0].arguments[0], '/health')
  assert.equal(health.mock.calls[0].arguments[1].redirect, 'manual')
  assert.equal(verificationRequired.value, true)
  assert.equal(store.token, 'valid-game-token')
  assert.deepEqual(store.currentUser, profile)
})

test('a healthy tunnel still reports bad credentials and an outage is not a redirect', async t => {
  window.location.hostname = 'test.trycloudflare.com'
  const health = t.mock.method(globalThis, 'fetch', async () => ({ type: 'basic', ok: true }))
  api.defaults.adapter = async () => { throw failure(401) }
  await assert.rejects(useUserStore().authenticate({}), error =>
    authErrorKey(error, 'authenticate') === 'invalidEmailOrPassword')
  assert.equal(verificationRequired.value, false)
  health.mock.mockImplementation(async () => ({ type: 'basic', ok: false }))
  assert.equal(await checkGameHealth(), false)
  assert.equal(verificationRequired.value, false)
  health.mock.mockImplementation(async () => ({ type: 'opaqueredirect', ok: false }))
  assert.equal(await checkGameHealth(), false)
  assert.equal(verificationRequired.value, true)
})

test('only explicit account conflicts and rejected login credentials get specific advice', () => {
  for (const [status, key] of [[400, 'authInvalidInput'], [403, 'authAccessDenied'],
    [429, 'authRateLimited'], [503, 'serviceUnavailable'], [0, 'authConnectionFailed']]) {
    for (const action of ['authenticate', 'register']) assert.equal(authErrorKey(failure(status), action), key)
  }
  assert.equal(authErrorKey(failure(401), 'authenticate'), 'invalidEmailOrPassword')
  assert.equal(authErrorKey(failure(401, '<html>'), 'authenticate'), 'authUnexpectedResponse')
  assert.equal(authErrorKey(failure(401), 'register'), 'authUnexpectedResponse')
  assert.equal(authErrorKey(failure(409), 'register'), 'authUnexpectedResponse')
})

test('a late profile response cannot restore a signed-out session', async () => {
  const store = useUserStore()
  const pending = Promise.withResolvers()
  const started = Promise.withResolvers()
  api.defaults.adapter = async config => {
    if (config.url === 'authenticate') return { data: { token: 'candidate' } }
    started.resolve()
    return pending.promise
  }
  const result = store.authenticate({})
  await started.promise
  store.logout()
  pending.resolve({ data: profile })
  await assert.rejects(result, { key: 'authProfileFailed' })
  assert.equal(store.token, null)
  assert.equal(store.currentUser, null)
  assert.equal(api.defaults.headers.common.Authorization, undefined)
  assert.doesNotMatch(document.cookie, /candidate/)
})

for (const action of ['register', 'authenticate']) {
  test(action + ' waits for the profile before publishing the session', async () => {
    const store = useUserStore()
    const pending = Promise.withResolvers()
    const started = Promise.withResolvers()
    api.defaults.adapter = async config => {
      if (config.url === action) return { data: { token: 'candidate' } }
      started.resolve(config)
      return pending.promise
    }
    const result = store[action]({})
    const request = await started.promise
    assert.equal(request.url, 'whoami')
    assert.equal(request.headers.Authorization, 'Token candidate')
    assert.equal(store.token, null)
    assert.equal(document.cookie, '')
    assert.equal(api.defaults.headers.common.Authorization, undefined)
    pending.resolve({ data: profile })
    await result
    assert.deepEqual(store.currentUser, profile)
    assert.equal(store.token, 'candidate')
    assert.match(document.cookie, /^arkham-token=candidate;/)
    assert.equal(api.defaults.headers.common.Authorization, 'Token candidate')
  })

  test(action + ' rejects unexpected responses and distinguishes profile failures', async () => {
    const store = useUserStore()
    for (const data of ['<html>', {}, { token: ' ' }, { token: 42 }]) {
      api.defaults.adapter = async () => ({ data })
      await assert.rejects(store[action]({}), { key: 'authUnexpectedResponse' })
    }
    for (const response of ['<html>', {}, failure(401)]) {
      api.defaults.adapter = async config => {
        if (config.url === action) return { data: { token: 'candidate' } }
        if (response instanceof Error) throw response
        return { data: response }
      }
      await assert.rejects(store[action]({}), {
        key: action === 'register' ? 'accountCreatedSignIn' : 'authProfileFailed',
      })
      assert.equal(store.currentUser, null)
      assert.equal(store.token, null)
      assert.equal(document.cookie, '')
      assert.equal(api.defaults.headers.common.Authorization, undefined)
    }
  })
}

for (const [view, action, error, key] of [
  ['SignUp', 'register', failure(409, { code: 'registrationConflict' }), 'usernameOrEmailAlreadyTaken'],
  ['SignIn', 'authenticate', failure(503), 'serviceUnavailable'],
]) {
  test(view + ' renders a failed submission as an alert and stays on the form', async t => {
    t.mock.method(globalThis, 'fetch', async () => ({ ok: true }))
    t.mock.timers.enable({ apis: ['setTimeout'] })
    api.defaults.adapter = async () => { throw error }
    const { default: component } = await server.ssrLoadModule('/src/views/' + view + '.vue')
    const form = {
      ...component,
      async setup(props, context) {
        const state = await component.setup(props, context)
        await state[action]()
        return state
      },
    }
    const router = createRouter({ history: createMemoryHistory(), routes: [{ path: '/form', component: form }, { path: '/password-reset', component: {} }] })
    await router.push('/form')
    const app = createSSRApp(() => h(RouterView)).use(router).use(createPinia())
    app.config.globalProperties.$t = k => k
    const html = await renderToString(app)
    assert.match(html, new RegExp('role="alert"[^>]*>' + key + '</div>'))
    assert.equal(router.currentRoute.value.path, '/form')
  })
}

test('registration stays locked while the invitation route is loading', async () => {
  let registrations = 0
  api.defaults.adapter = async config => {
    if (config.url === 'whoami') return { data: profile }
    registrations++
    return { data: { token: 'candidate' } }
  }
  const { default: component } = await server.ssrLoadModule('/src/views/SignUp.vue')
  const navigating = Promise.withResolvers()
  const resume = Promise.withResolvers()
  const form = {
    ...component,
    async setup(props, context) {
      const state = await component.setup(props, context)
      const submission = state.register()
      await navigating.promise
      await state.register()
      resume.resolve()
      await submission
      return state
    },
  }
  const router = createRouter({
    history: createMemoryHistory(),
    routes: [
      { path: '/form', component: form },
      { path: '/join', component: {}, beforeEnter() {
        navigating.resolve()
        return resume.promise
      } },
    ],
  })
  await router.push({ path: '/form', query: { nextUrl: '/join?event=example' } })
  const app = createSSRApp(() => h(RouterView)).use(router).use(createPinia())
  app.config.globalProperties.$t = k => k
  await renderToString(app)
  assert.equal(registrations, 1)
  assert.equal(router.currentRoute.value.fullPath, '/join?event=example')
})
