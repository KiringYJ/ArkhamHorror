import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import test from 'node:test'
import ts from 'typescript'

const source = await readFile(new URL('../src/authToken.ts', import.meta.url), 'utf8')
const { outputText } = ts.transpileModule(source, {
  compilerOptions: { module: ts.ModuleKind.ES2022, target: ts.ScriptTarget.ES2022 },
})

function loadAuthToken(protocol, env) {
  const browser = `
    import.meta.env = ${JSON.stringify(env)}
    export const document = { cookie: '' }
    const window = { location: { protocol: ${JSON.stringify(protocol)} } }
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

test('login uses a host-only cookie when the shared domain is unset', async () => {
  const { document, setToken } = await loadAuthToken('http:', {})
  setToken('sample-token')
  assert.match(document.cookie, /^arkham-token=sample-token;/)
  assert.doesNotMatch(document.cookie, /; (Domain=|Secure)/)
})
