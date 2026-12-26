module Arkham.Replay.InterludesSpec (spec) where

import Arkham.Campaign (lookupCampaign)
import Arkham.Campaign.Types (CampaignAttrs (campaignChaosBag, campaignStep), logL)
import Arkham.CampaignLog (CampaignLogPartner (..), PartnerStatus (Safe), partnersL)
import Arkham.CampaignStep qualified as Step
import Arkham.Campaigns.EdgeOfTheEarth.Partner (expeditionTeam)
import Arkham.Campaigns.TheCircleUndone.Key qualified as Circle
import Arkham.Campaigns.TheForgottenAge.Supply qualified as Supply
import Arkham.Classes.HasGame (getGame)
import Arkham.Difficulty (Difficulty (Easy))
import Arkham.Homebrew.CircusExMortis.Key qualified as Circus
import Arkham.Investigator.Cards qualified as Investigators
import Arkham.Message qualified as Msg
import Arkham.Xp (XpBreakdown (..), XpDetail (..), XpEntry (..), XpSource (XpBonus))
import Data.Text qualified as T
import TestImport hiding (logL)

-- Keep the scenario and player from the test harness. Campaign queries (in
-- particular the expedition team and chaos bag) read the live game mode.
attach :: CampaignId -> (CampaignAttrs -> CampaignAttrs) -> TestAppT ()
attach cid seed = do
  That scene <- gameMode <$> getGame
  let campaign = overAttrs seed (lookupCampaign cid Easy)
  overTest \g -> g {gameMode = These campaign scene}

stepMessages :: Step.CampaignStep -> TestAppT [Message]
stepMessages step = do
  These campaign scene <- gameMode <$> getGame
  let current = overAttrs (\a -> a {campaignStep = step}) campaign
  overTest \g -> g {gameMode = These current scene}
  dispatchReplay current (Msg.CampaignStep step)

-- Only execute the selected option, through the same UI-to-Run conversion
-- as a player answer. Never harvest XP from the unanswered question.
answer :: (Msg.UI Message -> Bool) -> [Message] -> TestAppT [Message]
answer accepts messages = do
  let prompts = flip concatMap messages \case
        Msg.Ask _ q -> [q]
        Msg.AskMap qs -> toList qs
        _ -> []
      choices = flip concatMap prompts \q -> case stripQuestionWrappers q of
        Msg.Read _ (Msg.BasicReadChoices options) _ -> options
        Msg.ChooseOne options -> options
        _ -> []
  case filter accepts choices of
    [option] -> do
      g <- getGame
      dispatchReplay g (Msg.uiToRun option)
    _ -> fail "Expected exactly one matching interlude choice"

namedChoice :: Text -> Msg.UI Message -> Bool
namedChoice name = \case
  Msg.Label caption _ -> ("." <> name) `T.isSuffixOf` caption
  _ -> False

-- Check that the reported bonus and the actual award agree for this seat.
-- The source string comes exclusively from the emitted breakdown.
award :: Investigator -> Int -> [Message] -> TestAppT ()
award self expected messages = do
  let reports = [report | Msg.ReportXp report <- messages]
      bonuses =
        [ (iid, n)
        | XpBreakdown entries <- reports
        , InvestigatorGainXp iid (XpDetail XpBonus _ n) <- entries
        ]
      gains = [(iid, n) | Msg.GainXP iid CampaignSource n <- messages]
  liftIO do
    bonuses `shouldBe` [(self.id, expected)]
    gains `shouldBe` bonuses
  traverse_ traceI18n reports

-- The partner list normally comes from StartCampaign. Nobody has died or
-- been crossed out in these fixtures, so Cookie can advise an investigator.
expedition :: CampaignAttrs -> CampaignAttrs
expedition attrs = foldl' addPartner attrs expeditionTeam
 where
  addPartner a def = a & logL . partnersL . at (toCardCode def) ?~ CampaignLogPartner 0 0 Safe

spec :: Spec
spec = describe "Campaign interludes" do
  for_ [("west", [Cultist, Tablet, Skull]), ("east", [Tablet, Tablet, Skull])] \(route, expected) ->
    it ("applies the campaign bag change for the " <> T.unpack route <> " expedition") . scenarioTest "11501" $ \_ -> do
      attach "11" \a -> a {campaignChaosBag = [Tablet, Tablet, Skull]}
      prompts <- stepMessages $ Step.InterludeStep 2 Nothing
      branch <- answer (namedChoice route) prompts
      -- Leave the ally choice and next scenario outside this interlude test.
      for_ branch \case
        msg@Msg.RemoveChaosToken {} -> run msg
        msg@Msg.RemoveAllChaosTokens {} -> run msg
        msg@Msg.AddChaosTokenWith {} -> run msg
        _ -> pure ()
      These campaign _ <- gameMode <$> getGame
      liftIO $ campaignChaosBag (toAttrs campaign) `shouldBe` expected

  for_ [(1, "08501c"), (2, "08596"), (3, "08621")] \(night, sid) ->
    it ("takes Cookie's advice on night " <> show night) . scenarioTest sid $ \self -> do
      attach "08" expedition
      let step = Step.InterludeStep night Nothing
      opening <- stepMessages step
      -- The campaign calculates the number of visits for this particular night.
      [visit] <- pure [event | event@(Msg.DoStep n (Msg.CampaignStep s)) <- opening, s == step, n > 0]
      These campaign _ <- gameMode <$> getGame
      partners <- dispatchReplay campaign visit
      recipients <- answer (namedChoice "jamesCookieFredericks") partners
      let portrait = \case
            Msg.PortraitLabel iid _ -> iid == self.id
            _ -> False
      award self 1 =<< answer portrait recipients

  it "gives insight to the lookout carrying binoculars" . scenarioTest "04043" $ \self -> do
    attach "04" id
    updateInvestigator self \a ->
      a {investigatorSupplies = [Supply.Blanket, Supply.Provisions, Supply.Binoculars]}
    prompts <- stepMessages $ Step.InterludeStep 1 Nothing
    let lookout = \case
          Msg.CardLabel code _ _ -> code == unInvestigatorId self.id
          _ -> False
    award self 2 =<< answer lookout prompts

  it "reads the map after lighting the braziers" . scenarioTest "04277" $ \self -> do
    attach "04" id
    updateInvestigator self \a -> a {investigatorSupplies = [Supply.Torches, Supply.Map]}
    torchlight <- stepMessages $ Step.InterludeStepPart 5 Nothing 2
    -- Apply the decision the torches handler made before checking the map.
    [result] <- pure [event | event@Msg.Record {} <- torchlight]
    run result
    award self 2 =<< stepMessages (Step.InterludeStepPart 5 Nothing 3)

  it "rewards rescuing Josef at Death's Doorstep" . scenarioTest "05065" $ \self -> do
    attach "05" id
    award self 2 =<< stepMessages (Step.InterludeStep 2 $ Just Step.ThePriceOfProgress5)

  it "accepts Anette's spells of old in Return to the Circle Undone" . scenarioTest "54049" $ \self -> do
    attach "54" id
    record Circle.AnetteTaughtYouTheSpellsOfOld
    prompts <- stepMessages $ Step.InterludeStep 4 Nothing
    award self 4 =<< answer (namedChoice "yes") prompts

  it "recognizes a clairvoyant in The Future and the Past"
    . scenarioTestWith Investigators.jacquelineFine ":circus-ex-mortis:017"
    $ \self -> do
      attach ":circus-ex-mortis" id
      award self 1 =<< stepMessages (Step.InterludeStep 1 Nothing)

  it "rewards the fulfilled prophecy in the Circus epilogue" . scenarioTest ":circus-ex-mortis:190" $ \self -> do
    attach ":circus-ex-mortis" id
    record Circus.TheProphecyWasFulfilled
    award self 2 =<< stepMessages Step.EpilogueStep

  it "selects Daisy Walker to read The Name of the Rose"
    . scenarioTestWith Investigators.daisyWalker ":night-of-vespers:075"
    $ \self -> do
      attach ":night-of-vespers" id
      prompts <- stepMessages $ Step.InterludeStep 2 Nothing
      let reader = \case
            Msg.TargetLabel (InvestigatorTarget iid) _ -> iid == self.id
            _ -> False
      award self 2 =<< answer reader prompts

  -- Both answers to Taylor swap symbols in opposite directions. A fifth
  -- copy of the destination symbol is unavailable in either case.
  for_ [("tell", ElderThing, Tablet), ("doNotTell", Tablet, ElderThing)] \(reply, old, new) ->
    it ("awards experience for the capped token swap after " <> T.unpack reply) . scenarioTest "09501" $ \self -> do
      attach "09" \a -> a {campaignChaosBag = old : replicate 4 new}
      prompts <- stepMessages $ Step.InterludeStep 1 Nothing
      branch <- answer (namedChoice reply) prompts
      [part] <- pure [step | Msg.NextCampaignStep (Just step) <- branch]
      award self 1 =<< stepMessages part
