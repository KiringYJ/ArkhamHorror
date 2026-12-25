module Controller where

import Common
import Control.Concurrent
import Control.Exception
import Control.Monad
import Data.Aeson
import qualified Data.ByteArray as BA
import qualified Data.ByteString as B
import qualified Data.ByteString.Lazy as L
import Data.IORef
import Data.Maybe (fromMaybe, isNothing)
import Data.Time
import Network.HTTP.Types hiding (Status)
import Network.Wai
import qualified Stack as S
import System.FilePath
import System.Info (os)
import System.Process
import qualified Tunnel as T

data Action = Action String String
instance FromJSON Action where
  parseJSON = withObject "action" $ \o -> Action <$> o .: "action" <*> o .:? "value" .!= ""

data Status = Status
  { up :: Bool, busy :: String, failure :: String, tested :: String
  , needsBuild :: Bool, ghcrAuth :: Bool, misses :: Int, generation :: Int }

data Room = Room
  { stack :: S.Stack, tunnel :: T.Tunnel, root :: FilePath
  , status :: MVar Status, events :: IORef [(String,String)], done :: MVar () }

newRoom :: FilePath -> FilePath -> IO Room
newRoom app home = do
  logRef <- newIORef []
  s <- S.openStack app home (note logRef)
  running <- S.reconnect s
  Room s <$> T.newTunnel <*> pure home
    <*> newMVar (Status running "" "" "" False False 0 0) <*> pure logRef <*> newEmptyMVar

note :: IORef [(String,String)] -> String -> IO ()
note ref msg = do
  stamp <- formatTime defaultTimeLocale "%H:%M:%S" <$> getZonedTime
  atomicModifyIORef' ref $ \xs -> (take 18 ((stamp,msg):xs), ())

snapshot :: Room -> IO Value
snapshot r = do
  st <- readMVar (status r)
  external <- T.current (tunnel r)
  logs <- readIORef (events r)
  fields <- S.state (stack r)
  local <- S.localSource (stack r)
  let (link,count) = fromMaybe ("",0) external
      err | isNothing external = "對外連線已中斷，請重新開放邀請，再分享新網址。"
          | otherwise = failure st
      msg = case logs of
        [] -> "請先確認 Docker 已啟動，再啟動遊戲。"
        (_,m):_ -> m
  pure $ object $ fields ++
    [ "up" .= up st, "busy" .= busy st, "public" .= link, "count" .= count
    , "shareUnavailable" .= T.shareUnavailable
    , "error" .= err, "tested" .= tested st, "build" .= (needsBuild st || local)
    , "ghcrAuth" .= ghcrAuth st, "status" .= msg, "exiting" .= (busy st == "exit")
    , "log" .= [object ["time" .= t, "text" .= m] | (t,m) <- logs] ]

submit :: Room -> Action -> IO ()
submit r (Action a value) = modifyMVar_ (status r) $ \st -> do
  let s = stack r
      ok = note (events r)
  when (a == "share") $ mapM_ problem T.shareUnavailable
  unless (null (busy st)) $ problem "請等目前操作完成。"
  when (not (up st) && elem a ["backup","share","restore","test","stop"]) $
    problem "請先啟動遊戲。"
  when (up st && elem a ["start","build","release","exit"]) $ problem "請先按「備份並關房」。"
  when (elem a ["test","restore","share"]) $ do
    known <- S.translated s
    unless known $ problem "請先備份並關房，再用這個版本啟動遊戲。"
  when (elem a ["start","build","release","test","share","restore","exit"]) $ do
    public <- T.current (tunnel r)
    when (maybe False (not . null . fst) public) $ problem "請先停止分享。"
  when (a == "build" && not (needsBuild st)) $ do
    available <- S.localSource s
    unless available $ problem "請先嘗試下載已發佈的版本。"
  when (a == "share") $ either problem (const (pure ())) (T.recipients value)
  run <- case a of
    _ | elem a ["start","build","release"] -> pure $
      S.launch s a >> ok "遊戲已就緒。請開啟遊戲，登入後建立多人房間或繼續戰役。"
    "test" -> pure $ S.rehearsal s
    "share" -> pure $ do
      ready <- S.ready s
      online <- S.online s
      unless (ready && online) $ problem "本機服務未就緒，沒有開放外部連線。"
      T.start (tunnel r) (root r) (S.url s) value
      ok "已確認信箱驗證生效。請只把邀請網址傳給這次的玩家。"
    "private" -> pure $ T.close (tunnel r) >> ok "外部連線已關閉。本機遊戲繼續執行。"
    "backup" -> pure $ S.backup s >> ok "已建立並檢查資料庫備份，可繼續遊戲。"
    "restore" -> pure $ S.restore s value >> ok "已切換到還原的資料庫。請重新整理遊戲網頁。"
    "stop" -> pure $ T.close (tunnel r) >> S.stop s >> ok "已備份並關房。下次可登入原帳號續玩。"
    "files" -> pure $ openPath (S.backups s)
    "exit" -> pure $ T.close (tunnel r) >> putMVar (done r) ()
    _ -> problem "找不到此操作。"
  let next = st { busy = a, failure = "", ghcrAuth = False, generation = generation st + 1
                , tested = case a of
                    "test" -> "running"
                    _ | elem a ["start","build","release"] -> ""
                    _ -> tested st }
  void $ forkFinally run (complete r next)
  pure next

complete :: Room -> Status -> Either SomeException () -> IO ()
complete r st result = do
  let a = busy st
      started = elem a ["start","build","release"]
      update new = modifyMVar_ (status r) (const (pure new))
      idle = st { busy = "", misses = 0 }
  case result of
    Right () -> update idle
      { up = started || (up st && a /= "stop")
      , tested = if a == "test" then "ok" else tested st
      , needsBuild = not started && needsBuild st
      , busy = if a == "exit" then "exit" else "" }
    Left e -> do
      let (msg,build,auth) = case fromException e of
            Just (Problem m) -> (m,needsBuild st,False)
            Just (NeedBuild m) -> (m,True,False)
            Just (GhcrAuth m) -> (m,True,True)
            Nothing -> ("操作中斷，請檢查 Docker 與網路。",needsBuild st,False)
      note (events r) msg
      running <- if started || elem a ["restore","stop"]
        then catch (S.online (stack r)) (\(_ :: SomeException) -> pure (up st))
        else pure (up st)
      update idle { failure = msg, needsBuild = build, ghcrAuth = auth, up = running
                  , tested = if a == "test" then "failed" else tested st }

watch :: Room -> IO ()
watch r = forever $ do
  threadDelay 8000000
  old <- readMVar (status r)
  when (up old && null (busy old)) $ do
    healthy <- catch (S.ready (stack r)) (\(_ :: Problem) -> pure False)
    modifyMVar_ (status r) $ \st ->
      if generation old /= generation st then pure st
      else if healthy then pure st {misses = 0}
      else if misses st == 0 then pure st {misses = 1}
      else do
        T.close (tunnel r)
        pure st {up = False, failure = "本機遊戲連續兩次未回應，已停止分享。請確認 Docker 後重新啟動。"}

openPath :: String -> IO ()
openPath target = do
  let binary = if os == "mingw32" then "explorer.exe" else "xdg-open"
  (_,_,_,ph) <- createProcess (proc binary [target]) {std_out = NoStream, std_err = NoStream}
  void $ forkIO (void (waitForProcess ph))

application :: FilePath -> B.ByteString -> B.ByteString -> Room -> Application
application dist host key room req respond
  | requestHeaderHost req /= Just host = reject
  | otherwise = case (requestMethod req,rawPathInfo req) of
      ("GET","/") -> asset "index.html" "text/html"
      ("GET","/panel.js") -> asset "panel.js" "text/javascript"
      ("GET","/panel.css") -> asset "panel.css" "text/css"
      ("GET","/mark.svg") -> asset "mark.svg" "image/svg+xml"
      ("GET","/state") | authorized && maybe True (== origin) (header "Origin") ->
        snapshot room >>= json status200
      ("POST","/action") | authorized && header "Origin" == Just origin
                        && header hContentType == Just "application/json" ->
        case requestBodyLength req of
          KnownLength n | n > 0 && n <= 4096 -> do
            body <- strictRequestBody req
            case decode body of
              Nothing -> json status400 (object [])
              Just act -> do
                res <- try (submit room act)
                case res of
                  Left (Problem msg) -> json status409 (object ["message" .= msg])
                  Left (NeedBuild msg) -> json status409 (object ["message" .= msg])
                  Left (GhcrAuth msg) -> json status409 (object ["message" .= msg])
                  Right () -> json status202 (object ["ok" .= True])
          _ -> json status400 (object [])
      _ -> reject
  where
    header name = lookup name (requestHeaders req)
    origin = "http://" <> host
    authorized = maybe False (BA.constEq key) (header "X-Host-Key")
    reject = json status403 (object [])
    asset name mime = B.readFile (dist </> name) >>= send status200 mime . L.fromStrict
    json code val = send code "application/json" (encode val)
    send code mime body = respond $ responseLBS code
      [ (hContentType,mime <> "; charset=utf-8"), (hCacheControl,"no-store")
      , ("X-Content-Type-Options","nosniff"), ("Referrer-Policy","no-referrer")
      , ("X-Frame-Options","DENY")
      , ("Content-Security-Policy","default-src 'self'; base-uri 'none'; form-action 'none'; object-src 'none'; frame-ancestors 'none'") ] body
