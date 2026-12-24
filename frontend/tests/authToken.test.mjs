import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import test from 'node:test'
import ts from 'typescript'

const source = await readFile(new URL('../src/authToken.ts', import.meta.url), 'utf8')
const { outputText } = ts.transpileModule(source, {
  compilerOptions: { module: ts.ModuleKind.ES2022, target: ts.ScriptTarget.ES2022 },
})

function loadAuthToken(protocol, env, hostname = 'play.example.com') {
  const browser = `
    import.meta.env = ${JSON.stringify(env)}
    export const document = { cookie: '' }
    const window = { location: ${JSON.stringify({ protocol, hostname })} }
    const storage = new Map()
    const localStorage = {
      getItem: key => storage.get(key) ?? null,
      setItem: (key, value) => storage.set(key, value),
      removeItem: key => storage.delete(key),
    }
  `
  return import(`data:text/javascript;base64,${Buffer.from(browser + outputText).toString('base64')}`)
}

test('login and logout use the configured domain on HTTPS', async () => {
  const { document, setToken, clearToken } = await loadAuthToken('https:', {
    VITE_SHARED_LOGIN_DOMAIN: 'example.com',
  })
  setToken('sample-token')
  assert.match(document.cookie, /^arkham-token=sample-token;/)
  assert.match(document.cookie, /; Domain=example\.com;/)
  assert.match(document.cookie, /; Secure$/)

  clearToken()
  assert.match(document.cookie, /^arkham-token=;.*; Max-Age=0;/)
  assert.match(document.cookie, /; Domain=example\.com;/)
  assert.match(document.cookie, /; Secure$/)
})

// Keep host-only and Domain cookies separate, as browsers do on subdomains.
// A write expires only the matching name, path and domain.
function scopedCookies(document) {
  const jar = new Map()
  Object.defineProperty(document, 'cookie', {
    get: () => [...jar.values()].join('; '),
    set(value) {
      const [pair, ...attributes] = value.split('; ')
      const domain = attributes.find(a => a.startsWith('Domain='))?.slice(7).replace(/^\./, '')
      const path = attributes.find(a => a.startsWith('Path='))
      const key = [pair.split('=')[0], domain, path].join('|')
      if (attributes.includes('Max-Age=0')) jar.delete(key)
      else jar.set(key, pair)
    },
  })
}

test('logout after a host-only upgrade removes an older parent-domain login', async () => {
  const auth = await loadAuthToken('https:', {}, 'play.eu.arkhamhorror.app')
  scopedCookies(auth.document)
  auth.document.cookie = 'arkham-token=old; Path=/; Domain=.arkhamhorror.app; Secure'
  auth.document.cookie = 'language=en; Path=/; Domain=.arkhamhorror.app'
  assert.equal(auth.getToken(), 'old')
  auth.setToken('old')
  auth.clearToken()
  assert.equal(auth.getToken(), null)
  assert.equal(auth.document.cookie, 'language=en')
})

test('logout after enabling sharing removes a previous host-only login too', async () => {
  const auth = await loadAuthToken('https:', { VITE_SHARED_LOGIN_DOMAIN: 'example.org' }, 'play.example.org')
  scopedCookies(auth.document)
  auth.document.cookie = 'arkham-token=old; Path=/; Secure'
  auth.setToken('shared')
  auth.clearToken()
  assert.equal(auth.getToken(), null)
  assert.equal(auth.document.cookie, '')
})

test('login uses a host-only cookie when the shared domain is unset', async () => {
  const { document, setToken } = await loadAuthToken('http:', {})
  setToken('sample-token')
  assert.match(document.cookie, /^arkham-token=sample-token;/)
  assert.doesNotMatch(document.cookie, /; (Domain=|Secure)/)
})
