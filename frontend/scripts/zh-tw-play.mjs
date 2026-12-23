// Optional, local-only draft for selected missing gameplay and guide strings.
// Never reads a Simplified card export. Never writes to tracked locales.
import { readFileSync, existsSync, readdirSync } from 'node:fs'
import { join } from 'node:path'
import { createHash } from 'node:crypto'

export const scopes = ['nightOfTheZealot', 'theDunwichLegacy', 'thePathToCarcosa',
  'theForgottenAge', 'theCircleUndone', 'theDreamEaters', 'theInnsmouthConspiracy']
const han = s => typeof s === 'string' && /\p{Script=Han}/u.test(s)
const variables = s => [...new Set(s.match(/\{[a-zA-Z0-9_$]+\}/g) ?? [])].sort().join('|')
const hash = s => createHash('sha256').update(s).digest('hex')
const words = {
  '調査員':'調查員','敵軍階段':'敵人階段','卡組':'牌組','戰役日誌':'戰役紀錄',
  '劇本日誌':'劇本紀錄','冒險設置':'劇本設置','食尸鬼':'食屍鬼','卡爾克薩':'卡爾克薩',
  '詭鎮奇談':'詭鎮奇談','阿卡姆市':'阿卡姆市','緋紅鑰匙':'緋紅密鑰',
}
const ui = {
  '創建':'建立','跟朋友一起':'與好友一起','自定義':'自訂','電子郵箱':'電子信箱',
  '賬號':'帳號','登錄':'登入','退出登錄':'登出','郵箱':'信箱','粘貼':'貼上',
  '數據':'資料','鏈接':'連結','屏幕':'螢幕','顯示器':'螢幕','設置':'設定',
  '日誌':'紀錄','默認':'預設','用戶名':'使用者名稱','用戶':'使用者','服務器':'伺服器',
  '調試':'除錯','快捷鍵':'快速鍵','空格鍵':'空白鍵','加載':'載入','撤銷':'復原',
  '單擊':'點選','點擊':'點選','鼠標':'滑鼠','菜單':'選單','保存':'儲存','導入':'匯入',
  '導出':'匯出','文件':'檔案','搜索':'搜尋','過濾':'篩選','文本':'文字','圖標':'圖示',
}

function stage(entries) {
  const longest = new Map()
  for (const key of entries.keys()) longest.set(key[0], Math.max(key.length, longest.get(key[0]) || 0))
  return input => {
    let out = ''
    for (let i = 0; i < input.length;) {
      let n = Math.min(input.length-i, longest.get(input[i]) || 1)
      while (n > 1 && !entries.has(input.slice(i, i+n))) n--
      const token = input.slice(i,i+n)
      out += entries.get(token) ?? token
      i += n
    }
    return out
  }
}

export function taiwanDraft(directory) {
  const dictionary = (...files) => {
    const map = new Map()
    for (const file of files) {
      for (const line of readFileSync(join(directory,file+'.txt'),'utf8').split(/\r?\n/)) {
        if (!line || line.startsWith('#')) continue
        const [src,dst] = line.split('\t')
        if (!src || !dst || /[<>{}]/.test(dst)) throw Error('Unexpected dictionary entry in '+file)
        map.set(src,dst.split(' ')[0])
      }
    }
    return stage(map)
  }
  const first = dictionary('STCharacters','STPhrases')
  const second = dictionary('TWVariants','TWVariantsPhrases')
  const prose = stage(new Map(Object.entries(words)))
  const menus = stage(new Map(Object.entries({...words, ...ui})))
  // Never mutate HTML attributes, icon placeholders, URLs or translation references.
  const markup = /(<[^<>]+>|\{[^{}]*\}|\[[a-zA-Z_0-9:-]+\]|@:[\w.]+|https?:\/\/[^\s<>"]+)/g
  return (text, menu) => text.split(markup).map((part,i) =>
    i%2 || !han(part) ? part : (menu ? menus : prose)(second(first(part)))).join('')
}

const allowedKey = key => !['__proto__','prototype','constructor'].includes(key)
const valid = (s, original) => han(s) && variables(s) === variables(original)
  && !/<(?:script|iframe|object|embed)\b|\son[a-z]+\s*=|javascript:/i.test(s)
export function fillPlayText(root, directory, campaigns, chinese, additions) {
  const convert = taiwanDraft(directory)
  const files = {}, counts = {}, gaps = [], provenance = {}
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
  function missing(path, obj, older, simplified, dest, native, area) {
    const stats = counts[area] ??= {source:0, ready:0, draft:0, missing:0}
    for (const [key,source] of Object.entries(obj)) {
      if (!allowedKey(key)) throw Error('Unsafe message key')
      const id = path ? path+'.'+key : key
      const a = see(older,key), b = see(simplified,key), saved = see(native,key)
      if (source && typeof source === 'object') {
        if (!Object.hasOwn(dest,key)) dest[key] = Array.isArray(source) ? [] : {}
        if (typeof dest[key] === 'object') missing(id, source, a, b, dest[key], saved, area)
        if (!Object.keys(dest[key]).length) delete dest[key]
      } else if (typeof source === 'string') {
        stats.source++
        if (saved !== undefined || see(dest,key) !== undefined) {stats.ready++; continue}
        const oldValid = valid(a,source), newValid = valid(b,source)
        if (!oldValid && !newValid) {
          if (!/[a-zA-Z]{2}/.test(source.replace(/@:[a-zA-Z0-9_.]+|<[^>]*>|\{[^}]*\}/g,'')) ||
              ['arkham.build','ArkhamDB','Tabletop Simulator'].includes(source)) {
            dest[key] = source
            stats.ready++
          } else {gaps.push(id); stats.missing++}
          continue
        }
        const isUI = area === 'ui'
        // Prefer existing Hant, then the matching older Chinese guide,
        // then the zh-cn revision. Both Chinese trees contain mixed scripts.
        const isHant = v => /[點員線調線體發與爲為開張檢後劇於賽戰陣斷過門擇]/u.test(v) &&
          !/[点员线调体发与为开张检后剧于赛战阵断过门择]/u.test(v)
        const useOld = oldValid && (!newValid || isHant(a) || (!isHant(b) && !isUI))
        const text = useOld ? a : b
        const origin = useOld ? 'zh' : 'zh-cn'
        const value = isHant(text) ? text : convert(text,isUI)
        dest[key] = value
        provenance[id] = [origin, value === text ? 'source-unverified' : 'draft', hash(text)]
        stats.draft++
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
      missing(prefix, data('en',key),data('zh',key),data('zh-cn',key),dest,
        name ? committed[scope]?.[name] : committed[scope],scope)
    }
  }
  // Limit supplemental UI to actual play. No other campaigns, images,
  // admin, custom content, or card catalogs are converted.
  const play = new Set(['newDeck','deckList','deck','chooseDeck','game','deckToolbar','lobby',
    'importGame','claimSeat','gameRow','home','scenarioSettings','campaignSettings','skillTestActions',
    'investigatorRow','scenarioComponent','scenarioDeck','token','slot','draw','enemy','location',
    'encounterDeck','player','phaseTransition','modifier','tooltips','campaignLog','campaignLogView',
    'choice','campaign','campaignLogTooltip','questionFilter','resourcesAria','nav','headings','treachery',
    'cardDetails','cardPool','cardBuilder','settingsForm','partnerStatus','pickSupplies','waitingOn'])
  const filtered = Object.fromEntries(Object.entries(data('en','base')).filter(([key,v]) => play.has(key)||typeof v==='string'))
  missing('',filtered,data('zh','base'),data('zh-cn','base'),campaigns,committed,'ui')
  for (const [key,file] of Object.entries({create:'create',phase:'phases',skillTest:'skill_test',gameBar:'game_bar',
    historyPanel:'history_panel',investigator:'investigator',scenario:'scenario',card:'card',upgrade:'upgrade',
    base:'base',log:'log',label:'label',cards:'cards',event:'event',cardOption:'cardOption',campaignLog:'campaignLog',xp:'xp'})) {
    const common = ['log','label','cards','event','cardOption','campaignLog','xp'].includes(file)
    const path = common ? file : 'gameBoard/'+file
    const flat = ['base','cardOption','event','campaignLog'].includes(key)
    if (!flat && !campaigns[key]) campaigns[key] = {}
    missing(flat ? '' : key,data('en',path),data('zh',path), data('zh-cn',path),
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
      scenarios['04205a'] = value + '，第一章'
      scenarios['04205b'] = value + '，第二章'
    } else scenarios[id] = value
  }
  for (const [key, name] of Object.entries(scenarios)) names.scenarios[key] = { name }
  campaigns.catalogNames = names
  return {files, counts, gaps, provenance, scenarioCodes:Object.keys(scenarios).sort()}
}
