import assert from 'node:assert/strict'
import { after, before, test } from 'node:test'
import { createServer } from 'vite'
import { createSSRApp } from 'vue'
import { renderToString } from 'vue/server-renderer'
import { createI18n } from 'vue-i18n'
import { routeLocationKey } from 'vue-router'
import { createPinia } from 'pinia'

let server
const messages = {}
before(async () => {
  server = await createServer({
    appType: 'custom', logLevel: 'silent',
    server: { middlewareMode: true, watch: null, hmr: false },
  })
  const { loadLocaleMessages } = await server.ssrLoadModule('/src/locales/messages.ts')
  for (const locale of ['en', 'zh', 'zh-cn', 'zh-tw']) {
    messages[locale] = (await loadLocaleMessages(locale)).messages
  }
})
after(async () => { await server?.close() })

async function render(page, locale) {
  const { default: component } = await server.ssrLoadModule('/src/views/' + page + '.vue')
  const app = createSSRApp(component)
  app.provide(routeLocationKey, { query: {} })
  app.use(createPinia())
  const i18n = createI18n({
    legacy: false, locale, messages, fallbackLocale: 'en',
    warnHtmlMessage: false, missingWarn: false, fallbackWarn: false,
  })
  app.use(i18n)
  return { html: await renderToString(app), t: i18n.global.t }
}

test('About renders the localized paragraphs with three fixed credit links, including on fallback', async () => {
  for (const locale of Object.keys(messages)) {
    const { html, t } = await render('About', locale)
    const text = html.replace(/<[^>]*>/g, '')
    for (const key of ['about.copyrightBody', 'about.projectBody']) {
      assert.ok(text.includes(t(key)), locale + ' ' + key)
    }
    const links = [...html.matchAll(/<a href="([^"]+)"[^>]*>([^<]+)<\/a>/g)]
    assert.deepEqual(links.slice(-3).map(([, url, label]) => [url, label]), [
      ['https://www.fantasyflightgames.com/en/products/arkham-horror-the-card-game/', t('about.links.game')],
      ['https://github.com/halogenandtoast', t('about.links.author')],
      ['https://github.com/KiringYJ/ArkhamHorror', t('about.links.repository')],
    ])
  }
})

test('the notification composer shows sample markup literally without creating a link', async () => {
  for (const locale of ['en', 'zh-cn']) {
    const { html } = await render('AdminNotifications', locale)
    const hint = html.match(/<p class="hint"[^>]*>(.*?)<\/p>/)?.[1]
    assert.match(hint, /&lt;a href=&quot;…&quot;&gt;.+&lt;\/a&gt;.*&lt;strong&gt;.+&lt;\/strong&gt;/)
  }
})

test('the bug report sends only the title and description to the fork issue form', async () => {
  const { bugReportUrl } = await server.ssrLoadModule('/src/projectLinks.ts')
  const url = new URL(bugReportUrl('Error #42', 'Details\nInvalid & value'))
  assert.equal(url.origin + url.pathname, 'https://github.com/KiringYJ/ArkhamHorror/issues/new')
  assert.deepEqual([...url.searchParams], [
    ['labels', 'bug'],
    ['title', 'Error #42'],
    ['body', 'Details\nInvalid & value'],
  ])
})
