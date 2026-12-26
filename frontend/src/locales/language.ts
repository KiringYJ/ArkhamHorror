export const uiLocales = ['en', 'zh-tw'] as const
export type UiLocale = (typeof uiLocales)[number]

export const languageNames: Record<UiLocale, string> = {
  en: 'English',
  'zh-tw': '繁體中文/Traditional Chinese',
}

// Browser tags and preferences saved before the two-language switch use
// the same fallback, including the old zh and zh-cn preferences.
export function uiLocaleFor(language: string): UiLocale {
  return /^zh(?:-|$)/i.test(language.trim()) ? 'zh-tw' : 'en'
}

export const preferredLanguage = uiLocaleFor
