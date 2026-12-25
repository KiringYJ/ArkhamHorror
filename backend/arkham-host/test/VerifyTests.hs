module VerifyTests (runTests) where

import Common (Problem)
import Control.Exception (try)
import Control.Monad (unless, void)
import Data.Aeson
import Data.Aeson.KeyMap qualified as KM
import Data.ByteString.Char8 qualified as B
import Data.IORef
import Data.List (isInfixOf)
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.Text qualified as T
import Data.UUID qualified as UUID
import Data.UUID.V4 qualified as UUID
import Network.HTTP.Types (status200, status404)
import Network.Wai qualified as Wai
import Network.Wai.Handler.Warp (testWithApplication)
import Network.Wai.Handler.WebSockets (websocketsOr)
import Network.WebSockets qualified as WS
import Verify

assert :: Bool -> String -> IO ()
assert ok message = unless ok (fail message)

rejected :: IO a -> IO ()
rejected action = do
  result <- try (void action) :: IO (Either Problem ())
  case result of
    Left _ -> pure ()
    Right () -> fail "Expected rejection"

runTests :: IO ()
runTests = do
  rejected (exercise (const (pure ())) "app" "http://127.0.0.1:3000" "ahroom0123456789ab" (pure ()))
  rejected (exercise (const (pure ())) "app" "http://example.com:3000" "ahtest0123456789ab" (pure ()))
  key <- UUID.toString <$> UUID.nextRandom
  let deck code slots = object ["investigator_code" .= (code :: Value), "slots" .= (slots :: Value)]
      original = deck "01001" (object ["01016" .= Number 2, "c01018" .= Number 1])
      apiSlots = object ["c01016" .= Number 2, "c01018" .= Number 1]
      stored d = object ["id" .= key, "list" .= d]
      check d = checkDeck (stored d) original "after restore" (Just key)
  mapM_ (\d -> check d >>= \result -> assert (result == key) "Wrong deck ID")
    [original, deck "c01001" apiSlots]
  mapM_ (\code -> rejected (check (deck code apiSlots)))
    [Null, Number 1001, "0101", "c1001", "cc01001", "01001b", "01001 ", "C01001", "０１００１", "c01002"]
  mapM_ (\slots -> rejected (check (deck "c01001" slots)))
    [ Null, object [], object ["01016" .= Number 2]
    , object ["c01016" .= Number 1, "c01018" .= Number 1]
    , object ["01016" .= Number 2, "01018" .= True]
    , object ["c01016" .= Number 2, "01016" .= Number 2, "01018" .= Number 1]
    , object ["c01016" .= Number 2, "01019" .= Number 1] ]
  rejected (checkDeck (stored original) original "after restore" (Just "different"))
  mapM_ (\item -> rejected (checkDeck item original "after import" Nothing))
    [Null, object [], object ["list" .= Null], object ["list" .= original]]
  protocol

-- Only model the wire responses used by the rehearsal. Exercise actual
-- HTTP and WebSocket requests without starting Docker or touching player data.
protocol :: IO ()
protocol = do
  gid <- UUID.toText <$> UUID.nextRandom
  accounts <- newIORef Map.empty
  identities <- newIORef Map.empty
  authenticated <- newIORef Set.empty
  identityChecks <- newIORef Set.empty
  chosen <- newIORef Set.empty
  decks <- newIORef Map.empty
  reloaded <- newIORef Set.empty
  sockets <- newIORef (0 :: Int)
  restored <- newIORef False
  let socket pending = do
        connection <- WS.acceptRequest pending
        atomicModifyIORef' sockets (\n -> (n + 1, ()))
        void (try (WS.receiveDataMessage connection) :: IO (Either WS.ConnectionException WS.DataMessage))
      web req respond = do
        let reply = respond . Wai.responseLBS status200 [] . encode
            player = String . T.pack . B.unpack . B.drop 6 <$> lookup "Authorization" (Wai.requestHeaders req)
            state tag = object ["id" .= gid, "gameState" .= object ["tag" .= (tag :: String)]]
        body <- decode <$> Wai.strictRequestBody req
        count <- Set.size <$> readIORef chosen
        let game = ["api", "v1", "arkham", "games", gid]
        case (Wai.requestMethod req, Wai.pathInfo req, body) of
          ("POST", ["api", "v1", "register"], Just (Object fields)) -> do
            Just email <- pure (KM.lookup "email" fields)
            Just user <- pure (KM.lookup "username" fields)
            Just password <- pure (KM.lookup "password" fields)
            modifyIORef' accounts (Map.insert email (user, password))
            auth <- String . UUID.toText <$> UUID.nextRandom
            modifyIORef' identities (Map.insert auth (email, user))
            reply (object ["token" .= auth])
          ("POST", ["api", "v1", "authenticate"], Just (Object fields)) -> do
            assert (player == Nothing) "Password login sent an authorization token"
            Just email <- pure (KM.lookup "email" fields)
            Just password <- pure (KM.lookup "password" fields)
            registered <- readIORef accounts
            Just (user, expected) <- pure (Map.lookup email registered)
            assert (password == expected) "Password login did not use the registration password"
            auth <- String . UUID.toText <$> UUID.nextRandom
            modifyIORef' identities (Map.insert auth (email, user))
            modifyIORef' authenticated (Set.insert (Just auth))
            reply (object ["token" .= auth])
          ("GET", ["api", "v1", "whoami"], _) -> do
            Just auth <- pure player
            issued <- readIORef identities
            Just (email, user) <- pure (Map.lookup auth issued)
            modifyIORef' identityChecks (Set.insert auth)
            reply (object ["email" .= email, "username" .= user])
          ("POST", ["api", "v1", "arkham", "games"], Just (Object fields)) -> do
            assert (KM.lookup "playerCount" fields == Just (Number 3)
              && KM.lookup "multiplayerVariant" fields == Just "WithFriends") "Wrong room options"
            reply (state "IsPending")
          (_, path, _) | path == game ++ ["join"] -> reply (object ["id" .= gid])
          ("GET", path, _) | path == game ++ ["step"] -> reply (object ["step" .= count])
          ("GET", path, _) | path == game ->
            reply (object ["playerId" .= player, "game" .= state (if count == 3 then "IsActive" else "IsChooseDecks")])
          ("POST", ["api", "v1", "arkham", "decks", "validate"], Just (Object fields)) -> do
            Just (Object slots) <- pure (KM.lookup "slots" fields)
            assert (KM.size slots == 18 && sum [n | Number n <- KM.elems slots] == 33) "Bad deck"
            reply Null
          ("POST", ["api", "v1", "arkham", "decks"], Just (Object fields)) -> do
            key <- UUID.toText <$> UUID.nextRandom
            Just deck <- pure (KM.lookup "deckList" fields)
            let saved = object ["id" .= key, "list" .= deck]
            modifyIORef' decks (Map.insert key saved)
            reply saved
          ("PUT", path, Just (Object fields)) | path == game -> do
            Just (String key) <- pure (KM.lookup "deckId" fields)
            exists <- Map.member key <$> readIORef decks
            assert (exists && KM.lookup "tag" fields == Just "DeckAnswer"
              && KM.lookup "playerId" fields == player) "Bad seat or deck selection"
            modifyIORef' chosen (Set.insert player)
            reply Null
          ("GET", ["api", "v1", "arkham", "decks", key], _) -> do
            readIORef restored >>= flip assert "Deck read before restore"
            modifyIORef' reloaded (Set.insert key)
            saved <- readIORef decks
            reply (saved Map.! key)
          _ -> respond (Wai.responseLBS status404 [] "")
      restore = do
        done <- atomicModifyIORef' restored (\old -> (True, old))
        assert (not done) "Repeated restore"
        seats <- readIORef chosen
        assert (Set.size seats == 3) "Expected three distinct players"
  testWithApplication (pure (websocketsOr WS.defaultConnectionOptions socket web)) $ \port -> do
    result <- exercise (const (pure ())) "app" ("http://127.0.0.1:" ++ show port) "ahtest0123456789ab" restore
    assert ("通過" `isInfixOf` result) "Rehearsal failed"
    registered <- readIORef accounts
    issued <- readIORef identities
    logins <- readIORef authenticated
    checked <- readIORef identityChecks
    seats <- readIORef chosen
    assert (Map.size registered == 3 && Set.size logins == 3) "Expected three registrations and three password logins"
    assert (Set.size checked == 6 && checked == Map.keysSet issued) "Expected an identity check for each issued token"
    assert (seats == logins) "Expected seats to use password login tokens"
    n <- readIORef sockets
    assert (n == 3) "Expected three WebSocket connections"
    saved <- readIORef decks
    loaded <- readIORef reloaded
    assert (Map.size saved == 3 && loaded == Map.keysSet saved) "Expected three restored decks"
