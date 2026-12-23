module Arkham.Replay.AgesSpec (spec) where

import Arkham.Agenda.Sequence qualified as Sequence
import Arkham.Agenda.Types (Agenda, AgendaAttrs (agendaSequence))
import Arkham.Asset.Cards qualified as Assets
import Arkham.Classes.HasGame (getGame)
import Arkham.DamageEffect (DamageEffect (AttackDamageEffect))
import Arkham.Enemy.Types (EnemyAttrs (enemyPlacement, enemyTokens))
import Arkham.Homebrew.AgesUnwound.CardDefs.Agendas qualified as Agendas
import Arkham.Homebrew.AgesUnwound.CardDefs.Enemies qualified as Enemies
import Arkham.Homebrew.AgesUnwound.CardDefs.Locations qualified as Locations
import Arkham.Homebrew.AgesUnwound.CardDefs.Stories qualified as Stories
import Arkham.Homebrew.AgesUnwound.CardDefs.Treacheries qualified as Treacheries
import Arkham.Homebrew.AgesUnwound.Key qualified as Log
import Arkham.Location.Types (revealedL)
import Arkham.Message qualified as Msg
import Arkham.Placement (Placement (AtLocation))
import Arkham.Resolution (Resolution (..))
import Arkham.Scenario.Types (Scenario (..))
import Arkham.SkillTest.Type (SkillTestType (SkillSkillTest))
import Arkham.Story (createStory)
import Arkham.Story.Runner ()
import Arkham.Token qualified as Token
import Arkham.Treachery (createTreachery)
import Arkham.Treachery.Types (Treachery)
import Arkham.Window qualified as Window
import TestImport.New

-- Stop at the message boundary. In particular, an agenda can grant an
-- AdditionalActions modifier instead of asking a question. Follow any
-- nested choices explicitly before observing their effects.
capture :: RunMessage a => a -> Message -> TestAppT ()
capture subject input = do
  emitted <- dispatchReplay subject input
  emitted `shouldSatisfy` notNull
  traverse_ traceI18n emitted

-- Dispatch to the concrete scenario registered for this fixture. This is
-- the step after the generic runner's end-of-game window in a resolution.
scenarioStep :: Message -> TestAppT ()
scenarioStep input = do
  That (Scenario handler) <- gameMode <$> getGame
  capture handler input

agendaCard :: CardDef -> TestAppT Agenda
agendaCard def = do
  card <- genCard def
  pure $ lookupAgenda (AgendaId $ toCardCode card) 1 (toCardId card)

advanceBack :: CardDef -> TestAppT ()
advanceBack def = do
  front <- agendaCard def
  let back = overAttrs (\a -> a {agendaSequence = Sequence.flipSequence (agendaSequence a)}) front
  capture back $ Msg.AdvanceAgendaBy (toId back) Msg.AgendaAdvancedWithDoom

treacheryCard :: Investigator -> CardDef -> TestAppT Treachery
treacheryCard self def = do
  card <- genCard def
  createTreachery card self.id <$> getRandom

readStoryCard :: Investigator -> CardDef -> TestAppT ()
readStoryCard self def = do
  card <- genCard def
  let sid = StoryId $ toCardCode card
  capture (createStory card Nothing sid) $ Msg.StoryMessage $ Msg.ResolveStory self.id Msg.ResolveIt sid

activate :: (RunMessage a, Sourceable a) => Investigator -> a -> Int -> TestAppT ()
activate self subject n = capture subject $ Msg.UseCardAbility self.id (toSource subject) n [] NoPayment

-- Both Myriad abilities display the prompt in the amount dialog's heading.
-- Its individual rows are amounts to allocate, not choices to follow.
amountPrompt :: RunMessage a => a -> Message -> Int -> TestAppT ()
amountPrompt subject input rowCount = do
  messages <- dispatchReplay subject input
  case [q | Msg.Ask _ q <- messages] of
    [q@(Msg.ChooseAmounts _ _ rows _)] -> do
      length rows `shouldBe` rowCount
      traceI18n q
    _ -> expectationFailure "Expected a Myriad damage allocation prompt"

spec :: Spec
spec = describe "Ages Unwound message replay" do
  -- The standalone campaign log is initially empty. Use the real Record
  -- handler to select the other intro branches in separate fixtures below.
  for_
    [ (":ages-unwound:001", "Night of Fire", [NoResolution, Resolution 1, Resolution 2, Resolution 3, Resolution 4])
    , (":ages-unwound:023", "The Myriad Gentleman", [NoResolution, Resolution 1, Resolution 2])
    , (":ages-unwound:048", "A World Torn Down", NoResolution : map Resolution [1 .. 5])
    , (":ages-unwound:062", "Unstuck", [Resolution 1])
    , (":ages-unwound:155", "A World Torn Down Again", [NoResolution, Resolution 1, Resolution 2])
    , (":ages-unwound:182", "Time Runs Out", [NoResolution, Resolution 1, Resolution 2, Resolution 3])
    ]
    \(sid, title, endings) -> describe title do
      it "introduces the scenario and sets up the board and special rules" . scenarioTest sid $ \_ -> do
        scenarioStep Msg.PreScenarioSetup
        scenarioStep Msg.Setup
      for_ endings \ending ->
        it ("reads " <> show ending) . scenarioTest sid $ \_ ->
          scenarioStep (Msg.ScenarioResolution ending)

  it "reads the accepted offer at the manor" . scenarioTest ":ages-unwound:023" $ \_ -> do
    record Log.TheInvestigatorsAcceptedAnOfferOfHelp
    scenarioStep Msg.PreScenarioSetup

  it "introduces the school after fleeing the manor" . scenarioTest ":ages-unwound:048" $ \_ -> do
    record Log.TheInvestigatorsFledTheGentlemansManor
    scenarioStep Msg.PreScenarioSetup

  it "reads the hunters' return and the harnessed realm" . scenarioTest ":ages-unwound:155" $ \_ -> do
    record Log.YourHuntersFoundANewQuarry
    record Log.TheMyriadHarnessedThePowerOfAnotherRealm
    scenarioStep Msg.PreScenarioSetup

  it "checks all six task rewards on the last resolution panel" . scenarioTest ":ages-unwound:105" $ \_ ->
    scenarioStep (Msg.DoStep 0 $ Msg.ScenarioResolution $ Resolution 1)

  it "lets the investigators spend two clues or spawn time spirits" . scenarioTest ":ages-unwound:001" $ \self -> do
    withProp @"clues" 2 self
    advanceBack Agendas.hunted

  it "offers horror or discarded cards before searching the dummy deck" . scenarioTest ":ages-unwound:023" $ \self -> do
    withHand self [Assets.flashlight, Assets.beatCop, Assets.beatCop2]
    advanceBack Agendas.armyOfOne

  for_
    [ (":ages-unwound:048", Agendas.timeRunningOut, 1)
    , (":ages-unwound:048", Agendas.endOfTheLine, 1)
    , (":ages-unwound:155", Agendas.timeRunningShort, 1)
    , (":ages-unwound:155", Agendas.rageAgainstTheEnd, 2)
    ]
    \(sid, def, n) -> it ("grants actions from " <> show (toCardCode def)) . scenarioTest sid $ \self -> do
      withProp @"remainingActions" 2 self
      current <- agendaCard def
      activate self current n

  it "offers the Sphinx's rewards after a successful parley" . scenarioTest ":ages-unwound:062" $ \self -> do
    sphinx <- testEnemyWithDef Enemies.eagerSphinx id
    capture sphinx $
      Msg.PassedSkillTest self.id Nothing (AbilitySource (toSource sphinx) 1)
        (SkillTestInitiatorTarget $ toTarget sphinx) (SkillSkillTest #intellect) 1

  it "divides the attack and distributes excess damage between copies" . scenarioTest ":ages-unwound:023" $ \self -> do
    here <- testLocation
    self `moveTo` here
    let atManor a = a {enemyPlacement = AtLocation (toId here)}
    master <- testEnemyWithDef Enemies.theMyriadGentleman_043 atManor
    firstCopy <- testEnemyWithDef Enemies.theMyriadGentleman_042 atManor
    void $ testEnemyWithDef Enemies.theMyriadGentleman_042 atManor
    amountPrompt master (Msg.UseCardAbility self.id (toSource master) 1 [] NoPayment) 2
    let excess = Window.mkWhen $ Window.DealtExcessDamage (toSource self) AttackDamageEffect (toTarget firstCopy) 2
    amountPrompt firstCopy (Msg.UseCardAbility self.id (toSource firstCopy) 1 [excess] NoPayment) 1

  it "offers damage or horror for spent supplies" . scenarioTest ":ages-unwound:182" $ \self -> do
    dawn <- testLocationWithDef Locations.dawnOfTheUniverse_202b (revealedL .~ True)
    self `moveTo` dawn
    light <- self `putAssetIntoPlay` Assets.flashlight
    run $ Msg.SpendUses GameSource (toTarget light) Token.Supply 1
    offered <- dispatchReplay dawn (Msg.UseCardAbility self.id (toSource dawn) 1 [] NoPayment)
    -- The penalty is not displayed until the investigator selects the asset.
    [option] <- pure
      [ choice
      | Msg.Ask _ (Msg.ChooseOne choices) <- offered
      , choice@(Msg.TargetLabel target _) <- choices
      , target == toTarget light
      ]
    g <- getGame
    selected <- dispatchReplay g (Msg.uiToRun option)
    case [q | Msg.Ask _ q <- selected] of
      [q@(Msg.ChooseOne [Msg.Label {}, Msg.Label {}])] -> traceI18n q
      _ -> expectationFailure "Expected damage and horror choices after selecting the flashlight"

  it "offers exile at round end and on a failed elder thing test" . scenarioTest ":ages-unwound:182" $ \self -> do
    days <- testLocationWithDef Locations.daysThatNeverWere_191b (revealedL .~ True)
    self `moveTo` days
    withHand self [Assets.beatCop2]
    activate self days 1
    token <- createChaosToken ElderThing
    scenarioStep $ Msg.FailedSkillTest self.id Nothing (toSource days) (ChaosTokenTarget token) (SkillSkillTest #intellect) 1

  for_ [Locations.secretsLongForgotten_193, Locations.secretsLongForgotten_194] \def ->
    it ("offers a skill search at " <> show (toCardCode def)) . scenarioTest ":ages-unwound:182" $ \self -> do
      secrets <- testLocationWithDef def (revealedL .~ True)
      self `moveTo` secrets
      activate self secrets 1

  it "offers all unused forms of aid with an enemy present" . scenarioTest ":ages-unwound:048" $ \self -> do
    here <- testLocation
    self `moveTo` here
    void $ testEnemyWith \a -> a {enemyPlacement = AtLocation (toId here)}
    readStoryCard self Stories.aidFromAfar

  it "orders all four tests on Erasure" . scenarioTest ":ages-unwound:182" $ \self ->
    readStoryCard self Stories.erasure

  it "offers both costs of Aerial Bombardment" . scenarioTest ":ages-unwound:062" $ \self -> do
    withProp @"remainingActions" 2 self
    withHand self [Assets.flashlight]
    bombardment <- treacheryCard self Treacheries.aerialBombardment
    activate self bombardment 1
    capture bombardment $ Msg.DoStep 1 $ Msg.UseCardAbility self.id (toSource bombardment) 2 [] NoPayment

  it "includes the damaged enemy in Dark Maledict's options" . scenarioTest ":ages-unwound:062" $ \self -> do
    here <- testLocation
    self `moveTo` here
    withHand self [Assets.flashlight]
    void $ testEnemyWithDef Enemies.determinedGeneral \a ->
      a {enemyPlacement = AtLocation (toId here), enemyTokens = Token.setTokens Token.Damage 1 mempty}
    curse <- treacheryCard self Treacheries.darkMaledict
    capture curse $ Msg.Revelation self.id (toSource curse)

  it "offers the clue and both skills on Overwhelming Numbers" . scenarioTest ":ages-unwound:062" $ \self -> do
    here <- testLocation
    self `moveTo` here
    withProp @"clues" 1 self
    numbers <- treacheryCard self Treacheries.overwhelmingNumbers
    let reveal = Msg.Revelation self.id (toSource numbers)
    capture numbers reveal
    capture numbers (Msg.DoStep 1 reveal)

  it "limits actions after failing Time Loop" . scenarioTest ":ages-unwound:182" $ \self -> do
    loopCard <- treacheryCard self Treacheries.timeLoop
    capture loopCard $
      Msg.FailedSkillTest self.id Nothing (toSource loopCard)
        (SkillTestInitiatorTarget $ toTarget loopCard) (SkillSkillTest #willpower) 1

  for_ [Treacheries.unwrittenExistence, Treacheries.watchYouBreak] \def ->
    it ("offers the choices on " <> show (toCardCode def)) . scenarioTest ":ages-unwound:182" $ \self -> do
      threat <- treacheryCard self def
      capture threat $ Msg.Revelation self.id (toSource threat)
