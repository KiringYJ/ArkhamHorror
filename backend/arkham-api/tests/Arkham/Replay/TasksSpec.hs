module Arkham.Replay.TasksSpec (spec) where

import Arkham.Campaign.Campaigns.TheInnsmouthConspiracy (flashback15Memories)
import Arkham.CampaignLogKey (recorded, toCampaignLogKey)
import Arkham.CampaignStep qualified as Step
import Arkham.Campaigns.TheDrownedCity.CampaignSteps qualified as City
import Arkham.Campaigns.TheDrownedCity.Helpers qualified as City
import Arkham.Campaigns.TheDrownedCity.Key qualified as City
import Arkham.Campaigns.TheForgottenAge.Supply (Supply, prologueSupplies, resupplyPointSupplies)
import Arkham.Campaigns.TheInnsmouthConspiracy.Key qualified as Innsmouth
import Arkham.Classes.HasGame (getGame)
import Arkham.Difficulty (Difficulty (Easy))
import Arkham.Message qualified as Msg
import Helpers.Achievements (asAchievementCampaign, asTheDrownedCity, asTheInnsmouthConspiracy)
import TestImport.New

-- TestImport observes the questions delivered by runMessages. Check the
-- resulting live question as well, so a skipped campaign beat fails the spec.
currentPrompt :: TestAppT (Msg.Question Msg.Message)
currentPrompt = do
  [q] <- toList . gameQuestion <$> getGame
  pure $ stripQuestionWrappers q

expectStory :: TestAppT ()
expectStory = currentPrompt `shouldSatisfyM` \case
  Msg.Read {} -> True
  _ -> False

-- Validate the actual items offered for purchase via their PickSupply actions.
-- A label without its tooltip or an unaffordable item cannot satisfy this check.
checkSupplies :: Bool -> [Supply] -> TestAppT ()
checkSupplies isResupply inventory = do
  Msg.PickSupplies points _ choices resupply <- currentPrompt
  points `shouldSatisfy` (> 0)
  resupply `shouldBe` isResupply
  [item | Msg.TooltipLabel _ _ actions <- choices, Msg.PickSupply _ item <- actions]
    `shouldMatchList` inventory

spec :: Spec
spec = describe "Campaign task and supply prompts" do
  describe "The Drowned City" do
    -- Each game makes one real choice. Select by the resulting log record,
    -- not by the text shown on the button or the order of the task deck.
    for_ City.tasks \(task, card, _) -> do
      it ("takes " <> show task <> " and resolves its progress check") . gameTest $ \self -> do
        asTheDrownedCity
        let key = toCampaignLogKey task
        run $ Msg.ForInvestigator self.id (Msg.CampaignStep City.AnOfferYouCantRefuse)
        chooseOptionMatching "take the offered task" \case
          Msg.Label _ messages -> Msg.Record key `elem` messages
          _ -> False
        expectStory
        City.investigatorHasTask self.id card `shouldReturn` True
        click "read the selected task"

        -- The completed and failed readings are both visible. Failing No
        -- Place Like Home also replaces Continue with the two trauma choices.
        let progress = if task == City.NoPlaceLikeHome then 4 else 5
        run $ Msg.IncrementRecordCountForInvestigator self.id key progress
        City.getRecordCountForInvestigator self.id task `shouldReturn` progress
        run $ Msg.ForInvestigator self.id (Msg.CampaignStep City.ReturnToArkham)
        expectStory
        when (task == City.NoPlaceLikeHome) do
          Msg.Read _ (Msg.BasicReadChoices choices) _ <- currentPrompt
          length choices `shouldBe` 2

    for_
      [ [City.CthulhuAnnihilatedTheCityOfArkham]
      , [City.CthulhuWasDrivenAway]
      , [City.CthulhuWasBanished, City.ArkhamWasDestroyed]
      , [City.CthulhuWasBanished]
      , [City.TheInvestigatorsHaltedCthulhusAwakening]
      ]
      \outcome ->
        it ("reads the epilogue for " <> show outcome) . gameTest $ \_ -> do
          asTheDrownedCity
          traverse_ record outcome
          run $ Msg.CampaignStep Step.EpilogueStep
          click "check the campaign log"
          expectStory

  describe "The Innsmouth Conspiracy" do
    it "checks all fourteen memories with both recovered and missing entries" . gameTest $ \_ -> do
      asTheInnsmouthConspiracy
      let memories = map (recorded . fst) (take 7 flashback15Memories)
      run $ Msg.RecordSetInsert (toCampaignLogKey Innsmouth.MemoriesRecovered) memories
      run $ Msg.CampaignStep Step.EpilogueStep
      expectStory

  describe "The Forgotten Age" do
    it "offers the initial expedition supplies after both prologue panels" . gameTest $ \_ -> do
      asAchievementCampaign "04" Easy
      run $ Msg.CampaignStep Step.PrologueStep
      click "read the epigraph"
      click "read the prologue"
      checkSupplies False prologueSupplies

    it "offers the resupply inventory to a healthy returning investigator" . gameTest $ \_ -> do
      asAchievementCampaign "04" Easy
      run $ Msg.CampaignStep Step.ResupplyPoint
      checkSupplies True resupplyPointSupplies
