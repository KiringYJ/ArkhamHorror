module Arkham.Replay.HomebrewSpec (spec) where

import Arkham.Agenda.Types (AgendaAttrs (agendaDoom))
import Arkham.Campaign (lookupCampaign)
import Arkham.Campaign.Types (CampaignAttrs (campaignLog, campaignStep, campaignStoryCards))
import Arkham.CampaignStep (CampaignStep (EpilogueStep, InterludeStepPart))
import Arkham.Classes.HasGame (getGame)
import Arkham.Difficulty (Difficulty (Easy))
import Arkham.Homebrew.AgainstTheWendigo.Key qualified as Wendigo
import Arkham.Homebrew.CircusExMortis.CampaignSteps qualified as Circus
import Arkham.Homebrew.CircusExMortis.CardDefs.Assets qualified as Assets
import Arkham.Homebrew.CircusExMortis.NowArriving (Arrival (..), nowArrivingKey)
import Arkham.Homebrew.DarkMatter.CardDefs.Stories qualified as Stories
import Arkham.Homebrew.NightOfVespers.CampaignSteps qualified as Vespers
import Arkham.Homebrew.NightOfVespers.Key qualified as Log
import Arkham.Investigator.Cards qualified as Investigators
import Arkham.Message qualified as Msg
import Arkham.Resolution (Resolution (..))
import Arkham.Scenario.Types (Scenario (..), ScenarioAttrs (scenarioStandaloneCampaignLog))
import Arkham.Story (createStory)
import Arkham.Story.Runner ()
import Control.Monad.State (evalStateT)
import Data.Map.Strict qualified as Map
import TestImport

-- Keep the current observer, but isolate the game, queue and random state.
inBranch :: TestAppT () -> TestAppT ()
inBranch body = do
  branch <- liftIO . cloneTestApp =<< get
  liftIO $ evalStateT (unTestAppT body) branch

readPrompt :: TestAppT [Msg.UI Message]
readPrompt = do
  questions <- Map.elems . gameQuestion <$> getGame
  case questions of
    [q@(Msg.Read _ (Msg.BasicReadChoices choices) _)] -> traceI18n q $> choices
    _ -> fail "Expected a story question for the lead investigator"

-- Stop before later queued messages end the game. For a choice leading to a
-- story, select the real option in its own snapshot so sibling branches never
-- see each other's card swaps or campaign records.
capturePrompts :: RunMessage a => a -> Message -> TestAppT ()
capturePrompts subject input = do
  messages <- dispatchReplay subject input
  let prompts = flip concatMap messages \case
        Msg.Ask _ q -> [q]
        Msg.WindowAsk _ _ q -> [q]
        Msg.AskMap qs -> Map.elems qs
        _ -> []
  liftIO $ prompts `shouldSatisfy` notNull
  for_ prompts \q -> do
    traceI18n q
    let options = case stripQuestionWrappers q of
          Msg.Read _ (Msg.BasicReadChoices choices) _ -> choices
          Msg.ChooseOne choices -> choices
          _ -> []
    for_ options \case
      option@(Msg.Label _ consequences) | any opensStory consequences -> inBranch do
        run $ Msg.uiToRun option
        void readPrompt
      _ -> pure ()
 where
  opensStory (Msg.AskMap qs) = any (\case Msg.Read {} -> True; _ -> False) qs
  opensStory _ = False

-- Follow the real queued intro steps. The final Garden of Bones prompt
-- chooses a starting position rather than opening another story.
readLead :: Msg.UI Message -> TestAppT ()
readLead option = inBranch do
  run $ Msg.uiToRun option
  continueIntro
 where
  continueIntro = do
    void readPrompt
    isQueued <- fromQueue (any isIntro)
    when isQueued do
      chooseFirstOption "continue to the next introduction or effect"
      continueIntro
  isIntro (Msg.DoStep _ Msg.PreScenarioSetup) = True
  isIntro (Msg.AskMap qs) = any (\case Msg.Read {} -> True; _ -> False) qs
  isIntro _ = False

-- The outer Scenario runner normally opens an end-of-game window before
-- dispatching ScenarioResolution. Exercise the registered scenario itself.
scenarioPrompts :: Message -> TestAppT ()
scenarioPrompts input = do
  mode <- gameMode <$> getGame
  case mode of
    That (Scenario handler) -> capturePrompts handler input
    _ -> fail "Expected the standalone scenario seeded by scenarioTest"

-- Keep the same investigator and campaign log used by the scenario fixture.
-- Record messages run through the engine before the campaign step is handled.
campaignPrompts :: CampaignId -> CampaignStep -> Investigator -> [CardDef] -> TestAppT ()
campaignPrompts cid step self cards = do
  owned <- traverse genCard cards
  mode <- gameMode <$> getGame
  case mode of
    That scene -> do
      let campaign = overAttrs
            ( \a -> a
                { campaignStep = step
                , campaignLog = scenarioStandaloneCampaignLog (toAttrs scene)
                , campaignStoryCards = Map.singleton self.id owned
                }
            )
            (lookupCampaign cid Easy)
      overTest \g -> g {gameMode = These campaign scene}
      capturePrompts campaign (Msg.CampaignStep step)
    _ -> fail "Expected a fresh scenario before installing the campaign"

spec :: Spec
spec = describe "Homebrew message replay" do
  describe "Against the Wendigo" do
    for_
      [ ("defeating the Wendigo", [Wendigo.YouDefeatedTheWendigo])
      , ("clearing Dr. Nadelmann", [Wendigo.YouHaveEnoughEvidenceToClearDrNadelmann])
      , ("the Wendigo still roaming", [Wendigo.TheWendigoStillRoamsTheNorthHanninahValley])
      , ("no conclusive evidence", [])
      ]
      \(outcome, records) ->
        it ("reads the epilogue after " <> outcome) . scenarioTest ":against-the-wendigo:001" $ \_ -> do
          traverse_ record records
          scenarioPrompts $ Msg.ScenarioResolution (Resolution 3)

  describe "Circus Ex Mortis" do
    it "offers all eight destinies and both story card decisions" . scenarioTest ":circus-ex-mortis:074" $ \self ->
      campaignPrompts ":circus-ex-mortis" Circus.WrittenInStone self
        [Assets.amaltheaWeaverCircusFortuneTeller, Assets.deCultusBestiaeForgottenWorkOfApuleius]
    for_
      [ ("courage and conviction", Assets.amaltheaWeaverAspirantOfCourage, Assets.deCultusBestiaeInterpretationOfConviction)
      , ("wisdom and obsession", Assets.amaltheaWeaverAspirantOfWisdom, Assets.deCultusBestiaeInterpretationOfObsession)
      ]
      \(path, weaver, book) ->
        it ("follows the Good Omens branches for " <> path) . scenarioTest ":circus-ex-mortis:122" $ \self ->
          campaignPrompts ":circus-ex-mortis" Circus.GoodOmens self [weaver, book]
    for_ [ArrivingAtChicago, ArrivingAtMemphis, ArrivingAtStLouis, ArrivingAtDenver] \arrival ->
      for_ [6, 7] \doom ->
        it (unpack $ tshow arrival <> " with " <> tshow doom <> " doom") . scenarioTest ":circus-ex-mortis:074" $ \_ -> do
          void $ testAgenda "01105" \a -> a {agendaDoom = doom}
          scenarioPrompts $ Msg.ScenarioSpecific nowArrivingKey (toJSON arrival)
    it "offers all four vices in Bacchanalia" . scenarioTest ":circus-ex-mortis:122" $ \_ ->
      scenarioPrompts Msg.PreScenarioSetup

  describe "Dark Matter" do
    -- Each scenario supplies its own XP and bonuses. Starfall emits its
    -- final scene after exiting the resolution scope.
    for_
      [ (":dark-matter:014", [NoResolution, Resolution 1])
      , (":dark-matter:054", map Resolution [2, 3])
      , (":dark-matter:089", map Resolution [1, 2, 3])
      , (":dark-matter:112", map Resolution [3, 4, 5])
      , (":dark-matter:153", map Resolution [1, 2])
      , (":dark-matter:190", map Resolution [1, 2])
      , (":dark-matter:209", map Resolution [2, 3])
      , (":dark-matter:243", [Resolution 2])
      ]
      \(sid, outcomes) -> for_ outcomes \outcome ->
        it (unpack $ tshow sid <> " awards XP for " <> tshow outcome) . scenarioTest sid $ \_ ->
          scenarioPrompts $ Msg.ScenarioResolution outcome

    it "offers each removable symbol in Delights" . scenarioTest ":dark-matter:209" $ \self -> do
      run $ Msg.SetChaosTokens [Skull, Cultist, Tablet, ElderThing, ElderSign, AutoFail, Zero]
      card <- genCard Stories.delights
      let sid = StoryId (toCardCode card)
      capturePrompts (createStory card Nothing sid) (Msg.StoryMessage $ Msg.ResolveStory self.id Msg.ResolveIt sid)

  describe "Night of Vespers" do
    -- Real investigator traits qualify different research options. Roland
    -- qualifies for police and Mandel, Preston for academy and lodge.
    for_
      [ ("police and Mandel", Investigators.rolandBanks, [])
      , ("Armitage", Investigators.daisyWalker, [])
      , ("the dream", Investigators.calvinWright, [])
      , ("the academy and lodge", Investigators.prestonFairmont, [])
      , ("Finlay", Investigators.skidsOToole, [Log.FinlayODoyleIsAssistingTheInvestigation])
      , ("Gigi", Investigators.skidsOToole, [Log.GigiGiulianoIsAssistingTheInvestigation])
      , ("Kaslow", Investigators.agnesBaker, [])
      ]
      \(topic, investigator, records) ->
        it ("researches " <> topic) . scenarioTestWith investigator ":night-of-vespers:105" $ \self -> do
          traverse_ record records
          campaignPrompts ":night-of-vespers" Vespers.TheThreeMothers self []

    for_ [InterludeStepPart 3 Nothing 2, Vespers.ChooseDestination] \step ->
      it (unpack $ "offers destinations at " <> tshow step) . scenarioTest ":night-of-vespers:105" $ \self -> do
        record Log.DrArmitageTaughtYouAboutTheThreeMothers
        campaignPrompts ":night-of-vespers" step self []

    for_
      [ [Log.TheInvestigatorsDefeatedTheThreeMothersAndEscapedThePalaceOfSorrows, Log.FinlaySurvived]
      , [Log.TheInvestigatorsDefeatedANewbornGoddessAndEscapedThePalaceOfSorrows, Log.GigiSurvived]
      , [Log.TheInvestigatorsUnboundAFracturedGoddess, Log.ABargainWasMade, Log.StolasIsUnbound]
      ]
      \records ->
        it (unpack $ "reads epilogue records " <> tshow records) . scenarioTest ":night-of-vespers:257" $ \self -> do
          traverse_ record records
          campaignPrompts ":night-of-vespers" EpilogueStep self []

    -- These intros choose a companion branch or always proceed to part 2.
    for_
      [ (":night-of-vespers:037", [Log.FinlayODoyleIsAssistingTheInvestigation], 2)
      , (":night-of-vespers:037", [Log.GigiGiulianoIsAssistingTheInvestigation], 3)
      , (":night-of-vespers:075", [Log.GigiGiulianoIsAssistingTheInvestigation], 2)
      , (":night-of-vespers:075", [Log.FinlayODoyleIsAssistingTheInvestigation], 3)
      , (":night-of-vespers:105", [], 2)
      , (":night-of-vespers:257", [], 2)
      ]
      \(sid, records, part) ->
        it (unpack $ "introduces " <> tshow sid <> " via part " <> tshow part) . scenarioTest sid $ \_ -> do
          traverse_ record records
          run Msg.PreScenarioSetup
          isQueued <- fromQueue (elem (Msg.DoStep part Msg.PreScenarioSetup))
          liftIO $ isQueued `shouldBe` True
          chooseFirstOption "continue to the companion branch"
          void readPrompt

    -- Leads 2–5 come from research, 6 from Maddalena. San Francisco and
    -- Naples also have a companion scene at step 7.
    for_
      [ ( ":night-of-vespers:136"
        , [Log.YouLearnedAboutTheTenebrarumMurders, Log.YouWereInvitedToJoinTheTenebrarumLodge]
        , [Log.FinlayODoyleIsAssistingTheInvestigation]
        )
      , ( ":night-of-vespers:168"
        , [Log.YouLearnedWhereToFindHelenaNussbaum, Log.YouReadSgtMandelsFile]
        , []
        )
      , ( ":night-of-vespers:214"
        , [Log.YouHadAPropheticDream, Log.YouDiscoveredAnaGiulianosConnectionToAmaliaVerdi]
        , [Log.GigiGiulianoIsAssistingTheInvestigation]
        )
      ]
      \(sid, leads, companion) ->
        it (unpack $ "reads every available lead in " <> tshow sid) . scenarioTest sid $ \_ -> do
          traverse_ record $
            leads <> companion <>
              [ Log.DrArmitageTaughtYouAboutTheThreeMothers
              , Log.AnnaKaslowDirectedYouTowardAnOldColleague
              , Log.MaddalenaGuidesYourPath
              ]
          run Msg.PreScenarioSetup
          chooseFirstOption "choose an available lead"
          options <- readPrompt
          liftIO $ length options `shouldBe` 5
          traverse_ readLead options

  it "offers Ichabod Crane to a surviving investigator" . scenarioTest ":the-legend-of-sleepy-hollow:001" $ \_ ->
    scenarioPrompts $ Msg.ScenarioResolution (Resolution 2)
