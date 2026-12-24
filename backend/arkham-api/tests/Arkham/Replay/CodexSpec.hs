module Arkham.Replay.CodexSpec (spec) where

import Arkham.Action qualified as Action
import Arkham.Asset.Cards qualified as Assets
import Arkham.Asset.Types (Asset, AssetAttrs (assetController, assetPlacement))
import Arkham.Classes.HasGame (getGame)
import Arkham.EnemyLocation.Cards qualified as Living
import Arkham.Location.Base (LocationAttrs (locationPosition, locationRevealed, locationTokens))
import Arkham.Location.CardDefs.TheDrownedCity.TheGrandVault qualified as Vault
import Arkham.Location.CardDefs.TheFeastOfHemlockVale.HemlockHouse qualified as House
import Arkham.Location.CardDefs.TheFeastOfHemlockVale.TheLostSister qualified as Sister
import Arkham.Location.CardDefs.TheFeastOfHemlockVale.TheSilentHeath qualified as Heath
import Arkham.Location.CardDefs.TheFeastOfHemlockVale.TheThingInTheDepths qualified as Depths
import Arkham.Message qualified as Msg
import Arkham.Placement (Placement (AtLocation, InPlayArea))
import Arkham.Resolution (Resolution (Resolution))
import Arkham.Scenario.Types qualified as S
import Arkham.ScenarioLogKey qualified as Log
import Arkham.Scenarios.TheFeastOfHemlockVale.TheThingInTheDepths.Helpers (cranberryBogPos)
import Arkham.SkillTest.Type (SkillTestType (SkillSkillTest))
import Arkham.Token qualified as Token
import Arkham.Xp qualified as XP
import TestImport

-- Capture a single production handler before its first story prompt pauses
-- the queue. Only ReportXp messages actually awarded to the investigator
-- supply the details below. Victory points have a different source.
scenarioBatch :: Message -> TestAppT [Message]
scenarioBatch input = do
  Just (S.Scenario handler) <- modeScenario . gameMode <$> getGame
  dispatchReplay handler input

bonuses :: Investigator -> [Message] -> [XP.XpDetail]
bonuses self batch =
  [ detail
  | Msg.ReportXp (XP.XpBreakdown entries) <- batch
  , XP.InvestigatorGainXp iid detail@(XP.XpDetail XP.XpBonus _ _) <- entries
  , iid == self.id
  ]

checkBonuses :: Investigator -> Int -> [Message] -> TestAppT ()
checkBonuses self expected batch = do
  let awards = bonuses self batch
  liftIO $ map (.amount) awards `shouldBe` replicate expected 1
  traverse_ traceI18n awards

placeLeadAt :: Investigator -> Location -> TestAppT ()
placeLeadAt self loc =
  updateInvestigator self \a -> a {investigatorPlacement = AtLocation (toId loc)}

controlled :: Investigator -> CardDef -> TestAppT Asset
controlled self def =
  testAssetWithDef def (\a -> a {assetPlacement = InPlayArea self.id, assetController = Just self.id}) self

-- Gideon uses an action. The other residents pass their parley skill test
-- before issuing the scenario-specific codex event, including the real source.
residentBonus :: Investigator -> Asset -> Maybe SkillType -> TestAppT ()
residentBonus self resident skill = do
  let input = case skill of
        Nothing -> Msg.UseCardAbility self.id (toSource resident) 1 [] (ActionPayment 1)
        Just kind -> Msg.PassedSkillTest self.id (Just Action.Parley) (toAbilitySource resident 1)
          (SkillTestInitiatorTarget $ toTarget resident) (SkillSkillTest kind) 1
  issued <- dispatchReplay resident input
  case [event | event@(Msg.ScenarioSpecific "codex" _) <- issued] of
    [event] -> checkBonuses self 1 =<< scenarioBatch event
    _ -> fail "Expected the resident to trigger exactly one codex entry"

spec :: Spec
spec = describe "Scenario bonus XP replay" do
  it "awards Gideon's bonus when he is already being helped" . scenarioTest "10523" $ \self -> do
    run $ Msg.Remember Log.YouAreHelpingGideon
    parlor <- testLocationWithDef House.parlorHemlockHouse \a -> a {locationRevealed = True}
    placeLeadAt self parlor
    gideon <- testAssetWithDef Assets.gideonMizrahSeasonedSailor
      (\a -> a {assetPlacement = AtLocation (toId parlor)}) self
    residentBonus self gideon Nothing

  for_
    [ ("William at Akwan", "10569", Sister.akwan, Assets.williamHemlockAspiringPoet, SkillIntellect)
    , ("Mother Rachel at Ashen Slope", "10549", Heath.ashenSlope, Assets.motherRachelKindlyMatron, SkillWillpower)
    ]
    \(who, sid, locationDef, residentDef, skill) ->
      it ("awards the codex bonus for " <> who) . scenarioTest sid $ \self -> do
        run $ Msg.ScenarioCountSet Log.HemlockStandaloneDay 3
        loc <- testLocationWithDef locationDef \a -> a {locationRevealed = True}
        placeLeadAt self loc
        resident <- testAssetWithDef residentDef (\a -> a {assetPlacement = AtLocation (toId loc)}) self
        residentBonus self resident (Just skill)

  it "awards River's second parley bonus in the cranberry bog" . scenarioTest "10588" $ \self -> do
    run $ Msg.ScenarioCountSet Log.HemlockStandaloneDay 2
    bog <- testLocationWithDef Depths.muddyFen \a ->
      a {locationRevealed = True, locationPosition = Just cranberryBogPos}
    placeLeadAt self bog
    river <- controlled self Assets.riverHawthorneBigInNewYork
    residentBonus self river (Just SkillWillpower)

  describe "Hemlock House resolution" do
    -- Use separate boards for the seal and victory routes. A room cannot
    -- be sealed in play and defeated in the victory display at the same time.
    let
      rooms =
        [ House.foyerHemlockHouse, House.parlorHemlockHouse, House.diningRoomHemlockHouse
        , House.bedroomHemlockHouse32, House.bedroomHemlockHouse33
        , House.bedroomHemlockHouse34, House.washroomHemlockHouse36
        , House.washroomHemlockHouse37, House.libraryHemlockHouse39, House.libraryHemlockHouse40
        ]
      livingRooms =
        [ Living.livingFoyerHemlockHouse, Living.livingParlorHemlockHouse, Living.livingDiningRoomHemlockHouse
        , Living.livingBedroomHemlockHouse32, Living.livingBedroomHemlockHouse33
        , Living.livingBedroomHemlockHouse34, Living.livingWashroomHemlockHouse36
        , Living.livingWashroomHemlockHouse37, Living.livingLibraryHemlockHouse39, Living.livingLibraryHemlockHouse40
        ]
      ending = Msg.ScenarioResolution (Resolution 2)

    for_ [(7, 0), (8, 1), (10, 2)] \(n, bonus) -> do
      it ("counts seals on " <> show n <> " distinct rooms") . scenarioTest "10523" $ \self -> do
        for_ (take n rooms) \room ->
          void $ testLocationWithDef room \a ->
            a {locationRevealed = True, locationTokens = Token.setTokens Token.Resource 1 mempty}
        checkBonuses self bonus =<< scenarioBatch ending

      for_ [False, True] \remodeling ->
        it ("counts defeated rooms and Judith's help " <> show (n, remodeling)) . scenarioTest "10523" $ \self -> do
          run $ Msg.ScenarioCountSet Log.HemlockStandaloneDay 3
          when remodeling $ run $ Msg.Remember Log.JudithIsRemodeling
          void $ controlled self Assets.judithParkTheMuscle
          defeated <- traverse genCard (take n livingRooms)
          overTest \g -> g
            { gameMode = fmap (overAttrs \a -> a {S.scenarioVictoryDisplay = defeated}) (gameMode g) }
          let judith = if remodeling && n >= 8 then 1 else 0
          checkBonuses self (bonus + judith) =<< scenarioBatch ending

  it "awards XP for leaving the Vault Core alone" . scenarioTest "11587" $ \self -> do
    core <- testLocationWithDef Vault.coreOfTheVaultHeartOfTheMachine \a -> a {locationRevealed = True}
    placeLeadAt self core
    let paid = ActionPayment 2 <> CluePayment self.id 3
    batch <- dispatchReplay core (Msg.UseCardAbility self.id (toSource core) 2 [] paid)
    let prompts = [q | Msg.AskMap qs <- batch, q <- toList qs]
    case prompts of
      [Msg.Read _ (Msg.BasicReadChoices [press, leave]) _] -> do
        let choiceEffects :: Msg.UI Message -> TestAppT [Message]
            choiceEffects option = case Msg.uiToRun option of
              Msg.Run effects -> pure effects
              _ -> fail "Expected a selectable Vault Core outcome"
        -- Only the second printed choice grants XP. Check the first without
        -- tracing any action from the unselected branch.
        declined <- choiceEffects press
        liftIO $ bonuses self declined `shouldBe` []
        chosen <- choiceEffects leave
        checkBonuses self 1 chosen
        awarded <- createMessageChecker \case
          msg@(Msg.ReportXp _) -> notNull (bonuses self [msg])
          _ -> False
        run $ Msg.uiToRun leave
        refShouldBe awarded True
      _ -> fail "Expected both Vault Core choices"
