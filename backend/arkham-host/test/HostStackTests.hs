{-# LANGUAGE CPP #-}
module HostStackTests (runTests) where

import Common (Problem (..), withTempDir)
import Control.Concurrent (newEmptyMVar, newMVar)
import Control.Exception (try)
import Control.Monad (unless, void)
import Controller qualified
import Data.Aeson (Value(..), encode, object)
import Data.ByteString.Char8 qualified as B
import Data.ByteString.Lazy qualified as BL
import Data.IORef
import Data.List (isInfixOf, isPrefixOf)
import Data.Set qualified as Set
import Docker qualified
import Stack
import System.Directory
import System.FilePath
import Tunnel qualified
#ifndef mingw32_HOST_OS
import Control.Exception (bracket)
import Data.Aeson ((.=))
import Network.HTTP.Types (status200)
import Network.Wai qualified as Wai
import Network.Wai.Handler.Warp qualified as Warp
import System.Environment (getEnv, setEnv)
import Data.Bits ((.&.))
import System.Posix.Files (fileGroup, fileMode, getFileStatus, setFileMode)
#endif

check :: String -> Bool -> IO ()
check name ok = unless ok $ fail name

reject :: String -> IO a -> IO ()
reject name action = do
  result <- try (void action)
  case result of
    Left (_ :: Problem) -> pure ()
    Right () -> fail name

runTests :: IO ()
runTests = do
  check "Docker Hub pull and Buildx credential failures" $ all Docker.hubDenied
    [ "Get \"https://registry-1.docker.io/v2/library/postgres/manifests/sha256:abc\": unauthorized"
    , "failed to fetch oauth token: unexpected status from GET request to https://auth.docker.io/token: 401 Unauthorized" ]
  check "other registries, throttling and unrelated errors cannot trigger anonymous retry" $
    not $ any Docker.hubDenied
      [ "https://ghcr.io/token: 401 Unauthorized", "https://auth.docker.io/token: 429 Too Many Requests"
      , "https://auth.docker.io/token: TLS handshake timeout", "https://auth.docker.io.example.org/: unauthorized"
      , "https://registry-1.docker.io/v2/\nhttps://ghcr.io/v2/: unauthorized" ]
  check "anonymous retry keeps the local endpoint and isolates credentials and builder selection" $
    Docker.anonymousEnv "temp" "unix:///local.sock"
      [ ("Docker_Config","old"), ("DOCKER_HOST","tcp://remote"), ("DOCKER_CONTEXT","other")
      , ("DOCKER_AUTH_CONFIG","old"), ("BUILDX_CONFIG","old"), ("BUILDX_BUILDER","other")
      , ("BUILDKIT_HOST","tcp://remote"), ("PATH","bin") ]
      == [("DOCKER_CONFIG","temp"), ("DOCKER_HOST","unix:///local.sock"), ("PATH","bin")]
  check "registry authentication errors" $ all Docker.ghcrDenied
    [ "failed to fetch anonymous token: 401 Unauthorized"
    , "Error response from daemon: Get \"https://ghcr.io/v2/example/manifests/sha256:123\": unauthorized"
    , "unexpected status from HEAD request: 403 Forbidden"
    , "denied: denied", "unauthorized: authentication required", "insufficient_scope" ]
  check "unrelated failures must not prompt for credentials" $ not $ any Docker.ghcrDenied
    [ "failed to authorize: failed to fetch anonymous token: TLS handshake timeout"
    , "permission denied while trying to connect to the Docker API"
    , "429 Too Many Requests", "sha256:401403", "no space left on device" ]
  check "local Docker sockets" $ Docker.localEndpoint "unix:///var/run/docker.sock"
    && Docker.localEndpoint "npipe:////./pipe/dockerDesktopLinuxEngine"
    && not (Docker.localEndpoint "ssh://host")
  let expected = Set.singleton "base"
      retired = "arkham_third_edition_tables"
      saved = Set.insert retired expected
  check "distinct nonempty Sqitch plan" $
    parsePlan "%syntax-version=1.0.0\n   # ignore\n base [changes]" == Just expected
    && parsePlan "base\nbase" == Nothing && parsePlan "" == Nothing
  check "retired migration retained only when expected" $
    activeMigrations expected saved == expected && activeMigrations saved saved == saved
  check "newer schema rejected" $ not (activeMigrations expected (Set.insert "new" saved) `Set.isSubsetOf` expected)
  check "validated backup names and tables" $
    validDump "arkham_20260101_120000_123abc.dump"
    && not (validDump "../arkham_20260101_120000_123abc.dump")
    && not (completeBackup "other_arkham_games arkham_players arkham_schema_migrations")
  temp <- getTemporaryDirectory
  withTempDir temp $ \base -> do
    reject "replacement directory removed" $ withTempDir base $ \owned -> do
      renameDirectory owned (base </> "original")
      createDirectory owned
      writeFile (owned </> "preserve") "untouched"
    entries <- listDirectory base
    case filter ("trial-" `isPrefixOf`) entries of
      [replacement] -> doesFileExist (base </> replacement </> "preserve")
        >>= check "replacement file preserved"
      _ -> fail "Expected a preserved replacement directory"
  withTempDir temp $ \dir -> do
    let open = openStack "app" dir (const (pure ()))
        keyFile = dir </> "config/db.txt"
    live <- open
    reopened <- open
    original <- readIORef (selected live)
    again <- readIORef (selected reopened)
    check "room survives restart" (room original == room again && validRoom (room original))
    key <- B.readFile keyFile
    response <- BL.toStrict . encode . object <$> state live
    check "secrets absent from state" $
      not (key `B.isInfixOf` response || B.pack (jwt (room original)) `B.isInfixOf` response)
    (vars, args) <- composeArgs live
    check "Compose can inspect an unresolved release without pinning an old version" $
      lookup "AH_WEB" vars == Just "ghcr.io/kiringyj/arkham-horror:main"
      && lookup "AH_MIGRATE" vars == Just "ghcr.io/kiringyj/arkham-horror:migrate-main"
    reject "an unresolved release cannot start" (start live)
    tunnel <- Tunnel.newTunnel
    status <- newMVar (Controller.Status True "" "" "" False False 0 0)
    events <- newIORef []
    done <- newEmptyMVar
    let controller = Controller.Room live tunnel dir status events done
    sharing <- try (Controller.submit controller (Controller.Action "share" "guest@example.test"))
    check "The control API rejects Quick Tunnel invitations before starting an action" $
      case sharing of
        Left (Problem msg) -> "#1752" `isInfixOf` msg
        _ -> False
#ifndef mingw32_HOST_OS
    art <- getFileStatus (dir </> "img")
    custom <- getFileStatus (dir </> "img/custom")
    config <- getFileStatus (dir </> "config")
    check "web group can read artwork and write only custom artwork" $
      lookup "AH_ART_GID" vars == Just (show (fileGroup art))
      && fileGroup custom == fileGroup art
      && fileMode art .&. 0o7777 == 0o2750
      && fileMode custom .&. 0o7777 == 0o2770
      && fileMode config .&. 0o777 == 0o700
    setFileMode (dir </> "img") 0o700
    setFileMode (dir </> "img/custom") 0o755
    void open
    repaired <- getFileStatus (dir </> "img")
    preserved <- getFileStatus (dir </> "img/custom")
    check "repair legacy private artwork without changing existing uploads" $
      fileMode repaired .&. 0o7777 == 0o2750 && fileMode preserved .&. 0o7777 == 0o755
#endif
    check "live Compose and asset defaults" $
      lookup "AH_ASSET_MODE" vars == Just "online" && takeFileName (last args) == "live.yaml"
    writeFile (dir </> "config/offline-assets") ""
    offline live >>= check "offline marker"
    removeFile (dir </> "config/offline-assets")
    createDirectoryIfMissing True (dir </> "img/arkham/cards")
    offline live >>= check "local card assets"
    let trialDir = dir </> "trial"
    test <- initialize "app" trialDir (const (pure ())) True (images original)
    writeFile (trialDir </> "config/offline-assets") ""
    (trialVars, trialArgs) <- composeArgs test
    check "trial isolated from live mounts, credentials and assets" $
      "ahtest" `isPrefixOf` identity test && takeFileName (last trialArgs) == "rehearsal.yaml"
      && lookup "AH_JWT" vars /= lookup "AH_JWT" trialVars && lookup "AH_ASSET_MODE" trialVars == Just "online"
    reject "live directory reused by trial" (loadRoom (dir </> "config") True)
#ifndef mingw32_HOST_OS
    testBackups live
#endif
    removeFile keyFile
    reject "missing database key not rejected" open
    doesPathExist keyFile >>= check "missing key not regenerated" . not

#ifndef mingw32_HOST_OS
-- No real daemon: a process fixture checks binary stdin/stdout, while the
-- ephemeral web endpoint exercises the same startup checks as a live restore.
testBackups :: Stack -> IO ()
testBackups live = Warp.testWithApplication (pure game) $ \p -> do
  let dir = root live
      binary = dir </> "docker"
      readDB stack = db . room <$> readIORef (selected stack)
      reopen = openStack "app" dir (const (pure ())) >>= readDB
      control mode = writeFile (dir </> "mode") (mode ++ "\n")
      ref digit = "ghcr.io/kiringyj/arkham-horror@sha256:" ++ replicate 64 digit
  BL.writeFile (dir </> "config/release.json") $ encode $ object
    ["revision" .= replicate 40 'a', "schema" .= ("0.1.66" :: String),
     "web" .= ref 'a', "migrate" .= ref 'b']
  prepared <- openStack "app" dir (const (pure ()))
  let s = prepared {url = "http://127.0.0.1:" ++ show p}
  writeFile binary $ unlines
    [ "#!/bin/sh"
    , "read mode < \"$PATH/mode\""
    , "case \"$*\" in"
    , "  *pg_dump*) printf 'PGDMP\\000\\377\\015\\012' ;;"
    , "  *'pg_restore --list'*) /bin/cat > \"$PATH/input\""
    , "    if [ \"$mode\" != invalid ]; then echo 'arkham_games arkham_players arkham_schema_migrations'; fi ;;"
    , "  *pg_restore*) /bin/cat > \"$PATH/input\"; [ \"$mode\" != failed ] ;;"
    , "  *sqitch.plan*) echo base ;;"
    , "  *to_regclass*) echo t ;;"
    , "  *'SELECT name'*) echo base; if [ \"$mode\" = newer ]; then echo extra; fi ;;"
    , "  *'never web'*) echo started > \"$PATH/started\" ;;"
    , "  *) exit 0 ;;"
    , "esac"
    ]
  setFileMode binary 0o700
  bracket (getEnv "PATH") (setEnv "PATH") $ \_ -> do
    setEnv "PATH" dir
    control "newer"
    reject "newer schema must block web startup" (start s)
    doesFileExist (dir </> "started") >>= check "web not started" . not
    control "invalid"
    reject "incomplete dumps rejected" (backup s)
    listDumps s >>= check "incomplete dump not published" . null
    control "failed"
    name <- createBackup s
    bytes <- B.readFile (dir </> "input")
    check "binary pg_dump forwarded intact" (bytes == "PGDMP\0\255\r\n")
    modifyIORef' (selected s) (\active -> active {translation = Just Null})
    reject "no restore outside backup directory" (restore s ("../" ++ name))
    reject "failed restore must roll back" (restore s name)
    reopen >>= check "original DB preserved on disk" . (== baseDB)
    readDB s >>= check "original DB preserved in memory" . (== baseDB)
    control "success"
    restore s name
    target <- readDB s
    check "successful restore uses a fresh database" ("restore_" `isPrefixOf` target)
    reopen >>= check "new DB survives restart" . (== target)
    writeFile (backups s </> name) "changed"
    reject "reject corrupt backup" (restore s name)
    listDumps s >>= check "old backups retained" . ((== 3) . length)
  where
    game req respond = respond $ Wai.responseLBS status200 [] $ case Wai.rawPathInfo req of
      "/api/v1/capabilities" -> "{\"schemaRevision\":\"0.1.66\"}"
      "/zh-tw-status.json" -> "{\"edition\":\"native-zh-tw-1\",\"primary\":{\"cards\":1,\"names\":1,\"absent\":0},\"total\":1}"
      _ -> "<html>"
#endif
