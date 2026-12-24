import assert from 'node:assert/strict'
import test from 'node:test'
import { reloadIfMissingAsset, reloadIfStaleChunk } from '../src/chunkRecovery.ts'

test('missing hashed assets and stale imports share the same reload cooldown', t => {
  const original = Object.getOwnPropertyDescriptor(globalThis, 'sessionStorage')
  const storage = new Map()
  const reload = t.mock.fn()
  Object.defineProperty(globalThis, 'sessionStorage', {
    configurable: true,
    value: { getItem: key => storage.get(key), setItem: (key, value) => storage.set(key, value) },
  })
  globalThis.window = { location: { reload } }
  t.after(() => {
    delete globalThis.window
    if (original) Object.defineProperty(globalThis, 'sessionStorage', original)
    else delete globalThis.sessionStorage
  })
  for (const status of [200, 401, 403, 429, 500]) assert.equal(reloadIfMissingAsset(status), false)
  assert.equal(reloadIfMissingAsset(404), true)
  assert.equal(reloadIfMissingAsset(410), false)
  assert.equal(reloadIfStaleChunk(new Error('Failed to fetch dynamically imported module')), false)
  storage.clear()
  assert.equal(reloadIfMissingAsset(410), true)
  assert.equal(reload.mock.callCount(), 2)
})
