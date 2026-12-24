// Keys and arguments are taken from the Haskell calls, including the scope
// supplied by each caller. The extractor sometimes visits one labeled call
// twice (both application nodes). Its two visits have the same runtime domain.
export default function cases(add) {
  const keys = (prefix, suffixes) => suffixes.map(suffix => prefix + '.' + suffix)

  add(197, [], {}, 'Prelude.breakNM calls the predicate p on a list element. It never builds flavor text.')

  // NewHorizons resolutions 1 and 2 both pop "resolutions" for the choices.
  // Only the separate flavor builder binds xp, even when the cost is affordable.
  add(198, keys('childrenOfBlood.newHorizons.label', [
    'spendExperienceToRemoveBlood', 'doNotSpendExperience',
  ]))

  // Part II resolutions 2 and 3 ask this question only during a campaign.
  add(199, 'standalone.fortuneAndFolly.part2.resolutions.label.fortunesChosen')

  // RedTideRising: each available optional swap also permits keeping the
  // current cards. Both options can be available together. A defeated Wendy
  // or the second resolution invokes the mandatory swap.
  const swap = 'standalone.redTideRising.resolutions.label'
  for (const available of [
    ['upgradeWendysAmulet'], ['downgradeAbandonedAndAlone'],
    ['upgradeWendysAmulet', 'downgradeAbandonedAndAlone'],
  ]) add(200, keys(swap, [...available, 'doNotSwap']))
  add(201, keys(swap, ['upgradeAbandonedAndAlone', 'downgradeWendysAmulet']))

  // RelicsOfThePast.Helpers.scenarioSupplies filtered by previous picks.
  add(202, keys('standalone.relicsOfThePast.label.supplies', [
    'chalk', 'compass', 'journal', 'satchel', 'torches',
  ]))

  // DisappearanceAtTheTwilightEstate: the return route draws from the full
  // tarot deck and binds the printed title of the chosen prologue investigator.
  // The ordinary route uses readingFor (05046–05049) without a name binding.
  const estate = 'theCircleUndone.disappearanceAtTheTwilightEstate.intro'
  const arcana = [
    'TheFool0', 'TheMagicianI', 'TheHighPriestessII', 'TheEmpressIII', 'TheEmperorIV',
    'TheHierophantV', 'TheLoversVI', 'TheChariotVII', 'StrengthVIII', 'TheHermitIX',
    'WheelOfFortuneX', 'JusticeXI', 'TheHangedManXII', 'DeathXIII', 'TemperanceXIV',
    'TheDevilXV', 'TheTowerXVI', 'TheStarXVII', 'TheMoonXVIII', 'TheSunXIX', 'JudgementXX', 'TheWorldXXI',
  ]
  for (const name of ['Gavriella Mizrah', 'Jerome Davids', 'Valentino Rivas', 'Penny White']) {
    add(203, keys(estate, arcana), { name })
  }
  add(203, keys(estate, ['gavriellaIntro', 'jeromeIntro', 'valentinoIntro', 'pennyIntro']))

  // Each class/trait dream has one nested bullet and its effect. The wizard
  // narrows this list to the investigator's available dreams before prompting.
  const sleep = 'theDreamEaters.beyondTheGatesOfSleep'
  for (const dream of [
    'guardian', 'seeker', 'rogue', 'mystic', 'survivor', 'criminal', 'drifter', 'hunter',
    'medicOrAssistant', 'miskatonicOrScholar', 'veteran', 'wayfarer', 'neutral1', 'neutral2',
  ]) {
    const scope = sleep + '.dreams.' + dream
    add(204, scope + '.effect')
    add(205, scope + '.body')
  }

  // Helpers.FlavorText.resolutionWithXp sets xp on both title and body.
  // Kadath's no-resolution reading uses resolution instead, then queues R1/R2.
  for (const step of ['noResolution', 'resolution1', 'resolution2']) {
    add(206, keys(sleep + '.resolutions.' + step, ['title', 'body']), { xp: 3 })
    if (step !== 'noResolution') {
      add(207, keys('theDreamEaters.theSearchForKadath.resolutions.' + step, ['title', 'body']), { xp: 3 })
    }
  }

  // SepulchreOfTheSleeper calls readInvestigatorDefeat from both resolution
  // branches. A false li.validate flag changes styling, not the key.
  const defeat = 'theDrownedCity.sepulchreOfTheSleeper.resolutions.investigatorDefeat'
  add(208, defeat + '.drivenInsane')
  add(209, defeat + '.otherResolution')
  add(210, defeat + '.body')
  add(211, defeat + '.title')

  // TheExpeditionHeadedWest selects the version. TheWesternWall reorders
  // the same three versioned steps in the east and west branches.
  for (const direction of ['west', 'east']) {
    const apiary = 'theDrownedCity.theApiary.setup.' + direction
    add(212, keys(apiary, [
      'gatherSets', 'buildActDeck', 'removeFromGame', 'setCardsAside', 'shuffleIntoBottomTen',
    ]))
    add(213, apiary + '.title')
    const wall = 'theDrownedCity.theWesternWall.setup.' + direction
    add(214, keys(wall, [
      'setLocationsAside', 'placeUpperWalkways', 'placeBottomWalkways', 'setCardsAside',
      'buildActDeck', 'chooseExpeditionAsset', 'floodLevels', 'fullyFloodLevels',
    ]))
    add(215, wall + '.title')
  }

  // PreludeTheFinalEvening's awardXp closes over the codex scope and pops
  // it. Include direct awards and every recruitResident argument.
  const prelude = 'theFeastOfHemlockVale.prelude4'
  add(216, keys(prelude + '.xp', [
    'leahAtwood', 'simeonAtwood', 'williamHemlock', 'riverHawthorne',
    'gideonMizrah', 'judithPark', 'theoPeters', 'theAtwoodHouse',
  ]))
  // Codex 9 (boarding house) and 11 (chapel) pass 3 and 1 to drawOrResource.
  for (const n of [3, 1]) {
    add(217, keys(prelude + '.codex.label', ['draw' + n, 'gainResource' + n]))
  }
  // TheThingInTheDepths.posLabels is read after the setup flavor block.
  add(218, keys('theFeastOfHemlockVale.theThingInTheDepths.ui', [
    'northShore', 'startingLocation', 'cranberryBog',
  ]))

  // TheLabyrinthsOfLunacy.chooseGroup starts in intro, pops it for each
  // remaining group button, then re-enters intro for the heading and note.
  const labyrinth = 'standalone.theLabyrinthsOfLunacy'
  add(219, labyrinth + '.intro.title')
  add(220, keys(labyrinth + '.label', ['groupA', 'groupB', 'groupC']))
  add(221, labyrinth + '.intro.note')

  // TheMidwinterGala.Faction.factionLabel returns only a suffix. Each caller
  // supplies the actual scope, including the validated list of all factions.
  const gala = 'standalone.theMidwinterGala'
  const factions = [
    'theFoundation', 'miskatonicUniversity', 'theSyndicate', 'theSilverTwilightLodge', 'localsOfKingsport',
  ]
  add(222, keys(gala + '.label', factions))
  add(223, keys(gala + '.theFabledJewel', factions))
  add(224, keys(gala + '.resolutions', factions))
  add(225, keys(gala + '.intro', factions))

  // WarOfTheOuterGods: the lead chooses among tied factions.
  add(226, keys('standalone.warOfTheOuterGods.resolutions.label', [
    'greenFactionInTheLead', 'blueFactionInTheLead', 'redFactionInTheLead',
  ]))

  // CharlesTammJustHereToGetPaid and VicarYangTryingToDoTheRightThing
  // call twoPartCodex. Both displays use the same title inside and outside
  // the codex panel. Only a first visit includes the first body.
  for (const person of ['charlesTamm', 'vicarYang']) {
    const entry = 'standalone.tracesToNowhere.codex.' + person
    add(227, entry + '.title')
    add(228, keys(entry, ['first.body', 'second.body']))
    add(229, entry + '.title')
  }

  add(230, [], {}, 'Script.script calls the CardHandler callback h with the matched game message.')

  // CloudedMemory.toKey accepts only the seven filtered scenario log records.
  add(231, keys('thePathToCarcosa.theUnspeakableOath.label.remembered', [
    'setAFireInTheKitchen', 'incitedAFightAmongstThePatients', 'distractedTheGuards',
    'releasedADangerousPatient', 'knowTheGuardsPatrols', 'recalledTheWayOut', 'youTookTheKeysByForce',
  ]))

  // RealityAcid.againWith only renders p key for Just key. An unmatched
  // token pair passes Nothing. Successful showOutcome calls are separate.
  const outcomes = 'standalone.theBlobThatAteEverything.realityAcid.outcomes'
  add(232, keys(outcomes, [
    // Direct rerolls when a required target or state is missing.
    'heal', 'ignorance', 'locationClues', 'regurgitate', 'manifold', 'uses',
    'levelCards', 'exiledCards', 'discardPile', 'countermeasure', 'easiness',
    // Empty candidate lists in chooseToDevour and devourEach.
    'nearestEnemy', 'treachery', 'talentAsset', 'ally', 'top3Deck', 'top3Discard',
    'events', 'skills', 'spellRitual', 'item',
    // Already consumed by the group or by this investigator.
    'yourHouse', 'noSoul', 'foodAndDrinks', 'language', 'playerReferenceCard', 'miniCard',
    'voice', 'light', 'cellPhone', 'chaosBag', 'deckbox', 'cardSleeve',
  ]))

  // TerrorFromBeyond chooses one or two types from the same unscoped list.
  add(233, keys('label', ['assets', 'events', 'skills']))
}
