#!/usr/bin/env node
// Inspect source tokens before HTML tree construction silently closes list
// items or drops stray end tags. Locale messages require explicit end tags.
const { globSync, readFileSync } = require('node:fs')
const { resolve } = require('node:path')
const { Tokenizer } = require('parse5')

const listTags = new Set(['ul', 'ol', 'li'])

function listProblem(message) {
  if (!/<\/?(?:ul|ol|li)\b/i.test(message)) return null

  const stack = []
  const parent = () => stack.at(-1)
  const insideList = () => parent() === 'ul' || parent() === 'ol'
  let problem = null
  new Tokenizer({}, {
    onStartTag({ tagName, selfClosing }) {
      if (insideList() && tagName !== 'li') {
        problem ??= `Expected <li> inside <${parent()}>, found <${tagName}>`
      }
      if (!listTags.has(tagName)) return
      if (selfClosing) problem ??= `<${tagName}> cannot be self-closing`
      if (tagName === 'li' && !insideList()) {
        problem ??= parent() === 'li' ? 'Missing </li> before <li>' : '<li> outside a list'
      }
      stack.push(tagName)
    },
    onEndTag({ tagName }) {
      if (!listTags.has(tagName)) return
      const open = stack.pop()
      if (open !== tagName) {
        problem ??= open ? `Expected </${open}>, found </${tagName}>` : `Unexpected </${tagName}>`
      }
    },
    onCharacter({ chars }) {
      if (insideList() && chars.trim()) problem ??= `Text outside <li> in <${parent()}>`
    },
    onWhitespaceCharacter() {},
    onNullCharacter() {},
    onComment() {},
    onDoctype() {},
    onEof() {},
  }).write(message, true)
  return problem ?? (stack.length ? `Missing </${parent()}>` : null)
}

function checkLocales() {
  const root = resolve(__dirname, '..')
  const errors = []
  function walk(value, path) {
    if (typeof value === 'string') {
      const problem = listProblem(value)
      if (problem) errors.push(`${path}: ${problem}`)
    } else if (value && typeof value === 'object') {
      for (const [key, child] of Object.entries(value)) walk(child, `${path}.${key}`)
    }
  }

  const patterns = ['src/locales/**/*.json', 'homebrew/*/locales/**/*.json']
  for (const file of globSync(patterns, { cwd: root }).sort()) {
    walk(JSON.parse(readFileSync(resolve(root, file), 'utf8')), file)
  }
  return errors
}

module.exports = { checkLocales, listProblem }

if (require.main === module) {
  const errors = checkLocales()
  if (errors.length) {
    console.error(errors.join('\n'))
    console.error(`${errors.length} locale string(s) with invalid list markup.`)
    process.exitCode = 1
  } else {
    console.log('No invalid list markup found.')
  }
}
