import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import { resolve } from 'node:path'
import test from 'node:test'
import ts from 'typescript'

async function importTsModule(path) {
  const source = await readFile(path, 'utf8')
  const { outputText } = ts.transpileModule(source, {
    compilerOptions: {
      module: ts.ModuleKind.ES2022,
      target: ts.ScriptTarget.ES2022,
      verbatimModuleSyntax: true,
    },
    fileName: path,
  })

  return import(`data:text/javascript;base64,${Buffer.from(outputText).toString('base64')}`)
}

const modulePath = resolve('src/locales/language.ts')

test('settings and custom cards offer only English and Traditional Chinese', async () => {
  const { uiLocales, languageNames } = await importTsModule(modulePath)
  assert.deepEqual(uiLocales, ['en', 'zh-tw'])
  assert.deepEqual(Object.keys(languageNames), uiLocales)
})

test('browser tags and legacy preferences resolve to a shipped locale', async () => {
  const { preferredLanguage, uiLocaleFor } = await importTsModule(modulePath)
  for (const tag of ['zh', 'zh-CN', 'zh-SG', 'zh-Hans', 'zh-Hant-HK', 'ZH-tw', 'zh-TW-u-nu-hanidec']) {
    assert.equal(preferredLanguage(tag), 'zh-tw')
    assert.equal(uiLocaleFor(tag), 'zh-tw')
  }
  for (const tag of ['en', 'en-US', 'fr-CA', 'de', 'ko', 'pl', 'zhx', '']) {
    assert.equal(preferredLanguage(tag), 'en')
    assert.equal(uiLocaleFor(tag), 'en')
  }
})

test('bootstrap initializes Vue I18n with the normalized UI locale', async () => {
  const source = await readFile(resolve('src/main.ts'), 'utf8')

  assert.match(source, /locale:\s*currentLocale/)
})

test('language settings switch Vue I18n to the normalized UI locale', async () => {
  const source = await readFile(resolve('src/components/SettingsForm.vue'), 'utf8')

  assert.match(source, /locale\.value\s*=\s*uiLocale/)
})
