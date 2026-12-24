import type { Game } from '@/arkham/types/Game'
import type { useDbCardStore } from '@/stores/dbCards'
import { cardArt } from '@/arkham/cardImages'

type Cards = Pick<ReturnType<typeof useDbCardStore>, 'getDbCard' | 'getDbCardByRealName'>
type Translate = (key: string, params?: Record<string, string>) => string

// Legacy Label and ChooseAmounts values are also used as identifiers by the
// engine. Only translate their display text, never the submitted choice.
const labels = new Map([
  ['Number of cards to draw', 'drawCards'],
  ['Resources to spend', 'payResourceCount'],
  ['Do not choose any more assets', 'stopChoosingAssets'],
  ['Spend Charges', 'chargeCost'],
  ['Trigger sealed keyword again', 'repeatSeal'],
  ['Trigger seal again', 'repeatSeal'],
  ['Cancel Token', 'cancelToken'],
  ['Use True Magick', 'trueMagick'],
  ['Commit Diabolical Luck from your hand', 'diabolicalLuck'],
  ['Cancel a revealed chaos token (Contingency)', 'contingency'],
  ['Place 1 of your clues on your location (Analysis)', 'analysis'],
  ['Spend 1 charge to cancel that token, return it to the bag, and reveal a new one', 'replaceToken'],
  ['Take 1 damage (Strong-Armed)', 'strongArmed'],
  ['Disengage from each engaged enemy and move up to 2 locations away (On the Lam)', 'onTheLam'],
  ['Use Ace of Rods (1) extra action with +2 to each skill', 'aceOfRods'],
  ['Use Eldritch Tongue to play parley event', 'eldritchTongue'],
  ['Boon of Destiny: search your deck for 1 copy of a card and add it to your hand', 'destinyBoon'],
  ['Boon of Osiris: after suffering trauma, heal all damage and horror', 'osirisBoon'],
  ['Boon of Athena: cancel the autofail token, return it to the chaos bag, and draw another in its place', 'athenaBoon'],
  ['Boon of the Child: play the topmost event in your discard pile as if it were in your hand', 'childBoon'],
  ['{reaction}: After you play Easy Mark: Play another Easy Mark from your hand, at no cost.', 'easyMark'],
  ['{reaction}  When you play Decoy, increase its cost by 2: Change "a non-Elite enemy" to "up to 2 non-Elite enemies."', 'decoyTargets'],
  ['{reaction} When you play Counterespionage, increase its cost by 2. Change "the encounter deck" to "your deck".', 'counterDeck'],
  ['{reaction} When you play Counterespionage, increase its cost by 2: Change "you" to "any investigator".', 'counterTarget'],
  ['{reaction} When you play Intel Report, increase its cost by 2: Change "Discover 1 clue" to "Discover 2 clues."', 'intelCount'],
  ['{reaction} When you play Small Favor, increase its cost by 2: Change "Deal 1 damage" to "Deal 2 damage."', 'favorCount'],
  ['Spend 1 additional action', 'extraAction'],
  ['Done giving keys', 'finishKeys'],
  ['Do not change slots', 'keepSlots'],
  ['Done exhausting', 'finishExhausting'],
  ['Pay X Horror', 'payHorror'],
  ['Pay X resources', 'payResources'],
  ['Number of cards to pay', 'payCards'],
  ['Amount of Damage/Horror to cancel', 'cancelDamage'],
  ['Amount of Charges to Spend', 'spendCharges'],
  ['Evidence to spend', 'spendEvidence'],
  ['Number of bounties to place', 'placeBounties'],
  ['Bounties', 'bounties'],
  ['Additional ammo to spend', 'extraAmmo'],
  ['Distribute starting resources', 'startingResources'],
  ['Cards each player should draw', 'drawCounts'],
  ['Choose amount of horror to heal', 'healHorror'],
  ['Cancel up to 4 damage and or horror', 'cancelUpToFour'],
  ['Clues to give', 'giveClues'],
  ['Clues to place', 'placeClues'],
  ['Done choosing skills', 'finishSkills'],
  ['Fury', 'fury'],
  ['Add Bless Tokens or Remove Curse Tokens', 'adjustChaosBag'],
  ['Add Bless Tokens', 'addBless'],
  ['Remove Curse Tokens', 'removeCurse'],
  ['Number of Bless tokens to seal', 'sealBless'],
  ['Bless Tokens', 'blessTokens'],
  ['Number of cards and resources', 'cardsAndResources'],
  ['Name a number', 'nameNumber'],
  ['Number', 'number'],
  ['Do not draw more cards', 'stopDrawing'],
  ['Done revealing cards', 'finishRevealing'],
  ['Done engaging enemies', 'finishEngaging'],
  ['Done returning bless tokens', 'finishReturning'],
  ['Do not discard any assets', 'keepAssets'],
  ['Shuffle Weaknesses back in', 'shuffleWeaknesses'],
  ['Cancel card effects and discard it', 'cancelCard'],
  ['Immediately play that card at -2 cost', 'playDiscounted'],
  ['Deal Excess Damage to Host or Swarm?', 'excessDamage'],
  ['Take 1 direct damage and suffer 1 physical trauma', 'physicalTrauma'],
  ['Take 1 direct horror and suffer 1 mental trauma', 'mentalTrauma'],
  ['Place 2 ammo or supply tokens on that asset and draw 1 card.', 'refillAndDraw'],
  ['Double the number of ammo or supply tokens on that asset.', 'doubleSupplies'],
])

// Token keys arrive with the engine's display names, not their enum tags.
const tokenKeys = new Map([
  ['Skull', 'skull'], ['Cultist', 'cultist'], ['Tablet', 'tablet'], ['Elder Thing', 'elderthing'],
  ['Auto Fail', 'autofail'], ['Elder Sign', 'eldersign'], ['Curse', 'curse'], ['Bless', 'bless'],
  ['Frost', 'frost'], ['Blood', 'blood'],
])

function actionSource(source: string, game: Game, cards: Cards, t: Translate) {
  if (source === 'Boon of Hermes') return t('ultimatumsAndBoons.entries.BoonOfHermes.name')
  if (source === 'Boon of the Explorer') return t('ultimatumsAndBoons.entries.BoonOfTheExplorer.name')
  // The original investigator's additional action is spelled this way on the wire.
  const name = source === 'Alessadra Zorzi' ? 'Alessandra Zorzi' : source
  const active = game.investigators[game.activeInvestigatorId]
  if (active?.name.title === name) {
    const card = cards.getDbCard(cardArt(active.cardCode))
    if (card?.real_name === name) return card.name
  }
  const level = /^(.+) (\(\d+\))$/.exec(name)
  const card = cards.getDbCardByRealName(level?.[1] ?? name)
  return card ? card.name + (level ? ' ' + level[2] : '') : source
}

function enemyName(name: string, game: Game, cards: Cards) {
  const test = game.skillTest
  const id = test?.target.contents
  const target = typeof id === 'string' ? game.enemies[id] ?? game.locations[id] : null
  const entity = target ?? (test?.targetCard && Object.values(game.enemies).find(e => e.cardId === test.targetCard))
  const card = entity && cards.getDbCard(cardArt(entity.cardCode))
  if (card && card.real_name) {
    if (name === card.real_name) return card.name
    if (name.startsWith(card.real_name + ': ')) {
      return card.name + '：' + (card.subname || name.slice(card.real_name.length + 2))
    }
  }
  // Older questions may outlive their skill test. The store refuses to
  // guess when several printings share the same untranslated title.
  const unique = cards.getDbCardByRealName(name)
  return unique?.type_code === 'enemy' ? unique.name : name
}

export function rawQuestionLabel(body: string, locale: string, game: Game, cards: Cards, t: Translate): string | null {
  if (locale !== 'zh-tw' || body.startsWith('$')) return null
  const key = labels.get(body)
  if (key) return t('questionLabels.' + key)
  if (/^(Counterbalance|Extended Magazine|Armor of Thorns|Always Prepared|Hexdrinker)$/.test(body)) {
    return t('customizations.' + body.replaceAll(' ', '').replace('of', 'Of'))
  }
  const range = /^\{reaction\} When you play (Decoy|Intel Report|Small Favor), increase its cost by 2: Change "at your location" to "at a location up to 2 connections away\."$/.exec(body)
  if (range) return t('questionLabels.extendedRange', { name: t('questionLabels.' + range[1].replaceAll(' ', '')) })
  const assignment = /^Assign (\d+) (damage|horror)$/.exec(body)
  if (assignment) return t(assignment[2] === 'damage' ? 'questionLabels.assignDamage' : 'questionLabels.assignHorror', { amount: assignment[1] })
  const both = /^Assign (\d+) damage and (\d+) horror$/.exec(body)
  if (both) return t('questionLabels.assignBoth', { damage: both[1], horror: both[2] })
  const ammo = /^Distribute (\d+) Ammo$/.exec(body)
  if (ammo) return t('questionLabels.distributeAmmo', { count: ammo[1] })
  if (/^(Ammo|Damage|Horror|Clues|Evidence|Charges|Cards|Resources)$/.test(body)) {
    return t('choice.' + (body === 'Charges' ? 'charge' : body.toLowerCase()))
  }
  const enemy = /^(Damage|Evade) (.+)$/.exec(body)
  if (enemy) {
    return t(enemy[1] === 'Damage' ? 'questionLabels.damageEnemy' : 'questionLabels.evadeEnemy',
      { name: enemyName(enemy[2], game, cards) })
  }
  const action = /^(Use|Lose) action from (.+)$/.exec(body)
  if (action) {
    const name = actionSource(action[2], game, cards, t)
    return t(action[1] === 'Use' ? 'questionLabels.useAction' : 'questionLabels.loseAction', { name })
  }
  const harm = /^Take (\d+) (damage|horror)$/.exec(body)
  if (harm) return t(harm[2] === 'damage' ? 'questionLabels.takeDamage' : 'questionLabels.takeHorror', { count: harm[1] })
  const distribute = /^Distribute (\d+) Resources$/.exec(body)
  if (distribute) return t('questionLabels.distribute', { count: distribute[1] })
  const resource = /^(Tommy Muldoon|Becky) Resources$/.exec(body)
  if (resource) {
    // These labels are specific to Tommy's original investigator ability.
    const card = cards.getDbCard(resource[1] === 'Becky' ? '06006' : '06001')
    return t('questionLabels.resourcesFor', { name: card?.name || resource[1] })
  }
  const token = /^(Resource|Secret|Charge|Supply|Ammo|Evidence|Offering) from (.+)$/.exec(body)
  if (token) return t('questionLabels.assetTokens',
    { name: cards.getDbCardByRealName(token[2])?.name ?? token[2], token: t('token.' + token[1]) })
  const skill = /^Use (\{(?:willpower|intellect|combat|agility)\})$/.exec(body)
  if (skill) return t('Use') + ' ' + skill[1]
  const clues = /^Spend (\d+)-(\d+)( \{perPlayer\})? clues(, as a group)?$/.exec(body)
  if (clues) return t(clues[4] ? 'questionLabels.groupClues' : 'questionLabels.spendClues',
    { amount: clues[1] + '～' + clues[2] + (clues[3] ?? '') })
  const slot = /^(Add|Remove) (Hand|Body|Ally|Accessory|Arcane|Tarot|Head) Slot$/.exec(body)
  if (slot) return t(slot[1] === 'Add' ? 'questionLabels.addSlot' : 'questionLabels.removeSlot',
    { name: t('slot.' + slot[2].toLowerCase()) })
  const give = /^(Give|Take) (.+) key$/.exec(body)
  if (give) {
    const seal = /^\{seal[A-E]\}$/.test(give[2])
    const face = tokenKeys.get(give[2])
    const name = face ? t('log.token.' + face)
      : /^(Red|Blue|Green|Yellow|Purple|Black|White|Unrevealed)$/.test(give[2])
        ? t('questionLabels.key.' + give[2]) : give[2]
    return t('questionLabels.' + give[1].toLowerCase() + (seal ? 'Seal' : 'Key'), { name })
  }
  const spent = /^Done spending additional actions \((\d+) spent so far\)$/.exec(body)
  if (spent) return t('questionLabels.finishActions', { count: spent[1] })
  const time = /^Place (\d+) time$/.exec(body)
  if (time) return t('questionLabels.placeTime', { count: time[1] })
  const trauma = /^Suffer (\d+) total physical and\/or mental trauma$/.exec(body)
  if (trauma) return t('questionLabels.sufferTrauma', { count: trauma[1] })
  const evidence = /^Spend X\((\d+)\) Evidence to discard the chosen enemy if it is non-Elite\. X is that enemy's remaining health\.$/.exec(body)
  if (evidence) return t('questionLabels.discardEnemy', { count: evidence[1] })
  // Some ChooseAmounts rows carry a bare investigator title and no ID.
  const investigators = Object.values(game.investigators).filter(inv => inv.name.title === body)
  if (investigators.length === 1) {
    const card = cards.getDbCard(cardArt(investigators[0].cardCode))
    if (card?.real_name === body) return card.name
  }
  return null
}
