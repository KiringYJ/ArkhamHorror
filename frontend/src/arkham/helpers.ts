import type { useI18n } from 'vue-i18n'
import { useSiteSettingsStore } from '@/stores/site_settings'
import { useSettings } from '@/stores/settings'
import { reprintedArt, variantArt } from '@/arkham/artVariants'
import { replaceHomebrewIcons } from '@/arkham/homebrewAssets'
import { iconClasses, runePlaceholder, runeSegmentPattern, runeTokenPlaceholder } from '@/arkham/icons'
import {
  cardArtReference,
  customCardArt,
  customCardDef,
  customCardPlaceholder,
  isCustomCardCode,
} from '@/arkham/customCards'
import { normalizeArkhamBuildDeckCodes } from '@/arkham/arkhamBuildImport'

export function toCapitalizedWords(name: string) {
  const words = name.match(/[A-Z]?[a-z']+|[A-Z]/g) || [];
  return capitalize(words.map(lowercase).join(" "));
}

export function toCamelCase(str: string) {
  return str
    .toLowerCase()
    .replace(/\s+(\w)/g, (_, letter) => letter.toUpperCase())
    .replace(/\s+/g, '');
}

export function capitalize(word: string) {
  return word.charAt(0).toUpperCase() + word.substring(1);
}

export function lowercase(word: string) {
  return word.charAt(0).toLowerCase() + word.substring(1);
}

// Absolute, shareable URL for a router-resolved href. Combines the current origin
// + pathname with the resolved href so invite/seat links work under hash-history
// routing. Pass `router.resolve({...}).href`.
export function buildShareableUrl(resolvedHref: string): string {
  return window.location.origin + window.location.pathname + resolvedHref
}

/* `ignoreVariants` asks for the art the card itself names, rather than whatever
 * the player's art preferences would swap in: the card browser shows each
 * printing as it was printed, and the preference is about play. */
export function imgsrc(src: string, ignoreVariants = false): string {
  // A debug-authored card carries its art with it (a URL, or a data URI for a
  // dropped image) rather than living under the asset host -- unless it names a
  // printed card's art instead, which resolves down the ordinary path below.
  if (isCustomCardCode(src)) {
    const art = customCardArt(src)
    if (!art) return customCardPlaceholder(src)
    const reference = cardArtReference(art)
    return reference ? imgsrc(cardImgPath(reference)) : art
  }

  const store = useSiteSettingsStore()
  const path = src.replace(/^\//, '').replace(/^cards\/(.+)\.avif$/, (_, art: string) =>
    `cards/${reprintedArt(ignoreVariants ? art : variantArt(art, useSettings().useVariants))}.avif`
  )
  return `${store.assetHost}/img/arkham/${path}`
}

/* Box art for the campaign/scenario a game belongs to. A homebrew campaign keeps its
 * boxes in its own folder, named by the part of the id after the leading colon -- the
 * same shape as its set icons below. */
export function campaignBox(campaignId: string): string {
  if (campaignId.startsWith(':')) {
    const homebrewId = campaignId.slice(1)
    return imgsrc(`homebrew/${homebrewId}/boxes/${homebrewId}.jpg`)
  }
  return imgsrc(`boxes/${campaignId}.jpg`)
}

export function scenarioBox(scenarioId: string): string {
  const homebrew = scenarioId.match(/^c?:([^:]+):(.+)$/)
  if (homebrew) {
    const [, homebrewId, boxId] = homebrew
    return imgsrc(`homebrew/${homebrewId}/boxes/${boxId}.jpg`)
  }
  return imgsrc(`boxes/${scenarioId.replace(/^c/, '')}.jpg`)
}

/* Set icons for the campaign/scenario a game belongs to. A homebrew campaign keeps its
 * icons in its own folder, and names them by the part of the id after the campaign: its
 * own id is `:campaign`, a scenario's is `c:campaign:set`. */
export function campaignSetIcon(campaignId: string): string {
  if (campaignId.startsWith(':')) {
    const homebrewId = campaignId.slice(1)
    return imgsrc(`homebrew/${homebrewId}/sets/${homebrewId}.png`)
  }
  return imgsrc(`sets/${campaignId}.png`)
}

export function scenarioSetIcon(scenarioId: string, variant?: string | null): string {
  const homebrew = scenarioId.match(/^c?:([^:]+):(.+)$/)
  if (homebrew) {
    const [, homebrewId, setId] = homebrew
    return imgsrc(`homebrew/${homebrewId}/sets/${setId}.png`)
  }
  return imgsrc(`sets/${scenarioId.replace(/^c/, '')}${variant ? `-${variant}` : ''}.png`)
}

// Homebrew card art (prefixed codes) lives under its campaign folder.
// `art` is a c-stripped card code, optionally with suffixes (e.g. "circus-ex-mortis:001b", "dark-matter:063aa").
export function cardImgPath(art: string): string {
  // Custom card art is resolved by `imgsrc`, not by path.
  if (isCustomCardCode(art)) return art

  // The local part is usually the printed number, but a card with no number in
  // the pack is named instead -- `:ages-unwound:xsoldier`, after the core
  // engine's `xpolyp`/`xreanimated`.
  const homebrewMatch = art.match(/^:(.+):([^:]+)$/)

  if (homebrewMatch) {
    const [, campaign, cardCode] = homebrewMatch
    // The past-selves act deck uses C/D in game, but its art files use
    // the usual front / b naming convention.
    if (campaign === 'ages-unwound' && /^16[4-7][cd]$/.test(cardCode)) {
      const artCode = cardCode.replace(/c$/, '').replace(/d$/, 'b')
      return `homebrew/${campaign}/cards/${artCode}.avif`
    }
    return `homebrew/${campaign}/cards/${cardCode}.avif`
  }

  return `cards/${art}.avif`
}

export function cardImg(art: string, ignoreVariants = false): string {
  return imgsrc(cardImgPath(art), ignoreVariants)
}

export function pluralize(w: string, n: number) {
  const language = localStorage.getItem('language')
  return language === 'zh-tw' ? `${n}${w}` : `${n} ${w}${n === 1 ? '' : 's'}`
}

export function formatContent(body: string) {
  return replaceIcons(body).
    replace(/_([^_]*)_/g, '<strong>$1</strong>').
    replace(/\*([^\*]*)\*/g, '<i>$1</i>').
    // A footnote marker, pointing at the numbered note a `FootnoteEntry` prints
    // at the foot of the same panel.
    replace(/\[\^(\d+)\]/g, '<sup class="footnote-ref">$1</sup>').
    replace(/{asterisk}/g, '*').
    replace(/{underscore}/g, '_')
}

export function replaceIcons(body: string) {
  return Object.entries(iconClasses).reduce(
    (acc, [key, cls]) => acc.replaceAll(`{${key}}`, `<span class="${cls}"></span>`),
    replaceHomebrewIcons(body),
  ).replace(runePlaceholder, '<span class="rune-$1"></span>')
    .replace(runeTokenPlaceholder, (_, letter: string) => `<span class="rune-${letter.toUpperCase()}"></span>`)
}

export type RuneSegment = { text: string; rune?: never } | { rune: string; text?: never }

/* Split a string into plain-text and rune segments.
 *
 * For the renderers that cannot use `formatContent`: the game log builds nodes
 * rather than HTML, so it has no `v-html` to put a <span> through, and a rune in
 * a card name would otherwise print as the raw "[tdc_rune_m]". Returning
 * segments keeps the text escaped -- card names reach the log from card data, so
 * handing them to `v-html` would be the wrong trade for one glyph. */
export function splitRunes(body: string): RuneSegment[] {
  const segments: RuneSegment[] = []
  let cursor = 0
  for (const match of body.matchAll(runeSegmentPattern)) {
    const at = match.index ?? 0
    if (at > cursor) segments.push({ text: body.slice(cursor, at) })
    segments.push({ rune: (match[1] ?? match[2]).toUpperCase() })
    cursor = at + match[0].length
  }
  if (cursor < body.length) segments.push({ text: body.slice(cursor) })
  return segments
}

/* A rune is a glyph in the panel and has no word to print, so it keeps its
   letter and the locale decides how to frame it. */
function runeText(t: ReturnType<typeof useI18n>['t'], rune: string): string {
  const framed = t('log.rune', { rune })
  return framed === 'log.rune' ? `[${rune}]` : framed
}

/* Rune markers inside a card name or a text run become their letters rather
   than the raw `[tdc_rune_m]` the markup uses. */
export function withRunes(t: ReturnType<typeof useI18n>['t'], body: string): string {
  return splitRunes(body)
    .map((seg) => (seg.rune ? runeText(t, seg.rune) : seg.text))
    .join('')
}

export type InvestigatorClass =
  | "guardian"
  | "seeker"
  | "rogue"
  | "mystic"
  | "survivor"
  | "neutral"

export type CssClassFlags = Partial<Record<InvestigatorClass, true>>

const CLASS_TO_CODES: Record<InvestigatorClass, Set<string>> = {
  guardian: new Set([
    "01001", "01501", "02001", "03001", "04001", "05001", "06001", "07001",
    "08001", "09001", "10001", "11001", "12001", "60101", "60151", "90024", "90059", "98004",
    "98010",
  ]),
  seeker: new Set([
    "01002", "01502", "02002", "03002", "04002", "05002", "06002", "07002",
    "08004", "09004", "10004", "11004", "11007", "12004", "60201", "60251", "90001", "90078",
    "98007",
  ]),
  rogue: new Set([
    "01003", "01503", "02003", "03003", "04003", "05003", "06003", "07003",
    "08007", "09008", "10009", "11011", "12007", "60301", "60351", "90008", "90062", "90084",
    "98001",
  ]),
  mystic: new Set([
    "01004", "01504", "02004", "03004", "04004", "05004", "05006", "06004",
    "07004", "08010", "09011", "10012", "11008", "11014", "12010", "60401", "60451", "90017",
    "90049", "98016", "98019", "99001",
  ]),
  survivor: new Set([
    "01005", "01505", "02005", "03005", "04005", "05005", "06005", "07005",
    "08016", "09015", "10015", "11017", "12013", "60501", "60551", "90037", "90046", "98013",
  ]),
  neutral: new Set([
    "03006", "04244", "05046", "05047", "05048", "05049", "09018", "89001", "90087",
  ]),
}

export function investigatorClass(code: string): CssClassFlags {
  // An investigator you built is in no printed set, so its class comes off its
  // own def rather than the table above.
  if (isCustomCardCode(code)) {
    const symbol = customCardDef(code)?.classSymbols?.[0]?.toLowerCase()
    return symbol && symbol in CLASS_TO_CODES ? { [symbol as InvestigatorClass]: true } : {}
  }

  const flags: CssClassFlags = {}
  for (const cls of Object.keys(CLASS_TO_CODES) as InvestigatorClass[]) {
    if (CLASS_TO_CODES[cls].has(code)) {
      flags[cls] = true
    }
  }
  return flags
}

export function waitForImagesToLoad(callback: () => void) {
  const images = document.querySelectorAll('img')
  const totalImages = images.length
  let loadedCount = 0

  if (totalImages === 0) {
    callback()
    return
  }

  const checkIfAllLoaded = () => {
    loadedCount++
    if (loadedCount === totalImages) {
      callback()
    }
  };

  images.forEach(image => {
    if (image.complete) {
      checkIfAllLoaded()
    } else {
      image.addEventListener('load', checkIfAllLoaded)
      image.addEventListener('error', checkIfAllLoaded)
    }
  });
}

export function groupBy<T, K extends string | number | symbol>(
  array: T[],
  getKey: (item: T) => K
): Record<K, T[]> {
  return array.reduce((result, item) => {
    const key = getKey(item);
    if (!result[key]) {
      result[key] = [];
    }
    result[key].push(item);
    return result;
  }, {} as Record<K, T[]>);
}

export const arkhamDBBaseUrl = 'https://arkhamdb.com'

export function normalizeDeckUrl(url: string): string {
  // Saved decks may still point to a localized host from an earlier import.
  return url.replace(/^https:\/\/[a-z0-9-]+\.arkhamdb\.com\//i, arkhamDBBaseUrl + '/')
}

export function deckUrlToPage(url: string): string {
  return normalizeDeckUrl(url)
    .replace('/api/public/decklist', '/decklist/view')
    .replace('/api/public/deck', '/deck/view')
}

export function processArkhamBuildDeck<T extends { slots?: Record<string, number> }>(
  data: T,
  url: string | null,
): T & { slots: Record<string, number>; url: string | null } {
  const rawMeta = (data as { meta?: unknown }).meta
  const meta: { hidden_slots?: Record<string, unknown> } =
    typeof rawMeta === 'string' ? JSON.parse(rawMeta) : {}
  const { slots: hiddenSlotCards, ...hiddenRest } = (meta.hidden_slots ?? {}) as {
    slots?: Record<string, number>
    [key: string]: unknown
  }
  const mergedSlots = { ...(data.slots ?? {}), ...(hiddenSlotCards ?? {}) }
  // arkham.build names a custom card by its own bare UUID; this app only ever
  // recognizes a custom card by a `*`-prefixed code, so any such code here has
  // to be rewritten before this deck reaches validation or it will look like
  // it references cards that don't exist.
  return normalizeArkhamBuildDeckCodes({ ...data, ...hiddenRest, slots: mergedSlots, url })
}

export function isTypingTarget(target: EventTarget | null): boolean {
  if (!(target instanceof HTMLElement)) return false
  if (target.isContentEditable) return true
  return ['INPUT', 'TEXTAREA', 'SELECT'].includes(target.tagName)
}
