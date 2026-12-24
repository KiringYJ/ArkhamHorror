module Arkham.Replay.TooltipSpec (spec) where

import Arkham.Ability.Types qualified as Ability
import Arkham.Act (lookupAct)
import Arkham.Act.Cards (allActCards)
import Arkham.Asset (allAssets)
import Arkham.Asset.Cards qualified as Assets
import Arkham.Asset.Types (AssetAttrs (assetController, assetCustomizations, assetPlacement))
import Arkham.CampaignLogKey (recorded, toCampaignLogKey)
import Arkham.Campaigns.EdgeOfTheEarth.Seal (Seal (..), SealKind (SealA))
import Arkham.Campaigns.ThePathToCarcosa.Key (ThePathToCarcosaKey (VIPsInterviewed))
import Arkham.Difficulty (Difficulty (Easy))
import Arkham.Effect qualified as Effect
import Arkham.Enemy.CardDefs.TheCircleUndone.TrappedSpirits qualified as Enemies
import Arkham.Enemy.CardDefs.TheDunwichLegacy.BloodOnTheAltar qualified as Enemies
import Arkham.Enemy.Types (EnemyAttrs (enemyPlacement, enemyTokens))
import Arkham.Event.Cards qualified as Events
import Arkham.Event.Types (EventAttrs (eventPlacement))
import Arkham.Homebrew.TheStrangeCaseOfDrJekyllAndMrHyde.CardDefs.Investigators qualified as Jekyll
import Arkham.Homebrew.TheStrangeCaseOfDrJekyllAndMrHyde.CardDefs.Stories qualified as Stories
import Arkham.Homebrew.TheSymphonyOfErichZann.CardDefs.Enemies qualified as Enemies
import Arkham.Key qualified as Key
import Arkham.Location.Base (
  LocationAttrs (locationCardsUnderneath, locationKeys, locationLabel, locationRevealed),
 )
import Arkham.Location.CardDefs.TheDunwichLegacy.ExtracurricularActivity qualified as Locations
import Arkham.Message qualified as Msg
import Arkham.Placement
import Arkham.Scenario.Scenarios.ThePathToCarcosa.BlackStarsRise (blackStarsRise)
import Arkham.Story (lookupStory)
import Arkham.Token qualified as Token
import Arkham.Treachery qualified as Treachery
import Arkham.Treachery.Types (TreacheryAttrs (treacheryPlacement))
import Arkham.Zone qualified as Zone
import Data.IntMap.Strict qualified as IntMap
import Data.Map.Strict qualified as Map
import Data.Text qualified as Text
import TestImport.New

-- Keep the whole production Ability, including the source card and the variables
-- already encoded in its tooltip. Literal tooltips are not localization requests.
traceAbilities :: [Ability.Ability] -> TestAppT ()
traceAbilities abilities = do
  let localized = filter (maybe False (Text.isPrefixOf "$") . Ability.abilityTooltip) abilities
  localized `shouldSatisfy` notNull
  traverse_ traceI18n localized

-- Build the effects requested by the production handler before later messages
-- drain the queue or disable them, then inspect their granted abilities.
traceGrantedAbility :: RunMessage a => a -> Message -> TestAppT ()
traceGrantedAbility subject input = do
  queued <- dispatchReplay subject input
  effects <- traverse Effect.createEffect [builder | Msg.CreateEffect builder <- queued]
  traceAbilities $ concatMap (getAbilities . snd) effects

spec :: Spec
spec = describe "Ability tooltip replay" do
  -- Builders include homebrew and alternate printings. The cards are inspected
  -- independently, never all placed in the same game or asked to pay their costs.
  it "builds both faces of locations and the populated Alchemy Labs" . gameTest $ \_ -> do
    lid <- getRandom
    -- Beyond Dreams assigns a compass position before revealing a Forsaken
    -- Tower. Its ability uses that position to select the matching treachery.
    let
      placed code =
        let loc = lookupLocation code lid nullCardId
         in if code `elem` ["06300", "06301", "06302", "06303", "06304", "06305"]
              then overAttrs (\a -> a {locationLabel = "northTower"}) loc
              else loc
      locations = map placed (Map.keys allLocations)
    for_ [False, True] \revealed -> do
      let showSide = overAttrs (\a -> a {locationRevealed = revealed})
      traceAbilities $ concatMap (getAbilities . showSide) locations
    concoction <- genCard Assets.alchemicalConcoction
    labs <- testLocationWithDef Locations.alchemyLabs \a ->
      a {locationRevealed = True, locationCardsUnderneath = [concoction]}
    traceAbilities $ getAbilities labs

  it "builds active acts, agendas, the bonded story and investigator" . gameTest $ \_ -> do
    traceAbilities $ concat
      [ getAbilities act'
      | code <- Map.keys allActCards
      , Right act' <- [lookupAct (ActId code) 1 nullCardId]
      ]
    traceAbilities $ concat
      [ getAbilities (lookupAgenda (AgendaId code) 1 nullCardId)
      | code <- Map.keys allAgendas
      ]
    let storyId = StoryId $ toCardCode Stories.adaptedFormula
    traceAbilities $ getAbilities $ lookupStory storyId Nothing nullCardId
    otherHalf <- testInvestigator Jekyll.yourOtherHalf
    traceAbilities $ getAbilities otherHalf

  it "offers seal exchanges and the revealed location's keys" . gameTest $ \self -> do
    let seal = Seal SealA True (Just self.id)
    traceAbilities $ getAbilities $ overAttrs (\a -> a {investigatorSeals = singleton seal}) self
    tokens <- traverse createChaosToken allChaosTokenFaces
    let colors =
          [ Key.RedKey, Key.BlueKey, Key.GreenKey, Key.YellowKey
          , Key.PurpleKey, Key.BlackKey, Key.WhiteKey, Key.UnrevealedKey Key.RedKey
          ]
    location <- testLocationWith \a ->
      a {locationRevealed = True, locationKeys = setFromList (colors <> map Key.TokenKey tokens)}
    traceAbilities $ getAbilities location

  it "offers enemy abilities on location, attached, and after paying Isabel" . gameTest $ \_ -> do
    lid <- getRandom
    eid <- getRandom
    traceAbilities $ concat
      [ getAbilities $ overAttrs (\a -> a {enemyPlacement = AtLocation lid}) enemy
      | code <- Map.keys allEnemies
      , let enemy = lookupEnemy code eid nullCardId
      ]
    wraith <- testEnemyWithDef Enemies.wraith \a -> a {enemyPlacement = AttachedToLocation lid}
    traceAbilities $ getAbilities wraith
    isabel <- testEnemyWithDef Enemies.isabelLaFratta \a ->
      a
        { enemyPlacement = AtLocation lid
        , enemyTokens = mapFromList [(Token.Clue, 1), (Token.Resource, 1)]
        }
    traceAbilities $ getAbilities isabel

  it "builds threat-area and attached treachery abilities" . gameTest $ \self -> do
    tid <- getRandom
    lid <- getRandom
    aid <- getRandom
    for_ [InThreatArea self.id, AttachedToLocation lid, AttachedToAsset aid Nothing] \place ->
      traceAbilities $ concat
        [ getAbilities $ overAttrs (\a -> a {treacheryPlacement = place}) treachery'
        | code <- Map.keys Treachery.allTreacheries
        , let treachery' = Treachery.lookupTreachery code self.id tid nullCardId
        ]

  it "builds controlled assets and actions on attached assets and events" . gameTest $ \self -> do
    aid <- getRandom
    lid <- getRandom
    eid <- getRandom
    let inPlay a = a {assetController = Just self.id, assetPlacement = InPlayArea self.id}
    traceAbilities $ concat
      [ getAbilities $ overAttrs inPlay (lookupAsset code aid (Just self.id) nullCardId)
      | code <- Map.keys allAssets
      ]
    let attachedAssets =
          [(Assets.hatchet1, AttachedToEnemy eid), (Assets.pitchfork, AttachedToLocation lid)]
    for_ attachedAssets \(def, place) -> do
      attached <- buildAsset def (Just self)
      traceAbilities $ getAbilities $ overAttrs (\a -> a {assetPlacement = place}) attached
    let attachedEvents =
          [(Events.shortcut2, AttachedToLocation lid), (Events.transmogrify, AttachedToEnemy eid)]
    for_ attachedEvents \(def, place) -> do
      attached <- buildEvent def self
      traceAbilities $ getAbilities $ overAttrs (\a -> a {eventPlacement = place}) attached

  it "builds Empirical Hypothesis upgrades and all six trigger effects" . gameTest $ \self -> do
    -- Separate sheets for the three upgraded abilities and the four additional
    -- criteria. Each stays within the customization budget.
    let hypothesis sheet =
          testAssetWithDef
            Assets.empiricalHypothesis
            ( \a ->
                a
                  { assetController = Just self.id
                  , assetPlacement = InPlayArea self.id
                  , assetCustomizations = IntMap.fromList sheet
                  }
            )
            self
    upgraded <- hypothesis [(5, (2, [])), (6, (3, [])), (7, (4, []))]
    traceAbilities $ getAbilities upgraded
    criteria <- hypothesis [(i, (1, [])) | i <- [0 .. 3]]
    for_ [1 .. 6] \n -> do
      traceGrantedAbility criteria (Msg.HandleAbilityOption self.id (toSource criteria) n)

  it "offers Third Time's a Charm during the targeted test" . gameTest $ \self -> do
    event <- buildEvent Events.thirdTimesACharm2 self
    setChaosTokens [Zero]
    sid <- getRandom
    runSkillTest sid self #willpower 1
    traceGrantedAbility event
      $ Msg.InvestigatorPlayEvent self.id (toId event) Nothing [] Zone.FromHand

  it "offers the jam-clearing action after an automatic failure" . gameTest $ \self -> do
    rifle <- self `putAssetIntoPlay` Assets.oldHuntingRifle3
    location <- testLocation
    enemy <- testEnemy
    self `moveTo` location
    enemy `spawnAt` location
    setChaosTokens [AutoFail]
    [attack] <- rifle.abilities
    self `useAbility` attack
    chooseTarget enemy
    startSkillTest
    traceAbilities =<< rifle.abilities

  it "captures the deferred Servant of Many Mouths ability" . gameTest $ \self -> do
    servant <- testEnemyWithDef Enemies.servantOfManyMouths id
    traceGrantedAbility servant (Msg.UseCardAbility self.id (toSource servant) 1 [] NoPayment)

  it "grants Ashleigh's information after interviewing her" . scenarioTest "03274" $ \_ -> do
    run $ Msg.RecordSetInsert
      (toCampaignLogKey VIPsInterviewed) [recorded $ toCardCode Assets.ashleighClarke]
    traceGrantedAbility (blackStarsRise Easy) Msg.PreScenarioSetup
