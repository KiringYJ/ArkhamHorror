// Check gameplay coverage against the English sources.
import { readFileSync, existsSync, readdirSync } from 'node:fs'
import { join } from 'node:path'
import { createHash } from 'node:crypto'

export const scopes = ['nightOfTheZealot', 'theDunwichLegacy', 'thePathToCarcosa',
  'theForgottenAge', 'theCircleUndone', 'theDreamEaters', 'theInnsmouthConspiracy']
const hash = s => createHash('sha256').update(s).digest('hex')
const allowedKey = key => !['__proto__','prototype','constructor'].includes(key)
// Flag common Simplified spellings for review. Never rewrite the translation.
const simplified = /[调员线体发与开张检剧战阵断过门择设选组弃动敌]/u

export function auditPlayText(root) {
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
  function checkMessages(path, obj, native, area) {
    const stats = counts[area] ??= {source:0, ready:0, missing:0}
    for (const [key,source] of Object.entries(obj)) {
      if (!allowedKey(key)) throw Error('Unsafe message key')
      const id = path ? path+'.'+key : key
      const saved = see(native,key)
      if (source && typeof source === 'object') {
        checkMessages(id, source, saved, area)
      } else if (typeof source === 'string') {
        stats.source++
        if (area === 'ui' && typeof saved === 'string' && simplified.test(saved)) simplifiedWarnings.push(id)
        if (typeof saved === 'string' && saved.trim()) {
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
      const name = suffix.split('/')[1]
      const prefix = name ? scope+'.'+name : scope
      checkMessages(prefix, data('en',key),
        name ? committed[scope]?.[name] : committed[scope],scope)
    }
  }
  // Limit the UI coverage check to gameplay messages.
  const play = new Set(['newDeck','deckList','deck','chooseDeck','game','deckToolbar','lobby',
    'importGame','claimSeat','gameRow','home','scenarioSettings','campaignSettings','skillTestActions',
    'investigatorRow','scenarioComponent','scenarioDeck','token','slot','draw','enemy','location',
    'encounterDeck','player','phaseTransition','modifier','tooltips','campaignLog','campaignLogView',
    'choice','campaign','campaignLogTooltip','questionFilter','resourcesAria','nav','headings','treachery',
    'cardDetails','cardPool','settingsForm','partnerStatus','pickSupplies','waitingOn'])
  const filtered = Object.fromEntries(Object.entries(data('en','base')).filter(([key,v]) => play.has(key)||typeof v==='string'))
  checkMessages('',filtered,committed,'ui')
  for (const [key,file] of Object.entries({create:'create',phase:'phases',skillTest:'skill_test',gameBar:'game_bar',
    historyPanel:'history_panel',investigator:'investigator',scenario:'scenario',card:'card',upgrade:'upgrade',
    base:'base',log:'log',label:'label',cards:'cards',event:'event',cardOption:'cardOption',campaignLog:'campaignLog',xp:'xp'})) {
    const common = ['log','label','cards','event','cardOption','campaignLog','xp'].includes(file)
    const path = common ? file : 'gameBoard/'+file
    const flat = ['base','cardOption','event','campaignLog'].includes(key)
    checkMessages(flat ? '' : key,data('en',path),
      flat ? committed : committed[key],'ui')
  }
  return {files, counts, gaps, simplifiedWarnings}
}
