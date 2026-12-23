// Arkham.Narrative.OlausWormius.{TheDunwichLegacy,TheInnsmouthConspiracy}.
// The caller resolves the narrative under campaignI18n or scenarioI18n.
// useNarrative merges the rewrite at that same scope, without a variant prefix.
// Include the conditional paragraphs, styled text and footnotes in each beat
// alongside the literal calls that the extractor counted.
export default function cases(add) {
  const dunwich = (site, scope, ...keys) =>
    add(site, keys.map(key => `theDunwichLegacy.${scope}.${key}`))
  const innsmouth = (site, scope, ...keys) =>
    add(site, keys.map(key => `theInnsmouthConspiracy.${scope}.${key}`))

  // Campaign.Campaigns.TheDunwichLegacy, InterludeStep 1, unconscious branch.
  dunwich(135, 'interlude1', 'armitagesFate1', 'footnote3')
  dunwich(136, 'interlude1', 'title')

  // BloodOnTheAltar: the mobsters appear only with the O'Bannion log entry.
  dunwich(137, 'bloodOnTheAltar.intro', 'title')
  dunwich(138, 'bloodOnTheAltar.intro', 'body', 'footnote10')
  dunwich(139, 'bloodOnTheAltar.intro', 'oBannionGang')
  // Both answers to the deckbuilding question end with the book taking over.
  const silas = 'bloodOnTheAltar.resolutions.resolution2'
  dunwich(140, silas, 'label.allowsSecondLevelMystic', 'label.otherwise')
  dunwich(141, silas, 'part2a', 'part2c')
  dunwich(141, silas, 'part2b', 'part2c')

  // The rewritten epilogue does not branch on warning the townsfolk.
  dunwich(142, 'epilogue', 'intro', 'body')
  dunwich(143, 'epilogue', 'title')
  // Completing either edition of The House Always Wins selects the second reading.
  dunwich(144, 'extracurricularActivity.intro', 'title', 'firstScenario', 'completedTheHouseAlwaysWins')
  // False Leads and The Survivors. Armitage's rescue determines which part
  // and which notes are read. Morgan's block requires him to have survived.
  dunwich(145, 'interlude1a', 'body', 'proceedToPart1', 'part1', 'footnote5', 'footnote6',
    'proceedToPart2', 'part2', 'sideScenario')
  dunwich(146, 'interlude1a', 'title')
  dunwich(147, 'interlude2', 'drFrancisMorgan', 'footnote11')
  dunwich(148, 'interlude2', 'title')
  dunwich(149, 'lostInTimeAndSpace.intro', 'title')
  dunwich(150, 'lostInTimeAndSpace.intro', 'body', 'footnote14', 'footnote15')

  // firstBranch checks the lead in order, defaulting to "otherwise".
  dunwich(151, 'prologue', 'body', 'readOneOfTheFollowing', 'miskatonic', 'mystic',
    'charlieKane', 'seekerOrKohaku', 'otherwise', 'tail', 'footnote2')
  dunwich(152, 'prologue', 'title')
  const express = 'theEssexCountyExpress.intro'
  dunwich(153, express, 'title')
  dunwich(154, express, 'proceedToPart1', 'part1', 'footnote7', 'proceedToPart2', 'part2', 'part3')

  // narrativeResolution resolves the chosen recipe inside withXp. All the
  // paragraphs in each resolution receive the same allGainXp' result.
  const resolution = (site, scope, ...keys) =>
    add(site, keys.map(key => `theDunwichLegacy.${scope}.${key}`), { xp: 4 })
  resolution(155, 'theEssexCountyExpress.resolutions', 'resolution1.body', 'footnote8')
  resolution(156, 'theEssexCountyExpress.resolutions', 'resolution1.title')
  dunwich(157, 'theHouseAlwaysWins.intro', 'title')
  dunwich(158, 'theHouseAlwaysWins.intro', 'body', 'readOneOfTheFollowing',
    'jimOrMarie', 'criminal', 'daniela', 'otherwise')
  const naomi = 'theHouseAlwaysWins.resolutions.resolution3'
  resolution(159, naomi, 'body', 'charlieKane', 'otherwise', 'part3a', 'consequences')
  resolution(160, naomi, 'title')

  const museum = 'theMiskatonicMuseum.intro'
  dunwich(161, museum, 'title')
  dunwich(162, museum, 'body', 'footnote4')
  dunwich(163, museum, 'proceedToPart1', 'proceedToPart2')
  // Each DoStep scopes "intro.part1" or "intro.part2" as ONE segment.
  // popScope drops it in full before the letter reopens "intro".
  dunwich(164, museum, 'title')
  dunwich(165, museum, 'part3')

  // PreScenarioSetup and its two DoSteps share the intro. The powder adds
  // the last paragraph to either the Survivor or Guardian/Warden decision.
  const unseen = 'undimensionedAndUnseen.intro'
  dunwich(166, unseen, 'title')
  dunwich(167, unseen, 'body', 'drHenryArmitage', 'footnote12', 'tail')
  dunwich(168, unseen, 'title')
  dunwich(169, unseen, 'part1Survivor', 'part1NotSurvivor', 'part1a', 'part1b')
  dunwich(170, unseen, 'title')
  dunwich(171, unseen, 'part2GuardianOrWarden', 'part2NotGuardianOrWarden', 'part2a')
  const hill = 'whereDoomAwaits.intro'
  dunwich(172, hill, 'title')
  dunwich(173, hill, 'body', 'footnote13', 'proceedToPart1', 'otherwise')
  dunwich(174, hill, 'drHenryArmitage', 'zebulonWhateley')
  resolution(175, 'whereDoomAwaits.resolutions.resolution1', 'body', 'verse', 'owixa', 'part1a', 'consequences')
  resolution(176, 'whereDoomAwaits.resolutions.resolution1', 'title')

  // Scenarios.TheInnsmouthConspiracy.InTooDeep.Helpers calls both Flashbacks
  // from scenarioI18n. The lead's Believer trait and the circled suspect
  // select the middle paragraphs. No suspect means only intro/rest/tail.
  const sixth = 'inTooDeep.flashback6'
  innsmouth(177, sixth, 'title')
  innsmouth(178, sixth, 'intro', 'believer', 'otherwise', 'rest', 'tail')
  innsmouth(179, sixth, 'title')
  const eighth = 'inTooDeep.flashback8'
  innsmouth(180, eighth, 'title')
  innsmouth(181, eighth, 'intro', 'brianBurnham', 'otheraGilman', 'joyceLittle',
    'barnabasMarsh', 'zadokAllen', 'robertFriendly', 'rest', 'tail')
  innsmouth(182, eighth, 'title')

  // Campaign.Campaigns.TheInnsmouthConspiracy: agility >= 4, Science,
  // no keys recovered at Devil Reef, and the Science branch of Hidden Truths.
  innsmouth(183, 'interlude1.part2', 'intro', 'agility', 'otherwise', 'flophouse', 'science', 'rest')
  innsmouth(184, 'interlude1.part2', 'title')
  innsmouth(185, 'interlude3', 'noKeys')
  innsmouth(186, 'interlude4.hiddenTruths', 'intro', 'science', 'otherwise', 'rest')
  innsmouth(187, 'interlude4.hiddenTruths', 'title')

  // The mantle adds a paragraph, Silas has an independent flashback lead-in,
  // and Veteran/Mystic/Agency is a first-match choice with no default text.
  const maelstrom = 'intoTheMaelstrom.intro'
  innsmouth(188, maelstrom, 'title')
  innsmouth(189, maelstrom, 'ignore', 'body', 'awakenedMantle')
  innsmouth(190, maelstrom, 'title')
  const first = 'thePitOfDespair.flashback1'
  innsmouth(191, first, 'title')
  innsmouth(192, first, 'intro', 'silasMarsh', 'veteran', 'mystic', 'agency', 'rest', 'tail')
  innsmouth(193, first, 'title')
  const harper = 'theVanishingOfElinaHarper.intro1'
  innsmouth(194, harper, 'title')
  innsmouth(195, harper, 'ignore', 'body', 'silasMarsh', 'rest')
  innsmouth(196, harper, 'title')
}
