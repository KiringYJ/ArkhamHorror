module Arkham.Replay.RewardsSpec (spec) where

import Arkham.Act (lookupAct)
import Arkham.Act.CardDefs.TheForgottenAge.ThreadsOfFate qualified as Acts
import Arkham.Act.CardDefs.TheInnsmouthConspiracy.IntoTheMaelstrom qualified as Maelstrom
import Arkham.Act.Types (actTokens)
import Arkham.Asset.Cards qualified as Assets
import Arkham.Campaign.Types qualified as Campaign
import Arkham.CampaignLog (CampaignLogPartner (..), PartnerStatus (Safe), partnersL)
import Arkham.CampaignStep qualified as Step
import Arkham.Campaigns.TheDrownedCity.Key qualified as Rlyeh
import Arkham.Campaigns.TheDunwichLegacy.Key qualified as Dunwich
import Arkham.Campaigns.TheFeastOfHemlockVale.Key qualified as Vale
import Arkham.Campaigns.TheForgottenAge.Key qualified as Forgotten
import Arkham.Campaigns.TheInnsmouthConspiracy.Key qualified as Innsmouth
import Arkham.Campaigns.TheScarletKeys.Meta qualified as Keys
import Arkham.Classes.HasGame (getGame)
import Arkham.Difficulty (Difficulty (Easy))
import Arkham.Enemy.CardDefs.BrethrenOfAsh.SmokeAndMirrors qualified as Ash
import Arkham.Enemy.CardDefs.TheFeastOfHemlockVale.TheThingInTheDepths qualified as Enemies
import Arkham.Entities qualified as Entities
import Arkham.Homebrew.AgainstTheWendigo.Key qualified as Wendigo
import Arkham.Homebrew.CircusExMortis.Key qualified as Circus
import Arkham.Investigator.Cards qualified as Investigators
import Arkham.Location.CardDefs.EdgeOfTheEarth.TheHeartOfMadness qualified as Locations
import Arkham.Message qualified as Msg
import Arkham.Resolution (Resolution (..))
import Arkham.Scenario.Types (Scenario (..), ScenarioAttrs (..))
import Arkham.ScenarioLogKey qualified as Log
import Arkham.Scenarios.TheMidwinterGala.Faction qualified as Gala
import Arkham.Scenarios.TheMidwinterGala.Meta qualified as Gala
import Arkham.Token qualified as Token
import Arkham.Xp (XpBreakdown (..))
import Data.Aeson qualified as Aeson
import Data.IntMap.Strict qualified as IntMap
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Helpers.Achievements (asAchievementCampaign)
import TestImport

-- Run the resolution or interlude in the engine. Stop at its outgoing
-- queue, before an EndOfScenario can tear down the game under test.
reward :: RunMessage a => a -> Msg.Message -> TestAppT ()
reward subject event = do
  batch <- dispatchReplay subject event
  let reports = [details | Msg.ReportXp (XpBreakdown details) <- batch]
  liftIO $ concat reports `shouldSatisfy` notNull
  traceI18n reports

resolveEnding :: Msg.Message -> TestAppT ()
resolveEnding event = do
  scene <- gameMode <$> getGame >>= \case
    That s -> pure s
    These _ s -> pure s
    _ -> fail "A scenario is required"
  case scene of
    Scenario handler -> reward handler event

updateScene :: (ScenarioAttrs -> ScenarioAttrs) -> TestAppT ()
updateScene f = overTest \g -> g {gameMode = fmap (overAttrs f) (gameMode g)}

ending :: Int -> Msg.Message
ending n = Msg.ScenarioResolution $ if n == 0 then NoResolution else Resolution n

-- The prologue initializes the travel map before any Keys interlude.
attach :: CampaignId -> TestAppT ()
attach cid = do
  asAchievementCampaign cid Easy
  when (cid == "09") do
    These campaign scene <- gameMode <$> getGame
    let started = overAttrs (\a -> a {Campaign.campaignMeta = Aeson.toJSON Keys.initMeta}) campaign
    overTest \g -> g {gameMode = These started scene}

interlude :: CampaignId -> Step.CampaignStep -> (Msg.Message -> Msg.Message) -> TestAppT ()
interlude cid step wrap = do
  attach cid
  These campaign scene <- gameMode <$> getGame
  let current = overAttrs (\a -> a {Campaign.campaignStep = step}) campaign
  overTest \g -> g {gameMode = These current scene}
  reward current $ wrap $ Msg.CampaignStep step

-- Zero represents NoResolution. Do and DoStep are continuation messages
-- issued by the scenario after the investigators have read the first part.
resolutions :: [(ScenarioId, [Msg.Message])]
resolutions =
  [ (":against-the-wendigo:001", [ending 4])
  , (":ages-unwound:001", [ending 2])
  , (":and-then-there-were-none:001", [ending 1])
  , (":circus-ex-mortis:190", [ending 2])
  , (":dark-matter:153", [ending 1])
  , (":dark-matter:190", [ending 1])
  , ("12168", [ending 1])
  , ("12133", [ending 0])
  , ("12105", [ending 1])
  , ("13068", [ending 1])
  , ("13001", [ending 0, ending 3])
  , ("08621", [ending 1])
  , (":circus-ex-mortis:108", [ending 5])
  , ("72001", [Msg.Do (ending 1)])
  , ("04237", [ending 1])
  , ("07123", [ending 1])
  , ("05120", [ending 1, ending 2])
  , ("10501", [ending 1, ending 2])
  , ("10605", [ending 3])
  , ("08501a", [ending 1])
  , ("08501c", [ending 1])
  , ("08648a", [ending 1])
  , ("08648b", map ending [1, 2, 3])
  , ("01142", [ending 1, ending 2])
  , ("01104", [ending 1])
  , ("85001", [ending 2])
  , ("05325", map ending [2, 3, 5, 6])
  , ("05050", [ending 1])
  , ("06333", [ending 1])
  , ("06286", [ending 2])
  , ("11673", [ending 1])
  , ("11553", [ending 1])
  , ("11682", [ending 2])
  , ("11688a", [ending 3])
  , ("11536", [ending 3])
  , ("02195", [Msg.Do (ending 0)])
  , ("02041", [ending 0, ending 4])
  , ("02311", [Msg.Do (ending 1)])
  , ("02062", [ending 1, ending 4])
  , ("10651", map ending [1, 3, 4, 5])
  , ("10626", [Msg.Do (ending 1)])
  , ("10569", [ending 0, ending 2, ending 4])
  , ("10588", [ending 1, ending 5, Msg.DoStep 2 Msg.PreScenarioSetup])
  , ("04314", [ending 1])
  , ("04161", [Msg.DoStep 1 (ending 1)])
  , ("04277", [ending 2])
  , ("04113", [ending 0])
  , ("07311", [ending 1])
  , ("71001", [Msg.Do (ending 7)])
  , ("03200", [ending 2])
  , ("03316", [Msg.Do (ending 1), Msg.Do (ending 2)])
  , ("03120", [Msg.Do (ending 4)])
  , ("09694", [Msg.Do (ending 1)])
  , ("09520", [ending 5])
  , ("09545", [ending 1, ending 2])
  , ("09660", [ending 1])
  , ("09681", [ending 1])
  , ("73001", [ending 5])
  , ("86001", [ending 1])
  ]

prepare :: ScenarioId -> Investigator -> TestAppT ()
prepare sid self = case sid of
  ":against-the-wendigo:001" -> do
    record Wendigo.YouSavedCharlie
    record Wendigo.YouSavedTheGoldProspector
  ":circus-ex-mortis:108" -> record Circus.TheInvestigatorsUnmaskedBlake
  "08648a" -> void $ testLocationWithDef Locations.theGateOfYquaa id
  "10626" -> void $ testAssetWithDef Assets.theCaptives id self
  "07123" -> record Innsmouth.TheInvestigatorsMadeItSafelyToTheirVehicles
  "72001" -> rememberFacts [Log.TheInvestigatorsMadeTheirCallTime]
  "04237" -> rememberFacts [Log.FoundTheProcess, Log.DissectedAnOrgan, Log.InterviewedASubject, Log.RealizedWhatYearItIs]
  "10605" -> updateScene \a -> a {scenarioResignedCardCodes = [toCardCode Assets.bertieMusgraveATrueAesthete]}
  "10501" -> updateProp @"clues" 2 self
  "10569" -> do
    updateProp @"clues" 2 self
    rememberFacts [Log.GideonIsSearchingForAnHeirloom]
  "10588" -> do
    record Vale.JudithSharedAGrudge
    defeated <- genCard Enemies.thingInTheDepths
    updateScene \a -> a {scenarioVictoryDisplay = [defeated]}
  "04113" -> do
    record Forgotten.YouAreForgingYourOwnWay
    completed <- traverse genCard [Acts.trialOfTheHuntress, Acts.theCaveOfDarknessEmbroiledInBattle, Acts.strangeOccurences]
    updateScene \a -> a {scenarioCompletedActStack = IntMap.singleton 3 completed}
  "09545" -> updateScene \a -> a {scenarioTokens = Token.setTokens Token.Target 2 mempty}
  "12133" -> updateScene \a -> a {scenarioMeta = Aeson.toJSON Ash.davidRenfieldDisillusionedEschatologist}
  "08621" -> updateScene \a -> a {scenarioMeta = Aeson.toJSON (Map.singleton Skull (2 :: Int))}
  "08648b" -> updateScene \a ->
    a { scenarioStandaloneCampaignLog = scenarioStandaloneCampaignLog a
          & partnersL . at (toCardCode Assets.drAmyKenslerProfessorOfBiology) ?~ CampaignLogPartner 0 0 Safe
      }
  "11536" -> record Rlyeh.ThePowerWasDiverted
  "07311" -> do
    victories <- traverse genCard [Maelstrom.cityOfTheDeepV1, Maelstrom.cityOfTheDeepV3]
    updateScene \a -> a {scenarioVictoryDisplay = victories}
  "71001" -> do
    let tally = Gala.Meta Gala.TheFoundation Gala.TheSyndicate (Map.singleton Gala.FactionBonus 4)
    updateScene \a -> a {scenarioMeta = Aeson.toJSON tally}
  "05120" -> do
    Right finalAct <- pure $ lookupAct (ActId "05127") 1 nullCardId
    overTest $ entitiesL . Entities.actsL %~ insertEntity finalAct
    updateScene \a -> a {scenarioMeta = Aeson.object ["nahabDefeated" Aeson..= True, "brownJenkinDefeated" Aeson..= True]}
  _ -> pure ()
 where
  rememberFacts facts = updateScene \a -> a {scenarioLog = Set.fromList facts}

spec :: Spec
spec = describe "Experience reports at game transitions" do
  for_ resolutions \(sid, events) -> for_ events \event ->
    it (show sid <> " " <> show event) . scenarioTest sid $ \self -> do
      when (sid `elem` ["05050", "02311", "02195", "09520"]) $ run Msg.Setup
      prepare sid self
      resolveEnding event

  for_ [(14, 2), (27, 6), (32, 5), (36, 2), (44, 2), (45, 3), (52, 2), (53, 3), (54, 2), (55, 2)] \(number, part) ->
    it ("Scarlet Keys interlude " <> show number) . gameTest $ \_ ->
      interlude "09" (Step.InterludeStep number Nothing) (Msg.DoStep part)

  it "completes the Great Work" . gameTest $ \_ ->
    interlude "09" (Step.InterludeStepPart 20 Nothing 3) id
  it "hears Daniel's warning" . gameTest $ \_ ->
    interlude "03" (Step.InterludeStep 2 (Just Step.DanielSurvived)) id
  it "returns with all three keys" . gameTest $ \_ ->
    interlude "07" (Step.InterludeStep 3 (Just Step.HasPurpleWhiteAndBlackKeys)) id
  for_ [("preludeTheFirstEvening", "omega"), ("preludeTheSecondEvening", "alone")] \(evening, entry) ->
    it (show evening) . gameTest $ \self ->
      interlude "10" (Step.CampaignSpecificStep evening (Just entry)) (Msg.ForInvestigator self.id)

  it "awards the unconscious investigators Armitage's experience" . gameTest $ \_ -> do
    asAchievementCampaign "02" Easy
    record Dunwich.InvestigatorsWereUnconsciousForSeveralHours
    These campaign _ <- gameMode <$> getGame
    reward campaign $ Msg.CampaignStep (Step.InterludeStep 1 Nothing)

  it "chooses supplies at Quid Pro Quo" . gameTest $ \_ -> do
    attach "09"
    These campaign _ <- gameMode <$> getGame
    let event = Msg.CampaignStep (Step.InterludeStepPart 26 Nothing 1)
    batch <- dispatchReplay campaign event
    let choices =
          [ option
          | Msg.AskMap qs <- batch
          , Msg.Read _ (Msg.BasicReadChoices options) _ <- toList qs
          , option@Msg.Label {} <- options
          ]
    case choices of
      _ : supplies : _ -> case Msg.uiToRun supplies of
        Msg.Run effects -> do
          let awards = [xp | Msg.ReportXp xp <- effects]
          liftIO $ awards `shouldSatisfy` notNull
          traceI18n awards
        _ -> fail "Expected a supplies action"
      _ -> fail "No ticket and supplies choices"

  it "counts Skids's winnings on the last act" . scenarioTestWith Investigators.skidsOToole "90011" $ \_ -> do
    Right finalAct <- pure $ lookupAct (ActId "90014") 1 nullCardId
    let won = overAttrs (\a -> a {actTokens = Token.setTokens Token.Resource 40 mempty}) finalAct
    overTest $ entitiesL . Entities.actsL %~ insertEntity won
    resolveEnding (ending 1)
