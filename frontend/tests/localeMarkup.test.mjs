import assert from 'node:assert/strict'
import { readdirSync, readFileSync } from 'node:fs'
import { join, relative, resolve } from 'node:path'
import test from 'node:test'
import markup from '../scripts/check-locale-markup.cjs'

const { checkLocales, listProblem } = markup

const localeRoot = resolve('src/locales')

function jsonFilesUnder(directory) {
  return readdirSync(directory, { withFileTypes: true }).flatMap((entry) => {
    const path = join(directory, entry.name)
    return entry.isDirectory() ? jsonFilesUnder(path) : path.endsWith('.json') ? [path] : []
  })
}

test('locale markup uses complete HTML closing tags', () => {
  const malformedTags = []
  const incompleteClosingTag = /(?<!<)\/(p|div|ul|ol|li|span|b|i|strong|em|blockquote)>/g

  for (const file of jsonFilesUnder(localeRoot)) {
    const contents = readFileSync(file, 'utf8')
    for (const match of contents.matchAll(incompleteClosingTag)) {
      malformedTags.push(`${relative(localeRoot, file)}:${match.index} /${match[1]}>`)
    }
  }

  assert.deepEqual(malformedTags, [])
})

/* A translator changed the Setup suffix and period in an `investigatorSetup.`
 * key inside a `@:` link. vue-i18n still
 * resolves the outer message, so `fallbackLocale` never fires -- the link
 * resolves to '' and the modal renders empty, with nothing in the console. */
test('locale message links keep ASCII key paths', () => {
  const localizedLinks = []
  const nonAsciiLinkKey = /@:[A-Za-z0-9_.]*[^\x20-\x7E]/g

  for (const file of jsonFilesUnder(localeRoot)) {
    const contents = readFileSync(file, 'utf8')
    for (const match of contents.matchAll(nonAsciiLinkKey)) {
      localizedLinks.push(`${relative(localeRoot, file)}:${match.index} ${match[0]}`)
    }
  }

  assert.deepEqual(localizedLinks, [])
})

/* A PDF-extraction artefact: the FFG bullet glyph survives text extraction as a
 * standalone "Æ", and the campaign-log entry that should have opened the <ul>
 * ends up stranded inside the preceding <p> next to it (issue #5939, The
 * Devourer Below resolution 1). Matched only when whitespace-delimited, so a
 * legitimate ligature inside a word is never flagged. */
test('locale markup has no stray bullet-glyph artifacts', () => {
  const artifacts = []
  const strandedGlyph = /(?<=\s)Æ(?=\s)/g

  for (const file of jsonFilesUnder(localeRoot)) {
    const contents = readFileSync(file, 'utf8')
    for (const match of contents.matchAll(strandedGlyph)) {
      artifacts.push(`${relative(localeRoot, file)}:${match.index}`)
    }
  }

  assert.deepEqual(artifacts, [])
})

test('list markup accepts HTML case, attributes, comments and nested lists', () => {
  for (const html of [
    "<ul class='level-2'><Li>內容</li></ul>",
    '<UL><!-- note --> <li title="a > b">a<ol><li>b</li></ol></li></UL>',
    '<p>&lt;li&gt;</p><!-- <ul> -->',
    '<ul><li>first</li></ul><ul><li>second</li></ul>',
  ]) assert.equal(listProblem(html), null, html)
})

test('list markup catches missing, extra and misordered tags before browser repair', () => {
  for (const html of [
    '<ul><li>one</ul>',
    '<ul><li>one</li>',
    '<ul><li>one</li></li></ul>',
    '<ul><li>one</ul></li>',
    '<ul><li>one<li>two</li></li></ul>',
    '<ul><li>one<ul><li>two</li></ul></li>',
    '<li>orphan</li>',
    '<ol><li/></ol>',
    '<ul class="steps">bare text</ul>',
    '<ul><li>one</li>bare text</ul>',
    '<ul><ul><li>nested without a parent item</li></ul></ul>',
  ]) assert.ok(listProblem(html), html)
})

test('all locale messages, including homebrew, have valid list markup', () => {
  assert.deepEqual(checkLocales(), [])
})
