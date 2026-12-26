const CARD_DATA_FILENAME = /^cards_(?:en|zh)\.json$/

function isCardDataFilename(filename) {
  return CARD_DATA_FILENAME.test(filename)
}

module.exports = { isCardDataFilename }
