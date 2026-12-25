import assert from 'node:assert/strict'
import test from 'node:test'
import { createServer } from 'vite'

// Other test processes create and remove catalog bundles under the Vite root.
// Check the effective server after config merging, including the inline null
// used by tests that previously still installed a watcher.
for (const options of [{}, { watch: null }]) {
  test(`Vite test servers leave catalog builds unwatched (watch: ${options.watch})`, async t => {
    const server = await createServer({
      appType: 'custom',
      logLevel: 'silent',
      server: { middlewareMode: true, hmr: false, ...options },
    })
    t.after(() => server.close())
    assert.equal(server.config.server.watch, null)
    await server.ssrLoadModule('/src/locales/language.ts')
    assert.deepEqual(server.watcher.getWatched(), {})
  })
}
