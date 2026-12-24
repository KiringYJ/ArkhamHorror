import { useI18n } from 'vue-i18n'
import { useDbCardStore } from '@/stores/dbCards'
import { formatContent } from '@/arkham/helpers'
import { handleEmbeddedI18n } from '@/arkham/i18n'
import { rawQuestionLabel } from '@/arkham/questionLabels'
import { cardArt } from '@/arkham/cardImages'
import type { Game } from '@/arkham/types/Game'

const escapeText = (value: string) => value.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;')

export function useQuestionLabels(props: { game: Game }) {
  const { locale, t, te } = useI18n()
  const cards = useDbCardStore()
  const raw = (body: string) => rawQuestionLabel(body, locale.value, props.game, cards, t)

  function markupLabel(body: string) {
    const localized = raw(body)
    if (localized !== null) return escapeText(localized)
    // Preserve markup in shipped messages. Card authors and runtime arguments
    // supply text, which may still contain the game's icon notation.
    return handleEmbeddedI18n(body, (key, params) => {
      if (key.startsWith('custom.')) return escapeText(t(key, params))
      const safe = Object.fromEntries(Object.entries(params).map(([name, value]) =>
        [name, typeof value === 'string' ? escapeText(value) : value]))
      const message = t(key, safe)
      return message === key ? escapeText(key) : message
    }, escapeText)
  }

  const label = (body: string) => formatContent(markupLabel(body))

  function plainLabel(body: string) {
    return raw(body) ?? (te(body) ? t(body) : handleEmbeddedI18n(body, t))
  }

  function investigatorName(id: string, title: string) {
    if (locale.value !== 'zh-tw') return title
    const inv = props.game.investigators[id] ?? props.game.otherInvestigators[id]
    const card = inv && cards.getDbCard(cardArt(inv.cardCode))
    return card && card.real_name === title ? card.name : title
  }

  return { label, markupLabel, plainLabel, investigatorName }
}
