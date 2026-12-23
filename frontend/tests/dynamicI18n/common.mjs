import { customizations } from './log.mjs'

const keys = (scope, ...names) => names.map(name => `${scope}.${name}`)

export default function cases(add) {
  // Ability.withI18nTooltip appends tooltips to the caller's scope. This
  // includes hauntedI and Ability.tooltip, not the scripted Knife builder's
  // unrelated literal tooltip. Card subscopes can precede tooltips, too.
  // The explicit suffixes here come from ability definitions, not locales.
  const tips = (scope, ...names) => add(0, keys(scope, ...names))
  tips('againstTheWendigo.tooltips',
    'northHanninah.investigate', 'sarceeTerritory.intimidate', 'sarceeTerritory.persuade',
  )
  tips('agesUnwound.theMyriadGentleman.tooltips', 'lawn.resign')
  tips('agesUnwound.tooltips',
    'arkhamMassachusetts.helpingYourself', 'arkhamMassachusetts.move',
    'arkhamMassachusetts.resign', 'cafeteria.haunted', 'cafeteria.investigate',
    'cairo.search', 'classroomEnergisedAndUnstable.haunted',
    'classroomGuardedSecrets.haunted', 'classroomRitualSupplies.haunted',
    'displacedLegion.parley', 'displacedLegion.portal', 'distantEntity.flip',
    'distantEntity.test', 'frontHallway.haunted', 'gettingYourBearings.move',
    'istanbul.heal', 'istanbul.move', 'london.move', 'mexicoCity.gainClues', 'onTheLam.move',
    'paris.move', 'principalsOffice.haunted', 'ritualCircleAHarnessedFuture.haunted',
    'ritualCircleGatewayToThePast.haunted', 'ritualCircleThePresentFractured.haunted',
    'sanFrancisco.move', 'schemeOfTheMyriad.investigate', 'shanghai.gainClue',
    'shanghai.move', 'sydney.move', 'sydney.replenish', 'theLongGame.drawTask',
  )
  tips('andThenThereWereNone.scenario.tooltips',
    'antediluvianSigils.spend', 'antediluvianSigils.test',
    'anthonyMarstonDelusionsOfGrandeur.offering', 'beach.cost', 'bedrooms.clue',
    'bestLaidPlans.additionalDamage', 'bestLaidPlans.objective', 'causeUNOwen.objective',
    'causeUNOwen.reveal', 'crypticMessage.decipher', 'darkPresence.dispel',
    'diningRoom.clue', 'edwardArmstrongDreamingDeeply.dreaming',
    'emilyBrentInATangledWeb.web', 'ethelRogersMaidenNameMarsh.offerings',
    'grimImplications.doom', 'grimImplications.solved',
    'johnMacArthurAmountedToNothing.drain', 'johnMacArthurAmountedToNothing.offerings',
    'lawrenceWargraveManOfManyFaces.offering', 'lingeringHatred.spent',
    'philipLombardSnakeInTheGrass.blunt', 'restlessSpirit_040.tokens',
    'restlessSpirit_041.lash', 'spectralConduit.conceal', 'spectralConduit.offering',
    'sunroom.clue', 'terrace.hunter', 'terrace.resign', 'thanatophobia.dread',
    'thomasRogersColdAndDistant.cold', 'veraClaythorneDiscipliningTheYoung.offerings',
    'williamBloreInTheBusinessOfSecrets.secrets',
  )
  tips('brethrenOfAsh.smokeAndMirrors.tooltips', 'arkhamAlive.resign', 'emergentEvils.resign')
  tips('cards.combatTraining1.tooltips', 'spendForAgility', 'spendForCombat')
  tips('cards.holySpear5.tooltips', 'fightWithReleaseBless', 'fightWithSealBless')
  tips('cards.joeyTheRatVigil3.tooltips', 'discardForResources', 'spendForItem')
  tips('cards.moxie1.tooltips', 'spendForAgility', 'spendForWillpower')
  tips('cards.oldHuntingRifle3.tooltips', 'clearJam')
  tips('cards.ornateBow3.tooltips', 'nockArrow')
  tips('cards.ravenousMyconidNurturingStrain4.tooltips', 'healOrMoveDamageHorror', 'searchForUncannyGrowth')
  tips('cards.ravenousMyconidUnidentified.tooltips', 'classifyNewSpecies', 'searchForUncannyGrowth')
  tips('cards.scientificTheory1.tooltips', 'spendForCombat', 'spendForIntellect')
  tips('cards.thirdTimesACharm2.tooltips', 'cancelAndReveal')
  tips('cards.tooltips',
    'agencyBackup5.fastExhaustAgency', 'agencyBackup5.fastExhaustAgency2',
    'arcaneStudies.fastSpend1Resource', 'arcaneStudies.fastSpend1Resource2',
    'arcaneStudies2.fastSpend1Resource', 'arcaneStudies2.fastSpend1Resource2',
    'bloodPact.fastAdd1Doom', 'bloodPact.fastAdd1Doom2', 'bloodPact3.fastAdd1Doom',
    'bloodPact3.fastAdd1Doom2', 'cryptographicCipher.exhaust',
    'cryptographicCipher.exhaust2', 'digDeep.fastSpend1Resource',
    'digDeep.fastSpend1Resource2', 'digDeep2.fastSpend1Resource',
    'digDeep2.fastSpend1Resource2', 'empiricalHypothesis.alternativeHypothesis',
    'empiricalHypothesis.fastSpend1EvidenceDraw1Card',
    'empiricalHypothesis.fastSpend2Evidence', 'empiricalHypothesis.fastSpend3Evidence',
    'endurance.fastSpend1Resource', 'endurance.fastSpend1Resource2',
    'endurance3.fastSpend1Resource', 'endurance3.fastSpend1Resource2',
    'hardKnocks.fastSpend1Resource', 'hardKnocks.fastSpend1Resource2',
    'hardKnocks2.fastSpend1Resource', 'hardKnocks2.fastSpend1Resource2',
    'hatchet1.takeControlOfHatchet', 'higherEducation.fastSpend1Resource',
    'higherEducation.fastSpend1Resource2', 'higherEducation3.fastSpend1Resource',
    'higherEducation3.fastSpend1Resource2', 'hyperawareness.fastSpend1Resource',
    'hyperawareness.fastSpend1Resource2', 'hyperawareness2.fastSpend1Resource',
    'hyperawareness2.fastSpend1Resource2', 'keenEye.fastSpend2Resources',
    'keenEye.fastSpend2Resources2', 'keenEye3.fastSpend2Resources',
    'keenEye3.fastSpend2Resources2', 'levelheaded.fastSpend1Resource',
    'levelheaded.fastSpend1Resource2', 'levelheaded3.fastSpend1Resource',
    'levelheaded3.fastSpend1Resource2', 'livreDeibon.fastExhaustLivre',
    'livreDeibon.fastExhaustLivre2', 'longbow3.youNockAnotherArrow',
    'madameLabranche.fastIfYou', 'madameLabranche.fastIfYou2', 'obsidianClaw.flip',
    'obsidianClaw.move', 'physicalTraining.fastSpend1Resource',
    'physicalTraining.fastSpend1Resource2', 'physicalTraining2.fastSpend1Resource',
    'physicalTraining2.fastSpend1Resource2', 'pitchfork.takeControlOfPitchfork',
    'plucky1.fastSpend1Resource', 'plucky1.fastSpend1Resource2',
    'quickdrawHolster4.fastChooseA', 'quickdrawHolster4.fastExhaustQuickdraw',
    'scrapper.fastSpend1Resource', 'scrapper.fastSpend1Resource2',
    'scrapper3.fastSpend1Resource', 'scrapper3.fastSpend1Resource2',
    'sharpRhetoric.fastSpend1Resource', 'sharpRhetoric.fastSpend1Resource2',
    'shortcut.ability', 'silverTongue.fastSpend1Resource',
    'silverTongue.fastSpend1Resource2', 'silverTongue3.fastSpend1Resource',
    'silverTongue3.fastSpend1Resource2', 'spiritualIntuition.fastSpend1Resource',
    'spiritualIntuition.fastSpend1Resource2', 'spiritualIntuition3.fastSpend1Resource',
    'spiritualIntuition3.fastSpend1Resource2', 'streetwise.fastSpend2Resources',
    'streetwise.fastSpend2Resources2', 'streetwise3.fastSpend2Resources',
    'streetwise3.fastSpend2Resources2', 'theKeyOfSolomonSecretsOfTheUnknown4.ifThereAre',
    'theKeyOfSolomonSecretsOfTheUnknown4.ifThereAre2',
    'theNecronomiconPetrusDeDaciaTranslation5.fastSpend1Secret',
    'theNecronomiconPetrusDeDaciaTranslation5.fastSpend2SecretsDraw2Cards',
    'theNecronomiconPetrusDeDaciaTranslation5.fastSpend3Secrets',
    'theNecronomiconPetrusDeDaciaTranslation5.fastSpend4Secrets', 'thermos.heal',
    'thermos.heal2', 'timewornBrand5.actionExhaustTimeworn',
    'timewornBrand5.actionIfTimeworn', 'trueMagickReworkingReality5.useTrueMagick',
    'winchesterModel522.actionDiscardWinchester', 'winchesterModel522.actionSpend1Ammo',
    'yaotl1.fastDiscardThe', 'yaotl1.fastExhaustYaotl',
  )
  tips('cards.transmogrify.tooltips', 'discoverClue')
  tips('circusExMortis.bacchanalia.tooltips', 'vestibule.resign')
  tips('circusExMortis.tooltips', 'moonlitForestShadowedPath')
  tips('core2.tooltips', 'sewerCulvert.resign')
  tips('darkMatter.electricNightmare.tooltips', 'cafeteria.investigate')
  tips('edgeOfTheEarth.cityOfTheElderThings.tooltips', 'cityLandscape.look', 'cityLandscape.move')
  tips('edgeOfTheEarth.fatalMirage.tooltips', 'mirage')
  tips('edgeOfTheEarth.theHeartOfMadness.part2.tooltips', 'theGateOfYquaa.resign')
  tips('nightOfTheZealot.theDevourerBelow.tooltips', 'mainPath.resign')
  tips('nightOfTheZealot.theGathering.tooltips', 'parlor.resign')
  tips('standalone.byTheBook.tooltips',
    'arkhamPoliceStation.captureCultist', 'arkhamPoliceStation.moveToConnecting',
    'captureTheConspirators.exhaustCultist', 'captureTheConspirators.flipConspirator',
  )
  tips('standalone.filmFatale.tooltips',
    'castleHallways.haunted', 'catacombs.haunted', 'clockTower.haunted',
    'moonlitGarden.haunted', 'rocketShip.move', 'ruinsOfTheSerpentKing.attemptToWrestStaff',
    'ruinsOfTheSerpentKing.exhaustEnemy',
  )
  tips('standalone.fortuneAndFolly.tooltips',
    'casinoFloorBusyNight.resign', 'casinoFloorCalmNight.resign', 'relicRoom.reveal',
  )
  tips('standalone.laidToRest.tooltips',
    'gatheringMists.parley', 'jeanDevereuxPossessed.parley',
    'jeanDevereuxSeekingClosure.parley', 'laidToRest.flipLocation', 'laidToRest.moveEnemy',
  )
  tips('standalone.murderAtTheExcelsiorHotel.tooltips',
    'bloodstainedDagger.fight', 'bloodstainedDagger.fightWithDamage', 'foyer.resign',
    'hotelRoof.moveClues', 'hotelRoof.moveToRoom', 'office.moveClues', 'office.pickLock',
    'room212.moveClues', 'room212.pickLock', 'room225.cleanBlood', 'room225.hideBody',
    'room225.tidyRoom', 'theTrueCulprit.basement', 'theTrueCulprit.room212',
  )
  tips('standalone.readOrDie.tooltips',
    'mortalInquiry.moveJazz', 'namerOfTheDead.parley', 'speedReading.takeTome',
  )
  tips('standalone.theBlobThatAteEverything.tooltips',
    'bridge.defeat', 'church.evade', 'fungusMound.test', 'researchSite.gainCountermeasure',
    'researchSite.placeClues', 'sewer.move', 'temporaryHQ.action', 'theCrater.deal',
    'theMilitarysPlan.action', 'waterTower.damage',
  )
  tips('standalone.theMidwinterGala.tooltips',
    'thePaleLanternBeguilingAura.break', 'thePaleLanternBeguilingAura.flip',
  )
  tips('theCircleUndone.atDeathsDoorstep.tooltips',
    'balconySpectral.haunted', 'billiardsRoomSpectral.haunted', 'entryHall.resign',
    'entryHallSpectral.resign', 'masterBedroomSpectral.haunted', 'officeSpectral.haunted',
    'trophyRoomSpectral.haunted', 'wineCellarSpectral.haunted',
  )
  tips('theCircleUndone.beforeTheBlackThrone.tooltips',
    'cosmicIngress.ability', 'courtOfTheGreatOldOnes.ability', 'hideousPalace.ability',
    'theBlackThrone.haunted', 'windingGulf.haunted',
  )
  tips('theCircleUndone.forTheGreaterGood.tooltips',
    'lobbyWeveBeenExpectingYou.parley', 'lodgeCellarMembersOnly.action',
    'lodgeGatesMembersOnly.resign', 'lodgeGatesWeveBeenExpectingYou.resign',
  )
  tips('theCircleUndone.inTheClutchesOfChaos.tooltips', 'southChurch.resign')
  tips('theCircleUndone.theSecretName.tooltips',
    'courtOfTheGreatOldOnesANotTooDistantFuture.haunted', 'frankElwoodsRoom.haunted',
    'joeMazurewiczsRoom.haunted', 'keziahsRoom.haunted', 'landlordsQuarters.haunted',
    'salemGaol1692.haunted', 'siteOfTheSacrifice.haunted', 'the9thWard.haunted',
    'the9thWard.investigate', 'thePriceManor.haunted',
  )
  tips('theCircleUndone.theWagesOfSin.tooltips',
    'abandonedChapelSpectral.haunted', 'chapelAtticSpectral_175.haunted',
    'chapelAtticSpectral_176.haunted', 'chapelCryptSpectral_173.haunted',
    'chapelCryptSpectral_174.haunted', 'hangmansBrook.resign',
    'hangmansBrookSpectral.haunted', 'hangmansBrookSpectral.resign',
    'hauntedFieldsSpectral.haunted', 'hereticsGravesSpectral_171.haunted',
    'hereticsGraves_172.haunted', 'returnToHangmansBrookSpectral.haunted',
    'returnToHangmansBrookSpectral.resign', 'theGallowsSpectral_169.haunted',
    'theGallowsSpectral_170.haunted',
  )
  tips('theCircleUndone.tooltips', 'wraith.spawn')
  tips('theCircleUndone.unionAndDisillusion.tooltips',
    'forbiddingShore.haunted', 'miskatonicRiver.resign',
    'unvisitedIsleDecayedWillow.haunted', 'unvisitedIsleForsakenWoods.haunted',
    'unvisitedIsleHauntedSpring.haunted', 'unvisitedIsleMistyClearing.haunted1',
    'unvisitedIsleMossCoveredSteps.haunted', 'unvisitedIsleStandingStones.haunted',
  )
  tips('theDreamEaters.aThousandShapesOfHorror.tooltips',
    'frontPorchEntryway.placeUnmarkedTomb', 'frontPorchEntryway.revealUpstairs',
  )
  tips('theDreamEaters.theSearchForKadath.tooltips', 'portResign')
  tips('theDreamEaters.wakingNightmare.tooltips', 'containingTheOutbreak.sealRift', 'waitingRoom.resign')
  tips('theDrownedCity.obsidianCanyons.tooltips',
    'ancientDome.resign', 'magneticSpires.swap', 'westernWall.resign',
  )
  tips('theDrownedCity.sepulchreOfTheSleeper.tooltips',
    'sigilCarvedAlcoveStoryOfAmbition.test', 'sigilCarvedAlcoveStoryOfDefiance.test',
    'sigilCarvedAlcoveStoryOfInfinity.test', 'sigilCarvedAlcoveStoryOfResilience.test',
    'weakenCthulhu',
  )
  tips('theDrownedCity.theApiary.tooltips',
    'apiaryEntranceBeckoningLight.resign', 'apiaryEntranceDangerousExit.resign',
  )
  tips('theDrownedCity.theDoomOfArkhamPartI.tooltips', 'theComingStorm.resign')
  tips('theDrownedCity.theGrandVault.tooltips', 'theGreatStair.resign')
  tips('theDunwichLegacy.bloodOnTheAltar.tooltips', 'villageCommons.resign')
  tips('theDunwichLegacy.extracurricularActivity.tooltips',
    'alchemyLabs.action.can', 'alchemyLabs.action.cannot', 'miskatonicQuad.resign',
  )
  tips('theDunwichLegacy.lostInTimeAndSpace.tooltips', 'tearThroughTime.resign')
  tips('theDunwichLegacy.theHouseAlwaysWins.tooltips', 'backAlley.resign', 'laBellaLuna.resign')
  tips('theDunwichLegacy.theMiskatonicMuseum.tooltips', 'museumEntrance.resign', 'museumHalls.action')
  tips('theDunwichLegacy.undimensionedAndUnseen.tooltips', 'dunwichVillage.resign')
  tips('theDunwichLegacy.whereDoomAwaits.tooltips',
    'ascendingPath.investigate', 'baseOfTheHill.investigate', 'baseOfTheHill.resign',
    'destroyedPath.investigate',
  )
  tips('theFallOfTheHouseOfUsher.scenario.tooltips',
    'banquetHall.collapse', 'banquetHall.hospitality', 'banquetHallRuined.evadeGeist',
    'grandHall.collapse', 'grandHallRuined.placeClue', 'manorChapel.collapse',
    'manorChapel.removeDoom', 'manorChapelRuined.theMadTrist', 'portraitGallery.collapse',
    'portraitGallery.peek', 'portraitGalleryRuined.theMadTrist', 'privateLibrary.collapse',
    'privateLibrary.unearth', 'rodericksStudio.collapse',
    'rodericksStudioRuined.gainVictory', 'theTarn.parley', 'usherFamilyCrypt.collapse',
    'usherFamilyCrypt.switchSign', 'usherFamilyCryptRuined.omenOfDeath',
    'wineCellar.collapse', 'wineCellar.fortifyingDraught',
    'wineCellarRuined.treacherousFooting',
  )
  tips('theFeastOfHemlockVale.fateOfTheVale.tooltips',
    'fateOfTheValeV3.drawFire', 'fateOfTheValeV3.drawFireMiners',
    'fateOfTheValeV3.placeKindling', 'fateOfTheValeV3.placeKindlingMiners',
  )
  tips('theFeastOfHemlockVale.theLostSister.tooltips',
    'akwan.resign', 'hiddenCove.remember', 'undergroundPools.remember',
  )
  tips('theFeastOfHemlockVale.theSilentHeath.tooltips', 'pearlEstateRuins.resign')
  tips('theFeastOfHemlockVale.theTwistedHollow.tooltips', 'glimmeringWoods.resign')
  tips('theFeastOfHemlockVale.tooltips',
    'boardingHouse.day.codex', 'boardingHouse.day.heal', 'hemlockChapel.day.codex',
    'hemlockChapel.day.search', 'valeSchoolhouse.day.codex', 'valeSchoolhouse.day.search',
  )
  tips('theFeastOfHemlockVale.writtenInRock.tooltips',
    'theUndergroundMaze.prismaticShard', 'theUndergroundMaze.slide',
  )
  tips('theForgottenAge.heartOfTheElders.tooltips',
    'featheredSerpent.evade', 'mouthOfKnYanTheCavernsMaw.resign',
  )
  tips('theForgottenAge.theCityOfArchives.tooltips', 'cyclopeanVaults.discard', 'cyclopeanVaults.remember')
  tips('theForgottenAge.theDoomOfEztli.tooltips', 'entryway.resign')
  tips('theForgottenAge.theUntamedWilds.tooltips', 'expeditionCamp.resign')
  tips('theInnsmouthConspiracy.aLightInTheFog.tooltips', 'falconPointGatehouse.resign', 'theMoonRoom.resign')
  tips('theInnsmouthConspiracy.horrorInHighGear.tooltips',
    'elinaHarpersCarRunning.drive', 'elinaHarpersCarRunning.stop',
    'thomasDawsonsCarRunning.drive', 'thomasDawsonsCarRunning.stop',
  )
  tips('theInnsmouthConspiracy.inTooDeep.tooltips', 'railroadStation.resign')
  tips('theInnsmouthConspiracy.theLairOfDagon.tooltips', 'grandEntryway.resign')
  tips('theInnsmouthConspiracy.theVanishingOfElinaHarper.tooltips',
    'innsmouthSquare.ability2', 'innsmouthSquare.resign',
  )
  tips('theInvisibleMan.scenario.tooltips',
    'cleverSabotage.discard', 'cleverSabotage.sabotage', 'countryRoad.resign',
    'doublingBack.discard', 'griffin.prowl', 'griffinsNotes.study',
    'invisibilitySerum.vanish', 'lonelyFarmstead.shelter', 'maddenedBeast.frenzy',
    'maliciousLaughter.laughter', 'meltwaterStream.redraw', 'moonshinersShack.interrogate',
    'obviousSigns.tracked', 'outOfNowhere.ambush', 'runDownCabin.notes',
    'seenByTheUnseen.combat', 'seenByTheUnseen.escape', 'senselessMurder.discard',
    'sentientSolution.adapt', 'serviceStation.parley', 'sheldonSupplier.resupply',
    'sparseWoodlands.forced', 'sparseWoodlands.lead', 'subtleInterference.discard',
    'subtleInterference.interfere', 'theQuestionOfFighting.commit',
    'theQuestionOfFighting.resolved', 'theQuestionOfFleeing.commit',
    'theQuestionOfFleeing.resolved', 'unseenMovements.discard',
  )
  tips('theLegendOfSleepyHollow.scenario.tooltips',
    'accursedHollow.banish', 'accursedHollow.haunted', 'banishingTheSpectre.banish',
    'bewitched.break', 'decapitatedVictim.haunted', 'derelictSchoolhouse.haunted',
    'derelictSchoolhouse.history', 'disembodiedSkull.story', 'ichabodCrane.vigil',
    'ichabodsBooks.divination', 'majorAndresTree.haunted', 'majorAndresTree.resign',
    'markedByTheHorseman.shake', 'oldDutchChurch.name', 'onTheWingsOfTheWind.doom',
    'quickeningRitual.break', 'quickeningRitual.surge', 'secretiveHag.discard',
    'secretiveHag.witch', 'theHeadlessHorseman.flee', 'theHeadlessHorseman.soul',
    'vanTasselFarmstead.hospitality', 'vanTasselFarmstead.parley', 'whitePlains.haunted',
    'whitePlains.skull', 'whitePlains.spawn', 'wileysSwamp.haunted', 'wileysSwamp.path',
    'witchOfTheHollow.curse', 'witchOfTheHollow.doom',
  )
  tips('theMasqueOfTheRedDeath.scenario.tooltips',
    'blueChamber.skull', 'grandBallroom.skull', 'greenChamber.skull', 'infectedGuest.skull',
    'morbidVisions.skull', 'pestilenceCarrier.skull', 'violentCrowd.skull',
    'violetChamber.skull', 'whiteChamber.skull',
  )
  tips('thePathToCarcosa.blackStarsRise.tooltips', 'ashleighsInformation.ability', 'knightsHall.investigate')
  tips('thePathToCarcosa.curtainCall.tooltips', 'greenRoom.investigate')
  tips('thePathToCarcosa.echoesOfThePast.tooltips',
    'entryHall.resign', 'historicalSocietyReadingRoom.investigate',
  )
  tips('thePathToCarcosa.theLastKing.tooltips', 'foyer.resign')
  tips('thePathToCarcosa.theUnspeakableOath.tooltips', 'noAsylum.resign')
  tips('thePhantomOfTheOpera.scenario.tooltips',
    'auditorium.drawIn', 'auditorium.panic', 'backstage.scour', 'boxFive.vantage',
    'chasingGhosts.misdirect', 'grandFoyer.resign', 'grandFoyer_008.parley',
    'grandFoyer_009.parley', 'grandFoyer_010.parley', 'grandFoyer_011.parley',
    'grandFoyer_012.parley', 'hiddenParlor.dread', 'hiddenParlor.openTheWay',
    'hiddenParlor.peer', 'masquerade.unmasked', 'organChamber.draw', 'organChamber.unmasked',
    'parisSewers_018.glimpse', 'parisSewers_018.toll', 'parisSewers_019.sacrifice',
    'parisSewers_020.sacrifice', 'parisSewers_021.sacrifice', 'parisSewers_022.brace',
    'thePhantomsDomain.misdirect', 'thePhantomsLair.despair', 'thePhantomsLair.lure',
  )
  tips('theScarletKeys.dancingMad.tooltips', 'falseColorsV2.resign')
  tips('theScarletKeys.deadHeat.tooltips',
    'marrakeshRailwayStation.resign', 'marrakeshRailwayStationAbandoned.resign',
  )
  tips('theScarletKeys.dealingsInTheDark.tooltips', 'grandBazaarJewelersRoad.investigate')
  tips('theScarletKeys.dogsOfWar.tooltips',
    'catacombsOfKomElShoqafa.investigate', 'theBourse.investigate', 'theClaretKnight.from',
    'theClaretKnight.to',
  )
  tips('theScarletKeys.onThinIce.tooltips', 'anchorage.resign')
  tips('theScarletKeys.riddlesAndRain.tooltips', 'rainyLondonStreets.resign')
  tips('theScarletKeys.sanguineShadows.tooltips', 'avenidaDeMayo.resign')
  tips('theScarletKeys.shadesOfSuffering.tooltips', 'kualaLumpurStationWestWing.resign')
  tips('theStrangeCaseOfDrJekyllAndMrHyde.scenario.tooltips',
    'abandonedFactory.clue', 'adaptedFormula.flip', 'adaptedFormula.gather',
    'aggressiveMutation.discard', 'chemicalFirm.blast', 'chemicalFirm.reaction',
    'chemicalSpill.discard', 'chemicalSpill.toll', 'creepingGrowth.forced',
    'drugstore.discard', 'drugstore.resources', 'duplicitousDrug.hurt',
    'duplicitousDrug.transform', 'edwardHyde.endure', 'edwardHyde.parley',
    'essentialMaterials.gather', 'essentialMaterials.objective', 'etchersShop.discard',
    'etchersShop.resources', 'festeringEvil.discard', 'festeringEvil.flip',
    'fleshyCreation.purge', 'fleshyCreation.return', 'fundamentalFormula.enter',
    'fundamentalFormula.flip', 'henryJekyll.heal', 'importsOffice.play',
    'importsOffice.search', 'markOfTheGate.forced', 'northsidePlaza.clue',
    'northsidePlaza.resign', 'servantOfYogSothoth.approach', 'sinisterChemist.discard',
    'sinisterChemist.intellect', 'supplyAndDemand.toll', 'tannery.damage', 'tannery.horror',
    'tasteOfYourOwnMedicine.objective', 'trainyard.forced', 'yourOtherHalf.revert',
    'yourOtherHalf.suppress',
  )
  tips('theSymphonyOfErichZann.scenario.tooltips',
    'isabelLaFratta.flip', 'isabelLaFratta.placeClue', 'isabelLaFratta.placeResource',
    'recordingStudio.reveal', 'recordingStudio.searchDiscard',
  )
  tips('theSymphonyOfErichZann.tooltips', 'gallery.investigate')
  tips('tooltips', 'giveSeal', 'takeSeal')

  // Enemy.Import.Lifted.deathRattle nests ikey "name" inside the tooltip.
  // ServantOfManyMouths is its only caller. Card names and codes travel together.
  add(0, 'tooltips.name', { name: 'Servant of Many Mouths', __name: '02224' })
  add(0, 'tooltips.attacksYou', { name: 'Nether Mist' })
  add(0, 'tooltips.discardTopOfEncounterDeck', { count: 2 })
  add(0, 'tooltips.loseResources', { count: 3 })
  add(0, ['tooltips.loseActions', 'tooltips.takeDamage', 'tooltips.takeHorror'], { count: 1 })
  add(0, 'tooltips.takeDamageAndHorror', { damage: 1, horror: 1 })
  // Location.Runner uses keyName; custom token slugs are open text values.
  for (const key of ['Red', 'Blue', 'Green', 'Yellow', 'Purple', 'Black', 'White', 'Unrevealed',
    '+1', '0', '-1', '-2', '-3', '-4', '-5', '-6', '-7', '-8', 'Skull', 'Cultist',
    'Tablet', 'Elder Thing', 'Auto Fail', 'Elder Sign', 'Curse', 'Bless', 'Frost', 'Blood']) {
    add(0, 'tooltips.takeControlOfKey', { key })
  }
  // SmallRadio.whenPartner passes the title of the same card for Safe and Resolute.
  for (const name of [
    'Professor William Dyer', 'Danforth', 'Eliyah Ashevak', 'Dr. Mala Sinha', 'Avery Claypool',
    'James "Cookie" Fredericks', 'Dr. Amy Kensler', 'Roald Ellsworth', 'Takada Hiroko',
  ]) add(0, 'cards.tooltips.smallRadio.partner', { name })
  // EmpiricalHypothesisEffect: all six EffectInt branches.
  for (const trigger of [
    'you fail a test by 2 or more.', 'you succeed at a test by 3 or more.',
    'you run out of cards in your hand.', 'you are dealt damage or horror.',
    'you discard a treachery or enemy from play.', 'you enter a location with 3 or more shroud.',
  ]) add(0, 'cards.tooltips.empiricalHypothesis.dynamicTrigger', { trigger })

  // FollowingLeads, step 7: all ten unordered pairs of the five lead assets.
  add(1, keys('standalone.murderAtTheExcelsiorHotel.interlude',
    'alienDeviceAndTimeWornLocket', 'alienDeviceAndSinisterSolution',
    'alienDeviceAndManagersKey', 'alienDeviceAndTomeOfRituals',
    'timeWornLocketAndSinisterSolution', 'timeWornLocketAndManagersKey',
    'timeWornLocketAndTomeOfRituals', 'sinisterSolutionAndManagersKey',
    'sinisterSolutionAndTomeOfRituals', 'managersKeyAndTomeOfRituals',
  ))

  // Each Kadath act excludes its own region. Only TheDoomThatCameBefore
  // scopes its labeled calls under the act before traversing the options.
  const kadath = 'theDreamEaters.theSearchForKadath'
  add(2, keys(kadath + '.label', 'visitOriab', 'visitMnar', 'visitTimelessRealm'))
  add(3, keys(kadath + '.theDoomThatCameBefore.label', 'visitOriab', 'visitForbiddenLands', 'visitTimelessRealm'))
  add(4, keys(kadath + '.label', 'visitMnar', 'visitForbiddenLands', 'visitTimelessRealm'))
  add(5, keys(kadath + '.label', 'visitOriab', 'visitMnar', 'visitForbiddenLands'))

  // labeledI resets the scope and variables. The grouped 4/12/12 occurrences
  // are repeated paths to one call each in InspectorFlint and the two Shrouds.
  add(6, 'label.exposeConcealed')
  add(7, [], {}, 'MysteriousSyringe hides Choose.labeled and records Arkham.Name.labeled in BeenInjected.')
  add(8, 'label.moveToConnecting')
  add(9, 'label.moveToConnecting')

  // Campaigns.TheDrownedCity.Helpers.tasks supplies both the offer's labels
  // and the interlude 4 taskStory scopes. Its only failed Task with a choice
  // is NoPlaceLikeHome. Both options explicitly clear all task scopes.
  add(10, ['label.sufferPhysicalTrauma', 'label.sufferMentalTrauma'], { count: 1 })
  for (const task of [
    'walkInFaith', 'toeTheLine', 'noPlaceLikeHome', 'goodMoney',
    'doNoHarm', 'proveYourWorth', 'dreamsOfDestruction', 'plumbTheDepths',
  ]) {
    const offer = 'theDrownedCity.anOfferYouCantRefuse.task.' + task
    add(11, offer + '.body')
    add(12, offer + '.title')
    const story = 'theDrownedCity.returnToArkham.tasks.' + task
    add(13, story + '.title')
    add(14, keys(story, 'completedEffect', 'failedEffect'))
    // Both compose.validate branches render; p.basic precedes the four p calls.
    add(15, keys(story, 'readOnly', 'fiveOrMoreProgress', 'completed', 'otherwise', 'failed'))
  }
  // The other p/setTitle pair uses epilogue 1–4. Zero skips the entire block.
  for (const ending of [1, 2, 3, 4]) {
    const scope = 'theDrownedCity.epilogue.epilogue' + ending
    add(11, scope + '.body')
    add(12, scope + '.title')
  }

  // Both official and Return To epilogues call readEpilogue1 under this
  // same official scope. li.validate decorates, but never omits, a memory.
  add(16, keys('theInnsmouthConspiracy.epilogue.memories',
    'aMeetingWithThomasDawson', 'aBattleWithAHorrifyingDevil', 'aDecisionToStickTogether',
    'anEncounterWithASecretCult', 'aDealWithJoeSargent', 'aFollowedLead', 'anIntervention',
    'aJailbreak', 'discoveryOfAStrangeIdol', 'discoveryOfAnUnholyMantle',
    'discoveryOfAMysticalRelic', 'aConversationWithMrMoore', 'theLifecycleOfADeepOne',
    'aStingingBetrayal',
  ))
  // GuardiansOfTheAbyss.Helpers.evidenceBenefitKey accepts 83031b–83036b.
  add(17, keys('standalone.guardiansOfTheAbyss',
    'theTranslatorsEvidence.benefit', 'theSupplicantsEvidence.benefit',
    'thePriestesssEvidence.benefit', 'theSalesmansEvidence.benefit',
    'theAssassinsEvidence.benefit', 'theProfessorsEvidence.benefit',
  ))
  add(18, [], {}, 'No caller of campaignFlavorText. The campaign uses the titled and green helpers instead.')

  // supplyLabel is called only by pickSupplies with prologueSupplies or
  // resupplyPointSupplies. Story-only relics and the Satchel are not sold.
  for (const supply of [
    'provisions', 'medicine', 'gasoline', 'rope', 'blanket', 'canteen', 'torches',
    'compass', 'map', 'binoculars', 'chalk', 'pendant', 'pocketknife', 'pickaxe',
  ]) add(19, keys('theForgottenAge.supplies.' + supply, 'name', 'tooltip'))

  // ChaosBag and Game.Runner use local refuse helpers without log parts.
  add(20, keys('log.debug', 'invalidRequest', 'revealDuringDraw', 'revealEmptyBag'))
  // ThroughTheCracks: neither enemies nor destinations means no prompt.
  for (const [index, card] of [[21, 'throughTheCracks'], [22, 'throughTheCracks2']]) {
    add(index, keys('cards.label.' + card, 'disengage', 'move', 'disengageAndMove'))
  }
  add(23, keys('log.debug', 'skillTestActive', 'invalidRequest', 'noTargetValue'))
  // Refine and Custom.Steps.runCustomize use the same unfinished upgrades as DebugCustomize.
  add(24, keys('customizations', ...customizations))
  // cdGrantedXp = Just: 08125, 11095, 53013. nameToLabel lowercases the
  // first title character and joins the remaining words in camel case.
  add(25, keys('xp', 'inTheThickOfIt', 'ascetic', 'offerYouCannotRefuse'))

  // Helpers.Xp.toBonus appends xp to the caller's current scope. The bonus
  // amount is stored separately, not supplied as an interpolation variable.
  // Keep the distinct campaign, interlude, codex and resolution scopes even
  // when the same short label is reused by several different scenarios.
  const bonuses = (scope, ...names) => add(26, keys(scope, ...names))
  bonuses('againstTheWendigo.scenario.resolutions.xp',
    'glimpsedTheMythos', 'savedCharlie', 'savedTheGoldProspector',
  )
  bonuses('agesUnwound.nightOfFire.resolutions.xp', 'desperateFlight')
  bonuses('andThenThereWereNone.scenario.xp', 'bonus')
  bonuses('brethrenOfAsh.queenOfAsh.resolutions.xp', 'bonus')
  bonuses('brethrenOfAsh.spreadingFlames.resolutions.xp', 'bonus')
  bonuses('childrenOfBlood.bloodMoney.resolutions.xp', 'rescuedGuests')
  bonuses('childrenOfBlood.riverOfBlood.resolutions.xp', 'noResolution', 'resolution3')
  bonuses('circusExMortis.epilogue.xp', 'kernelOfTruth')
  bonuses('circusExMortis.piperAtTheGatesOfDawn.resolutions.xp', 'bigTop', 'unmaskedBlake')
  bonuses('circusExMortis.theFutureAndThePast.xp', 'farSeeing')
  bonuses('circusExMortis.thousandToOne.resolutions.xp', 'savedTheWorld')
  bonuses('darkMatter.strangeMoons.resolutions.xp', 'resolution1')
  bonuses('darkMatter.theMachineInYellow.resolutions.xp', 'resolution1')
  bonuses('edgeOfTheEarth.cityOfTheElderThings.resolutions.xp', 'bonus')
  bonuses('edgeOfTheEarth.iceAndDeath.part1.resolutions.xp', 'bonus')
  bonuses('edgeOfTheEarth.iceAndDeath.part3.resolutions.xp', 'insight')
  bonuses('edgeOfTheEarth.interlude1.xp', 'cookiesAdvice')
  bonuses('edgeOfTheEarth.interlude2.xp', 'cookiesAdvice')
  bonuses('edgeOfTheEarth.interlude3.xp', 'cookiesAdvice')
  bonuses('edgeOfTheEarth.theHeartOfMadness.part1.resolutions.xp', 'bonus')
  bonuses('edgeOfTheEarth.theHeartOfMadness.part2.resolutions.xp',
    'bonus.resolution1', 'bonus.resolution2', 'bonus.resolution3',
  )
  bonuses('nightOfTheZealot.theDevourerBelow.resolutions.xp', 'bonus.resolution1', 'bonus.resolution2')
  bonuses('nightOfTheZealot.theGathering.resolutions.xp', 'bonus')
  bonuses('nightOfVespers.theRoseOfTuscany.xp', 'theRoseOfTuscany')
  bonuses('standalone.allOrNothing.resolutions.xp', 'gamblersTake')
  bonuses('standalone.filmFatale.resolutions.xp', 'bonus.score')
  bonuses('standalone.theBlobThatAteEverything.resolutions.xp', 'bonus')
  bonuses('standalone.tracesToNowhere.resolutions.xp', 'bonus.storyAssets')
  bonuses('standalone.warOfTheOuterGods.resolutions.xp', 'bonus')
  bonuses('theCircleUndone.beforeTheBlackThrone.resolutions.xp',
    'resolution2', 'resolution3', 'resolution5', 'resolution6',
  )
  bonuses('theCircleUndone.interlude2.xp', 'insight')
  bonuses('theCircleUndone.returnTo.xp', 'bonus')
  bonuses('theCircleUndone.theSecretName.resolutions.xp',
    'brownJenkinDefeated', 'nahabDefeated', 'resolution2',
  )
  bonuses('theCircleUndone.theWitchingHour.resolutions.xp', 'bonus')
  bonuses('theDreamEaters.weaverOfTheCosmos.resolutions.xp', 'resolution1')
  bonuses('theDreamEaters.whereTheGodsDwell.resolutions.xp', 'resolution2')
  bonuses('theDrownedCity.sepulchreOfTheSleeper.resolutions.xp', 'bonus')
  bonuses('theDrownedCity.theApiary.resolutions.xp', 'bonus')
  bonuses('theDrownedCity.theDoomOfArkhamPartI.resolutions.xp', 'bonus')
  bonuses('theDrownedCity.theDoomOfArkhamPartII.resolutions.xp', 'bonus')
  bonuses('theDrownedCity.theDrownedQuarter.resolutions.xp', 'bonus')
  bonuses('theDrownedCity.theGrandVault.theVaultCore.xp', 'leaveItAlone')
  bonuses('theDunwichLegacy.bloodOnTheAltar.resolutions.xp', 'bonus')
  bonuses('theDunwichLegacy.extracurricularActivity.resolutions.xp', 'noResolution', 'resolution4')
  bonuses('theDunwichLegacy.interlude1.xp', 'bonus')
  bonuses('theDunwichLegacy.lostInTimeAndSpace.resolutions.xp', 'bonus')
  bonuses('theDunwichLegacy.theHouseAlwaysWins.resolutions.xp', 'resolution1', 'resolution4')
  bonuses('theFeastOfHemlockVale.fateOfTheVale.resolutions.xp',
    'cosmicEmissary', 'eradicatedTheColour', 'savedTheVale', 'survivedTheFeast',
  )
  bonuses('theFeastOfHemlockVale.hemlockHouse.codex.xp', 'bonus')
  bonuses('theFeastOfHemlockVale.hemlockHouse.resolutions.xp', 'bonus', 'enemyLocationsBonus', 'sealsBonus')
  bonuses('theFeastOfHemlockVale.prelude.theFirstEvening.xp', 'bonus')
  bonuses('theFeastOfHemlockVale.prelude.theSecondEvening.xp', 'bonus')
  bonuses('theFeastOfHemlockVale.theLongestNight.resolutions.xp', 'bonus')
  bonuses('theFeastOfHemlockVale.theLostSister.codex.xp', 'bonus')
  bonuses('theFeastOfHemlockVale.theLostSister.resolutions.xp',
    'gideonBonus', 'helenBonus', 'noResolutionBonus',
  )
  bonuses('theFeastOfHemlockVale.theSilentHeath.codex.xp', 'bonus')
  bonuses('theFeastOfHemlockVale.theThingInTheDepths.codex.xp', 'bonus')
  bonuses('theFeastOfHemlockVale.theThingInTheDepths.intro.xp', 'bonus')
  bonuses('theFeastOfHemlockVale.theThingInTheDepths.resolutions.xp', 'bonus', 'bonusJudith')
  bonuses('theFeastOfHemlockVale.theTwistedHollow.resolutions.xp', 'bonus.bertie', 'bonus.insight')
  bonuses('theFeastOfHemlockVale.writtenInRock.resolutions.xp', 'bonus.leah', 'bonus.river', 'bonus.simeon')
  bonuses('theForgottenAge.interlude1.xp', 'insight')
  bonuses('theForgottenAge.interlude5.xp', 'bonus')
  bonuses('theForgottenAge.shatteredAeons.resolutions.xp', 'resolution1')
  bonuses('theForgottenAge.theBoundaryBeyond.resolutions.xp', 'additional')
  bonuses('theForgottenAge.theCityOfArchives.resolutions.xp', 'bonus')
  bonuses('theForgottenAge.theDepthsOfYoth.resolutions.xp', 'depth')
  bonuses('theForgottenAge.threadsOfFate.resolutions.xp', 'bonus', 'forgingYourOwnPath')
  bonuses('theInnsmouthConspiracy.inTooDeep.resolutions.xp', 'vehicles')
  bonuses('theInnsmouthConspiracy.interlude3.xp', 'blackKey', 'purpleKey', 'whiteKey')
  bonuses('theInnsmouthConspiracy.intoTheMaelstrom.resolutions.xp', 'bonus')
  bonuses('thePathToCarcosa.aPhantomOfTruth.resolutions.xp', 'bonus')
  bonuses('thePathToCarcosa.dimCarcosa.resolutions.xp', 'self', 'truth')
  bonuses('thePathToCarcosa.echoesOfThePast.resolutions.xp', 'bonus')
  bonuses('thePathToCarcosa.interlude2.xp', 'bonus')
  bonuses('theScarletKeys.congressOfTheKeys.resolutions.xp', 'bonus')
  bonuses('theScarletKeys.deadAndGone.xp', 'bonus')
  bonuses('theScarletKeys.deadHeat.resolutions.xp', 'bonus')
  bonuses('theScarletKeys.infernalMachinery.xp', 'bonus')
  bonuses('theScarletKeys.metamorphosis.xp', 'bonus')
  bonuses('theScarletKeys.paranaturalSelection.xp', 'bonus')
  bonuses('theScarletKeys.quidProQuo.xp', 'supplies')
  bonuses('theScarletKeys.rusesAndReclamation.xp', 'bonus')
  bonuses('theScarletKeys.sanguineShadows.resolutions.xp', 'bonus.insight', 'bonus.targets')
  bonuses('theScarletKeys.shadesOfSuffering.resolutions.xp', 'bonus')
  bonuses('theScarletKeys.strangeArchitecture.xp', 'bonus')
  bonuses('theScarletKeys.theCoiledSerpent.xp', 'bonus')
  bonuses('theScarletKeys.theGreatWork.xp', 'bonus')
  bonuses('theScarletKeys.theSafehouse.xp', 'bonus')
  bonuses('theScarletKeys.theoryOfAnnihilation.xp', 'bonus')
  bonuses('theScarletKeys.whistleOnTheWind.xp', 'bonus')
  bonuses('theScarletKeys.withoutATrace.resolutions.xp', 'bonus')
  bonuses('theScarletKeys.xp', 'chaosTokens')

  // SmokeAndMirrors: noResolution has no cardNameVar; resolution1 uses
  // the Person of Arkham stored by the setup's sampleWithRest.
  const smoke = 'brethrenOfAsh.smokeAndMirrors.resolutions.xp.bonus'
  add(26, smoke)
  for (const [code, name] of [
    ['12139', 'David Renfield'], ['12140', 'Cornelia Akely'], ['12141', "Naomi O'Bannion"],
    ['12142', 'Sgt. Earl Monroe'], ['12143', 'Abigail Foreman'], ['12144', 'Margaret Liu'],
  ]) add(26, smoke, { name, __name: code })
  // TheMidwinterGala resolution 7: the five class flags are bound before
  // applying toBonus, and the total score selects at most one valid tier.
  for (const score of [0, 10, 20, 30, 40, 50]) {
    const vars = { score }
    for (let tier = 1; tier <= 5; tier++) vars['bonus' + tier] = score === tier * 10 ? 'valid' : 'invalid'
    add(26, 'standalone.theMidwinterGala.resolutions.xp.bonus.score', vars)
  }
}
