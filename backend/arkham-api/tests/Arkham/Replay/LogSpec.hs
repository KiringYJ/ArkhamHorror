module Arkham.Replay.LogSpec (spec) where

import Arkham.Ability qualified as Ability
import Arkham.Action qualified as Action
import Arkham.ActiveCost.Base qualified as Cost
import Arkham.CampaignLogKey qualified as LogKey
import Arkham.Campaigns.TheScarletKeys.Concealed (mkConcealedCard)
import Arkham.Campaigns.TheScarletKeys.Concealed.Kind qualified as Kind
import Arkham.Classes.HasGame (getGame)
import Arkham.Event.Cards qualified as Events
import Arkham.GameEnv (runWithEnv)
import Arkham.Homebrew.AgesUnwound.CardDefs.Locations qualified as Ages
import Arkham.Investigator.Cards qualified as Investigators
import Arkham.Location.Base qualified as Loc
import Arkham.Location.CardDefs.EdgeOfTheEarth.TheHeartOfMadness qualified as Ramps
import Arkham.Location.CardDefs.FortuneAndFolly qualified as Casino
import Arkham.Location.CardDefs.TheCircleUndone.BeforeTheBlackThrone qualified as CosmosCards
import Arkham.Location.CardDefs.TheDrownedCity.CourtOfTheAncients qualified as Court
import Arkham.Location.Grid qualified as Grid
import Arkham.Log (logEntryBody)
import Arkham.Log.Narrator (narrationFor)
import Arkham.Log.Refs (placeConcealedBlockKey)
import Arkham.Matcher qualified as Matcher
import Arkham.Movement qualified as Movement
import Arkham.Phase qualified as Phase
import Arkham.Placement (Placement (AtLocation))
import Arkham.PlayerCard (allPlayerCards)
import Arkham.Scenarios.TheCircleUndone.BeforeTheBlackThrone.Cosmos qualified as Cosmos
import Arkham.SkillTest.Base qualified as Skill
import Arkham.SkillTest.Type (SkillTestType (SkillSkillTest))
import Control.Monad.Reader qualified as Reader
import Data.Map.Strict qualified as Map
import TestImport.New

-- Invoke the same before-message observer as the game. Running these messages
-- through the game first would change the values needed by the narrator
-- (notably the available healing and the face of a concealed card).
narrate :: Message -> TestAppT ()
narrate msg = case narrationFor msg of
  Nothing -> expectationFailure "Message has no narrator"
  Just render -> render >>= \case
    Nothing -> expectationFailure "The game state did not support this narration"
    Just entry -> do
      logEntryBody entry `shouldSatisfy` (not . null)
      traceI18n (logEntryBody entry)

-- Ask through the real location runner rather than constructing choices.
checkChoices :: Int -> TestAppT ()
checkChoices expected = do
  qs <- map stripQuestionWrappers . toList . gameQuestion <$> getGame
  case qs of
    [ChooseOne options] -> length options `shouldBe` expected
    [DropDown options] -> length options `shouldBe` expected
    _ -> expectationFailure "Expected exactly one choice prompt"

spec :: Spec
spec = describe "runtime choices and structured game log" do
  -- DebugCustomize must offer every unfinished customization printed on
  -- the card. Zero-cost choice placeholders start complete.
  for_ (filter (not . Map.null . cdCustomizations) $ Map.elems allPlayerCards) \def ->
    it ("offers the upgrades on " <> show (toCardCode def)) . gameTest $ \self -> do
      card <- genPlayerCard def
      withProp @"hand" [toCard card] self
      run $ DebugCustomize self.id (toCardId card)
      checkChoices $ length $ filter (> 0) $ Map.elems $ cdCustomizations def

  it "asks whether parallel Agnes heals on her elder sign" . gameTestWith Investigators.agnesBakerParallel $ \self -> do
    withProp @"damage" 1 self
    token <- createChaosToken ElderSign
    run $ ResolveChaosToken token ElderSign self.id
    checkChoices 2

  it "asks how to resolve a spell after Agnes pays damage" . gameTestWith Investigators.agnesBakerParallel $ \self -> do
    card <- genPlayerCard Events.wardOfProtection
    withProp @"hand" [toCard card] self
    cost <- createActiveCostForCard self.id (toCard card) Cost.NotPlayAction []
    let cid = Cost.activeCostId cost
        payment = InvestigatorDamageCost (toSource self) (Matcher.InvestigatorWithId self.id) DamageAny 1
    overTest \g -> g {gameActiveCost = Map.singleton cid cost}
    -- Only deliver the payment notification to the paying investigator:
    -- paying the rest of the card cost would start another prompt.
    env <- get
    Reader.runReaderT (runWithEnv $ void $ runMessage (PayCost cid self.id False payment) self) env
    runMessages
    checkChoices 2

  for_ [Ramps.titanicRamp_182, Ramps.titanicRamp_183, Ramps.titanicRamp_184, Ramps.titanicRamp_185] \def ->
    it ("offers a clue at " <> show (toCardCode def)) . gameTest $ \self -> do
      ramp <- testLocationWithDef def id
      withProp @"clues" 1 self
      run $ UseCardAbility self.id (toSource ramp) 1 [] NoPayment
      checkChoices 2

  it "offers all three baccarat bets" . gameTest $ \self -> do
    table <- testLocationWithDef Casino.baccaratTable id
    run $ UseCardAbility self.id (toSource table) 1 [] NoPayment
    checkChoices 3

  it "offers every roulette suit and rank" . gameTest $ \self -> do
    wheel <- testLocationWithDef Casino.rouletteWheel id
    let spinWheel = UseCardAbility self.id (toSource wheel) 1 [] NoPayment
    run spinWheel
    checkChoices 4
    [DropDown ((_, selectSuit) : _)] <- map stripQuestionWrappers . toList . gameQuestion <$> getGame
    run selectSuit
    checkChoices 11

  it "offers each empty neighbour for Pathway into Void" . gameTest $ \self -> do
    path <- testLocationWithDef CosmosCards.pathwayIntoVoid id
    deck <- testPlayerCards 1
    withProp @"deck" (Deck deck) self
    let cosmos :: Cosmos.Cosmos Card LocationId
        cosmos = Cosmos.insertCosmos (Cosmos.CosmosLocation (Cosmos.Pos 0 0) (toId path)) Cosmos.initCosmos
    run $ SetScenarioMeta $ toJSON cosmos
    run $ UseCardAbility self.id (toSource path) 3 [] NoPayment
    checkChoices 4

  for_ [1, 2, 3] \step ->
    it ("offers Great Lift moves at step " <> show step) . gameTest $ \self -> do
      elevator <- testLocationWithDef Court.greatLiftActive \a ->
        a {Loc.locationPosition = Just (Grid.Pos 0 1), Loc.locationRevealed = True}
      withProp @"clues" 2 self
      let target = toTarget elevator
      run $ DoStep step $ Successful (Action.Investigate, target) self.id (toSource self) (ProxyTarget target target) 1
      checkChoices 2

  it "narrates phase boundaries, movements, payments, cards, and trauma" . gameTest $ \self -> do
    loc <- testLocation
    let iid = self.id
        src = toSource loc
    traverse_ (narrate . Begin)
      [ Phase.MythosPhase, Phase.InvestigationPhase, Phase.EnemyPhase
      , Phase.UpkeepPhase, Phase.ResolutionPhase, Phase.CampaignPhase
      ]
    movement <- Movement.move self self (toId loc)
    narrate $ EnterLocation iid (toId loc) Nothing
    narrate $ EnterLocation iid (toId loc) (Just $ Movement.forcedMove movement)
    for_ [ActionCost 1, ResourceCost 2] \cost -> narrate $ AdditionalCostPaid iid src cost
    [card] <- testPlayerCards 1
    for_ [Nothing, Just src] \cause ->
      narrate $ InvestigatorDrewPlayerCardFrom iid card Nothing cause
    for_ [GameSource, src] \cause -> narrate $ Discarded (toTarget self) cause (toCard card)
    for_ [(1, 1), (1, 0), (0, 1)] \(physical, mental) ->
      narrate $ SufferTrauma iid physical mental
    narrate $ Record LogKey.KilledInvestigators
    narrate $ CrossOutRecord LogKey.KilledInvestigators

  it "uses the return narration from a suspended Ritual Circle seat" . gameTest $ \self -> do
    -- The location still accepts its original saved list of suspended ids.
    circle <- testLocationWithDef Ages.ritualCircle_224 \a ->
      a {Loc.locationMeta = toJSON [self.id], Loc.locationRevealed = True}
    tick
    getModifiers self `shouldSatisfyM` any \case
      EntersLocationNarratedAs _ -> True
      _ -> False
    narrate $ EnterLocation self.id (toId circle) Nothing

  it "distinguishes performed, prompted, and prevented abilities" . gameTest $ \self -> do
    loc <- testLocation
    let activated = [Ability.actionAbility, Ability.freeTrigger_, Ability.freeReaction Matcher.AnyWindow]
        automatic = [Ability.forced Matcher.AnyWindow, Ability.Haunted]
    for_ (activated <> automatic) \kind ->
      narrate $ UseAbility self.id (Ability.mkAbility loc 1 kind) []
    for_ activated \kind ->
      narrate $ AbilityPrevented self.id (Ability.mkAbility loc 1 kind) (toSource self)

  it "narrates named and anonymous damage, cancellation, healing and tokens" . gameTest $ \self -> do
    loc <- testLocation
    let target = toTarget self
        here = toTarget loc
    for_ [GameSource, toSource loc] \src ->
      for_ [(1, 1), (2, 0), (0, 2)] \(damage, horror) ->
        narrate $ AssignedDamage target src damage horror
    narrate $ CancelDamage self.id 1
    narrate $ CancelHorror self.id 1
    withProp @"damage" 2 self
    withProp @"horror" 2 self
    narrate $ Do $ HealDamage target GameSource 2
    narrate $ Do $ HealHorror target GameSource 2
    traverse_ narrate
      [ PlaceDoom GameSource here 1, RemoveDoom GameSource here 1
      , PlaceClues GameSource here 2, RemoveClues GameSource here 2
      ]

  it "narrates the three target shapes on both skill test outcomes" . gameTest $ \self -> do
    loc <- testLocation
    let replay target action = do
          BeginSkillTest st <- pure $ beginActionSkillTest self Action.Investigate (Just target) #intellect 2
          narrate $ BeginSkillTest st {Skill.skillTestAction = action}
          for_ [PassedSkillTest, FailedSkillTest] \result ->
            narrate $ result self.id action (toSource self) (SkillTestInitiatorTarget target) (SkillSkillTest #intellect) 1
    replay (toTarget self) Nothing
    replay (toTarget loc) Nothing
    -- The nested verb is selected from the Action carried by the test.
    for_ Action.coreActions \action -> replay (toTarget loc) (Just action)

  it "narrates the initial and remaining batch of concealed cards" . gameTest $ \self -> do
    left <- testLocation
    right <- testLocation
    firstCard <- mkConcealedCard Kind.Decoy
    secondCard <- mkConcealedCard Kind.Decoy
    traverse_ (run . CreateConcealedCard) [firstCard, secondCard]
    let lids = [toId left, toId right]
        firstId = toId firstCard
        secondId = toId secondCard
        askFor ids = ForTargets (map LocationTarget lids) (PlaceConcealedCards self.id ids lids)
    token <- getRandom
    let block = placeConcealedBlockKey self.id 2 token
    run $ OpenLogBlock block
    narrate $ askFor [firstId, secondId]
    run $ PlaceConcealedCard self.id firstId (AtLocation $ toId left)
    narrate $ askFor [secondId]
    run $ CloseLogBlock block

  it "exposes each concealed kind that has no enemy card definition" . gameTest $ \self -> do
    loc <- testLocation
    -- Unknown imported kinds have no registered CardDef and use the fallback.
    for_
      [ Kind.Decoy, Kind.DecoyVoidChimeraEarsplitter, Kind.DecoyVoidChimeraFellbeak
      , Kind.DecoyVoidChimeraFellhound, Kind.DecoyVoidChimeraGorefeaster
      , Kind.CityOfRemnants, Kind.CityOfRemnantsL, Kind.CityOfRemnantsM, Kind.CityOfRemnantsR
      , Kind.MimeticNemesis, Kind.HomebrewConcealedCardKind ":replay:unknown"
      ] \kind -> do
        card <- mkConcealedCard kind
        run $ CreateConcealedCard card
        run $ PlaceConcealedCard self.id (toId card) (AtLocation $ toId loc)
        narrate $ Flip self.id GameSource (toTarget card)
