module Docker (docker, checked, compose, engine, localEndpoint, ghcrDenied, explain,
               publicImage, hubDenied, anonymousEnv) where

import Common (cleanEnv, dockerPath, problem, withTempDir)
import Control.Concurrent.Async (concurrently)
import Control.Exception (IOException, handle)
import Control.Monad (unless, void)
import Data.Aeson (encodeFile, object, (.=))
import Data.ByteString (ByteString)
import Data.ByteString qualified as BS
import Data.ByteString.Char8 qualified as B
import Data.Char (toLower, toUpper)
import Data.List (isInfixOf, isPrefixOf)
import System.Directory (getTemporaryDirectory)
import System.Exit (ExitCode(..))
import System.FilePath ((</>), takeDirectory)
import System.IO (Handle, stderr)
import System.Process
import System.Timeout (timeout)

docker :: Int -> Bool -> String -> [String] -> IO (ExitCode, ByteString)
docker seconds showOutput title args =
  execute [] NoStream (if showOutput then Inherit else CreatePipe) seconds title args

checked :: Int -> Bool -> String -> [String] -> IO ByteString
checked seconds showOutput title args =
  docker seconds showOutput title args >>= requireSuccess title

-- Only used for PostgreSQL and builds with public Docker Hub bases.
publicImage :: (String -> IO ()) -> Int -> String -> [String] -> IO ()
publicImage note seconds title args = do
  result@(code, err) <- docker seconds True title args
  if code == ExitSuccess || not (hubDenied (B.unpack err))
    then void $ requireSuccess title result
    else do
      note "Docker Hub 拒絕登入，正在匿名重試公開映像。原有登入設定會保留。"
      endpoint <- localHost
      path <- dockerPath
      tmp <- getTemporaryDirectory
      withTempDir tmp $ \dir -> do
        -- The empty auth entry prevents default helper discovery.
        -- Docker Desktop bundles Buildx beside bin.
        encodeFile (dir </> "config.json") $ object
          [ "auths" .= object ["https://index.docker.io/v1/" .= object []]
          , "cliPluginsExtraDirs" .= [takeDirectory (takeDirectory path) </> "cli-plugins"] ]
        retry <- executeWith (anonymousEnv dir endpoint) NoStream Inherit seconds title args
        void $ requireSuccess (title ++ "（Docker Hub 匿名重試）") retry

anonymousEnv :: FilePath -> String -> [(String,String)] -> [(String,String)]
anonymousEnv dir endpoint envVars =
  ("DOCKER_CONFIG",dir) : ("DOCKER_HOST",endpoint) : filter keep envVars
  where
    keep (name,_) = map toUpper name `notElem`
      ["DOCKER_CONFIG","DOCKER_HOST","DOCKER_CONTEXT","DOCKER_AUTH_CONFIG",
       "BUILDX_CONFIG","BUILDX_BUILDER","BUILDKIT_HOST"]

hubDenied :: String -> Bool
hubDenied = any denied . lines . map toLower
  where
    denied line = any (`isInfixOf` line) ["https://auth.docker.io/", "https://registry-1.docker.io/"]
      && any (`isInfixOf` line) ["401 unauthorized", "incorrect username or password", ": unauthorized"]

compose :: [(String, String)] -> StdStream -> StdStream -> Int -> String -> [String] -> IO ByteString
compose vars input output seconds title args =
  execute vars input output seconds title ("compose" : args) >>= requireSuccess title

requireSuccess :: String -> (ExitCode, ByteString) -> IO ByteString
requireSuccess _ (ExitSuccess, result) = pure result
requireSuccess title (ExitFailure code, err) =
  problem (title ++ "失敗（代碼 " ++ show code ++ "）。" ++ explain (B.unpack err))

-- Dump files go straight to/from handles. Drain both pipes concurrently even
-- on failure, without including raw Docker output or credentials in the panel.
execute :: [(String, String)] -> StdStream -> StdStream -> Int -> String -> [String] -> IO (ExitCode, ByteString)
execute vars = executeWith (vars ++)

executeWith :: ([(String,String)] -> [(String,String)]) -> StdStream -> StdStream -> Int -> String -> [String] -> IO (ExitCode, ByteString)
executeWith configure input output seconds title args = do
  path <- dockerPath
  environment <- cleanEnv
  let streamBuildx = case output of
        Inherit -> ["buildx"] `isPrefixOf` args
        _ -> False
      command = (proc path args)
        { env = Just (configure environment)
        , std_in = input
        , std_out = output
        -- Keep pull progress on stdout and capture registry errors separately.
        , std_err = case (args, output) of
            ("pull":_, _) -> CreatePipe
            (_, Inherit) | not streamBuildx -> Inherit
            _ -> CreatePipe
        }
      drain = maybe (pure BS.empty) BS.hGetContents
      failure (_ :: IOException) = problem (title ++ "無法執行，請確認 Docker 已安裝。")
  result <- handle failure $ timeout (seconds * 1000000) $
    withCreateProcess command $ \_ out err process -> do
      (stdoutBytes, stderrBytes) <- concurrently (drain out) $
        case err of
          Just h | streamBuildx -> buildLog h
          _ -> drain err
      code <- waitForProcess process
      pure (code, if code == ExitSuccess then stdoutBytes else stderrBytes)
  maybe (problem (title ++ "逾時，請確認 Docker 和網路狀態。")) pure result

localEndpoint :: String -> Bool
localEndpoint endpoint = any (`isPrefixOf` endpoint) ["npipe:////./pipe/", "unix:///"]

-- Preserve live progress without retaining the full build transcript.
buildLog :: Handle -> IO ByteString
buildLog h = go BS.empty
  where
    go previous = do
      chunk <- BS.hGetSome h 8192
      if BS.null chunk then pure previous else do
        BS.hPut stderr chunk
        let combined = previous <> chunk
        go $! BS.drop (BS.length combined - 16384) combined

localHost :: IO String
localHost = do
  environment <- cleanEnv
  let variable name = maybe "" id (lookup name environment)
  endpoint <- if null (variable "DOCKER_CONTEXT") && not (null (variable "DOCKER_HOST"))
    then pure (variable "DOCKER_HOST")
    else B.unpack . B.strip <$> checked 15 False "檢查 Docker 環境" ["context","inspect","--format","{{.Endpoints.docker.Host}}"]
  unless (localEndpoint endpoint) $
    problem "請切回本機 Docker。遠端 Docker 無法使用這個房主工具。"
  pure endpoint

engine :: IO ()
engine = do
  void localHost
  info <- checked 25 False "檢查 Docker 引擎" ["info","--format","{{.OSType}}/{{.Architecture}}"]
  unless (B.strip info `elem` ["linux/x86_64","linux/amd64"]) $
    problem "此版本需要 x64 電腦，請使用 Linux 容器。"
  void $ checked 20 False "檢查 Docker Compose" ["compose","version"]

ghcrDenied :: String -> Bool
ghcrDenied raw = any (`isInfixOf` map toLower raw)
  ["unauthorized", "403 forbidden", "authentication required", "insufficient_scope",
   "pull access denied", "denied: denied", "denied: permission_denied", "\": denied"]

explain :: String -> String
explain raw
  | has ["denied","unauthorized","forbidden","403"] = "存取遭拒，請檢查映像權限或 Docker 登入狀態。"
  | has ["no space left","disk full"] = "Docker 可用磁碟空間不足。"
  | has ["port is already","address already","ports are not available"] = "遊戲連接埠已被其他程式占用。"
  | has ["too many requests","toomanyrequests","429"] = "映像網站暫時限制下載，請稍後重試。"
  | has ["x509:","tls handshake","no such host","i/o timeout","network is unreachable","connection reset","failed to resolve"] =
      "網路或憑證連線失敗，請確認可連到 Docker Hub、GitHub 和 GHCR。"
  | has ["not shared","mounts denied","bind source path"] = "Docker 無法掛載資料夾，請允許 Docker 讀取。"
  | has ["killed","out of memory","exit code: 137"] = "可能是 Docker 記憶體不足。"
  | has ["cannot connect","dockerdesktoplinuxengine","error during connect"] = "請開啟 Docker 並等引擎啟動。"
  | otherwise = "請查看此專案的容器記錄。"
  where
    has = any (`isInfixOf` map toLower raw)
