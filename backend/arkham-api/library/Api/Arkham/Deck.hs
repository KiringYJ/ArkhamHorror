module Api.Arkham.Deck (
  deckFromCreateRequest,
  DeckError (..),
  toDeckErrors,
  validateDeckUpgrade,
) where

import Api.Arkham.Types.Deck (CreateDeckRequest (..))
import Arkham.Card.CardCode (CardCode, HasCardCode (toCardCode))
import Arkham.ArkhamDB.Service (ArkhamDBError (..))
import Arkham.Decklist (ArkhamDBDecklist (..), extraDeckEntries)
import Arkham.Investigator (isKnownInvestigator)
import Arkham.PlayerCard (allPlayerCards)
import Data.Aeson
import Data.Map.Strict qualified as Map
import Entity.Arkham.Deck (ArkhamDeck (..))
import Entity.User (UserId)
import Relude

deckFromCreateRequest :: UserId -> CreateDeckRequest -> ArkhamDeck
deckFromCreateRequest userId CreateDeckRequest {deckName, deckUrl, deckList} =
  ArkhamDeck
    { arkhamDeckUserId = userId
    , arkhamDeckUrl = deckUrl
    , arkhamDeckInvestigatorName = investigator_name deckList
    , arkhamDeckName = deckName
    , arkhamDeckList = deckList
    , arkhamDeckLastUsedAt = Nothing
    }

newtype DeckError = UnimplementedCard CardCode
  deriving stock (Show, Eq, Generic)

instance ToJSON DeckError where
  toJSON = genericToJSON $ defaultOptions {tagSingleConstructors = True}

toDeckErrors :: ArkhamDBDecklist -> [DeckError]
toDeckErrors decklist =
  [UnimplementedCard (toCardCode decklist.investigator) | not (isKnownInvestigator decklist.investigator)]
    <> [UnimplementedCard code | code <- Map.keys cards, Map.notMember code allPlayerCards]
 where
  cards = Map.union decklist.slots $ Map.fromList [(code, n) | (code, n) <- extraDeckEntries decklist, n > 0]

validateDeckUpgrade :: ArkhamDBDecklist -> Either ArkhamDBError ()
validateDeckUpgrade deck =
  unless (null $ toDeckErrors deck) $
    Left $ ArkhamDBError "validationFailed" "Deck contains unsupported cards"
