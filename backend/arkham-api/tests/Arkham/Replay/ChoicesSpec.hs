module Arkham.Replay.ChoicesSpec (spec) where

import Arkham.Act (lookupAct)
import Arkham.Act.CardDefs.MurderAtTheExcelsiorHotel qualified as Excelsior
import Arkham.Act.CardDefs.TheDreamEaters.TheSearchForKadath qualified as Kadath
import Arkham.Act.Sequence qualified as Seq
import Arkham.Act.Types (Act, ActAttrs (actSequence))
import Arkham.Action qualified as Action
import Arkham.Asset.Cards qualified as Assets
import Arkham.Asset.Types (Asset, AssetAttrs (assetController, assetPlacement))
import Arkham.Calculation (GameCalculation (Fixed))
import Arkham.Campaigns.TheScarletKeys.Concealed (mkConcealedCard)
import Arkham.Campaigns.TheScarletKeys.Concealed.Kind (ConcealedCardKind (Decoy))
import Arkham.Effect (createEffect)
import Arkham.Effect.Types (EffectBuilder (effectBuilderCardCode, effectBuilderSkillTest))
import Arkham.Event.Cards qualified as Events
import Arkham.Location.CardDefs.MurderAtTheExcelsiorHotel qualified as Rooms
import Arkham.Location.CardDefs.TheDunwichLegacy.TheHouseAlwaysWins qualified as Club
import Arkham.Location.CardDefs.TheLabyrinthsOfLunacy qualified as Labyrinths
import Arkham.Location.Types (revealedL)
import Arkham.Message qualified as Msg
import Arkham.Name qualified as Name
import Arkham.Placement (Placement (AtLocation, InPlayArea))
import Arkham.ScenarioLogKey qualified as Log
import Arkham.Scenarios.TheDreamEaters.TheSearchForKadath.Helpers qualified as Regions
import Arkham.SkillTest.Base qualified as Skill
import Arkham.SkillTest.Type (SkillTestType (SkillSkillTest))
import Arkham.Window qualified as Window
import TestImport.New

-- Dispatch the same message the runner delivers to the card, stopping before
-- the next message can change the board. Never traverse a UI option's payload.
pendingQuestions :: [Message] -> [Question Message]
pendingQuestions = concatMap \case
  Msg.Ask _ q -> [q]
  Msg.AskMap qs -> toList qs
  Msg.WindowAsk _ _ q -> [q]
  _ -> []

-- Only the displayed labels matter here. The moves, target choices and other
-- messages behind the options have not been selected.
traceOptions :: Int -> [Message] -> TestAppT ()
traceOptions n messages = case map stripQuestionWrappers (pendingQuestions messages) of
  [Msg.ChooseOne choices] -> do
    length choices `shouldBe` n
    for_ choices \case
      choice@Msg.Label {} -> traceI18n choice
      _ -> expectationFailure "Expected a displayed text choice"
  _ -> expectationFailure "Expected one pending choice"

makeAct :: CardDef -> Seq.ActSide -> TestAppT Act
makeAct def side = do
  card <- genCard def
  let front = either (error . show) id $ lookupAct (ActId $ toCardCode def) 1 (toCardId card)
  pure $ overAttrs (\attrs -> attrs {actSequence = Seq.Sequence 2 side}) front

controlledAsset :: Investigator -> CardDef -> TestAppT Asset
controlledAsset self def =
  testAssetWithDef def (\a -> a {assetPlacement = InPlayArea self.id, assetController = Just self.id}) self

spec :: Spec
spec = describe "localization of choices from live card handlers" do
  describe "Following Leads" do
    let leads =
          [ Assets.alienDevice, Assets.timeWornLocket, Assets.sinisterSolution
          , Assets.managersKey, Assets.tomeOfRituals
          ]
    for_ (zip [0 ..] leads) \(i, leadOne) ->
      for_ (drop (i + 1) leads) \leadTwo ->
        it ("reads the interlude for " <> show (toCardCode leadOne, toCardCode leadTwo)) . gameTest $ \self -> do
          traverse_ (controlledAsset self) [leadOne, leadTwo]
          -- Different pairs place enemies in different rooms. Two combinations
          -- also fetch Room 212 immediately, before any spawn is processed.
          for_ [Rooms.room212, Rooms.room245, Rooms.hotelRoof, Rooms.restaurant, Rooms.basement] \room ->
            void $ testLocationWithDef room (revealedL .~ True)
          chapter <- makeAct Excelsior.followingLeads Seq.B
          messages <- dispatchReplay chapter $ Msg.DoStep 7 $ Msg.AdvanceAct (toId chapter) GameSource Msg.AdvancedWithOther
          case pendingQuestions messages of
            [Msg.Read flavor _ _] -> traceI18n flavor
            _ -> expectationFailure "Expected the selected pair's interlude"

  describe "The Search for Kadath" do
    for_
      [ (Kadath.seekOutTheNight, Regions.ForbiddenLands)
      , (Kadath.theDoomThatCameBefore, Regions.Mnar)
      , (Kadath.theIsleOfOriab, Regions.Oriab)
      , (Kadath.theKingsDecree, Regions.TimelessRealm)
      ] \(def, region) ->
        it ("offers the three unvisited regions from " <> show region) . gameTest $ \self -> do
          run $ Msg.SetScenarioMeta $ toJSON $ Regions.Meta [region]
          let onBack = region == Regions.Mnar
          chapter <- makeAct def (if onBack then Seq.B else Seq.A)
          -- Mnar advances first. The other regions ask at the end of the round.
          let input =
                if onBack
                  then Msg.AdvanceAct (toId chapter) GameSource Msg.AdvancedWithOther
                  else Msg.UseCardAbility self.id (toSource chapter) 1 [] NoPayment
          traceOptions 3 =<< dispatchReplay chapter input

  it "offers Inspector Flint another concealed card after exposing a decoy" . gameTest $ \self -> do
    here <- testLocation
    self `moveTo` here
    flint <- controlledAsset self Assets.inspectorFlintWithPrideAndCare
    decoy <- mkConcealedCard Decoy
    other <- mkConcealedCard Decoy
    for_ [decoy, other] \card -> do
      run $ Msg.CreateConcealedCard card
      run $ Msg.PlaceConcealedCard self.id (toId card) (AtLocation $ toId here)
    let exposed = Window.mkWhen $ Window.CampaignEvent "exposed[decoy]" (Just self.id) (toJSON $ toTarget decoy)
    traceOptions 2 =<< dispatchReplay flint (Msg.UseCardAbility self.id (toSource flint) 1 [exposed] NoPayment)

  for_ [Assets.shroudOfShadows, Assets.shroudOfShadows4] \def ->
    it ("offers a move on a curse for " <> show (toCardCode def)) . gameTest $ \self -> do
      (here, _) <- testConnectedLocations (revealedL .~ True) (revealedL .~ True)
      self `moveTo` here
      enemy <- testEnemy
      enemy `spawnAt` here
      shroud <- controlledAsset self def
      -- Use the effect and test id made by this copy of the spell. In
      -- particular the upgraded spell also emits a skill modifier.
      setup <- dispatchReplay shroud (Msg.UseCardAbility self.id (toSource shroud) 1 [] NoPayment)
      [builder] <- pure [b | Msg.CreateEffect b <- setup, effectBuilderCardCode b == toCardCode def]
      Just sid <- pure $ effectBuilderSkillTest builder
      (_, effect) <- createEffect builder
      let st = Skill.initSkillTest sid self.id (toAbilitySource shroud 1) enemy #willpower (Skill.SkillTestDifficulty (Fixed 2))
      overTest \g -> g {gameSkillTest = Just st {Skill.skillTestAction = Just Action.Evade}}
      curse <- createChaosToken #curse
      traceOptions 2 =<< dispatchReplay effect (Msg.RevealChaosToken (toSource shroud) self.id curse)

  -- Arkham.Name.labeled stores a name in the scenario history. With the
  -- only investigator present, the syringe auto-selects them and emits Run.
  it "records the injection without requesting a translated label" . gameTest $ \self -> do
    here <- testLocation
    self `moveTo` here
    syringe <- controlledAsset self Assets.mysteriousSyringe
    messages <- dispatchReplay syringe (Msg.UseCardAbility self.id (toSource syringe) 2 [] NoPayment)
    pendingQuestions messages `shouldSatisfy` null
    [Name.unLabel who | Msg.Run actions <- messages, Msg.Remember (Log.BeenInjected who) <- actions]
      `shouldBe` [toId self]

  for_ [Club.cloverClubBar, Labyrinths.chamberOfPoison] \def ->
    it ("records the visitor without a translated label at " <> show (toCardCode def)) . gameTest $ \self -> do
      here <- testLocationWithDef def (revealedL .~ True)
      messages <- dispatchReplay here (Msg.UseCardAbility self.id (toSource here) 1 [] NoPayment)
      pendingQuestions messages `shouldSatisfy` null
      let visitors = [Name.unLabel who | Msg.Remember (Log.HadADrink who) <- messages]
          operators = [Name.unLabel who | Msg.Remember (Log.TurnedTheValve who) <- messages]
      (visitors <> operators) `shouldBe` [toId self]

  -- The event chooses its text from the board after the evasion.
  for_ [Events.throughTheCracks, Events.throughTheCracks2] \def ->
    for_ [(engaged, destination) | engaged <- [False, True], destination <- [False, True]] \(engaged, destination) ->
      it ("resolves evade options for " <> show (toCardCode def, engaged, destination)) . gameTest $ \self -> do
        (here, _) <- testConnectedLocations (revealedL .~ True) (revealedL .~ destination)
        self `moveTo` here
        evaded <- testEnemy
        run $ exhaustEnemy evaded
        run $ Msg.PlaceEnemy (toId evaded) (AtLocation $ toId here)
        when engaged do
          other <- testEnemy
          other `spawnAt` here
        event <- buildEvent def self
        let success = Msg.PassedSkillTest self.id (Just Action.Evade) (toSource event)
              (SkillTestInitiatorTarget $ toTarget evaded) (SkillSkillTest #agility) 1
        messages <- dispatchReplay event success
        if engaged || destination
          then traceOptions 2 messages
          else pendingQuestions messages `shouldSatisfy` null
