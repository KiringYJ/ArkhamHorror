{-# LANGUAGE CPP #-}
module Stack where

import Common (Problem, atomic, problem, sha256, token, withTempDir)
import Control.Concurrent (threadDelay)
import Control.Exception (bracket, catch, finally, mask, onException)
import Control.Monad (filterM, unless, void, when)
import Data.Aeson
import Data.Aeson.Types (Pair, parseMaybe)
import Data.ByteString qualified as BS
import Data.ByteString.Char8 qualified as B
import Data.ByteString.Lazy qualified as BL
import Data.Char (isDigit, toLower)
import Data.IORef
import Data.List (sort, stripPrefix)
import Data.Maybe (isJust)
import Data.Set qualified as Set
import Data.Time (formatTime, defaultTimeLocale, getZonedTime)
import Docker qualified
import GHC.Generics (Generic)
import Images qualified
import Network.HTTP.Client qualified as HTTP
import Network.HTTP.Types.Status (statusIsSuccessful)
import Network.Socket qualified as Socket
import System.Directory
import System.FilePath
import System.IO (IOMode(..), withBinaryFile)
import System.IO.Error (catchIOError, isDoesNotExistError)
#ifndef mingw32_HOST_OS
import Data.Bits ((.&.))
import System.Posix.Files (fileGroup, fileMode, fileOwner, getFileStatus, setFileMode)
import System.Posix.User (getEffectiveUserID)
#endif
import System.Process (StdStream(..))
import Verify qualified

-- The live project name identifies the PostgreSQL volume. Never manufacture
-- a replacement identity when either of the existing key files is damaged.
data Room = Room { project :: String, port :: Int, jwt :: String, db :: String }
  deriving (Eq, Generic)

instance FromJSON Room
instance ToJSON Room

data Deployment = Deployment
  { room :: Room
  , images :: Images.Images
  , translation :: Maybe Value
  }

data Stack = Stack
  { app :: FilePath
  , root :: FilePath
  , note :: String -> IO ()
  , trial :: Bool
  , identity :: String
  , url :: String
  , manager :: HTTP.Manager
  , selected :: IORef Deployment
  }

isHex :: Int -> String -> Bool
isHex n s = length s == n && all (`elem` ("0123456789abcdef" :: String)) s

validRoom :: Room -> Bool
validRoom r =
  maybe False (isHex 12) (stripPrefix "ahroom" (project r))
  && port r >= 1024 && port r <= 65535 && isHex 96 (jwt r)
  && (db r == baseDB || maybe False (isHex 16) (stripPrefix "restore_" (db r)))

baseDB, user :: String
baseDB = "arkham-horror-backend"
user = "arkham_pg_user"

freePort :: Socket.PortNumber -> IO Int
freePort preferred = bracket (Socket.socket Socket.AF_INET Socket.Stream Socket.defaultProtocol) Socket.close $ \sock -> do
  Socket.bind sock (Socket.SockAddrInet preferred (Socket.tupleToHostAddress (127,0,0,1)))
  fromIntegral <$> Socket.socketPort sock

loadRoom :: FilePath -> Bool -> IO Room
loadRoom directory test = do
  let config = directory </> "room.json"
      password = directory </> "db.txt"
      invalid = problem "本機設定或金鑰不完整，已停下來保留舊存檔。請從備份復原 config 資料夾。"
  exists <- doesPathExist config
  hasKey <- doesPathExist password
  if exists then do
    when (test || not hasKey) invalid
    saved <- decodeFileStrict' config
    key <- B.readFile password
    case saved of
      Just r | validRoom r && isHex 64 (B.unpack key) -> pure r
      _ -> invalid
  else do
    when hasKey invalid
    name <- ((if test then "ahtest" else "ahroom") ++) <$> token 6
    secret <- token 48
    p <- if test then freePort 0 else freePort 3000 `catchIOError` const (freePort 0)
    let r = Room name p secret baseDB
    token 32 >>= atomic password
#ifndef mingw32_HOST_OS
    -- The enclosing directory is private. The mounted secret must also
    -- be readable by the unprivileged web process inside its container.
    setFileMode password 0o644
#endif
    atomic config (B.unpack (BL.toStrict (encode r)))
    pure r

openStack :: FilePath -> FilePath -> (String -> IO ()) -> IO Stack
openStack application directory notify = do
  picked <- Images.loadImages directory
  initialize application directory notify False picked

initialize :: FilePath -> FilePath -> (String -> IO ()) -> Bool -> Images.Images -> IO Stack
initialize application directory notify test picked = do
  let config = directory </> "config"
  mapM_ (createDirectoryIfMissing True . (directory </>)) ["config","backups"]
#ifndef mingw32_HOST_OS
  setFileMode config 0o700
  -- The web container may own an existing custom directory. Never change
  -- its permissions or assume it belongs to the parent directory's group.
  if test then createDirectoryIfMissing True (directory </> "img") else do
    let art = directory </> "img"
        custom = art </> "custom"
        checkDirectory path = do
          linked <- pathIsSymbolicLink path
          when linked $ problem "圖片資料夾不能是符號連結。"
    existing <- doesDirectoryExist art
    unless existing $ createDirectory art
    checkDirectory art
    status <- getFileStatus art
    owner <- getEffectiveUserID
    -- Repair the private directory made by older Linux launchers.
    when (not existing || (fileOwner status == owner && fileMode status .&. 0o7777 == 0o700)) $
      setFileMode art 0o2750
    present <- doesDirectoryExist custom
    if present then checkDirectory custom else do
      createDirectory custom
      setFileMode custom 0o2770
#else
  createDirectoryIfMissing True (directory </> "img")
#endif
  BS.writeFile (config </> "empty.env") BS.empty
  r <- loadRoom config test
  current <- newIORef (Deployment r picked Nothing)
  client <- HTTP.newManager (HTTP.managerSetProxy HTTP.noProxy HTTP.defaultManagerSettings)
  pure $ Stack application directory notify test (project r)
    ("http://127.0.0.1:" ++ show (port r)) client current

backups, worktree :: Stack -> FilePath
backups s = root s </> "backups"
worktree s = root s </> "config" </> "worktree-build.json"

localSource, offline, translated :: Stack -> IO Bool
localSource = Images.checkoutAvailable . app
translated s = isJust . translation <$> readIORef (selected s)
offline s
  | trial s = pure False
  | otherwise = (||) <$> doesDirectoryExist (root s </> "img/arkham/cards")
                     <*> doesFileExist (root s </> "config/offline-assets")

state :: Stack -> IO [Pair]
state s = do
  active <- readIORef (selected s)
  local <- localSource s
  release <- doesFileExist (worktree s)
  art <- offline s
  latest <- take 100 <$> listDumps s
  let choice = images active
      key = Images.sourceKey choice
      rev = Images.revision choice
      version = if null rev then "main" else take 10 rev ++ if null key then "" else "（本機 " ++ take 8 key ++ "）"
  pure ["local" .= url s, "project" .= identity s, "latest" .= latest,
        "version" .= version, "schema" .= Images.schema choice, "art" .= art,
        "translation" .= translation active, "localSource" .= local,
        "release" .= (release || Images.sourceRelease choice)]

composeArgs :: Stack -> IO ([(String,String)], [String])
composeArgs s = do
  active <- readIORef (selected s)
  art <- offline s
#ifndef mingw32_HOST_OS
  artGroup <- show . fileGroup <$> getFileStatus (root s </> "img")
#endif
  let r = room active
      config = root s </> "config"
      path = map (\c -> if isPathSeparator c then '/' else c)
      vars = [("AH_PORT",show (port r)),("AH_DB_FILE",path (config </> "db.txt")),
#ifndef mingw32_HOST_OS
              ("AH_ART_GID",artGroup),
#endif
              ("AH_IMAGES",path (root s </> "img")),("AH_ASSET_MODE",if art then "offline" else "online"),
              ("AH_WEB",Images.web (images active)),("AH_MIGRATE",Images.migrate (images active)),
              ("AH_JWT",jwt r),("AH_DATABASE",db r),("COMPOSE_ANSI","never"),("COMPOSE_MENU","false")]
      layer = if trial s then "rehearsal.yaml" else "live.yaml"
  pure (vars,["--env-file",config </> "empty.env","-p",project r,
              "-f",app s </> "compose.yaml","-f",app s </> layer])

runCompose :: Stack -> StdStream -> StdStream -> Int -> String -> [String] -> IO BS.ByteString
runCompose s input output seconds title args = do
  (vars, prefix) <- composeArgs s
  Docker.compose vars input output seconds title (prefix ++ args)

compose :: Stack -> Int -> String -> [String] -> IO BS.ByteString
compose s = runCompose s NoStream CreatePipe

engine :: Stack -> IO ()
engine s = do
  Docker.engine
  void $ compose s 20 "檢查開房設定" ["config","--quiet"]

fetch :: Stack -> String -> IO BL.ByteString
fetch s path = do
  req <- HTTP.parseRequest (url s ++ path)
  response <- HTTP.httpLbs req {HTTP.redirectCount = 0, HTTP.responseTimeout = HTTP.responseTimeoutMicro 3000000}
    (manager s) `catch` \(_ :: HTTP.HttpException) -> problem "遊戲服務暫時無法回應。"
  unless (statusIsSuccessful (HTTP.responseStatus response)) $ problem "遊戲服務暫時無法回應。"
  pure (HTTP.responseBody response)

health :: Stack -> Maybe String -> IO Bool
health s wanted = check `catch` \(_ :: Problem) -> pure False
  where
    check = do
      void $ fetch s "/health"
      body <- fetch s "/api/v1/capabilities"
      let actual = decode body >>= parseMaybe (.: "schemaRevision")
      pure $ maybe False (\v -> not (null v) && maybe True (== v) wanted) actual

ready, online :: Stack -> IO Bool
ready s = do
  active <- readIORef (selected s)
  health s (Images.schema (images active) <$ translation active)

webContainer :: Stack -> IO String
webContainer s = B.unpack . B.strip <$> compose s 15 "檢查現有遊戲服務" ["ps","--status","running","-q","web"]

online s = do
  ok <- health s Nothing
  if ok then Docker.engine >> (not . null <$> webContainer s) else pure False

validTranslation :: Value -> Bool
validTranslation report = Just True == parseMaybe (withObject "report" validate) report
  where
    validate o = do
      edition <- o .: "edition"
      primary <- o .: "primary"
      total <- o .: "total"
      cards <- primary .: "cards"
      names <- primary .: "names"
      absent <- primary .: "absent"
      pure (edition == ("native-zh-tw-1" :: String) && cards > (0 :: Int)
            && cards <= total && cards == names && absent == (0 :: Int))

languageReport :: Stack -> IO Value
languageReport s = do
  result <- decode <$> fetch s "/zh-tw-status.json"
  case result of
    Just report | validTranslation report -> pure report
    _ -> problem "遊戲仍是舊版，或繁中資料不符。請先關房，再由新版啟動。"

reconnect :: Stack -> IO Bool
reconnect s = do
  running <- online s `catch` \(_ :: Problem) -> pure False
  when running $ do
    let resume = do
          active <- readIORef (selected s)
          picked <- webContainer s >>= Images.reconnect (images active)
          report <- languageReport s
          writeIORef (selected s) active {images = picked, translation = Just report}
          note s "已重新連上這台電腦的遊戲服務，繁中卡表已就緒。"
    resume `catch` \(_ :: Problem) ->
      note s "已連上原有遊戲。若要使用繁中版，請先備份並關房，再重新啟動遊戲。"
  pure running

type Plan = Set.Set String

parsePlan :: String -> Maybe Plan
parsePlan content = do
  let names = [name | l <- lines content, name:_ <- [words l], take 1 name `notElem` ["%", "#"]]
      plan = Set.fromList names
  if null names || length names /= Set.size plan then Nothing else Just plan

migrationPlan :: Stack -> IO Plan
migrationPlan s = do
  picked <- images <$> readIORef (selected s)
  bytes <- Docker.checked 120 False "讀取資料庫更新清單"
    ["run","--rm","--network","none","--pull","never","--entrypoint","cat",
      Images.migrate picked,"/migrations/sqitch.plan"]
  maybe (problem "映像中的資料庫更新清單有誤。") pure (parsePlan (B.unpack bytes))

-- Older Windows saves retain this tracking record after Third Edition was
-- removed. Ignore only this known change, and only if absent from the plan.
activeMigrations :: Plan -> Plan -> Plan
activeMigrations expected applied
  | Set.member retired expected = applied
  | otherwise = Set.delete retired applied
  where retired = "arkham_third_edition_tables"

dbExec :: Stack -> StdStream -> StdStream -> String -> [String] -> IO BS.ByteString
dbExec s input output title args = runCompose s input output 1800 title (["exec","-T","db"] ++ args)

appliedMigrations :: Stack -> IO Plan
appliedMigrations s = do
  database <- db . room <$> readIORef (selected s)
  let query sql = B.strip <$> dbExec s NoStream CreatePipe "確認資料表更新"
        ["psql","-v","ON_ERROR_STOP=1","-U",user,"-d",database,"-Atqc",sql]
  tracked <- query "SELECT to_regclass('public.arkham_schema_migrations') IS NOT NULL"
  case tracked of
    "f" -> pure Set.empty
    "t" -> Set.fromList . lines . B.unpack <$> query "SELECT name FROM public.arkham_schema_migrations"
    _ -> problem "無法辨識資料庫更新紀錄。"

removeIfPresent :: FilePath -> IO ()
removeIfPresent path = removeFile path `catchIOError` \e -> unless (isDoesNotExistError e) (ioError e)

launch :: Stack -> String -> IO ()
launch s action = do
  note s "正在檢查 Docker 和版本設定。"
  engine s
  picked <- Images.prepare (identity s) (app s) (root s) (note s) action
  modifyIORef' (selected s) (\active -> active {images = picked, translation = Nothing})
  start s
  Images.rememberRelease (root s) picked `catchIOError` \_ ->
    note s "遊戲已啟動，但無法儲存已驗證的映像紀錄。"
  Images.cleanupWorktrees (Docker.checked 30 False "清除舊版映像") (note s) (identity s) picked

pauseWeb :: Stack -> IO ()
pauseWeb s = void $ compose s 120 "暫停遊戲" ["stop","web"]

start :: Stack -> IO ()
start s = do
  note s "正在啟動資料庫與繁中遊戲服務。"
  picked <- images <$> readIORef (selected s)
  when (null (Images.revision picked)) $ problem "尚未核對遊戲與資料庫工具的版本。"
  expected <- migrationPlan s
  let applied = activeMigrations expected <$> appliedMigrations s
      matches = health s (Just (Images.schema picked))
      page = (B.isInfixOf "<html" . B.map toLower . BL.toStrict <$> fetch s "/")
        `catch` \(_ :: Problem) -> pure False
      wait :: Int -> IO ()
      wait 0 = problem "網頁或規則引擎未能就緒。請查看 web 和 migrate 記錄。"
      wait n = do
        ok <- matches
        loaded <- if ok then page else pure False
        unless loaded $ threadDelay 1500000 >> wait (n-1)
  void $ compose s 300 "啟動資料庫" ["up","-d","--pull","never","--wait","db"]
  before <- applied
  unless (before `Set.isSubsetOf` expected) $
    problem "存檔含有這個遊戲版本無法使用的資料庫更新。請選用相符或更新的原始碼。"
  running <- webContainer s
  unless (null running) $ matches >>= flip unless (pauseWeb s)
  void $ compose s 300 "啟動遊戲與資料庫" ["up","-d","--pull","never","web"]
  note s "正在檢查網頁、繁中卡表、遊戲 API 與資料庫。"
  wait 80
  after <- applied
  unless (after == expected) $ problem "資料庫更新與映像的清單不符，請查看 migrate 記錄。"
  report <- languageReport s
  when (null (Images.sourceKey picked)) $ removeIfPresent (worktree s)
  modifyIORef' (selected s) (\active -> active {translation = Just report})
  note s "已核對繁中遊戲版本和核心至第四循環的卡號。"

validDump :: FilePath -> Bool
validDump name = case stripPrefix "arkham_" (dropExtension name) of
  Just suffix -> takeExtension name == ".dump" && case splitAt 8 suffix of
    (day, '_':rest) -> length day == 8 && all isDigit day && case splitAt 6 rest of
      (clock, '_':key) -> length clock == 6 && all isDigit clock && isHex 6 key
      _ -> False
    _ -> False
  Nothing -> False

listDumps :: Stack -> IO [FilePath]
listDumps s = do
  names <- listDirectory (backups s)
  let regular file = do
        exists <- doesFileExist file
        if exists then not <$> pathIsSymbolicLink file else pure False
      complete name = let path = backups s </> name
                      in (&&) <$> regular path <*> regular (replaceExtension path "sha256")
  reverse . sort <$> filterM complete (filter validDump names)

restoreInput :: Stack -> FilePath -> [String] -> IO BS.ByteString
restoreInput s file args = withBinaryFile file ReadMode $ \h ->
  dbExec s (UseHandle h) CreatePipe "讀取備份" ("pg_restore":args)

completeBackup :: BS.ByteString -> Bool
completeBackup toc = all (\table -> table `elem` B.words toc)
  ["arkham_games","arkham_players","arkham_schema_migrations"]

backup :: Stack -> IO ()
backup = void . createBackup

createBackup :: Stack -> IO FilePath
createBackup s = do
  stamp <- formatTime defaultTimeLocale "%Y%m%d_%H%M%S_" <$> getZonedTime
  suffix <- token 3
  database <- db . room <$> readIORef (selected s)
  let name = "arkham_" ++ stamp ++ suffix ++ ".dump"
      dump = backups s </> name
      part = replaceExtension dump "part"
  collision <- or <$> mapM doesPathExist [dump, part, replaceExtension dump "sha256"]
  when collision $ problem "備份名稱已存在，請重試。"
  flip finally (removeIfPresent part) $ do
    withBinaryFile part WriteMode $ \h ->
      void $ dbExec s NoStream (UseHandle h) "建立備份"
        ["pg_dump","-U",user,"-d",database,"-Fc","--no-owner","--no-acl"]
    header <- withBinaryFile part ReadMode (flip BS.hGet 5)
    unless (header == "PGDMP") $ problem "備份的格式有誤。"
    toc <- restoreInput s part ["--list"]
    unless (completeBackup toc) $ problem "備份缺少必要的資料表，已保留先前備份。"
    digest <- sha256 part
    atomic (replaceExtension dump "sha256") (digest ++ "\n")
    renameFile part dump
    pure name

stop :: Stack -> IO ()
stop s = do
  pauseWeb s
  backup s `onException` void (compose s 120 "重新啟動原有的遊戲" ["start","web"])
  void $ compose s 140 "停止本機遊戲服務" ["stop","--timeout","45"]
  modifyIORef' (selected s) (\active -> active {translation = Nothing})

requireCurrent :: Stack -> IO ()
requireCurrent s = translated s >>= flip unless (problem "請先備份並關房，再用這個版本啟動遊戲。")

restore :: Stack -> FilePath -> IO ()
restore s name = do
  requireCurrent s
  names <- listDumps s
  unless (name `elem` names) $ problem "請選擇本工具產生的備份。"
  let dump = backups s </> name
  expected <- B.unpack . B.strip <$> B.readFile (replaceExtension dump "sha256")
  actual <- sha256 dump
  unless (actual == expected) $ problem "檔案檢查失敗，原本的遊戲保持不變。"
  old <- readIORef (selected s)
  target <- ("restore_" ++) <$> token 8
  let destination = (room old) {db = target}
  -- Stage the switch privately. Keep room.json and the live selection
  -- unchanged until startup and schema checks have passed on the new DB.
  candidate <- newIORef old {room = destination, translation = Nothing}
  mask $ \run -> do
    pauseWeb s
    flip onException (start s) $ do
      run $ do
        backup s
        note s "正在將備份還原到新的資料庫，會保留原資料庫。"
        void $ dbExec s NoStream CreatePipe "建立新資料庫" ["createdb","-U",user,"-T","template0",target]
        void $ restoreInput s dump ["--exit-on-error","--single-transaction","--no-owner","--no-acl","-U",user,"-d",target]
        start s {selected = candidate}
      atomic (root s </> "config/room.json") (B.unpack (BL.toStrict (encode destination)))
      readIORef candidate >>= writeIORef (selected s)

rehearsal :: Stack -> IO ()
rehearsal live = do
  requireCurrent live
  note live "準備獨立測試環境，測試帳號只存在記憶體資料庫。"
  picked <- images <$> readIORef (selected live)
  withTempDir (root live) $ \directory -> do
    s <- initialize (app live) directory (note live) True picked
    let cleanup = do
          unless (trial s && maybe False (isHex 12) (stripPrefix "ahtest" (identity s))) $
            problem "測試服務名稱不符，已停止清理。"
          void $ compose s 90 "關閉獨立測試環境" ["down","--timeout","15"]
        roundTrip = do
          createBackup s >>= restore s
          database <- db . room <$> readIORef (selected s)
          when (database == baseDB) $ problem "未能切換到還原的資料庫。"
    engine s
    flip finally cleanup $ do
      start s
      Verify.exercise (note live) (app s) (url s) (identity s) roundTrip >>= note live
