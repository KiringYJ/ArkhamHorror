// Check gameplay coverage against the English sources and assemble the local overlay.
import { readFileSync, existsSync, readdirSync } from 'node:fs'
import { join } from 'node:path'
import { createHash } from 'node:crypto'

export const scopes = ['nightOfTheZealot', 'theDunwichLegacy', 'thePathToCarcosa',
  'theForgottenAge', 'theCircleUndone', 'theDreamEaters', 'theInnsmouthConspiracy']
const han = s => typeof s === 'string' && /\p{Script=Han}/u.test(s)
const hash = s => createHash('sha256').update(s).digest('hex')
const allowedKey = key => !['__proto__','prototype','constructor'].includes(key)
const brands = new Set(['arkham.build', 'ArkhamDB', 'Tabletop Simulator'])
const symbolic = text => !/\p{L}/u.test(text.replace(/@:[a-zA-Z0-9_.]+|<[^>]*>|\{[^}]*\}/g, ''))
// Flag common Simplified spellings for review. Never rewrite the translation.
const simplified = /[调员线体发与开张检剧战阵断过门择设选组弃动敌]/u

export function fillPlayText(root, campaigns, chinese, additions) {
  const files = {}, counts = {}, gaps = [], simplifiedWarnings = []
  const data = (lang,path) => {
    const key = lang+'/'+path+'.json'
    const file = join(root,'src/locales',key)
    if (!existsSync(file)) return {}
    const raw = readFileSync(file,'utf8').replaceAll('\r\n','\n')
    files[key] = hash(raw)
    return JSON.parse(raw)
  }
  const committed = {...data('zh-tw','base'), ...data('zh-tw','campaigns')}
  for (const file of readdirSync(join(root, 'src/locales/zh-tw/guides')).sort()) {
    if (file.endsWith('.json')) {
      const scope = file.slice(0, -5)
      committed[scope] = data('zh-tw', 'guides/' + scope)
    }
  }
  const see = (obj,key) => obj && Object.hasOwn(obj,key) ? obj[key] : undefined
  function checkMessages(path, obj, dest, native, area) {
    const stats = counts[area] ??= {source:0, ready:0, missing:0}
    for (const [key,source] of Object.entries(obj)) {
      if (!allowedKey(key)) throw Error('Unsafe message key')
      const id = path ? path+'.'+key : key
      const saved = see(native,key)
      if (source && typeof source === 'object') {
        if (!Object.hasOwn(dest,key)) dest[key] = Array.isArray(source) ? [] : {}
        if (typeof dest[key] === 'object') checkMessages(id, source, dest[key], saved, area)
        if (!Object.keys(dest[key]).length) delete dest[key]
      } else if (typeof source === 'string') {
        stats.source++
        if (area === 'ui' && typeof saved === 'string' && simplified.test(saved)) simplifiedWarnings.push(id)
        if ([saved, see(dest,key)].some(value => typeof value === 'string' && value.trim())) {
          stats.ready++
        } else if (symbolic(source) || brands.has(source)) {
          dest[key] = source
          stats.ready++
        } else {
          gaps.push(id)
          stats.missing++
        }
      }
    }
  }
  for (const scope of scopes) {
    const path = join(root,'src/locales/en',scope,'scenarios')
    const files = ['base', ...readdirSync(path).sort().filter(x=>x.endsWith('.json')).map(x=>'scenarios/'+x.slice(0,-5))]
    for (const suffix of files) {
      const key = scope+'/'+suffix
      const tree = campaigns[scope] ??= {}
      const name = suffix.split('/')[1]
      const dest = name ? tree[name] ??= {} : tree
      const prefix = name ? scope+'.'+name : scope
      checkMessages(prefix, data('en',key), dest,
        name ? committed[scope]?.[name] : committed[scope],scope)
    }
  }
  // Limit the UI coverage check to gameplay messages.
  const play = new Set(['newDeck','deckList','deck','chooseDeck','game','deckToolbar','lobby',
    'importGame','claimSeat','gameRow','home','scenarioSettings','campaignSettings','skillTestActions',
    'investigatorRow','scenarioComponent','scenarioDeck','token','slot','draw','enemy','location',
    'encounterDeck','player','phaseTransition','modifier','tooltips','campaignLog','campaignLogView',
    'choice','campaign','campaignLogTooltip','questionFilter','resourcesAria','nav','headings','treachery',
    'cardDetails','cardPool','cardBuilder','settingsForm','partnerStatus','pickSupplies','waitingOn'])
  const filtered = Object.fromEntries(Object.entries(data('en','base')).filter(([key,v]) => play.has(key)||typeof v==='string'))
  checkMessages('',filtered,campaigns,committed,'ui')
  for (const [key,file] of Object.entries({create:'create',phase:'phases',skillTest:'skill_test',gameBar:'game_bar',
    historyPanel:'history_panel',investigator:'investigator',scenario:'scenario',card:'card',upgrade:'upgrade',
    base:'base',log:'log',label:'label',cards:'cards',event:'event',cardOption:'cardOption',campaignLog:'campaignLog',xp:'xp'})) {
    const common = ['log','label','cards','event','cardOption','campaignLog','xp'].includes(file)
    const path = common ? file : 'gameBoard/'+file
    const flat = ['base','cardOption','event','campaignLog'].includes(key)
    if (!flat && !campaigns[key]) campaigns[key] = {}
    checkMessages(flat ? '' : key,data('en',path),
      flat ? campaigns : campaigns[key],flat ? committed : committed[key],'ui')
  }
  if (campaigns.cards?.label) (campaigns.label ??= {}).cards = campaigns.cards.label
  if (campaigns.theForgottenAge) campaigns.returnToTheForgottenAge = campaigns.theForgottenAge
  // Scenario identifiers are the codes on the reference cards. Use the
  // existing Traditional name for both the lobby and the catalog view.
  const names = { campaigns: {}, scenarios: {} }
  for (const [key, name] of Object.entries(committed.campaignNames)) {
    if (/^0[1-7]$/.test(key)) names.campaigns[key] = { name }
  }
  const scenarios = campaigns.scenarioNames ??= {}
  for (const card of chinese) {
    const id = card.code
    if (card.type_code !== 'scenario' || !/^0[1-7]\d{3}$/.test(id)) continue
    const value = committed.scenarioNames[id] ?? additions[id]?.name ?? card.name
    if (!han(value)) continue
    if (id === '04205') {
      scenarios['04205a'] = committed.scenarioNames['04205a'] ?? value + '，第一章'
      scenarios['04205b'] = committed.scenarioNames['04205b'] ?? value + '，第二章'
    } else scenarios[id] = value
  }
  for (const [key, name] of Object.entries(scenarios)) names.scenarios[key] = { name }
  campaigns.catalogNames = names
  return {files, counts, gaps, simplifiedWarnings, scenarioCodes:Object.keys(scenarios).sort()}
}
