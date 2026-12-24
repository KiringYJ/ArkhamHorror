module Arkham.Replay.ScenariosSpec (spec) where

import Arkham.Agenda.CardDefs.WarOfTheOuterGods qualified as War
import Arkham.Asset.Cards qualified as Assets
import Arkham.Asset.Types qualified as Asset
import Arkham.Campaign (lookupCampaign)
import Arkham.Campaign.Types qualified as Campaign
import Arkham.Campaigns.TheDrownedCity.Key qualified as Expedition
import Arkham.Campaigns.TheFeastOfHemlockVale.Key qualified as Vale
import Arkham.Classes.HasGame (getGame)
import Arkham.Difficulty (Difficulty (..))
import Arkham.Enemy.CardDefs.TheMidwinterGala qualified as GalaEnemies
import Arkham.Entities qualified as Entities
import Arkham.Investigator.Cards qualified as Investigators
import Arkham.Investigator.Types qualified as Investigator
import Arkham.Location.CardDefs.TheFeastOfHemlockVale.TheVale qualified as ValeLocations
import Arkham.Location.CardDefs.TheMidwinterGala qualified as GalaLocations
import Arkham.Location.Types qualified as Location
import Arkham.Message qualified as Msg
import Arkham.Placement (Placement (AtLocation))
import Arkham.Question qualified as Q
import Arkham.Resolution (Resolution (..))
import Arkham.Scenario.Options (defaultScenarioOptions)
import Arkham.Scenario.Types qualified as S
import Arkham.ScenarioLogKey qualified as Log
import Arkham.Scenarios.TheMidwinterGala.Faction qualified as Gala
import Arkham.Scenarios.TheMidwinterGala.Meta qualified as Gala
import Arkham.Tarot (TarotCardArcana)
import Arkham.Treachery (createTreachery)
import Arkham.Treachery.CardDefs.NightOfTheZealot qualified as Core
import Arkham.Treachery.CardDefs.ReturnToThePathToCarcosa.ReturnToTheUnspeakableOath qualified as Oath
import Arkham.Treachery.CardDefs.Standalone qualified as Parallel
import Arkham.Treachery.CardDefs.TheBlobThatAteEverything qualified as Blob
import Arkham.Treachery.CardDefs.TheDunwichLegacy.TheBeyond qualified as Beyond
import Arkham.Treachery.Types qualified as T
import Data.Set qualified as Set
import TestImport

-- Observe the batch immediately after a production handler queues it. Running
-- the whole batch would park at its first question or end the scenario.
dispatch :: RunMessage a => a -> Message -> TestAppT [Message]
dispatch entity msg = do
  batch <- dispatchReplay entity msg
  liftIO $ shouldSatisfy batch notNull
  traceI18n batch
  pure batch

currentScenario :: TestAppT S.Scenario
currentScenario = fromJustNote "expected a scenario" . modeScenario . gameMode <$> getGame

-- Deliver to the concrete scenario after the generic end-game window that
-- otherwise requeues ScenarioResolution before the actual reading.
scenarioStep :: Message -> TestAppT [Message]
scenarioStep msg = currentScenario >>= \(S.Scenario s) -> dispatch s msg

configure :: (S.ScenarioAttrs -> S.ScenarioAttrs) -> TestAppT ()
configure f = overTest \g -> g {gameMode = fmap (overAttrs f) (gameMode g)}

-- Use the same pre-answer snapshot for each independent alternative.
followChoices :: Int -> [Message] -> TestAppT ()
followChoices expected batch = do
  let
    prompts = concatMap (\case
      Msg.Ask _ q -> [q]
      Msg.AskMap qs -> toList qs
      _ -> []) batch
    options = concatMap (\q -> case stripQuestionWrappers q of
      Q.Read _ (Q.BasicReadChoices cs) _ -> cs
      Q.ChooseOne cs -> cs
      _ -> []) prompts
    answers = [Msg.uiToRun c | c@(Q.Label _ (_ : _)) <- options]
  liftIO $ shouldBe (length answers) expected
  traverse_ traceI18n answers

treacheryFor :: Investigator -> CardDef -> TestAppT T.Treachery
treacheryFor self def = do
  card <- genCard def
  createTreachery card (toId self) <$> getRandom

spec :: Spec
spec = describe "Scenario and encounter message replay" do
  -- Sites 197 and 230 are ordinary callbacks in Prelude.breakNM and Script.script.
  describe "resolution decisions" do
    for_ [1, 2] \n ->
      it ("offers the blood removal decision in New Horizons resolution " <> show n)
        . scenarioTest "13031" $ \_ ->
          void $ scenarioStep (ScenarioResolution $ Resolution n)

    it "offers actual replacement tokens in Fortune and Folly during a campaign"
      . scenarioTest "88001b" $ \_ -> do
        s <- currentScenario
        let campaign = overAttrs (\a -> a {Campaign.campaignChaosBag = [PlusOne, Zero, MinusOne]}) (lookupCampaign "01" Easy)
        overTest \g -> g {gameMode = These campaign s}
        void $ scenarioStep (ScenarioResolution $ Resolution 2)

    for_ [(1, [Assets.wendysAmulet, Parallel.abandonedAndAloneAdvanced]), (2, [Assets.wendysAmuletAdvanced, Core.abandonedAndAlone])] \(n, signatures) ->
      it ("resolves Wendy's signature swaps in Red Tide Rising resolution " <> show n)
        . scenarioTestWith Investigators.wendyAdams "90041" $ \self -> do
          cards <- for signatures \def -> do
            pc <- genPlayerCard def
            let owned = PlayerCard (pc {pcOwner = Just (toId self)})
            replaceCard (toCardId pc) owned
            pure owned
          withProp @"hand" cards self
          void $ scenarioStep (ScenarioResolution $ Resolution n)

    it "offers each remaining supply in Relics of the Past"
      . scenarioTestWith Investigators.montereyJack "90065" $ \self ->
        void $ scenarioStep (ForInvestigator (toId self) (ScenarioSpecific "pickSupply" Null))

  describe "the Twilight Estate" do
    for_ [Investigators.gavriellaMizrah, Investigators.jeromeDavids, Investigators.valentinoRivas, Investigators.pennyWhite] \def ->
      it ("draws every tarot reading and reads the ordinary introduction for " <> show (toCardCode def))
        . scenarioTestWith def "05043" $ \self -> do
          void $ scenarioStep (DoStep 2 PreScenarioSetup)
          -- A singleton remainder makes the actual draw deterministic.
          for_ [minBound .. maxBound :: TarotCardArcana] \arcana -> do
            configure \a -> a {S.scenarioTarotDeck = [arcana]}
            void $ scenarioStep (ForInvestigator (toId self) (DoStep 3 (LoadScenario defaultScenarioOptions)))

  describe "Dream-Eaters choices and resolutions" do
    -- Together the five printed investigators cover every class, both
    -- neutral dreams and all seven eligible trait groups.
    for_
      [ (Investigators.leoAnderson, 5)
      , (Investigators.mandyThompson, 5)
      , (Investigators.tonyMorgan, 5)
      , (Investigators.lukeRobinson, 5)
      , (Investigators.wendyAdams, 4)
      ]
      \(def, expected) ->
        it ("offers the eligible dreams for " <> show (toCardCode def))
          . scenarioTestWith def "06039" $ \self -> do
            void $ addInvestigator Investigators.rolandBanks
            batch <- scenarioStep (ForInvestigator (toId self) Setup)
            let sizes = [length cs | Msg.Ask _ (Q.ChooseOneWizard _ cs _ _) <- batch]
            liftIO $ shouldBe sizes [expected]

    for_ [("06039", [NoResolution, Resolution 1, Resolution 2]), ("06119", [Resolution 1, Resolution 2])] \(sid, endings) ->
      for_ endings \ending ->
        it ("reports victory experience for " <> show sid <> " " <> show ending)
          . scenarioTest sid $ \_ -> void $ scenarioStep (ScenarioResolution ending)

  describe "Drowned City expedition" do
    it "reads the investigator defeat section in Sepulchre of the Sleeper"
      . scenarioTest "11673" $ \self -> do
        updateInvestigator self \a -> a {Investigator.investigatorDefeated = True}
        void $ scenarioStep (ScenarioResolution NoResolution)

    for_ ["11517", "11553"] \sid ->
      for_ [Expedition.TheExpeditionHeadedWest, Expedition.TheExpeditionHeadedEast] \route ->
        it ("sets up " <> show sid <> " with " <> show route) . scenarioTest sid $ \_ -> do
          record route
          void $ scenarioStep Setup

  describe "Hemlock Vale" do
    it "reports resident awards, the Atwood truce and both draw or resource decisions"
      . scenarioTest "10679b" $ \self -> do
        void $ testLocationWithDef ValeLocations.theAtwoodHouseDay \a -> a {Location.locationRevealed = True}
        record Vale.TheoIsHavingSecondThoughts
        configure \a -> a {S.scenarioLog = Set.singleton Log.TheHemlocksAreHashingItOut}
        for_ [2, 3, 4, 5, 6, 7, 8, 9, 11, 13 :: Int] \n ->
          void $ scenarioStep (ScenarioSpecific "codex" (toJSON (toId self, ScenarioSource, n)))

    it "places all three important positions in the bog"
      . scenarioTest "10588" $ \_ -> void $ scenarioStep Setup

  describe "standalone scenario choices" do
    it "reads each unplayed group in The Labyrinths of Lunacy"
      . scenarioTest "70001" $ \_ -> scenarioStep PreScenarioSetup >>= followChoices 3

    it "reads the story for each Midwinter Gala faction"
      . scenarioTest "71001" $ \_ -> scenarioStep PreScenarioSetup >>= followChoices 5

    for_ [minBound .. maxBound :: Gala.Faction] \ally ->
      it ("resolves the allied interlude and score checklist for " <> show ally)
        . scenarioTest "71001" $ \_ -> do
          let rival = if ally == Gala.TheFoundation then Gala.TheSyndicate else Gala.TheFoundation
          setAside <- traverse genCard [Gala.factionStoryAllied ally, GalaEnemies.declanPearce, Assets.jewelOfSarnath]
          configure \a -> a
            { S.scenarioMeta = toJSON (Gala.Meta ally rival mempty)
            , S.scenarioSetAsideCards = setAside
            }
          void $ testLocationWithDef GalaLocations.lanternChamber id
          void $ testLocationWithDef GalaLocations.libraryTheMidwinterGala \a -> a {Location.locationLabel = "secondFloor3"}
          void $ scenarioStep (ScenarioSpecific "readInterlude" Null)
          void $ scenarioStep (Do (ScenarioResolution $ Resolution 1))

    it "lets the lead break a three-way tie in War of the Outer Gods"
      . scenarioTest "86001" $ \_ -> do
        for_ (zip [1 ..] [War.theIncubationOfTheEgg, War.theSummoningOfSilenus, War.theProliferationOfTheSwarm]) \(deck, def) -> do
          card <- genCard def
          let agenda = lookupAgenda (AgendaId $ toCardCode card) deck (toCardId card)
          overTest $ entitiesL . Entities.agendasL %~ insertEntity agenda
        void $ scenarioStep (ScenarioResolution NoResolution)

    for_ [Assets.charlesTammJustHereToGetPaid, Assets.vicarYangTryingToDoTheRightThing] \def ->
      it ("reads both parts of the witness codex for " <> show (toCardCode def))
        . scenarioTest "73001" $ \self -> do
          loc <- testLocation
          updateInvestigator self \a -> a {Investigator.investigatorPlacement = AtLocation (toId loc)}
          witness <- testAssetWithDef def (\a -> a {Asset.assetPlacement = AtLocation (toId loc)}) self
          void $ dispatch witness (UseCardAbility (toId self) (toSource witness) 1 [] NoPayment)

  describe "encounter choices" do
    it "offers all remembered diversions when Clouded Memory is revealed"
      . scenarioTest "03159" $ \self -> do
        configure \a -> a
          { S.scenarioLog = Set.fromList
              [ Log.SetAFireInTheKitchen, Log.IncitedAFightAmongstThePatients, Log.DistractedTheGuards
              , Log.ReleasedADangerousPatient, Log.KnowTheGuardsPatrols, Log.RecalledTheWayOut
              , Log.YouTookTheKeysByForce
              ]
          }
        card <- treacheryFor self Oath.cloudedMemory
        batch <- dispatch card (Revelation (toId self) (toSource card))
        case [option | Msg.Ask _ q <- batch, Q.ChooseOne (option : _) <- [stripQuestionWrappers q]] of
          [forgetChoice] -> traceI18n (Msg.uiToRun forgetChoice)
          _ -> liftIO $ expectationFailure "Expected Clouded Memory's choice of whether to forget"

    it "offers each card type when Terror from Beyond is revealed"
      . scenarioTest "02041" $ \self -> do
        card <- treacheryFor self Beyond.terrorFromBeyond
        void $ dispatch card (Revelation (toId self) (toSource card))

    it "consults Reality Acid again when there is no target or the aspect was already consumed"
      . scenarioTestWithDifficulty Investigators.jennyBarnes Hard "85001" $ \self -> do
        let iid = toId self
        loc <- testLocation
        updateInvestigator self \a -> a {Investigator.investigatorPlacement = AtLocation (toId loc)}
        -- The scenario records consumed aspects as group flags or lists of
        -- investigators. A second draw of those rows consults the chart again.
        configure \a -> a
          { S.scenarioMeta = object
              [ "yourHouse" .= True, "noSoul" .= True, "foodAndDrinks" .= True, "language" .= True
              , "playerReferenceCard" .= [iid], "miniCard" .= [iid], "voice" .= [iid]
              , "light" .= [iid], "cellPhone" .= [iid], "chaosBag" .= [iid]
              , "deckbox" .= [iid], "cardSleeve" .= [iid]
              ]
          }
        card <- treacheryFor self Blob.realityAcid
        let
          chaosPairs =
            [ (ElderSign, MinusOne), (PlusOne, Tablet), (Zero, Zero), (Zero, MinusOne)
            , (Zero, MinusThree), (Zero, MinusFour), (MinusOne, MinusFour), (Cultist, Cultist)
            , (AutoFail, PlusOne), (AutoFail, MinusTwo), (AutoFail, MinusFour)
            , (ElderSign, Skull), (ElderSign, Tablet), (MinusThree, Skull), (Skull, Skull)
            , (MinusTwo, Skull), (MinusTwo, Tablet), (Skull, Cultist), (Skull, ElderThing)
            , (AutoFail, Skull), (AutoFail, Tablet)
            , (MinusFour, Tablet), (MinusFour, MinusFour), (Zero, Cultist), (Zero, Tablet)
            , (PlusOne, Zero), (MinusFour, Skull), (Zero, Skull), (Zero, ElderThing)
            , (MinusOne, MinusTwo), (MinusOne, MinusThree), (MinusTwo, MinusTwo), (MinusTwo, MinusThree)
            ]
        -- Let Revelation generate the tokens and its own ability source via
        -- the scenario's deterministic chart draw. A normal success would
        -- not request another pair.
        for_ chaosPairs \(face1, face2) -> do
          configure $ S.setMetaKey "debugRealityAcidTokens" [face1, face2]
          drawn <- dispatch card (Revelation iid (toSource card))
          [result] <- pure [m | m@(RequestedChaosTokens _ _ [_, _]) <- drawn]
          outcome <- dispatch card result
          let rerolls = [who | RequestChaosTokens _ (Just who) _ _ <- outcome]
          liftIO $ shouldBe rerolls [iid]
