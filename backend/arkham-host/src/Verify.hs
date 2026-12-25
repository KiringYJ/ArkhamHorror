-- The rehearsal exercises the public game API on a disposable Compose project.
module Verify (exercise, checkDeck) where

import Common (problem, token)
import Control.Concurrent (threadDelay)
import Control.Exception (catch)
import Control.Monad (forM, forM_, replicateM, unless, void, when)
import Data.Aeson (FromJSON, Key, Value (..), decode, decodeFileStrict, encode, object, withObject, (.:), (.=))
import Data.Aeson.Types (parseMaybe)
import Data.ByteString.Char8 qualified as B
import Data.ByteString.Lazy qualified as L
import Data.Char (isDigit, isHexDigit)
import Data.List (nub, stripPrefix)
import Data.Map.Strict qualified as Map
import Data.Maybe (fromMaybe)
import Data.UUID qualified as UUID
import Network.HTTP.Client qualified as HTTP
import Network.HTTP.Types (Method, statusCode, urlEncode)
import Network.WebSockets qualified as WS
import System.FilePath ((</>))
import System.Timeout (timeout)
import Text.Read (readMaybe)

field :: FromJSON a => Key -> Value -> IO a
field key value = maybe (problem "測試服務回傳的資料不完整。") pure $
  parseMaybe (withObject "response" (.: key)) value

identifier :: Value -> IO String
identifier value = do
  raw <- field "id" value
  maybe (problem "測試服務回傳的識別碼無效。") (pure . UUID.toString) (UUID.fromString raw)

-- Core deck files use 01001 while API responses may use c01001.
-- Normalize only for comparison and reject collisions after normalization.
coreCode :: String -> IO String
coreCode raw = do
  let code = fromMaybe raw (stripPrefix "c" raw)
  unless (length code == 5 && all isDigit code) $ problem "核心牌組卡號格式有誤。"
  pure code

coreSlots :: Value -> IO (Map.Map String Int)
coreSlots deck = do
  slots <- field "slots" deck
  pairs <- forM (Map.toList slots) $ \(raw, count) -> do
    code <- coreCode raw
    when (count < 1) $ problem "牌組張數有誤。"
    pure (code, count)
  let result = Map.fromList pairs
  when (Map.null result || Map.size result /= length pairs) $ problem "牌組卡號重複或清單為空。"
  pure result

checkDeck :: Value -> Value -> String -> Maybe String -> IO String
checkDeck item deck stage savedId = do
  stored <- field "list" item
  expected <- field "investigator_code" deck >>= coreCode
  actual <- field "investigator_code" stored >>= coreCode
  unless (actual == expected) $
    problem (stage ++ "調查員代碼不符。預期 " ++ expected ++ "，實際 " ++ actual ++ "。")
  original <- coreSlots deck
  saved <- coreSlots stored
  unless (original == saved) $ problem (stage ++ "調查員 " ++ expected ++ " 的牌組卡號或張數不符。")
  deckId <- identifier item
  forM_ savedId $ \previous -> unless (previous == deckId) $ problem (stage ++ "牌組識別碼已改變。")
  pure deckId

call :: HTTP.Manager -> Int -> Method -> String -> Maybe Value -> String -> IO Value
call manager port method path payload auth = do
  let request = HTTP.defaultRequest
        { HTTP.host = "127.0.0.1", HTTP.port = port, HTTP.method = method
        , HTTP.path = B.pack ("/api/v1/" ++ path)
        , HTTP.requestHeaders = [("Accept", "application/json"), ("Cache-Control", "no-cache")]
            ++ [("Authorization", B.pack ("Token " ++ auth)) | not (null auth)]
            ++ [("Content-Type", "application/json") | Just _ <- [payload]]
        , HTTP.requestBody = HTTP.RequestBodyLBS (maybe L.empty encode payload)
        , HTTP.responseTimeout = HTTP.responseTimeoutMicro 45000000
        , HTTP.redirectCount = 0
        }
  response <- HTTP.httpLbs request manager `catch` \(_ :: HTTP.HttpException) ->
    problem "遊戲服務暫時無法回應，請檢查 Docker。"
  let status = statusCode (HTTP.responseStatus response)
      bytes = HTTP.responseBody response
  unless (status >= 200 && status < 300) $
    problem ("遊戲服務在 " ++ path ++ " 回傳 HTTP " ++ show status ++ "。")
  if L.null bytes then pure Null else maybe (problem "遊戲服務回傳的資料格式有誤。") pure (decode bytes)

room :: Value
room = object
  [ "deckIds" .= replicate 4 Null, "playerCount" .= (3 :: Int)
  , "campaignId" .= String "01", "scenarioId" .= Null, "difficulty" .= String "Standard"
  , "campaignName" .= String "Room check", "multiplayerVariant" .= String "WithFriends"
  , "includeTarotReadings" .= False, "options" .= ([] :: [Value]), "ultimatumsAndBoons" .= ([] :: [Value])
  , "achievementsEnabled" .= False, "allowSpectators" .= False
  ]

gameState :: Value -> IO String
gameState game = field "gameState" game >>= field "tag"

-- Keep all three upgraded connections open during the second seat check.
withSockets :: Int -> String -> [String] -> IO a -> IO a
withSockets port path tokens action = do
  let open auth next =
        let resource = "/api/v1/" ++ path ++ "?token=" ++ B.unpack (urlEncode True (B.pack auth))
            origin = B.pack ("http://127.0.0.1:" ++ show port)
        in WS.runClientWith "127.0.0.1" port resource WS.defaultConnectionOptions [("Origin", origin)] (const next)
  result <- timeout 60000000 (foldr open action tokens)
    `catch` \(_ :: WS.HandshakeException) -> problem "WebSocket 交握失敗。"
  maybe (problem "WebSocket 連線測試逾時。") pure result

-- The supplied operation backs up the trial database and restores into a
-- different database. Never register trial accounts against a live project.
exercise :: (String -> IO ()) -> FilePath -> String -> String -> IO () -> IO String
exercise note app url project restore = do
  case stripPrefix "ahtest" project of
    Just suffix | length suffix == 12 && all isHexDigit suffix -> pure ()
    _ -> problem "限用獨立測試服務。"
  port <- case stripPrefix "http://127.0.0.1:" url >>= readMaybe of
    Just p | p >= 1024 && p <= 65535 -> pure p
    _ -> problem "限用本機測試服務。"
  manager <- HTTP.newManager (HTTP.managerSetProxy HTTP.noProxy HTTP.defaultManagerSettings)
  let rpc = call manager port
      get path = rpc "GET" path Nothing
      registerAndSignIn = do
        user <- ("trial" ++) <$> token 5
        password <- token 16
        let email = user ++ "@example.com"
            checkIdentity auth = do
              identity <- get "whoami" auth
              actualEmail <- field "email" identity
              actualUser <- field "username" identity
              unless (actualEmail == email && actualUser == user) $
                problem "測試帳號的身分與預期不符。"
        registered <- rpc "POST" "register" (Just (object
          ["username" .= user, "email" .= email, "password" .= password])) ""
        registrationToken <- field "token" registered
        when (null registrationToken) $ problem "註冊未回傳測試帳號的登入憑證。"
        checkIdentity registrationToken
        authenticated <- rpc "POST" "authenticate" (Just (object
          ["email" .= email, "password" .= password])) ""
        auth <- field "token" authenticated
        when (null auth) $ problem "密碼登入未回傳測試帳號的登入憑證。"
        checkIdentity auth
        pure auth
  note "測試 1／6　建立三組臨時帳號並以密碼登入。"
  owner <- registerAndSignIn
  guests <- replicateM 2 registerAndSignIn
  let tokens = owner : guests
  note "測試 2／6　建立三人房間，讓兩位玩家分別加入。"
  game <- rpc "POST" "arkham/games" (Just room) owner
  gid <- identifier game
  state <- gameState game
  unless (state == "IsPending") $ problem "測試房間沒有進入等待狀態。"
  let path = "arkham/games/" ++ gid
      readSeats = do
        seats <- forM tokens $ \auth -> do
          data' <- get path auth
          current <- field "game" data'
          actual <- identifier current
          seat <- field "playerId" data' :: IO String
          tag <- gameState current
          when (actual /= gid || null seat || tag == "IsPending") $ problem "三人房的座位或等待狀態有誤。"
          pure seat
        unless (length (nub seats) == 3) $ problem "三位測試玩家沒有各自的座位。"
        pure seats
  forM_ guests $ \auth -> forM_ ["GET", "PUT"] $ \method -> do
    joined <- rpc method (path ++ "/join") Nothing auth >>= identifier
    unless (joined == gid) $ problem "測試玩家未能加入同一桌。"
  seats <- readSeats
  note "測試 3／6　同時檢查三個玩家的 WebSocket 交握。"
  connected <- withSockets port path tokens readSeats
  unless (connected == seats) $ problem "連線後玩家座位改變。"

  note "測試 4／6　各自驗證並儲存一副核心試玩牌組。"
  decks <- forM (zip tokens ["roland", "daisy", "wendy"]) $ \(auth, name) -> do
    deck <- decodeFileStrict (app </> "native" </> "try-decks" </> name ++ ".json")
      >>= maybe (problem "無法讀取試玩牌組。") pure
    void (rpc "POST" "arkham/decks/validate" (Just deck) auth)
    sourceId <- field "id" deck :: IO Value
    deckName <- field "name" deck :: IO String
    item <- rpc "POST" "arkham/decks" (Just (object
      [ "deckId" .= sourceId, "deckName" .= deckName, "deckList" .= deck
      , "deckUrl" .= Null, "deckOverlay" .= Null ])) auth
    deckId <- checkDeck item deck "匯入後" Nothing
    pure (deckId, deck)
  unless (length (nub (map fst decks)) == 3) $ problem "三位玩家取得重複的牌組識別碼。"
  note "測試 5／6　三人選取牌組，檢查核心戰役是否開始。"
  let step = get (path ++ "/step") owner >>= field "step" :: IO Int
      active = (== "IsActive") <$> (get path owner >>= field "game" >>= gameState)
  initial <- step
  forM_ (zip3 tokens seats decks) $ \(auth, seat, (deckId, _)) ->
    void (rpc "PUT" path (Just (object
      ["tag" .= String "DeckAnswer", "playerId" .= seat, "deckId" .= deckId, "overlay" .= Null])) auth)
  let waitForStart :: Int -> IO ()
      waitForStart 0 = problem "座位和牌組已建立，但沒有確認核心戰役開始。請查看遊戲服務紀錄。"
      waitForStart remaining = do
        progress <- step
        started <- active
        unless (progress > initial && started) $ threadDelay 500000 >> waitForStart (remaining - 1)
  waitForStart 20
  saved <- step
  note "測試 6／6　備份並還原，核對三副牌組、座位與戰役進度。"
  restore
  restored <- readSeats
  unless (restored == seats) $ problem "切換到還原備份後，三位玩家的座位不符。"
  started <- active
  progress <- step
  unless (started && progress == saved) $ problem "還原後的戰役狀態或進度有異。"
  forM_ (zip tokens decks) $ \(auth, (deckId, deck)) -> do
    item <- get ("arkham/decks/" ++ deckId) auth
    void (checkDeck item deck "還原後" (Just deckId))
  pure "本機三人自測通過。已檢查註冊、密碼登入、入座、WebSocket、匯入牌組與開始核心戰役。還原後三個座位、調查員、牌組內容及進度相符。"
