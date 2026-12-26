import assert from 'node:assert/strict'
import test from 'node:test'
import { createServer } from 'vite'
import { createI18n } from 'vue-i18n'

test('guest routes keep account and navigation translations without loading campaigns', async t => {
  const server = await createServer({
    appType: 'custom', logLevel: 'silent',
    server: { middlewareMode: true, hmr: false, watch: null },
  })
  t.after(() => server.close())
  const { startupMessages } = await server.ssrLoadModule('/src/startupMessages.ts')
  const { supportedLocales, loadLocaleMessages } = await server.ssrLoadModule('/src/locales/messages.ts')
  const keys = [
    'serviceUnavailable', 'pleaseTryAgainLater', 'nav', 'maintenance', 'sessionExpired',
    'email', 'password', 'logIn', 'forgotPassword', 'username', 'register',
    'invalidEmailOrPassword', 'usernameOrEmailAlreadyTaken', 'passwordUpdatedSuccessfully',
    'newPassword', 'updatePassword', 'passwordResetRequested', 'resetPassword',
  ]
  const guest = await startupMessages('zh-tw', true)
  assert.deepEqual(Object.keys(guest), ['en', 'zh-tw'])
  for (const path of server.moduleGraph.idToModuleMap.keys()) {
    assert.doesNotMatch(path, /\/locales\/(en|zh-tw)\/(guides|theScarletKeys)\//)
  }
  for (const locale of supportedLocales) {
    const account = await startupMessages(locale, true)
    const full = await startupMessages(locale, false)
    assert.deepEqual(full[locale], (await loadLocaleMessages(locale)).messages)
    for (const key of keys) {
      assert.deepEqual(account[locale][key] ?? account.en[key], full[locale][key] ?? full.en[key], `${locale}.${key}`)
    }
    assert.ok(full.en.nightOfTheZealot)
    assert.equal(account.en.nightOfTheZealot, undefined)
  }
  const i18n = createI18n({ legacy: false, locale: 'zh-tw', fallbackLocale: false, messages: guest })
  t.after(() => i18n.dispose())
  assert.equal(i18n.global.t('slashOr', ['調查', '移動']), '調查/移動')
})
