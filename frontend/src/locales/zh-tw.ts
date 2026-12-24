import base from '@/locales/zh-tw/base.json'
import questionLabels from '@/locales/zh-tw/questionLabels.json'
import campaigns from '@/locales/zh-tw/campaigns.json'
import customizations from '@/locales/zh-tw/customizations.json'
import { homebrewMessages } from '@/locales/homebrew'

// Keep each guide under the scope used by the engine. Narrative variants
// are loaded separately, only for games that opted into a rewrite.
const guides = Object.fromEntries(Object.entries(
  import.meta.glob<Record<string, unknown>>('./zh-tw/guides/*.json', { eager: true, import: 'default' })
).map(([path, messages]) => [path.split('/').pop()!.slice(0, -5), messages]))

// The lobby and catalog use different keys for the same titles. The first
// five campaigns also have Return To editions.
function catalogTitles(titles: Record<string, string>) {
  return Object.fromEntries(Object.entries(titles).map(([code, name]) => [
    code,
    /^0[1-5]/.test(code) ? { name, returnTo: { name: '重返' + name.replace(/，第[一二]章$/, '') } } : { name },
  ]))
}

export default {
  ...base,
  questionLabels,
  ...campaigns,
  ...guides,
  // Match the headings on the shared ArkhamDB cards_zh.json upgrade sheets.
  // Arkham.Customization supplies the exact option IDs, including repeated names.
  customizations,
  returnToTheForgottenAge: guides.theForgottenAge,
  catalogNames: {
    ...campaigns.catalogNames,
    campaigns: catalogTitles(campaigns.campaignNames),
    scenarios: catalogTitles(campaigns.scenarioNames),
  },
  ...homebrewMessages(import.meta.glob('@homebrew/*/locales/zh-tw/*.json', { eager: true, import: 'default' })),
}
