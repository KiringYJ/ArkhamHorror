import type { ArkhamDBCard } from '@/stores/dbCards'
import { loadLocaleMessages, normalizeIconPlaceholders } from '@/locales/messages'
import cardUrl from '@/locales/zh-tw-cards.json?url'
import { reloadIfMissingAsset } from '@/chunkRecovery'

// A local web build may explicitly include reviewed data. Nothing fetches a
// third-party database at runtime. The reproducible native catalog only sees
// committed inputs via loadLocaleMessages.
const fields = [
  'name', 'subname', 'text', 'traits', 'flavor', 'back_name', 'back_traits',
  'back_text', 'back_flavor', 'customization_text', 'pack_name',
] as const
type Row = Partial<Record<typeof fields[number], string>>
type Supplement = {
  cards: Record<string, Row>
  campaigns: Record<string, Record<string, unknown>>
}
const additions = import.meta.glob<Supplement>('/translation-private/zh-tw.generated.json', { import: 'default' })
const load = Object.values(additions)[0]

// Keep the translation data out of executable JS. A hashed URL lets the browser
// cache it alongside the game assets. Node-side rendering has no HTTP origin.
async function cardContributions(): Promise<Array<{ code: string, fields: Row, replaceIfContains?: string }>> {
  if (import.meta.env.SSR) return (await import('@/locales/zh-tw-cards.json')).default
  const response = await fetch(cardUrl)
  if (!response.ok) {
    reloadIfMissingAsset(response.status)
    throw new Error(`Card translations unavailable (HTTP ${response.status})`)
  }
  return response.json()
}

export async function applyZhTWCards(cards: ArkhamDBCard[]) {
  // Other languages do not need to download the zh-tw card supplement.
  const [contributions, supplement] = await Promise.all([cardContributions(), load?.()])
  const gaps = new Map<string, { fields: Row, replaceIfContains?: string }>(
    contributions.map(entry => [entry.code, entry])
  )
  for (const card of cards) {
    const row = supplement?.cards[card.code]
    const fallback = gaps.get(card.code)
    if (!row && !fallback) continue
    for (const key of fields) {
      const current = card[key] ?? ''
      // Limit corrections to known fragments in the shared Chinese data.
      // A later correction that removes the fragment takes precedence.
      const incomplete = !/\p{Script=Han}/u.test(current) ||
        (fallback?.replaceIfContains && current.includes(fallback.replaceIfContains))
      const value = row?.[key] ?? (incomplete ? fallback?.fields[key] : undefined)
      if (typeof value === 'string' && value.trim()) card[key] = value
    }
  }
}

export async function loadWebLocaleMessages(locale: string) {
  const loaded = await loadLocaleMessages(locale)
  if (loaded.locale !== 'zh-tw' || !load) return loaded
  const { campaigns } = await load()
  // Merge into a fresh tree. A reviewed native string wins over any
  // supplemental leaf, including if the PR later fills a previous gap.
  function fill(a: Record<string, unknown>, b: Record<string, unknown>): Record<string, unknown> {
    const out: Record<string, unknown> = { ...b }
    for (const [key, x] of Object.entries(a)) {
      const y = b[key]
      out[key] = x && y && typeof x === 'object' && typeof y === 'object' && !Array.isArray(x)
        ? fill(x as Record<string, unknown>, y as Record<string, unknown>) : x
    }
    return out
  }
  return { locale: loaded.locale, messages: fill(loaded.messages, normalizeIconPlaceholders(campaigns)) }
}
