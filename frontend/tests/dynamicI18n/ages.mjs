// AgesUnwound.Helpers.campaignI18n resets the scope, then the per-scenario
// Helpers modules append one segment. These aliases also apply to cards.
export default function cases(add) {
  const world = 'agesUnwound.aWorldTornDown'
  const again = 'agesUnwound.aWorldTornDownAgain'
  const night = 'agesUnwound.nightOfFire'
  const gentleman = 'agesUnwound.theMyriadGentleman'
  const time = 'agesUnwound.timeRunsOut'
  const unstuck = 'agesUnwound.unstuck'
  const keys = (scope, ...names) => names.map(name => `${scope}.${name}`)
  const labels = (scope, ...names) => keys(`${scope}.label`, ...names)

  // Arkham.Helpers.FlavorText appends title and body for additionalRules,
  // resolution and resolutionWithXp. Only the last binds the earned XP.
  const panels = (scope, ...names) => names.flatMap(name => keys(`${scope}.${name}`, 'title', 'body'))
  const rules = (scenario, ...names) => panels(`${scenario}.rules`, ...names)
  const results = (scenario, ...names) => panels(`${scenario}.resolutions`, ...names)
  const xp = { xp: 3 }
  // setup scopes its list under setup, except for explicit unscoped calls.
  // li.nested changes layout only, not the scope of the enclosed items.
  const setup = (scenario, ...names) => [
    ...keys(`${scenario}.setup`, ...names), 'shuffleRemainder', 'readyToBegin',
  ]

  // Agendas. AdditionalActions carries the ikey' directly, without label.
  add(30, labels(`${gentleman}.armyOfOne`, 'takeHorror'), { count: 2 })
  add(30, labels(`${gentleman}.armyOfOne`, 'discardCards'), { count: 3 })
  add(31, `${world}.endOfTheLine.additionalActions`)
  // Hunted's spawn branch is seen twice by the parser. Include its
  // labeledValidate alternative for groups with two spendable clues.
  add(32, labels(`${night}.hunted`, 'spendTwoClues', 'spawnTimeSpirits'))
  add(33, `${again}.rageAgainstTheEnd.additionalActions`)
  add(34, `${world}.timeRunningOut.additionalAction`)
  add(35, `${again}.timeRunningShort.additionalAction`)
  add(36, labels(`${unstuck}.eagerSphinx`, 'defeatEagerSphinx', 'drawTwoCards', 'gainThreeResources'))
  add(37, `${gentleman}.label.divideMyriadAttack`)
  add(38, `${gentleman}.label.dealExcessDamage`)

  // DawnOfTheUniverse_202b offers both costs only for positive spent uses.
  for (const count of [1, 3]) {
    add(39, labels(`${time}.dawnOfTheUniverse`, 'takeDamage', 'takeHorror'), { count })
  }
  add(40, labels(`${time}.daysThatNeverWere`, 'takeDirectHorror'), { count: 2 })
  add(40, labels(`${time}.daysThatNeverWere`, 'exileACard'))
  // Both printings have two choices. Each searchForASkill do-block is
  // reported twice, referring to the same application on line 39.
  for (const site of [41, 42]) {
    add(site, labels(`${time}.secretsLongForgotten`, 'drawACard', 'searchForASkill'))
  }

  // AWorldTornDown uses custom resolution panels, including two paths
  // through the ritual circle and a replay. allGainXp' is discarded here.
  const worldResult = `${world}.resolutions`
  const endings = ['noResolution', 'resolution1', 'resolution2', 'resolution3', 'resolution4', 'resolution5']
  add(43, rules(world, 'recordingTheTime', 'gainingAndLosingActions', 'haunted'))
  add(44, `${world}.intro.title`) // Both the campaign check and the selected intro.
  add(45, [
    ...keys(`${world}.setup`, 'gatherSets', 'placeLocations', 'setAside'), 'shuffleRemainder',
    ...keys(`${worldResult}.resolution2`, 'fellToTheMyriad', 'chaosTokens', 'victoryXp'),
    ...keys(`${worldResult}.resolution3`, 'steppedIntoThePast', 'pastChaosTokens',
      'steppedIntoTheFuture', 'futureChaosTokens', 'victoryXp'),
    ...keys(`${worldResult}.resolution4`, 'allTimesAreOne', 'drivenInsane', 'loseTheCampaign'),
    ...keys(`${worldResult}.resolution5`, 'timelineWasWeakened', 'chaosTokens', 'replayScenario'),
  ])
  add(46, [
    ...keys(`${worldResult}.noResolution`, 'proceedToResolution1', 'proceedToResolution2'),
    ...keys(`${worldResult}.resolution1`, 'proceedToResolution4', 'proceedToResolution5'),
    `${worldResult}.resolution2.eliminatedTheHighPriest`,
    ...keys(`${worldResult}.resolution3`, 'gatewayToThePast', 'aHarnessedFuture', 'eliminatedTheHighPriest'),
  ])
  add(47, [
    ...keys(`${world}.intro`, 'checkCampaignLog', 'intro1', 'intro2'),
    ...endings.map(end => `${worldResult}.${end}.body`),
    `${worldResult}.resolution1.checkCampaignLog`, `${worldResult}.resolution5.quote`,
  ])
  add(48, endings.map(end => `${worldResult}.${end}.title`))

  // AWorldTornDownAgain. Quarry adds intro1 independently of the
  // harnessed/not-harnessed choice of intro2 or intro3.
  add(49, rules(again, 'thePastAndThePresent'))
  add(50, `${again}.intro.title`)
  add(51, setup(again, 'gatherSets', 'lateInvestigators', 'addChaosToken', 'setAside'))
  // Sites 52, 74 and 80 report each li.nested application twice.
  add(52, `${again}.setup.checkCampaignLog`)
  add(53, keys(`${again}.setup`, 'paradox', 'harnessed', 'notHarnessed', 'nexus',
    'coloursSpread', 'removeLodge', 'sphinxBonus', 'myriadSphinx', 'disappeared',
    'removeHarnessedFuture', 'removeGatewayToThePast'))
  add(54, keys(`${again}.intro`, 'intro1', 'intro2', 'intro3'))
  add(55, results(again, 'noResolution', 'resolution2'))
  add(56, results(again, 'resolution1'), xp)

  // AYearToPlan.resolution1Panel renders a tick or cross for every
  // taskRewards tuple, with or without a separate plot choice.
  add(57, keys('agesUnwound.aYearToPlan.resolutions.resolution1',
    'enemyOfMyEnemy', 'aTreasureUnearthed', 'theDevilYouKnow', 'higherPowers',
    'entreatingTheGods', 'upToSomething'))

  add(58, rules(night, 'arkhamStreets'))
  add(59, `${night}.intro.title`)
  add(60, setup(night, 'gatherSets', 'placeRivertown', 'arkhamStreetsDeck', 'setAside'))
  add(61, `${night}.intro.body`)
  add(62, results(night, 'noResolution'))
  add(63, results(night, 'resolution1', 'resolution2', 'resolution3', 'resolution4'), xp)

  // TheMyriadGentleman reuses the title for the check, the accepted
  // or declined offer, and the last paragraph after the branches merge.
  add(64, rules(gentleman, 'copiesOfEnemies'))
  add(65, `${gentleman}.intro.title`)
  add(66, setup(gentleman, 'gatherSets', 'placeLocations', 'setAsideLocations', 'setAsideCards'))
  add(67, keys(`${gentleman}.intro`, 'checkCampaignLog', 'intro1', 'intro2', 'intro3'))
  add(68, results(gentleman, 'noResolution'))
  add(69, results(gentleman, 'resolution1', 'resolution2'), xp)

  // TimeRunsOut awards XP in resolution 2 alone. The elder thing offers
  // an exile option only if the investigator has cards in hand.
  add(70, rules(time, 'locationsOutsideOfTime'))
  add(71, `${time}.intro.title`)
  add(72, labels(`${time}.elderThing`, 'exileACard', 'placeDoomOnYourLocation'))
  add(73, setup(time, 'gatherSets', 'checkCampaignLog', 'removeOtherVersions', 'startAt', 'setAside'))
  add(74, `${time}.setup.placeLocations`)
  add(75, `${time}.intro.body`)
  add(76, results(time, 'noResolution', 'resolution1', 'resolution3'))
  add(77, results(time, 'resolution2'), xp)

  // Unstuck forwards NoResolution to resolution 1.
  add(78, `${unstuck}.intro.title`)
  add(79, setup(unstuck, 'gatherSets', 'setAside', 'removeOneVersion', 'shuffleAndPlace',
    'shuffleElites', 'steppedIntoThePast', 'steppedIntoTheFuture', 'fellToTheMyriad', 'addChaosToken'))
  add(80, keys(`${unstuck}.setup`, 'theRing', 'checkCampaignLog'))
  add(81, `${unstuck}.intro.body`)
  add(82, results(unstuck, 'resolution1'), xp)

  // AidFromAfar's first two do-blocks are each seen twice. Only the
  // latter two choices bind count from perPlayer 1.
  add(83, labels(`${world}.aidFromAfar`, 'searchYourDecks'))
  for (const count of [1, 2, 3, 4]) {
    add(83, labels(`${world}.aidFromAfar`, 'discoverClues', 'callInGunfire'), { count })
  }
  // Erasure enumerates erasureTests, with the difficulty varying by
  // investigator but not sent as an interpolation variable.
  add(84, labels(`${time}.erasure`, 'testWillpower', 'testIntellect', 'testCombat', 'testAgility'))
  // Both AerialBombardment triggers offer damage. The other choice
  // depends on leaving the location versus ending a turn there.
  add(85, labels(`${unstuck}.aerialBombardment`, 'spendAnAction', 'takeOneDamage', 'discardRandomCard'))
  add(86, labels(`${unstuck}.darkMaledict`, 'investigatorTakesHorror', 'healDamagedEnemy', 'eachInvestigatorDiscards'))
  add(87, labels(`${unstuck}.overwhelmingNumbers`, 'doNotPlaceAClue', 'testCombat', 'testAgility'))
}
