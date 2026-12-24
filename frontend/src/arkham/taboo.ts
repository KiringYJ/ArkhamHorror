import type { TabooList } from '@/arkham/types/TabooList'

// The array order matches the one-based ArkhamDB taboo_id.
const versions: [TabooList, string][] = [
  ['TabooList15', '2019-04-23'],
  ['TabooList16', '2019-09-27'],
  ['TabooList18', '2020-10-15'],
  ['TabooList19', '2021-06-28'],
  ['TabooList20', '2022-08-26'],
  ['TabooList21', '2023-08-30'],
  ['TabooList22', '2024-02-20'],
  ['TabooList23', '2024-10-24'],
  ['TabooList24', '2025-07-11'],
  ['TabooList25', '2026-02-21'],
]

function formatVersion(entry: [TabooList, string] | undefined, locale: string, unknown: string) {
  if (!entry) return unknown
  const [taboo, date] = entry
  const version = taboo.slice(-2).split('').join('.')
  const formatted = new Date(date).toLocaleDateString(locale, { dateStyle: 'medium', timeZone: 'UTC' })
  return `${version} (${formatted})`
}

export function displayTabooList(taboo: TabooList, locale = 'en', unknown = 'Unknown Taboo List'): string {
  return formatVersion(versions.find(([key]) => key === taboo), locale, unknown)
}

export function displayTabooId(tabooId: number, locale = 'en', unknown = 'Unknown Taboo List'): string {
  return formatVersion(versions[tabooId - 1], locale, unknown)
}
