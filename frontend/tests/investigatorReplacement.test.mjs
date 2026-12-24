import assert from 'node:assert/strict'
import { after, before, test } from 'node:test'
import { createPinia } from 'pinia'
import { createServer } from 'vite'
import { createSSRApp } from 'vue'
import { renderToString } from 'vue/server-renderer'
import { createI18n } from 'vue-i18n'

let server
before(async () => {
  server = await createServer({
    appType: 'custom',
    logLevel: 'silent',
    server: { middlewareMode: true, hmr: false },
  })
  globalThis.localStorage = { getItem: () => null }
})
after(async () => {
  await server.close()
  delete globalThis.localStorage
})

async function render(component, props) {
  const { default: view } = await server.ssrLoadModule(`/src/arkham/components/${component}.vue`)
  const app = createSSRApp(view, props)
  app.use(createPinia())
  app.use(createI18n({ legacy: false, missingWarn: false, fallbackWarn: false }))
  app.directive('tooltip', {})
  globalThis.document = new EventTarget()
  try {
    return await renderToString(app)
  } finally {
    delete globalThis.document
  }
}

test('token exchange keeps both portraits if an investigator has left play', async () => {
  const html = await render('ExchangeTokens', {
    game: { investigators: { c01001: { cardCode: '90001', form: { tag: 'RegularForm' } } } },
    investigator1: 'c01001', investigator1Amount: 2,
    investigator2: 'c01002', investigator2Amount: 1,
    token: 'Clue', source: {},
  })
  assert.match(html, /portraits\/90001\.jpg/)
  assert.match(html, /portraits\/01002\.jpg/)
})

function upgradePrompt(tag, question) {
  const playerId = 'p1'
  const game = {
    question: { [playerId]: question },
    investigators: { c01001: { id: 'c01001', playerId, xp: 1, spentXp: 0 } },
    killedInvestigators: { c01002: { id: 'c01002', playerId: null } },
    campaign: {
      log: { recordedSets: {
        'base.key.drivenInsaneInvestigators': [{ recordType: 'RecordableCardCode', tag, contents: 'c01001' }],
      } },
      xpBreakdown: [],
    },
  }
  return render('UpgradeDeck', { game, playerId })
}

test('a labelled upgrade question still offers the eliminated seat a replacement', async () => {
  const html = await upgradePrompt('Recorded', {
    tag: 'QuestionLabel', label: 'Choose a deck', question: { tag: 'ChooseUpgradeDeck' },
  })
  assert.match(html, /class="killed-prompt"/)
  assert.match(html, /portraits\/01001\.jpg/)
  assert.doesNotMatch(html, /class="skip"/)
})

test('a crossed-out insanity entry permits normal deck upgrades', async () => {
  const html = await upgradePrompt('CrossedOut', { tag: 'ChooseUpgradeDeck' })
  assert.doesNotMatch(html, /class="killed-prompt"/)
  assert.match(html, /class="skip"/)
})
