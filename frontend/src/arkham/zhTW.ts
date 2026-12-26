import type { ArkhamDBCard } from '@/stores/dbCards'
import cardUrl from '@/locales/zh-tw-cards.json?url'
import { reloadIfMissingAsset } from '@/chunkRecovery'

const fields = [
  'name', 'subname', 'text', 'traits', 'flavor', 'back_name', 'back_traits',
  'back_text', 'back_flavor', 'customization_text', 'pack_name',
] as const
type Row = Partial<Record<typeof fields[number], string>>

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
  const contributions = await cardContributions()
  const gaps = new Map(contributions.map(entry => [entry.code, entry]))
  for (const card of cards) {
    const fallback = gaps.get(card.code)
    if (!fallback) continue
    for (const key of fields) {
      const value = fallback.fields[key]
      if (!value?.trim()) continue
      const current = card[key] ?? ''
      // Limit corrections to known fragments in the shared Chinese data.
      // A later correction that removes the fragment takes precedence.
      if (!/\p{Script=Han}/u.test(current) ||
          (fallback.replaceIfContains && current.includes(fallback.replaceIfContains))) {
        card[key] = value
      }
    }
  }
}
