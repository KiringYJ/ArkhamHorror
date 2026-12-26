{-# LANGUAGE QuasiQuotes #-}
{-# LANGUAGE TemplateHaskell #-}
{-# LANGUAGE UndecidableInstances #-}

module Entity.Arkham.Deck (
  module Entity.Arkham.Deck,
) where

import Arkham.Decklist
import Data.Time.Clock (UTCTime)
import Data.UUID
import Database.Persist.Postgresql.JSON ()
import Database.Persist.TH
import Entity.Arkham.ArkhamDBDecklist ()
import Entity.User
import Json
import Orphans ()
import Relude

{- | @lastUsedAt@ is when the deck was last taken into a game -- see
'Entity.Answer.touchDeck'. Null for a deck that has never been played.
-}
share
  [mkPersist sqlSettings]
  [persistLowerCase|
ArkhamDeck sql=arkham_decks
  Id UUID default=uuid_generate_v4()
  userId UserId OnDeleteCascade
  url Text Maybe
  name Text
  investigatorName Text
  list ArkhamDBDecklist
  lastUsedAt UTCTime Maybe
  deriving Generic Show
|]

instance ToJSON ArkhamDeck where
  toJSON = genericToJSON $ aesonOptions $ Just "arkhamDeck"
