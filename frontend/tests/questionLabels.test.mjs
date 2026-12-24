import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { after, before, test } from 'node:test'
import { createPinia } from 'pinia'
import { createServer } from 'vite'
import { createSSRApp } from 'vue'
import { renderToString } from 'vue/server-renderer'
import { createI18n } from 'vue-i18n'

let server, component, useDbCardStore, messages
const priest = JSON.parse(readFileSync(new URL('../public/cards_zh.json', import.meta.url), 'utf8'))
  .find(card => card.code === '01116')
before(async () => {
  server = await createServer({
    appType: 'custom', logLevel: 'silent',
    server: { middlewareMode: true, watch: null, hmr: false },
  })
  component = (await server.ssrLoadModule('/src/arkham/components/QuestionChoices.vue')).default
  useDbCardStore = (await server.ssrLoadModule('/src/stores/dbCards.ts')).useDbCardStore
  const { loadLocaleMessages } = await server.ssrLoadModule('/src/locales/messages.ts')
  messages = { 'zh-tw': (await loadLocaleMessages('zh-tw')).messages }
})
after(async () => { await server?.close() })

async function render(labels, { locale = 'zh-tw', target = true, unique = true, card = priest } = {}) {
  const game = {
    skillTest: target ? { target: { tag: 'EnemyTarget', contents: 'e1' } } : null,
    enemies: { e1: { cardCode: 'c' + card.code } }, locations: {},
    activeInvestigatorId: 'c01002',
    investigators: { c01002: { cardCode: 'c01002', name: { title: 'Daisy Walker' } } },
  }
  const choices = labels.map((label, index) => [{ tag: 'Label', label }, index])
  const app = createSSRApp(component, { game, choices })
  app.directive('tooltip', {})
  const pinia = createPinia()
  app.use(pinia)
  const store = useDbCardStore(pinia)
  store.dbCards = [card]
  store.dbCardsIndex.set(card.code, card)
  store.dbCardsIndex.set('01002', { real_name: 'Daisy Walker', name: '黛西·沃克' })
  store.dbCardsByRealName.set(card.real_name, unique ? card : null)
  app.use(createI18n({ legacy: false, locale, messages, fallbackLocale: false, missingWarn: false }))
  const html = await renderToString(app)
  assert.deepEqual(choices.map(([choice, index]) => [choice.label, index]), labels.map((s, i) => [s, i]))
  return html
}

test('combat choices use the target printing and never guess an ambiguous title', async () => {
  const raw = ['Damage Ghoul Priest', 'Evade Ghoul Priest']
  const html = await render(raw, { unique: false })
  assert.match(html, /對食屍鬼祭司造成傷害/)
  assert.match(html, /躲避食屍鬼祭司/)
  assert.match(await render(raw, { target: false }), /躲避食屍鬼祭司/)
  assert.match(await render(raw, { target: false, unique: false }), /躲避Ghoul Priest/)
  assert.match(await render(['Damage Other Enemy']), /對Other Enemy造成傷害/)
  assert.match(await render(raw, { card: { ...priest, name: '<b>title<\/b>' } }), /&lt;b&gt;title&lt;\/b&gt;/)
})

test('amounts, icons, tokens and existing translation keys render in the same choice list', async () => {
  const html = await render([
    'Take 2 horror', 'Use {combat}', 'Done spending additional actions (3 spent so far)',
    'Spend 1-4 {perPlayer} clues, as a group', 'Give Red key', 'Take {sealA} key',
    'Add Hand Slot', 'Amount of Damage/Horror to cancel', '$continue', 'Custom choice',
  ])
  for (const fragment of [
    '承受 2 點恐懼', '使用', 'combat-icon', '已花費 3 次', '全體調查員合計花費 1～4',
    'per-player', '交出紅色鑰匙', '拿取封印', 'seal-a-icon', '增加 1 個手部槽位',
    '要取消的傷害與恐懼點數', '繼續', 'Custom choice',
  ]) assert.ok(html.includes(fragment), fragment)
})

test('legacy labels retain the original text outside Traditional Chinese', async () => {
  for (const locale of ['en', 'zh', 'zh-cn']) {
    const html = await render(['Damage Ghoul Priest', 'Take 2 horror'], { locale })
    assert.match(html, /Damage Ghoul Priest/)
    assert.match(html, /Take 2 horror/)
  }
})

test('damage assignment, swarm damage and reactions resolve with their arguments', async () => {
  const html = await render([
    'Assign 1 damage', 'Assign 2 horror', 'Assign 3 damage and 4 horror',
    'Deal Excess Damage to Host or Swarm?', 'Distribute 5 Ammo', 'Spend Charges',
    'Trigger sealed keyword again', 'Armor of Thorns',
    '{reaction} When you play Intel Report, increase its cost by 2: Change "at your location" to "at a location up to 2 connections away."',
  ])
  for (const fragment of [
    '分配 1 點傷害', '分配 2 點恐懼', '分配 3 點傷害與 4 點恐懼', '頭領卡牌還是蜂擁卡牌',
    '分配 5 個子彈', '花費充能', '再次觸發封印', '荊棘護甲', '情報報告', '最多 2 個連接',
  ]) assert.ok(html.includes(fragment), fragment)
})

test('all built-in token faces and counter types have Traditional Chinese labels', async () => {
  const { tokenOrder, chaosTokenKey } = await server.ssrLoadModule('/src/arkham/types/ChaosToken.ts')
  const { TOKENS } = await server.ssrLoadModule('/src/arkham/types/Token.ts')
  const zh = messages['zh-tw']
  for (const face of tokenOrder) assert.ok(zh.log.token[chaosTokenKey(face)], face)
  for (const token of TOKENS) assert.match(zh.token[token], /\p{Script=Han}/u, token)
  assert.equal(zh.log.token[chaosTokenKey('ElderSign')], '遠古印記')
})

test('additional actions resolve the active printing and token keys use the log terminology', async () => {
  const html = await render([
    'Give Elder Sign key', 'Take Skull key', 'Give Tablet key',
    'Use action from Daisy Walker', 'Lose action from Boon of Hermes',
  ])
  for (const phrase of ['遠古印記', '骷髏', '石板', '黛西·沃克', '赫密士的恩惠']) assert.ok(html.includes(phrase))
})

test('literal choice text stays text in the icon renderer across locales', async () => {
  for (const locale of ['en', 'zh-tw']) {
    const html = await render(['<b>Player text</b> & {combat}'], { locale })
    assert.match(html, /&lt;b&gt;Player text&lt;\/b&gt; &amp;/)
    assert.match(html, /combat-icon/)
  }
})

test('merged Traditional Chinese covers every English message containing words', async () => {
  const { loadLocaleMessages } = await server.ssrLoadModule('/src/locales/messages.ts')
  const english = (await loadLocaleMessages('en')).messages
  const missing = []
  function visit(source, target, prefix) {
    for (const [key, value] of Object.entries(source)) {
      const path = prefix ? prefix + '.' + key : key
      if (value && typeof value === 'object') visit(value, target?.[key], path)
      else if (typeof value === 'string' && /[A-Za-z]/.test(value)
        && (typeof target?.[key] !== 'string' || !target[key].trim())) missing.push(path)
    }
  }
  visit(english, messages['zh-tw'], '')
  assert.deepEqual(missing, [])
})
