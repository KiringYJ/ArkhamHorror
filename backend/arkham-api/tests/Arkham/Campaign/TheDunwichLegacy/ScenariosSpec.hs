{-# LANGUAGE ImplicitParams #-}

module Arkham.Campaign.TheDunwichLegacy.ScenariosSpec (spec) where

import Arkham.Helpers.Narrative (Flavor, narrativeResolution)
import Arkham.I18n qualified as I18n
import Arkham.Message qualified as Msg
import Arkham.Message.Lifted.Base qualified as Lifted
import Arkham.Narrative.OlausWormius.TheDunwichLegacy qualified as Olaus
import Arkham.Queue (QueueT)
import Arkham.Scenario.SpecHelpers
import Data.Aeson qualified as Aeson
import Data.Map.Strict qualified as Map
import TestImport

-- Inspect the actual Read prompt. The guide and the Express use a plain
-- paragraph, whereas the House and Sentinel Hill style their consequences.
checkResolutionXp
  :: Text
  -> Text
  -> Text
  -> (I18n.HasI18n => Flavor (QueueT Msg.Message TestAppT))
  -> TestAppT ()
checkResolutionXp scenarioName resolutionKey paragraph override = do
  let prefix = "theDunwichLegacy." <> scenarioName <> ".resolutions"
  prompts <- Lifted.capture $ I18n.withI18n $ I18n.scope prefix $
    narrativeResolution resolutionKey (pure override) (pure 4)
  let
    lookupXp = \case
      Msg.ModifyEntry _ inner -> lookupXp inner
      Msg.CompositeEntry entries -> concatMap lookupXp entries
      Msg.I18nEntry key vars | key == prefix <> "." <> resolutionKey <> "." <> paragraph ->
        [Map.lookup "xp" vars]
      _ -> []
    awarded =
      [ amount
      | Msg.AskMap questions <- prompts
      , Msg.Read (Msg.FlavorText _ entries) _ _ <- Map.elems questions
      , amount <- concatMap lookupXp entries
      ]
  liftIO $ awarded `shouldBe` [Just (Aeson.toJSON (4 :: Int))]

spec :: Spec
spec = describe "The Dunwich Legacy" do
  context "resolution experience" do
    it "passes the award to the campaign guide" . gameTest $ \_ ->
      checkResolutionXp "theEssexCountyExpress" "resolution1" "body" Nothing
    it "passes the award to the Olaus Wormius resolution paragraphs" . gameTest $ \_ -> do
      checkResolutionXp "theEssexCountyExpress" "resolution1" "body" (Just Olaus.theEssexCountyExpressResolution1)
      checkResolutionXp "theHouseAlwaysWins" "resolution3" "consequences" (Just Olaus.theHouseAlwaysWinsResolution3)
      checkResolutionXp "whereDoomAwaits" "resolution1" "consequences" (Just Olaus.whereDoomAwaitsResolution1)
  context "Extracurricular Activity" $ encounterDeckCountIs "02041" 32
  context "The House Always Wins" $ encounterDeckCountIs "02062" 19
  context "The Miskatonic Museum" $ encounterDeckCountIs "02118" 34
  context "The Essex Country Express" $ encounterDeckCountIs "02159" 35
  context "Blood on the Altar" $ encounterDeckCountIs "02195" 26 -- 3 are removed during setup
  context "Undimensioned and Unseen" $ encounterDeckCountIs "02236" 33
  context "Where Doom Awaits" $ encounterDeckCountIs "02274" 44
  context "Lost in Time and Space" $ encounterDeckCountIs "02311" 42
