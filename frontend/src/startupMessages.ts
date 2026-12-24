import { loadWebLocaleMessages } from '@/arkham/zhTW'
import { normalizeIconPlaceholders, type SupportedLocale } from '@/locales/messages'
import type { DefineLocaleMessage } from 'vue-i18n'

// A signed-out visitor only needs the login, account and navigation strings.
// Reuse the same base modules when loading the complete dictionaries later.
const bases = import.meta.glob<Record<string, unknown>>('./locales/*/base.json', { import: 'default' })

export async function startupMessages(locale: SupportedLocale, guest: boolean) {
  const languages: SupportedLocale[] = locale === 'en' ? ['en'] : ['en', locale]
  const entries = await Promise.all(languages.map(async language => {
    const base = bases[`./locales/${language}/base.json`]
    const messages = guest && base
      ? normalizeIconPlaceholders(await base())
      : (await loadWebLocaleMessages(language)).messages
    return [language, messages] as const
  }))
  return Object.fromEntries(entries) as Record<string, DefineLocaleMessage>
}
