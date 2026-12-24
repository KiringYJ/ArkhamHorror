export const uiLocales = ['en', 'fr', 'it', 'ko', 'es', 'zh', 'zh-cn', 'zh-tw', 'de'] as const

export type UiLocale = (typeof uiLocales)[number]

export function uiLocaleFor(language: string): UiLocale {
  const normalized = language.toLowerCase()
  return uiLocales.includes(normalized as UiLocale) ? (normalized as UiLocale) : 'en'
}

export function preferredLanguage(browserLocale: string): string {
  const normalized = browserLocale.trim().toLowerCase()
  if (!normalized) return 'en'

  const [language, ...subtags] = normalized.split('-')
  if (language !== 'zh') return language

  // Explicit script wins. Keep zh, zh-HK, zh-MO and bare zh-Hant unchanged.
  if (subtags.includes('tw') && !subtags.includes('hans')) return 'zh-tw'
  if (subtags.includes('hant')) return 'zh'

  if (subtags.includes('hans') || subtags.includes('cn') || subtags.includes('sg')) {
    return 'zh-cn'
  }

  return 'zh'
}
