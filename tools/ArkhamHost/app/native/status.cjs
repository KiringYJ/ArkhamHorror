'use strict'
const fs = require('node:fs')
const report = JSON.parse(fs.readFileSync(process.argv[2] || '/tmp/zh-tw.json', 'utf8'))
const top = ['nightOfTheZealot','theDunwichLegacy','thePathToCarcosa','theForgottenAge','theCircleUndone']
const second = ['theDreamEaters','theInnsmouthConspiracy']
const stats = (re, scopes) => {
  const cards = report.rows.filter(c => re.test(c.code))
  const strings = scopes.map(key => report.play.counts[key])
  return {cards:cards.length, names:cards.filter(c=>c.fields.name!=='missing').length,
    body:strings.reduce((n,s)=>n+s.source,0), absent:strings.reduce((n,s)=>n+s.missing,0)}
}
const summary = {edition:'native-zh-tw-1', total:report.total, primary:stats(/^0[1-5]/,top),
  secondary:stats(/^0[67]/,second), ui:report.play.counts.ui, transcribed:report.counters.pr1943}
if (!process.argv[2]) {
  if (!fs.existsSync('dist/cards/cards_zh.json') || !fs.existsSync('dist/index.html')) throw Error('Incomplete build')
  fs.writeFileSync('dist/zh-tw-status.json', JSON.stringify(summary))
}
console.log(JSON.stringify(summary))
