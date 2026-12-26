module Arkham.ArkhamDB.Identity where

import Arkham.Card.CardCode (unCardCode)
import Arkham.Id (InvestigatorId (..))
import Data.Aeson (Value, toJSON, parseJSON)
import Data.Aeson.Types (parseMaybe)
import Data.Map.Strict qualified as Map
import Relude

campaignDeckIdentityKey :: InvestigatorId -> Text
campaignDeckIdentityKey iid = "ahn_write_back_identity/" <> unCardCode (unInvestigatorId iid)

-- This is write-back identity only: gameplay keeps its own live id until reset.
-- Null marks an unknown/colliding origin; never guess a new XP lineage.
moveCampaignDeckIdentity :: InvestigatorId -> InvestigatorId -> [InvestigatorId] -> Map Text Value -> Map Text Value
moveCampaignDeckIdentity source target occupied store =
  let origin = do
        guard $ source `elem` occupied && (source == target || target `notElem` occupied)
        case Map.lookup (campaignDeckIdentityKey source) store of
          Nothing -> Just source
          Just value -> parseMaybe parseJSON value
  in Map.insert (campaignDeckIdentityKey target) (toJSON origin) $
    Map.delete (campaignDeckIdentityKey source) store
