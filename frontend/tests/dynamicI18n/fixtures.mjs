import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'

const { dynamicSites } = JSON.parse(readFileSync(
  new URL('../../../backend/arkham-api/i18n-emitted-keys.json', import.meta.url), 'utf8',
))

// Indexes refer to grouped sites. Fail if a binding, reason, count or order changes.
const inventoryHash = 'db23aa3a16b24a2cfbf2128ad70517af7261caa5f118286abe7b11e5d7de9243'

export async function examples() {
  assert.equal(createHash('sha256').update(JSON.stringify(dynamicSites.sites)).digest('hex'), inventoryHash)
  const groups = new Map()
  const rows = []
  function add(index, keys, vars = {}, reason) {
    assert.ok(dynamicSites.sites[index], 'Unknown dynamic site ' + index)
    const list = Array.isArray(keys) ? keys : [keys]
    if (!list.length) assert.ok(reason, 'Explain non-emitting site ' + index)
    if (groups.has(index)) assert.equal(groups.get(index), reason)
    groups.set(index, reason)
    for (const key of list) {
      assert.ok(typeof key === 'string' && key.length > 0 && !reason)
      const emitter = dynamicSites.sites[index].emitter
      const entry = ['p', 'li', 'li.validate', 'li.nested', 'p.validate', 'p.green', 'resolution', 'resolutionWithXp'].includes(emitter)
      rows.push({ index, key, vars, entry, variant: index >= 135 && index <= 196 })
    }
  }
  for (const module of ['common', 'ages', 'homebrew', 'log', 'variants', 'scenarios']) {
    const cases = await import('./' + module + '.mjs')
    cases.default(add)
  }
  assert.deepEqual(dynamicSites.sites.flatMap((_, i) => groups.has(i) ? [] : [i]), [])
  return { rows, groups, total: dynamicSites.total }
}
