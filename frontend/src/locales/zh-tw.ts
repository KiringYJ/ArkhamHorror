import base from '@/locales/zh-tw/base.json'
import campaigns from '@/locales/zh-tw/campaigns.json'
import { homebrewMessages } from '@/locales/homebrew'

// Only reviewed Taiwan messages. Never fall through to a Simplified guide.
export default { ...base, ...campaigns, ...homebrewMessages('zh-tw') }
