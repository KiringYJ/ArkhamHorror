// Sources below are relative to Arkham/Homebrew. Arkham.I18n.labelKey appends
// "label" to the current scope, before the (possibly dotted) choice name.
export default function cases(add) {
  // AgainstTheWendigo/Scenarios/AgainstTheWendigo.epilogue calls nadelmannsFate.
  // In priority order: defeated Wendigo, cleared doctor, still roaming, default.
  const epilogue = 'againstTheWendigo.scenario.epilogue'
  for (const fate of [1, 2, 3, 4]) {
    add(27, `${epilogue}.nadelmann${fate}`)
    add(28, `${epilogue}.nadelmann${fate}Body`)
  }
  add(29, `${epilogue}.nadelmannCheck`)

  // AgesUnwound/Treacheries/TimeLoop.choices uses campaignI18n, unlike
  // UnwrittenExistence and WatchYouBreak, which use timeRunsOutI18n.
  for (const action of ['fight', 'move', 'evade', 'investigate', 'play', 'draw', 'resource']) {
    add(88, `agesUnwound.label.timeLoop.${action}`)
  }
  // The extractor visits both application nodes of 'labeled key do ...'.
  // Site 89 counts four visits for these two distinct labels.
  const unwritten = 'agesUnwound.timeRunsOut.unwrittenExistence.label'
  add(89, [`${unwritten}.putIntoPlay`, `${unwritten}.removeFromGame`])
  const watch = 'agesUnwound.timeRunsOut.watchYouBreak.label'
  add(90, [`${watch}.placeDoom`, `${watch}.drawAWeakness`])

  // CircusExMortis/Campaign.chooseDestinies: later arrivals choose from a
  // subset of destinyWords. The named claimDestiny option is a separate site.
  for (const word of ['heart', 'pipes', 'torch', 'rock', 'sigil', 'stain', 'prayer', 'burden']) {
    add(91, `circusExMortis.writtenInStone.label.${word}`)
  }
  // Each chooseNextVersion call pairs a question with two answers. Both
  // screens use the interlude title, and only the choices use labelKey.
  for (const [interlude, question, first, second] of [
    ['writtenInStone', 'role', 'determination', 'guidance'],
    ['writtenInStone', 'motive', 'fanaticism', 'nemesis'],
    ['goodOmens', 'moreToDo', 'priorWarning', 'sawItComing'],
    ['goodOmens', 'moreToSee', 'writtenInInk', 'writtenInSmoke'],
    ['goodOmens', 'theInfinite', 'powersAbove', 'powersBelow'],
    ['goodOmens', 'theEndless', 'againstTheFlood', 'againstTheStorm'],
  ]) {
    const scope = `circusExMortis.${interlude}`
    add(93, `${scope}.${question}`)
    for (const answer of [first, second]) {
      add(92, `${scope}.label.${answer}`)
      add(94, `${scope}.${answer}`)
    }
  }
  add(95, ['circusExMortis.writtenInStone.title', 'circusExMortis.goodOmens.title'])

  // CircusExMortis/Scenarios/AllPointsWest.interludeFor has low-doom (<=6)
  // and high-doom branches for Chicago, Memphis, St Louis and Denver.
  for (const [interlude, skip] of [
    ['notInThisTown', 'smaller'],
    ['wrongTerritory', 'smaller'],
    ['stompingGround', 'backOnTrack'],
    ['foolsErrand', 'backOnTrack'],
    ['natureOfTheBeast', 'noTime'],
    ['skeletonsInTheCloset', 'noTime'],
    ['behindTheCurtain', 'cantStay'],
    ['humaneTreatment', 'cantStay'],
  ]) {
    const scope = `circusExMortis.allPointsWest.interludes.${interlude}`
    add(96, `${scope}.label.${skip}`)
    add(97, `${scope}.body`)
  }
  // Bacchanalia.PreScenarioSetup passes allVices to chooseVices in intro.
  for (const vice of ['revelry', 'intimacy', 'opulence', 'violence']) {
    add(98, `circusExMortis.bacchanalia.intro.label.${vice}`)
  }

  // DarkMatter/Helpers.earnXp delegates to earnXpWithBonus. Both application
  // nodes for resolutionWithXp in awardXp describe one invocation, attaching
  // initial XP to title and body whether or not Heir to Carcosa gives a reward.
  const awardXp = (base) => add(99, [`${base}.title`, `${base}.body`], { xp: 3 })
  for (const [scenario, resolutions] of [
    ['theTatterdemalion', ['noResolution', 'resolution1']],
    ['theMachineInYellow', ['resolution1', 'resolution2']],
    ['electricNightmare', ['resolution2', 'resolution3']],
    ['strangeMoons', ['resolution1', 'resolution2']],
    ['inTheShadowOfEarth', ['resolution3', 'resolution4', 'resolution5']],
    ['lostQuantum', ['resolution1', 'resolution2', 'resolution3']],
    ['fragmentOfCarcosa', ['resolution2', 'resolution3']],
  ]) {
    for (const resolution of resolutions) {
      awardXp(`darkMatter.${scenario}.resolutions.${resolution}`)
    }
  }
  // Starfall.resolution2 leaves the local "resolutions" scope before earnXp.
  awardXp('darkMatter.starfall.theEnd3')
  // DarkMatter/Stories/Delights.removableFaces uses the derived Show names.
  for (const face of ['Skull', 'Cultist', 'Tablet', 'ElderThing', 'ElderSign']) {
    add(100, `darkMatter.label.delights.remove${face}`)
  }

  // NightOfVespers/Campaign: unguided choice at Interlude 3, then guided
  // travel. The epilogue loops over seven record-dependent passages.
  for (const scope of ['theThreeMothers', 'travel']) {
    add(101, `nightOfVespers.${scope}.chooseDestination`)
    add(102, `nightOfVespers.${scope}.title`)
  }
  for (const passage of ['one', 'two', 'three', 'finlay', 'gigi', 'declan', 'stolas']) {
    add(103, `nightOfVespers.epilogue.${passage}`)
  }
  // research filters passages by investigator traits and allied companion.
  const topics = ['police', 'armitage', 'dream', 'academy', 'finlay', 'gigi', 'lodge', 'mandel', 'kaslow']
  for (const topic of topics) {
    add(104, `nightOfVespers.theThreeMothers.label.${topic}`)
    add(105, `nightOfVespers.theThreeMothers.passages.${topic}`)
  }

  // NightOfVespers/Intros.chooseLead and pEffect are called by the three
  // destination scenarios. Leads 2–6 are the numbered record checks, while
  // the optional seventh intro is a companion follow-up, never a lead.
  for (const scenario of ['theCityOfFog', 'theGardenOfBones', 'aChorusOfSuffering']) {
    const scope = `nightOfVespers.${scenario}`
    add(106, `${scope}.intro.title`)
    for (const lead of [2, 3, 4, 5, 6]) add(107, `${scope}.label.${lead}`)
    add(108, `${scope}.intro.title`)
  }
  // All reachable readIntro arguments, from PreScenarioSetup and introStep
  // in NightOfVespers/Scenarios. Only Fog and Chorus can reach step 7.
  for (const [scenario, lastPart] of [
    ['behindClosedDoors', 3],
    ['dancingWithDeath', 3],
    ['theTeachingsOfAradia', 2],
    ['theCityOfFog', 7],
    ['theGardenOfBones', 6],
    ['aChorusOfSuffering', 7],
    ['mothersMercy', 2],
  ]) {
    const intro = `nightOfVespers.${scenario}.intro`
    add(109, `${intro}.title`)
    for (let part = 1; part <= lastPart; part++) add(110, `${intro}.part${part}`)
  }

  // TheLegendOfSleepyHollow offers Ichabod in resolution 2, outside the
  // resolutionWithXp call. 'labeled "declineReward" nothing' is visited twice.
  const reward = 'theLegendOfSleepyHollow.scenario.resolutions.label'
  add(111, `${reward}.declineReward`)
  add(112, `${reward}.addToDeck`)
}
