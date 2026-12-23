// Investigator/Runner.DebugCustomize uses the Show constructor of every
// unfinished cdCustomizations entry. These are the positive-cost entries in
// Asset/Cards, Event/Cards and Skill/CardDefs/TheScarletKeys, grouped by card.
// ChoicePlaceholder costs zero, so hasCustomization_ always filters it out.
export const customizations = [
  'Enchanted ProtectiveRunes Durable Hallowed Lightweight Hexdrinker ArmorOfThorns',
  'Heirloom InscriptionOfGlory InscriptionOfTheElders InscriptionOfTheHunt InscriptionOfFury AncientPower Saga Scriptweaver',
  'NotchedSight ExtendedStock Counterbalance LeatherGrip ExtendedMagazine QuicksilverBullets',
  'MendingDistillate CalmingDistillate EnlighteningDistillate QuickeningDistillate Refined Empowered Perfected',
  'PessimisticOutlook TrialAndError IndepedentVariable FieldResearch PeerReview ResearchGrant IrrefutableProof AlternativeHypothesis',
  'LivingQuill SpectralBinding MysticVane EndlessInkwell EnergySap InterwovenInk SupernaturalRecord',
  'SearchWarrant FabricatedEvidence Blackmail Extort Surveil Expose',
  'Helpful Versatile Bolstering Clever Prompt Experienced Swift',
  'ReflexResponse SituationalAwareness KillerInstinct GutReaction MuscleMemory SharpenedTalent ImpulseControl ForceOfHabit',
  'ShiftingInk SubtleDepiction ImbuedInk EldritchInk EldritchInk2 MacabreDepiction Vibrancy',
  'ArmoredCarapace ClawsThatCatch JawsThatSnatch EyesOfFlame WingsOfNight Dominance DreamingCall DæmonicInfluence',
  'Betray Mercy Confess Distract GreaterControl Bonded Tonguetwister ThriceSpoken',
  'Detachable PryBar SharpenedKnife SignalMirror MagnifyingLens LuckyCharm SpringLoaded',
  'ImprovedTimer Tripwire Simple Poisonous RemoteConfiguration Net ExplosiveDevice',
  'Specialist Specialist2 Nemesis MythosHardened AlwaysPrepared',
  'Railshooter Telescanner Translocator Realitycollapser Matterweaver AethericLink EmpoweredConfiguration',
].flatMap(group => group.split(' '))

const scoped = (scope, names) => names.map(name => `${scope}.${name}`)

export default function cases(add) {
  // Message/Lifted/Choose.labeledI resets the scope even inside a card choice.
  // Agnes Baker's Elder Sign and PayCost branches both use this helper.
  add(113, ['label.healOneDamage', 'label.doNotHeal', 'label.resolveNormally'])
  add(114, scoped('customizations', customizations))

  // TitanicRamp_182 through _185 use scenarioI18n' (no part number).
  // labelKey appends "label" to the scope. The refusal uses withI18n.
  for (const index of [115, 116, 117, 118]) {
    add(index, 'edgeOfTheEarth.theHeartOfMadness.titanicRamp.label.spendClueToAutoSucceed')
    add(index, 'label.doNotSpendClues', { count: 1 })
  }

  // BaccaratTable and RouletteWheel enumerate [minBound ..] via tshow.
  // Rank in Scenarios/FortuneAndFolly/PlayingCard includes Ace.
  const casino = 'standalone.fortuneAndFolly.label'
  add(119, scoped(`${casino}.baccarat`, ['Player', 'Banker', 'Tie']))
  add(120, scoped(`${casino}.suit`, ['Hearts', 'Diamonds', 'Clubs', 'Spades']))
  add(120, scoped(`${casino}.rank`, [
    'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten', 'Jack', 'Queen', 'King', 'Ace',
  ]))

  // PathwayIntoVoid.toGridLabel and the two vertical GreatLiftActive choices.
  add(121, scoped('theCircleUndone.beforeTheBlackThrone.label', [
    'moveUp', 'moveDown', 'moveLeft', 'moveRight',
  ]))
  add(122, scoped('theDrownedCity.courtOfTheAncients.label.greatLift', [
    'slideUp', 'slideDown', 'slideUpAdditional', 'slideDownAdditional',
  ]))

  // These imports resolve to Arkham.Name.labeled, not the choice builder.
  add(123, [], {}, 'CloverClubBar stores a named investigator in HadADrink.')
  add(124, [], {}, 'ChamberOfPoison stores a named investigator in TurnedTheValve.')

  // Log/Narrator.concealedCardPart only looks up a message for a mini-card
  // without a card definition. Unknown kinds take the final "card" branch.
  add(125, scoped('log.concealed', [
    'decoy', 'decoyVoidChimeraEarsplitter', 'decoyVoidChimeraFellbeak',
    'decoyVoidChimeraFellhound', 'decoyVoidChimeraGorefeaster',
    'cityOfRemnants', 'cityOfRemnantsL', 'cityOfRemnantsM', 'cityOfRemnantsR',
    'mimeticNemesis', 'card',
  ]))

  // oneShot: use the text of the LogRef/LogIcon/LogCampaignKey parts where
  // the client inserts them. Numeric parts remain numbers for plural selection.
  const investigator = 'Daisy Walker'
  const location = 'Study'
  const source = 'Old Book of Lore'
  const blocker = 'Frozen in Fear'
  const card = 'Perception'
  const target = 'Roland Banks'
  add(126, scoped('log.phase', [
    'mythos', 'investigation', 'enemy', 'upkeep', 'resolution', 'campaign',
  ]))
  // EnterLocation: forced, voluntary or the override in RitualCircle_224.
  add(126, ['log.isMovedTo', 'log.movesTo', 'agesUnwound.ritualCircleAHarnessedFuture.returns'], {
    investigator, location,
  })
  add(126, ['log.actionSurcharge', 'log.resourceSurcharge'], { count: 1, source })
  add(126, 'log.drawsCard', { investigator, card })
  add(126, 'log.drawsCardFrom', { investigator, card, source })
  add(126, 'log.discarded', { card })
  add(126, 'log.discardedBy', { card, source })

  // abilityPhrasing and preventedPhrasing unwrap nested abilities. Only the
  // two triggered forms carry a symbol, and only blocked uses name a blocker.
  add(126, ['log.activatesAbility', 'log.triggersForcedAbility', 'log.triggersHauntedAbility'], {
    investigator, source,
  })
  add(126, 'log.cannotActivateAbility', { investigator, source, blocker })
  for (const symbol of ['fast', 'reaction']) {
    add(126, 'log.triggersAbility', { investigator, source, symbol })
    add(126, 'log.cannotTriggerAbility', { investigator, source, symbol, blocker })
  }
  add(126, 'log.sufferTraumaBoth', { investigator, physical: 1, mental: 2 })
  add(126, ['log.sufferPhysicalTrauma', 'log.sufferMentalTrauma'], { investigator, count: 1 })

  // Record/CrossOutRecord, then renderAssignedDamage with and without a source.
  add(127, ['log.recorded', 'log.crossedOut'], { entry: 'Your house is still standing' })
  for (const suffix of ['', 'From']) {
    const vars = suffix ? { target, source: 'Ghoul Minion' } : { target }
    add(128, `log.takesDamageAndHorror${suffix}`, { ...vars, damage: 1, horror: 2 })
    add(128, [`log.takesDamage${suffix}`, `log.takesHorror${suffix}`], { ...vars, count: 1 })
  }
  add(129, ['log.damageCancelled', 'log.horrorCancelled'], { target, count: 1 })
  add(130, ['log.healsDamage', 'log.healsHorror'], { target, count: 2 })
  add(131, 'log.mustPlaceConcealed', { investigator, count: 3 })
  add(131, 'log.mustPlaceMoreConcealed', { investigator, count: 1 })

  // Opening and result use the same target/action split. A self-target
  // disappears. A target with no action gets no verb. actionKey lowercases
  // the first letter of each core constructor in Arkham.Action.
  const verbs = [
    'activate', 'draw', 'engage', 'evade', 'fight', 'investigate', 'move',
    'parley', 'play', 'resign', 'resource', 'explore', 'circle',
  ]
  const test = { investigator, skill: 'intellect' }
  const against = { target: location, verb: 'investigate' }
  const opens = { ...test, difficulty: 2 }
  add(132, 'log.testOpens', opens)
  add(132, 'log.testOpensVs', { ...opens, target: 'Rotting Remains' })
  add(132, 'log.testOpensAgainst', { ...opens, ...against })
  add(133, scoped('log.action', verbs))
  for (const result of ['Passed', 'Failed']) {
    const base = `log.skillTest${result}`
    const vars = { ...test, by: 1 }
    add(133, base, vars)
    add(133, `${base}Vs`, { ...vars, target: 'Rotting Remains' })
    add(133, `${base}Against`, { ...vars, ...against })
  }

  // The four renderTokens callers require positive counts.
  add(134, ['log.placesDoom', 'log.removesDoom', 'log.placesClues', 'log.removesClues'], {
    target: location, count: 2,
  })
}
