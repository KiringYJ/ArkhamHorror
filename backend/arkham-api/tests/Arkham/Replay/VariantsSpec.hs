module Arkham.Replay.VariantsSpec (spec) where

import Arkham.Asset.Cards qualified as Assets
import Arkham.Campaign.Option (CampaignOption (NarrativeVariant))
import Arkham.Campaign.Types (CampaignAttrs (campaignCompletedSteps, campaignStep))
import Arkham.CampaignLogKey (circled, recorded, toCampaignLogKey)
import Arkham.CampaignStep qualified as Step
import Arkham.Campaigns.TheDunwichLegacy.CampaignSteps qualified as Dunwich
import Arkham.Campaigns.TheDunwichLegacy.Key qualified as Dunwich
import Arkham.Campaigns.TheInnsmouthConspiracy.Helpers (Suspect)
import Arkham.Campaigns.TheInnsmouthConspiracy.Key qualified as Innsmouth
import Arkham.Classes.HasGame (getGame)
import Arkham.Difficulty (Difficulty (Easy))
import Arkham.Game qualified as Game
import Arkham.GameEnv (runWithEnv)
import Arkham.Helpers.Narrative (getNarrative, leadHasTrait)
import Arkham.Investigator.Cards qualified as I
import Arkham.Message qualified as Msg
import Arkham.Narrative.OlausWormius.TheDunwichLegacy qualified as Olaus
import Arkham.Resolution (Resolution (Resolution))
import Arkham.Scenarios.TheInnsmouthConspiracy.InTooDeep.Helpers qualified as Deep
import Arkham.Scenarios.TheInnsmouthConspiracy.ThePitOfDespair.Helpers qualified as Pit
import Arkham.Trait (Trait (Science))
import Control.Monad.Reader qualified as Reader
import Data.Aeson qualified as Aeson
import Helpers.Achievements (asAchievementCampaign)
import TestImport.New

-- Use the actual scenario and campaign entities. Stop at the question boundary
-- so an interlude cannot advance the game or a resolution end it. Follow the
-- continuations emitted by the handlers, leaving unselected choices alone.
dispatch :: Msg.Message -> TestAppT [Msg.Question Msg.Message]
dispatch msg = do
  These campaign scenario <- gameMode <$> getGame
  env <- get
  updated <- flip Reader.runReaderT env $ runWithEnv $ case msg of
    Msg.CampaignStep _ -> flip These scenario <$> runMessage msg campaign
    _ -> These campaign <$> runMessage msg scenario
  overTest \g -> g {gameMode = updated}
  collectPrompts

collectPrompts :: TestAppT [Msg.Question Msg.Message]
collectPrompts = withQueue (\xs -> ([], xs)) >>= concatMapM follow
 where
  follow = \case
    Msg.Ask _ q -> pure [q]
    Msg.AskMap qs -> pure (toList qs)
    -- Scenario requeues the resolution after opening the end-of-game window.
    m@(Msg.ScenarioResolution _) -> dispatch m
    m@(Msg.Do (Msg.ScenarioResolution _)) -> dispatch m
    m@(Msg.DoStep _ (Msg.ScenarioResolution _)) -> dispatch m
    m@(Msg.DoStep _ Msg.PreScenarioSetup) -> dispatch m
    _ -> pure []

replay :: TestAppT [Msg.Question Msg.Message] -> TestAppT ()
replay collect = do
  prompts <- collect
  let isStory = \case
        Msg.Read {} -> True
        _ -> False
  prompts `shouldSatisfy` any isStory
  traverse_ traceNarrative prompts

-- Take one branch per game. Run the selected UI action to its next prompt,
-- tagging that prompt as a variant instead of logging it as a base-game read.
decide :: Bool -> Msg.Message -> TestAppT ()
decide takeFirst msg = do
  prompts <- dispatch msg
  traverse_ traceNarrative prompts
  let
    options = \case
      Msg.ChooseOne xs -> xs
      Msg.Read _ (Msg.BasicReadChoices xs) _ -> xs
      _ -> []
  [[firstOption, secondOption]] <- pure [xs | q <- prompts, let xs = options q, length xs == 2]
  push $ Msg.uiToRun (if takeFirst then firstOption else secondOption)
  env <- get
  Reader.runReaderT (Game.runMessages "TEST" Game.noRunObservers) env
  replay $ toList . gameQuestion <$> getGame

updateCampaign :: (CampaignAttrs -> CampaignAttrs) -> TestAppT ()
updateCampaign f = overTest \g -> case gameMode g of
  These c s -> g {gameMode = These (overAttrs f c) s}
  _ -> error "A campaign and scenario are required for a narrative replay"

variantGame :: CampaignId -> ScenarioId -> CardDef -> (Investigator -> TestAppT ()) -> IO ()
variantGame cid sid who body = scenarioTestWith who sid \self -> do
  asAchievementCampaign cid Easy
  updateCampaign \c -> c {campaignStep = Step.ScenarioStep sid}
  run $ Msg.HandleOption (NarrativeVariant Olaus.variant)
  getNarrative `shouldReturn` Just Olaus.variant
  body self

campaignBeat :: Step.CampaignStep -> TestAppT ()
campaignBeat step = do
  updateCampaign \c -> c {campaignStep = step}
  replay $ dispatch (Msg.CampaignStep step)

intro :: TestAppT ()
intro = replay $ dispatch Msg.PreScenarioSetup

-- The published investigators do not have the printed Science trait.
-- Exercise the same trait projection used by the campaign with a real effect.
scienceLead :: Investigator -> TestAppT ()
scienceLead self = do
  run =<< gameModifier (TestSource mempty) (toTarget self) (AddTrait Science)
  leadHasTrait Science `shouldReturn` True

spec :: Spec
spec = describe "Olaus Wormius narrative replays" do
  let
    dunwich = variantGame "02"
    innsmouth = variantGame "07"
    interlude n = campaignBeat (Step.InterludeStep n Nothing)
    resolution n = replay $ dispatch $ Msg.ScenarioResolution (Resolution n)

  describe "The Dunwich Legacy" do
    it "introduces the lead by affiliation, class, name or the ordinary reading" do
      for_ [I.daisyWalker, I.agnesBaker, I.charlieKane, I.rexMurphy, I.jennyBarnes] \who ->
        dunwich "02041" who \_ -> campaignBeat Step.PrologueStep

    it "reads both routes through the museum, False Leads, the train and the survivors" do
      for_ [Dunwich.DrHenryArmitageWasKidnapped, Dunwich.TheInvestigatorsRescuedDrHenryArmitage] \outcome -> do
        dunwich "02118" I.jennyBarnes \_ -> do
          record outcome
          intro
          campaignBeat Dunwich.FalseLeads
        dunwich "02159" I.jennyBarnes \_ -> record outcome >> intro
        dunwich "02195" I.jennyBarnes \_ -> record outcome >> interlude 2

    it "reads the telephone call after the investigators lost consciousness" do
      dunwich "02062" I.jennyBarnes \_ -> record Dunwich.InvestigatorsWereUnconsciousForSeveralHours >> interlude 1

    it "arrives at the university first or after the Clover Club" do
      for_ [[], [Dunwich.TheHouseAlwaysWins]] \completed ->
        dunwich "02041" I.jennyBarnes \_ -> do
          updateCampaign \c -> c {campaignCompletedSteps = completed}
          intro

    it "meets the bouncer and resolves Naomi's recognition of Charlie Kane" do
      for_ [I.jimCulver, I.skidsOToole, I.rolandBanks, I.charlieKane] \who ->
        dunwich "02062" who \_ -> intro >> resolution 3

    it "reads the Express resolution and restores Silas with either answer" do
      dunwich "02159" I.jennyBarnes \_ -> resolution 1
      for_ [True, False] \canUseMysticCards ->
        dunwich "02195" (if canUseMysticCards then I.agnesBaker else I.rolandBanks) \_ -> do
          record Dunwich.OBannionGangHasABoneToPickWithTheInvestigators
          intro
          decide canUseMysticCards (Msg.ScenarioResolution (Resolution 2))

    it "calms or warns the townsfolk with and without the powder" do
      for_ [(I.wendyAdams, True), (I.rolandBanks, False), (I.jennyBarnes, True), (I.jennyBarnes, False)] \(who, calm) ->
        dunwich "02236" who \self -> do
          when (who /= I.jennyBarnes) $ withDeck self [Assets.powderOfIbnGhazi]
          decide calm Msg.PreScenarioSetup

    it "approaches Sentinel Hill with or without Naomi, then enters the gate" do
      for_ [False, True] \backed ->
        dunwich "02274" I.jennyBarnes \_ -> do
          when backed $ record Dunwich.NaomiHasTheInvestigatorsBacks
          intro
          resolution 1

    it "reads the final journey and the variant epilogue" do
      dunwich "02311" I.jennyBarnes \_ -> intro >> campaignBeat Step.EpilogueStep

  describe "The Innsmouth Conspiracy" do
    it "recovers the Custom House meeting with each lead background" do
      for_ [I.silasMarsh, I.markHarrigan, I.agnesBaker, I.rolandBanks, I.jennyBarnes] \who ->
        innsmouth "07041" who \_ -> replay $ runQueueT (Pit.flashback Pit.Flashback1) >> collectPrompts

    it "recalls Innsmouth as a native or a stranger and takes both routes into town" do
      for_ [I.silasMarsh, I.jennyBarnes] \who ->
        innsmouth "07056" who \self -> do
          when (who == I.jennyBarnes) $ scienceLead self
          interlude 1
          updateCampaign \c -> c {campaignStep = Step.ScenarioStep "07056"}
          intro

    it "recalls the psalm with or without the Believer trait" do
      for_ [I.sisterMary, I.jennyBarnes] \who ->
        innsmouth "07123" who \self -> do
          teachings <- genCard Assets.teachingsOfTheOrder
          run $ Msg.SetAsideCards [teachings]
          replay $ runQueueT (Deep.flashback self.id Deep.Flashback6) >> collectPrompts

    it "recalls each circled kidnapper and a log with no circled suspect" do
      let suspects = [minBound .. maxBound] :: [Suspect]
      for_ (Nothing : map Just suspects) \kidnapper ->
        innsmouth "07123" I.jennyBarnes \self -> do
          let key = toCampaignLogKey Innsmouth.PossibleSuspects
          run $ Msg.RecordSetInsert key (map (recorded . Aeson.toJSON) suspects)
          for_ kidnapper \suspect -> do
            let value = Aeson.toJSON suspect
            run $ Msg.RecordSetReplace key (recorded value) (circled value)
          replay $ runQueueT (Deep.flashback self.id Deep.Flashback8) >> collectPrompts

    it "returns empty-handed from Devil Reef" do
      innsmouth "07163" I.jennyBarnes \_ -> campaignBeat $ Step.InterludeStep 3 (Just Step.HasNoKeys)

    it "recognizes the science and hears Harper's example if the mantle was kept" do
      for_ [False, True] \kept ->
        innsmouth "07311" I.jennyBarnes \self -> do
          when kept do
            scienceLead self
            addCampaignCardToDeck Assets.awakenedMantle
          interlude 4
          updateCampaign \c -> c {campaignStep = Step.ScenarioStep "07311"}
          intro
