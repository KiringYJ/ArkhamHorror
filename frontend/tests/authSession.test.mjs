import assert from 'node:assert/strict'
import { after, beforeEach, test } from 'node:test'
import { fileURLToPath } from 'node:url'
import vue from '@vitejs/plugin-vue'
import { AxiosError } from 'axios'
import { createPinia, setActivePinia } from 'pinia'
import { createServer } from 'vite'
import { createSSRApp, h } from 'vue'
import { renderToString } from 'vue/server-renderer'
import { createI18n } from 'vue-i18n'
import { createMemoryHistory, createRouter, RouterView } from 'vue-router'

const server = await createServer({
  configFile: false,
  optimizeDeps: { noDiscovery: true },
  resolve: { alias: { '@': fileURLToPath(new URL('../src', import.meta.url)) } },
  plugins: [vue()],
  server: { middlewareMode: true, hmr: false, ws: false, watch: null },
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
  globalThis.window = { location: { protocol: 'https:', hostname: 'example.com', origin: 'https://example.com' } }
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
  assert.equal(authErrorKey(failure(403, { code: 'registrationInvitationRequired' }), 'register'), 'registrationInvitationRequired')
  assert.equal(authErrorKey(failure(403, { code: 'registrationInvitationRequired' }), 'authenticate'), 'authAccessDenied')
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
  ['SignUp', 'register', failure(403, { code: 'registrationInvitationRequired' }), 'registrationInvitationRequired'],
  ['SignIn', 'authenticate', failure(503), 'serviceUnavailable'],
]) {
  test(view + ' renders ' + key + ' as an alert and stays on the form', async t => {
    t.mock.method(globalThis, 'fetch', async () => ({ ok: true }))
    t.mock.timers.enable({ apis: ['setTimeout'] })
    api.defaults.adapter = async config => {
      if (action === 'register') {
        assert.deepEqual(JSON.parse(config.data), { username: '', email: '', password: '' })
      }
      throw error
    }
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
  const registrations = []
  api.defaults.adapter = async config => {
    if (config.url === 'whoami') return { data: profile }
    registrations.push(JSON.parse(config.data))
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
  await router.push({ path: '/form', query: { nextUrl: '/join?event=example', invite: 'test-code+&' } })
  const app = createSSRApp(() => h(RouterView)).use(router).use(createPinia())
  app.config.globalProperties.$t = k => k
  await renderToString(app)
  assert.deepEqual(registrations, [{ username: '', email: '', password: '', invitationCode: 'test-code+&' }])
  assert.equal(router.currentRoute.value.fullPath, '/join?event=example')
})

test('the invitation panel handles disabled registration, invite management, and revoked access', async () => {
  const { default: component } = await server.ssrLoadModule('/src/components/admin/RegistrationInvites.vue')
  const code = 'test-code+&'
  const invite = { id: 'f10caea4-e959-4b96-b270-510e49acfd9d', expiresAt: '2027-01-01T01:00:00Z' }
  const earlier = { id: '9ed5ee2c-c8b6-4a91-bea2-296be5b99226', expiresAt: '2026-12-31T01:00:00Z' }
  const router = createRouter({
    history: createMemoryHistory(),
    routes: [{ path: '/sign-up', name: 'SignUp', component: {} }],
  })
  await router.push('/sign-up')

  async function render(enabled, act, { getFailures = 0, standalone = false, revoked = false } = {}) {
    let entries = enabled ? [earlier] : []
    const requests = []
    api.defaults.adapter = async config => {
      assert.equal(config.url, 'admin/registration-invites')
      requests.push(config.method)
      if (revoked) throw failure(403)
      if (config.method === 'post') {
        assert.deepEqual(JSON.parse(config.data), {})
        entries.push(invite)
        return { data: { code, id: invite.id } }
      }
      if (config.method === 'delete') {
        const id = JSON.parse(config.data).id
        assert.ok(entries.some(entry => entry.id === id))
        entries = entries.filter(entry => entry.id !== id)
        return { data: null }
      }
      assert.equal(config.method, 'get')
      if (getFailures > 0) {
        getFailures--
        throw failure(503)
      }
      return { data: { enabled, invitations: entries } }
    }
    const panel = {
      ...component,
      async setup(props, context) {
        const state = await component.setup(props, context)
        await state.loadInvites()
        await act(state, () => { revoked = true })
        return state
      },
    }
    const app = createSSRApp(panel, { standalone }).use(router)
      .use(createI18n({ legacy: false, missingWarn: false, fallbackWarn: false }))
    return { html: await renderToString(app), requests }
  }

  const disabled = await render(false, state => state.createInvite())
  assert.deepEqual(disabled.requests, ['get'])
  assert.doesNotMatch(disabled.html, /registration-invites-title/)

  const unavailable = await render(true, state => state.createInvite(), { getFailures: 1 })
  assert.deepEqual(unavailable.requests, ['get'])
  assert.match(unavailable.html, /role="alert"[^>]*>registrationInvites.loadFailed/)
  assert.match(unavailable.html, /registrationInvites.retry/)
  assert.doesNotMatch(unavailable.html, /registrationInvites.create/)

  const created = await render(true, async state => {
    await state.loadInvites()
    await state.createInvite()
  }, { getFailures: 1 })
  assert.deepEqual(created.requests, ['get', 'get', 'post', 'get'])
  assert.match(created.html, new RegExp('registrationInvites.id <code[^>]*>' + invite.id))
  assert.match(created.html, new RegExp('class="current-invite"[^>]*><code[^>]*>' + invite.id))
  assert.doesNotMatch(created.html, /registrationInvites.loadFailed/)
  const link = created.html.match(/value="(https:\/\/example\.com\/#\/sign-up\?invite=[^"]+)"/)[1]
  assert.equal(router.resolve(new URL(link).hash.slice(1)).query.invite, code)

  const revoked = await render(true, async state => {
    await state.createInvite()
    await state.revokeInvite(earlier.id)
    assert.equal(state.generated.value.id, invite.id)
    await state.revokeInvite(invite.id)
  })
  assert.deepEqual(revoked.requests, ['get', 'post', 'get', 'delete', 'get', 'delete', 'get'])
  assert.doesNotMatch(revoked.html, new RegExp(invite.id + '|registration-invite-link'))

  const inviter = await render(true, state => state.createInvite(), { standalone: true })
  assert.deepEqual(inviter.requests, ['get', 'post', 'get'])
  assert.match(inviter.html, /registration-invite-link/)

  const noGrant = await render(true, state => state.createInvite(), { standalone: true, revoked: true })
  assert.deepEqual(noGrant.requests, ['get'])
  assert.match(noGrant.html, /role="alert"[^>]*>registrationInvites.accessDenied/)
  assert.doesNotMatch(noGrant.html, /registrationInvites.create|registration-invite-link/)

  const lostGrant = await render(true, async (state, revokeGrant) => {
    await state.createInvite()
    revokeGrant()
    await state.revokeInvite(earlier.id)
  }, { standalone: true })
  assert.deepEqual(lostGrant.requests, ['get', 'post', 'get', 'delete'])
  assert.match(lostGrant.html, /role="alert"[^>]*>registrationInvites.accessDenied/)
  assert.doesNotMatch(lostGrant.html, new RegExp(invite.id + '|' + earlier.id + '|registration-invite-link'))
})
