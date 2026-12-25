import assert from 'node:assert/strict'
import test from 'node:test'
import { createServer } from 'vite'
import { h, nextTick, shallowRef } from 'vue'
import { renderToString } from 'vue/server-renderer'
import { parseFragment } from 'parse5'
import { invitation, useInvitation } from '../src/host/invitation.ts'
import { useController } from '../src/host/controller.ts'

const local = 'http://127.0.0.1:3000',
  external = 'https://test-one-two.trycloudflare.com'
const gid = '1aa1263d-3d04-4da9-8d9b-711baa52e22e'
const state = {
  local,
  up: false,
  public: '',
  shareUnavailable: null,
  count: 0,
  busy: '',
  status: '',
  error: '',
  build: false,
  latest: [],
  log: [],
  art: false,
}

test('preserves join, claim and optional event paths and uses HTTPS', () => {
  for (const route of ['join', 'claim-seat', 'join?event=' + gid]) {
    const fragment = '#/games/' + gid + '/' + route
    for (const prefix of [local, 'http://localhost:3000', external]) {
      assert.equal(invitation(prefix + '/' + fragment, local, external), external + '/' + fragment)
    }
  }
  assert.equal(invitation('', local, external), external + '/')
})
test('rejects irrelevant URLs, malformed IDs, query strings containing credentials and control links', () => {
  const p = '/#/games/' + gid + '/join'
  for (const bad of [
    'file:///a',
    'javascript:alert(0)',
    'http://127.0.0.1:10423' + p,
    local + '/?password=1' + p.slice(1),
    'http://a@127.0.0.1:3000' + p,
    'https://unrelated.example' + p,
    local + p + '?token=test',
    local + '/#/admin',
    local + '/#/games/' + gid,
    local + '/#/games/xx/join',
  ]) {
    assert.throws(() => invitation(bad, local, external))
  }
  assert.throws(() => invitation(local + p, local, 'https://login.example.net'))
})

test('publishing clears email addresses, copying uses the public origin, and stopping clears links', async (t) => {
  const room = shallowRef({ ...state, up: true })
  const { emails, invite, link, copied, copy } = useInvitation(() => room.value)
  emails.value = 'a@example.test'
  room.value = { ...room.value, public: external }
  await nextTick()
  assert.equal(emails.value, '')
  assert.equal(link.value.url, external + '/')
  const path = '/#/games/' + gid + '/claim-seat'
  invite.value = local + path
  await nextTick()
  let written
  Object.defineProperty(navigator, 'clipboard', {
    value: {
      writeText: async (url) => {
        written = url
      },
    },
    configurable: true,
  })
  t.after(() => {
    delete navigator.clipboard
  })
  await copy()
  assert.equal(written, external + path)
  assert.ok(copied.value)
  invite.value = 'bad'
  await nextTick()
  assert.equal(link.value.url, '')
  assert.equal(copied.value, '')
  invite.value = local + path
  room.value = { ...room.value, public: '' }
  await nextTick()
  assert.equal(invite.value, '')
  assert.equal(link.value.url, '')
})

test('competing actions are blocked and polling cannot undo a newer action', async (t) => {
  const panel = useController('test-key')
  const slow = Promise.withResolvers()
  const afterAction = Promise.withResolvers()
  const requests = []
  t.mock.method(globalThis, 'fetch', async (path, options) => {
    assert.equal(options.headers.get('X-Host-Key'), 'test-key')
    assert.equal(options.redirect, 'error')
    assert.equal(options.credentials, 'omit')
    requests.push(path)
    if (requests.length === 1) return slow.promise
    if (path === '/action') {
      assert.equal(options.method, 'POST')
      assert.equal(options.headers.get('Content-Type'), 'application/json')
      assert.deepEqual(JSON.parse(options.body), { action: 'share', value: 'a@example.test' })
      return Response.json({ ok: true })
    }
    return afterAction.promise
  })
  panel.state.value = { ...state, up: true }
  const stale = panel.refresh()
  const sharing = panel.run('share', 'a@example.test')
  await panel.run('stop')
  await new Promise(setImmediate)
  assert.equal(panel.disabled.value, true)
  afterAction.resolve(Response.json({ ...state, up: true, public: external }))
  await sharing
  slow.resolve(Response.json(state))
  await stale
  assert.deepEqual(requests, ['/state', '/action', '/state'])
  assert.equal(panel.state.value.public, external)
})

test('management access failures disable controls until the next good poll', async (t) => {
  const panel = useController('test-key')
  panel.state.value = { ...state, up: true }
  const fetch = t.mock.method(globalThis, 'fetch', async () => new Response(null, { status: 403 }))
  await panel.refresh()
  assert.ok(panel.failure.value)
  assert.equal(panel.disabled.value, true)
  assert.equal(panel.gameAvailable.value, false)
  fetch.mock.mockImplementation(async () => Response.json({ ...state, up: true }))
  await panel.refresh()
  assert.equal(panel.failure.value, '')
  assert.equal(panel.disabled.value, false)
  assert.equal(panel.gameAvailable.value, true)
})

test('the Vue panel reflects game availability, repairs, restore locks and sharing', async (t) => {
  const server = await createServer({
    configFile: 'vite.host.config.js',
    server: { middlewareMode: true, hmr: false, watch: null },
    appType: 'custom',
    logLevel: 'silent',
  })
  t.after(() => server.close())
  const { default: HostPanel } = await server.ssrLoadModule('/HostPanel.vue')
  async function render(overrides) {
    const controller = useController('test-key')
    controller.state.value = { ...state, ...overrides }
    const html = await renderToString(h(HostPanel, { controller }))
    const elements = {}
    function visit(node) {
      const attrs = Object.fromEntries((node.attrs || []).map(({ name, value }) => [name, value]))
      if (attrs.id) {
        assert.ok(!Object.hasOwn(elements, attrs.id))
        elements[attrs.id] = attrs
      }
      node.childNodes?.forEach(visit)
    }
    visit(parseFragment(html))
    return elements
  }
  const down = await render({ build: true, error: 'Docker Desktop' })
  assert.ok(down.trouble && down.compile)
  assert.ok(!down.registry && !down.retryDownload)
  assert.ok(!('disabled' in down.build))
  assert.ok(!('disabled' in down.start))
  assert.ok('disabled' in down.share)
  const paused = await render({ up: true, shareUnavailable: 'Cloudflare #1752' })
  assert.equal(paused.open.href, local + '/')
  assert.ok(paused.sharingPaused && !paused.emails)
  assert.ok('disabled' in paused.share && !('disabled' in paused.test))
  const unspecified = await render({ up: true, shareUnavailable: undefined })
  assert.ok('disabled' in unspecified.share)
  const denied = { ghcrAuth: true, build: true, error: 'Docker unauthorized' }
  for (const release of [false, true]) {
    const repair = await render({ ...denied, release })
    assert.ok(repair.registry && !repair.trouble && !repair.releaseChoice)
    for (const id of ['copyLogin', 'retryDownload', 'build']) {
      assert.ok(!('disabled' in repair[id]), id)
    }
  }
  for (const overrides of [{ busy: 'start' }, { up: true }, { build: false }]) {
    const unavailable = await render({ ...denied, ...overrides })
    assert.ok(!unavailable.registry && !unavailable.retryDownload)
  }
  const busy = await render({
    up: true,
    busy: 'restore',
    latest: ['arkham_20261223_120005_test.dump'],
  })
  for (const id of ['test', 'share', 'stop', 'backup', 'restore', 'exit'])
    assert.ok('disabled' in busy[id], id)
  assert.ok(!('href' in busy.open))
  const shared = await render({ up: true, public: external, count: 1, shareUnavailable: 'Cloudflare #1752' })
  assert.equal(shared.open.href, local + '/')
  assert.ok(shared.sharing && !shared.privatePanel)
  assert.equal(shared.result.value, external + '/')
  assert.ok(!('disabled' in shared.copy))
  assert.ok(!('disabled' in shared.private))
  assert.ok('disabled' in shared.test)
})
