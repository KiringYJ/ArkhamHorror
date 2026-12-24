import assert from 'node:assert/strict'
import test from 'node:test'
import { createServer } from 'vite'

test('homebrew fonts resolve catalog-tagged paths and still flag missing files', async (t) => {
  const server = await createServer({
    server: { middlewareMode: true, hmr: false, watch: null },
    appType: 'custom',
    logLevel: 'silent',
    plugins: [{
      name: 'catalog-font-fixture',
      enforce: 'post',
      transform(_, id) {
        if (!id.endsWith('/night-of-vespers/fonts.json')) return null
        return `export default {
          Pristina: new String('fonts/pristina.ttf'),
          Plain: 'fonts/pristina.ttf',
          Styled: { file: 'fonts/pristina.ttf', size: '2em', stroke: '0.1px' },
          Missing: new String('fonts/missing.ttf')
        }`
      },
    }],
  })
  t.after(() => server.close())
  const warn = t.mock.method(console, 'warn', () => {})
  const { homebrewFonts } = await server.ssrLoadModule('/src/arkham/homebrewAssets.ts')
  const find = (family) => homebrewFonts.find((font) => font.family === family)
  assert.match(find('Pristina')?.url, /\/night-of-vespers\/fonts\/pristina\.ttf$/)
  assert.equal(find('Pristina').url, find('Plain').url)
  assert.equal(find('Styled').size, '2em')
  assert.equal(find('Styled').stroke, '0.1px')
  assert.equal(find('Missing'), undefined)
  const warnings = warn.mock.calls.map(({ arguments: [message] }) => message)
    .filter((message) => message.includes('night-of-vespers'))
  assert.equal(warnings.length, 1)
  assert.match(warnings[0], /fonts\/missing\.ttf/)
})
