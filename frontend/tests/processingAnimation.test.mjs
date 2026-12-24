import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { build } from 'vite'

test('the processing animation uses only features supported by the light SVG player', () => {
  const source = readFileSync(new URL('../src/assets/processing.json', import.meta.url), 'utf8')
  const animation = JSON.parse(source, (key, value) => {
    if (key === 'x') assert.notEqual(typeof value, 'string', 'Lottie expressions require the full player')
    if (key === 'ef') assert.equal(value.length, 0, 'Layer effects require the full player')
    return value
  })
  assert.equal(animation.fr, 24)
  assert.equal(animation.op - animation.ip, 96)
})

test('the processing component bundles the player lazily without dynamic code evaluation', async () => {
  const { output } = await build({
    logLevel: 'silent',
    build: {
      write: false,
      rollupOptions: {
        input: 'src/arkham/components/ProcessingAnimation.vue',
        preserveEntrySignatures: 'strict',
        onwarn(warning, warn) {
          assert.notEqual(warning.code, 'EVAL', warning.message)
          warn(warning)
        },
      },
    },
  })
  const chunks = output.filter(item => item.type === 'chunk')
  const player = chunks.find(chunk =>
    chunk.moduleIds.some(id => id.endsWith('/lottie-web/build/player/lottie_light.js')),
  )
  assert.ok(player?.isDynamicEntry)
  for (const chunk of chunks) assert.doesNotMatch(chunk.code, /\beval\s*\(/)
})
