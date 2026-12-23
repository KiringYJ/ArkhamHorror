import base from '@/locales/zh-tw/base.json'
import campaigns from '@/locales/zh-tw/campaigns.json'
import { homebrewMessages } from '@/locales/homebrew'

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
  ...campaigns,
  catalogNames: {
    ...campaigns.catalogNames,
    campaigns: catalogTitles(campaigns.campaignNames),
    scenarios: catalogTitles(campaigns.scenarioNames),
  },
  ...homebrewMessages('zh-tw'),
}
