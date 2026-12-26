import assert from 'node:assert/strict'
import test from 'node:test'

import cardDataFiles from '../scripts/card-data-files.cjs'

const { isCardDataFilename } = cardDataFiles

test('only English and Traditional Chinese card sources are bundled', () => {
  assert.equal(isCardDataFilename('cards_en.json'), true)
  assert.equal(isCardDataFilename('cards_zh-cn.json'), false)
  assert.equal(isCardDataFilename('cards_fr.json'), false)
  assert.equal(isCardDataFilename('cards_zh.json'), true)
})

test('card data filenames reject unrelated and unsafe paths', () => {
  assert.equal(isCardDataFilename('cards_zh.json.tmp'), false)
  assert.equal(isCardDataFilename('../cards_en.json'), false)
})
