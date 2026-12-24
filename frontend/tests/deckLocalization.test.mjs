import assert from 'node:assert/strict'
import test from 'node:test'
import { fileURLToPath, URL } from 'node:url'
import { createPinia, setActivePinia } from 'pinia'
import { createServer } from 'vite'

test('challenge requirements localize display names without changing deck eligibility', async (testContext) => {
  const server = await createServer({
    root: fileURLToPath(new URL('..', import.meta.url)),
    appType: 'custom',
    logLevel: 'silent',
    server: { middlewareMode: true, hmr: false },
  })
  testContext.after(() => server.close())
  const { deckRequirementDescriptions, deckRestrictionError } =
    await server.ssrLoadModule('/src/arkham/deckRestrictions.ts')
  const { useDbCardStore } = await server.ssrLoadModule('/src/stores/dbCards.ts')
  setActivePinia(createPinia())
  const store = useDbCardStore()
  const daisy = { code: '01002', name: '黛西·沃克', real_name: 'Daisy Walker' }
  store.dbCards = [daisy]
  store.dbCardsIndex.set(daisy.code, daisy)
  const translate = (key, params) => JSON.stringify([key, params])
  const [required, tomes] = deckRequirementDescriptions('c90004', undefined, translate)
  assert.deepEqual(JSON.parse(required), ['deckRestrictions.requireInvestigator', { name: daisy.name }])
  assert.equal(JSON.parse(tomes)[0], 'deckRestrictions.tomes')

  const other = { investigator_code: '01001', slots: {} }
  const check = (deck, chosen = []) => deckRestrictionError('90004', deck, chosen, undefined, translate)
  assert.equal(check(other), required)
  assert.equal(check(other, ['c90001']), null)
  const parallel = { investigator_code: '90001', slots: { c01031: 3 } }
  assert.deepEqual(JSON.parse(check(parallel)), ['deckRestrictions.tomesError', { count: 3, minimum: 4 }])
  assert.equal(check({ ...parallel, slots: { c01031: 2, '01035': 2 } }), null)
})
