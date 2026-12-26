{-# LANGUAGE CPP #-}
module ImageTests (runTests) where

import Common (Problem (..), problem, withTempDir)
import Control.Exception (try)
import Control.Monad (unless)
import Data.Aeson (encode, object, (.=))
import qualified Data.ByteString.Char8 as C
import qualified Data.ByteString.Lazy as L
import Data.IORef
import Images
import System.Directory
import System.FilePath ((</>))
#ifndef mingw32_HOST_OS
import Control.Exception (bracket_)
import Control.Monad (forM_)
import Data.List (isInfixOf)
import System.Environment (getEnv, setEnv)
#endif

runTests :: IO ()
runTests = do
  tmp <- getTemporaryDirectory
  withTempDir tmp $ \root -> do
    let config = root </> "config"
        marker = config </> "worktree-build.json"
        rev = replicate 40 'a'
        key = replicate 64 'b'
        metadata k = "{\"revision\":\"" ++ rev ++ "\",\"schema\":\"0.1.99\",\"source_key\":\"" ++ k ++ "\"}"
        check ok = unless ok . fail
    createDirectory config
    release <- loadImages root
    check (web release == registry ++ ":main" && migrate release == registry ++ ":migrate-main"
           && null (sourceKey release) && null (revision release)) "Invalid release defaults"
    let localWeb = "arkham-room-web:sha-" ++ rev
        localTool = "arkham-room-migrate:sha-" ++ rev
    cacheFixture root rev "0.1.99" localWeb localTool
    local <- loadImages root
    check (web local == localWeb && migrate local == localTool) "Missing local source release"
    cacheFixture root rev "0.1.99" "untrusted.invalid/image:latest" localTool
    invalidRelease <- loadImages root
    check (null (revision invalidRelease) && web invalidRelease == web release) "Accepted malformed release metadata"
    cacheFixture root rev "0.1.99" localWeb localTool
    writeFile marker (metadata key)
    saved <- loadImages root
    cleanupTests saved release
    check (web saved == "arkham-room-web:worktree-" ++ key &&
           migrate saved == "arkham-room-migrate:worktree-" ++ key &&
           revision saved == rev && schema saved == "0.1.99") "Saved worktree selection changed"
    writeFile marker (metadata "../unsafe")
    invalid <- try (loadImages root) :: IO (Either Problem Images)
    check (either (const True) (const False) invalid) "Accepted malformed worktree metadata"

    let native = root </> "native"
    createDirectory native
    createDirectory (native </> "try-decks")
    writeFile (native </> ".dockerignore") ""
    writeFile (native </> "status.cjs") ""
    writeFile (native </> "Dockerfile") "FROM scratch"
    a <- frontendIdentity native release
    b <- frontendIdentity native local
    writeFile (native </> "Dockerfile") "FROM scratch\n"
    c <- frontendIdentity native release
    check (a /= b && a /= c && length a == 64) "Localized tag did not track image base and context"
    createDirectory (native </> "local")
    writeFile (native </> "local" </> "review.json") "{}"
    d <- frontendIdentity native release
    check (c == d) "Private translation files changed the localized image tag"
    writeFile (native </> "try-decks" </> "sample.json") "{}"
    e <- frontendIdentity native release
    check (d /= e) "Starter deck files did not change the localized image tag"
#ifndef mingw32_HOST_OS
    writeFile marker (metadata key)
    cachedImages root saved local
    releaseUpdates root saved
#endif

    let checkout = root </> "checkout"
        schemaFile = "backend/arkham-api/library/Base/Api/Types/Capabilities.hs"
        input = "frontend/src/changed.ts"
        names = [input, "frontend/src/removed.ts", schemaFile]
        stage dir = snapshot checkout (root </> dir) rev names
    createDirectoryIfMissing True (checkout </> "backend/arkham-api/library/Base/Api/Types")
    createDirectoryIfMissing True (checkout </> "frontend/src")
    writeFile (checkout </> schemaFile) "    { schemaRevision = \"0.1.99\"\n"
    writeFile (checkout </> input) "first"
    writeFile (checkout </> "frontend/private") "ignored"
    first <- stage "first"
    writeFile (checkout </> input) "second"
    second <- stage "second"
    again <- snapshot checkout (root </> "again") rev (reverse names)
    copy <- readFile (root </> "second" </> input)
    leaked <- doesPathExist (root </> "second/frontend/private")
    check (sourceKey first /= sourceKey second && sourceKey second == sourceKey again &&
           schema second == "0.1.99" && copy == "second" && not leaked) "Invalid working-tree snapshot"
    escaped <- try (snapshot checkout (root </> "outside") rev ("../native/Dockerfile" : names))
      :: IO (Either Problem Images)
    check (either (const True) (const False) escaped) "Accepted path traversal"
#ifndef mingw32_HOST_OS
    createFileLink (checkout </> "frontend/private") (checkout </> "frontend/src/link")
    linked <- try (snapshot checkout (root </> "links") rev ("frontend/src/link" : names))
      :: IO (Either Problem Images)
    check (either (const True) (const False) linked) "Followed a symbolic link"

#endif

registry :: String
registry = "ghcr.io/kiringyj/arkham-horror"

cacheFixture :: FilePath -> String -> String -> String -> String -> IO ()
cacheFixture root rev ver game tool = L.writeFile (root </> "config/release.json") $ encode $ object
  ["revision" .= rev, "schema" .= ver, "web" .= game, "migrate" .= tool]

cleanupTests :: Images -> Images -> IO ()
cleanupTests saved release = do
  removed <- newIORef []
  warnings <- newIORef (0 :: Int)
  inspections <- newIORef (0 :: Int)
  let owner = "ahroom000000000001"
      old = replicate 64 'c'
      ident = "sha256:" ++ replicate 64 'd'
      client = "arkham-room-tw:" ++ take 24 old
      activeClient = "arkham-room-tw:" ++ take 24 (sourceKey saved)
      current = saved {web = activeClient}
      base = "arkham-room-web:worktree-" ++ old
      tool = "arkham-room-migrate:worktree-" ++ old
      check tag project key translation busy moved = do
        writeIORef inspections 0
        let run args = case args of
              "image":"ls":_ -> pure (C.pack (tag ++ " " ++ ident))
              ["image","inspect","--format",_,ref] | ref == tag -> do
                n <- readIORef inspections
                writeIORef inspections (n + 1)
                let actual = if moved && n > 0 then "changed" else ident
                pure (C.pack (actual ++ "|" ++ project ++ "|" ++ key ++ "|" ++ translation))
              ["ps","--all","--quiet","--filter",f] | f == "ancestor=" ++ ident ->
                pure (if busy then "stopped-container" else "")
              ["image","rm","--no-prune",ref] -> modifyIORef' removed (++ [ref]) >> pure ""
              _ -> fail "Unexpected cleanup command"
        cleanupWorktrees run (const (fail "Unexpected cleanup warning")) owner current
      unused tag = check tag owner old "" False False
  mapM_ unused [base,tool,"unrelated:latest","arkham-room-web:sha-" ++ revision saved]
  check client owner old old False False
  check activeClient owner (sourceKey saved) (sourceKey saved) False False
  check client owner old "" False False
  check base "other" old "" False False
  check base owner old "" True False
  check base owner old "" False True
  check base owner (sourceKey saved) "" False False
  mapM_ (\tag -> check tag owner (sourceKey saved) "" False False) [web saved,migrate saved]
  cleanupWorktrees (const (fail "Release cleanup")) (const (fail "Release warning")) owner release
  cleanupWorktrees (const (problem "Docker unavailable")) (\_ -> modifyIORef' warnings (+1)) owner saved
  actual <- readIORef removed
  count <- readIORef warnings
  unless (actual == [base,tool,client] && count == 1) $ fail "Unsafe worktree image cleanup"

#ifndef mingw32_HOST_OS
-- Restrict PATH to a private fixture so the test can never call a real engine.
cachedImages :: FilePath -> Images -> Images -> IO ()
cachedImages root saved local = do
  path <- getEnv "PATH"
  let fake = root </> "docker"
      marker = root </> "config/worktree-build.json"
      pullLog = root </> "pulls"
      run = prepare "ahroom000000000001" root root (const (pure ()))
      fixture images translation = do
        let source = if null (sourceKey images) then "" else "|" ++ sourceKey images
        writeFile fake $ unlines
          [ "#!/bin/sh"
          , "case \"$*\" in"
          , "  pull*) echo pull >> \"$PATH/pulls\"; exit 1 ;;"
          , "  'image inspect --format '*io.arkhamhost.translation*) echo '" ++ translation ++ "' ;;"
          , "  'image inspect --format '*) echo '" ++ revision images ++ "|" ++ schema images ++ source ++ "' ;;"
          , "  'image inspect '*) exit 0 ;;"
          , "  *) exit 1 ;;"
          , "esac"
          ]
        p <- getPermissions fake
        setPermissions fake p {executable = True}
  bracket_ (setEnv "PATH" root) (setEnv "PATH" path) $ do
    savedKey <- frontendIdentity (root </> "native") saved
    fixture saved savedKey
    active <- run "start"
    unless (web active == "arkham-room-tw:" ++ take 24 savedKey && migrate active == migrate saved) $
      fail "Cached worktree images were not reused"
    badLabels <- try (run "release") :: IO (Either Problem Images)
    unless (either (const True) (const False) badLabels) $ fail "Mismatched image revision was accepted"
    fixture local savedKey
    badTranslation <- try (run "release") :: IO (Either Problem Images)
    unless (either (const True) (const False) badTranslation) $ fail "Stale localized image was accepted"
    releaseKey <- frontendIdentity (root </> "native") local
    fixture local releaseKey
    selected <- run "release"
    reopened <- loadImages root
    unless (web selected == "arkham-room-tw:" ++ take 24 releaseKey && web reopened == web saved) $
      fail "One-time release selection replaced the saved worktree"
    worktree <- C.readFile marker
    removeFile marker
    writeFile pullLog ""
    standalone <- run "start"
    pulls <- readFile pullLog
    unless (web standalone == web selected && migrate standalone == migrate selected && null pulls) $
      fail "Ordinary start did not preserve the explicit standalone source selection"
    fixture local savedKey
    unavailable <- try (run "start") :: IO (Either Problem Images)
    attempts <- readFile pullLog
    unless (either (const True) (const False) unavailable && not (null attempts)) $
      fail "Unavailable standalone source did not fall back to release resolution"
    C.writeFile marker worktree

releaseUpdates :: FilePath -> Images -> IO ()
releaseUpdates root saved = do
  oldPath <- getEnv "PATH"
  let fake = root </> "docker"
      modeFile = root </> "mode"
      invocationLog = root </> "docker.log"
      clients = root </> "clients"
      cacheFile = root </> "config/release.json"
      marker = root </> "config/worktree-build.json"
      native = root </> "native"
      gameA = digest '1'
      toolA = digest '2'
      gameB = digest '3'
      toolB = digest '4'
      digest digit = registry ++ "@sha256:" ++ replicate 64 digit
      revA = replicate 40 'c'
      revB = replicate 40 'd'
      ver = "0.1.66"
      prepareRelease = prepare "ahroom000000000001" root root (const (pure ())) "release"
      check ok = unless ok . fail
      run mode = writeFile modeFile (mode ++ "\n") >> prepareRelease
      rejects mode = do
        result <- try (run mode) :: IO (Either Problem Images)
        check (either (const True) (const False) result) ("Accepted invalid publication " ++ mode)
  removeFile cacheFile
  writeFile clients ""
  writeFile invocationLog ""
  writeFile fake $ unlines
    [ "#!/bin/sh"
    , "printf '%s\n' \"$*\" >> \"$PATH/docker.log\""
    , "read -r mode < \"$PATH/mode\""
    , "rev_a='" ++ revA ++ "'; rev_b='" ++ revB ++ "'"
    , "game_a='" ++ gameA ++ "'; game_b='" ++ gameB ++ "'"
    , "tool_a='" ++ toolA ++ "'; tool_b='" ++ toolB ++ "'"
    , "ver='" ++ ver ++ "'"
    , "find_client() {"
    , "  while read -r tag key rev; do"
    , "    if [ \"$tag\" = \"$1\" ]; then return 0; fi"
    , "  done < \"$PATH/clients\""
    , "  return 1"
    , "}"
    , "case \"$1 $2\" in"
    , "  'pull --platform')"
    , "    [ \"$3\" = linux/amd64 ] || exit 2"
    , "    if [ \"$mode\" = offline ] || { [ \"$mode\" = partial ] && [ \"$4\" = '" ++ registry ++ ":migrate-main' ]; }; then"
    , "      echo 'network is unreachable' >&2; exit 1"
    , "    fi ;;"
    , "  'image inspect')"
    , "    if [ \"$3\" != --format ]; then"
    , "      case \"$3\" in"
    , "        arkham-room-tw:*) find_client \"$3\" ;;"
    , "        postgres@sha256:*) exit 0 ;;"
    , "        *) exit 1 ;;"
    , "      esac"
    , "      exit $?"
    , "    fi"
    , "    case \"$5\" in"
    , "      '" ++ registry ++ ":main')"
    , "        [ \"$4\" = '{{json .RepoDigests}}' ] || exit 3"
    , "        case \"$mode\" in"
    , "          malformed-digest) printf '[\"another.invalid/game@sha256:123\"]\n' ;;"
    , "          ambiguous-digest) printf '[\"%s\",\"%s\"]\n' \"$game_a\" \"$game_b\" ;;"
    , "          old|wrong-schema|malformed-label) printf '[\"%s\"]\n' \"$game_a\" ;;"
    , "          *) printf '[\"%s\"]\n' \"$game_b\" ;;"
    , "        esac ;;"
    , "      '" ++ registry ++ ":migrate-main')"
    , "        [ \"$4\" = '{{json .RepoDigests}}' ] || exit 3"
    , "        case \"$mode\" in new|failed-localize) ref=$tool_b ;; *) ref=$tool_a ;; esac"
    , "        printf '[\"%s\"]\n' \"$ref\" ;;"
    , "      \"$game_a\"|\"$tool_a\")"
    , "        if [ \"$mode\" = malformed-label ]; then rev=invalid; else rev=$rev_a; fi"
    , "        if [ \"$mode\" = wrong-schema ] && [ \"$5\" = \"$tool_a\" ]; then ver=0.1.67; fi"
    , "        printf '%s|%s\n' \"$rev\" \"$ver\" ;;"
    , "      \"$game_b\"|\"$tool_b\") printf '%s|%s\n' \"$rev_b\" \"$ver\" ;;"
    , "      arkham-room-tw:*)"
    , "        find_client \"$5\" || exit 4"
    , "        case \"$4\" in"
    , "          *io.arkhamhost.translation*) printf '%s\n' \"$key\" ;;"
    , "          *) printf '%s|%s\n' \"$rev\" \"$ver\" ;;"
    , "        esac ;;"
    , "      *) exit 3 ;;"
    , "    esac ;;"
    , "  'buildx build')"
    , "    [ \"$mode\" != failed-localize ] || exit 5"
    , "    while [ \"$#\" -gt 0 ]; do"
    , "      case \"$1\" in"
    , "        --tag) tag=$2; shift ;;"
    , "        --label)"
    , "          case \"$2\" in"
    , "            org.opencontainers.image.revision=*) rev=${2#*=} ;;"
    , "            io.arkhamhost.translation=*) key=${2#*=} ;;"
    , "          esac; shift ;;"
    , "      esac"
    , "      shift"
    , "    done"
    , "    printf '%s %s %s\n' \"$tag\" \"$key\" \"$rev\" >> \"$PATH/clients\" ;;"
    , "  'container inspect')"
    , "    read -r tag key rev < \"$PATH/clients\""
    , "    printf '%s\n' \"$tag\" ;;"
    , "  *) exit 2 ;;"
    , "esac"
    ]
  permissions <- getPermissions fake
  setPermissions fake permissions {executable = True}
  bracket_ (setEnv "PATH" root) (setEnv "PATH" oldPath) $ do
    mapM_ rejects ["partial","wrong-schema","wrong-revision","malformed-digest","ambiguous-digest","malformed-label"]
    readFile clients >>= \built -> check (null built) "An invalid pair reached Buildx"
    first <- run "old"
    check (revision first == revA && schema first == ver && migrate first == toolA)
      "Release did not bind the first pair"
    rememberRelease root first
    originalCache <- L.readFile cacheFile
    forM_ ["offline","partial","wrong-revision"] $ \mode -> do
      cached <- run mode
      check (web cached == web first && migrate cached == toolA) "Incomplete update replaced the cached pair"
      cache <- L.readFile cacheFile
      check (cache == originalCache) "Fallback changed saved release metadata"
    persistedWorktree <- loadImages root
    check (web persistedWorktree == web saved) "Release overrode saved worktree selection"
    removeFile marker
    persistedRelease <- loadImages root
    check (web persistedRelease == gameA && migrate persistedRelease == toolA)
      "Cache persisted a localized tag or a moving registry tag"
    resumed <- reconnect persistedRelease (replicate 64 'a')
    check (web resumed == web first && migrate resumed == toolA) "Validated release could not reconnect"
    rejects "failed-localize"
    newer <- run "new"
    check (revision newer == revB && web newer /= web first && migrate newer == toolB)
      "Updated release did not bind the new pair and regenerate the localized image key"
    oldCache <- L.readFile cacheFile
    check (oldCache == originalCache) "Release preparation replaced the last healthy cache"
    rememberRelease root newer
    cachedNew <- run "offline"
    check (web cachedNew == web newer && migrate cachedNew == toolB) "Offline restart selected the wrong release"
    logText <- readFile invocationLog
    let builtWith rev game = ("--build-context game-source=https://github.com/KiringYJ/ArkhamHorror.git#"
          ++ rev ++ " --build-arg GAME=" ++ game) `isInfixOf` logText
    check (builtWith revA gameA && builtWith revB gameB) "Localized build used unpinned inputs"
    let expectedCache = frontendIdentity native persistedRelease
    key <- expectedCache
    check (web first == "arkham-room-tw:" ++ take 24 key) "Release cache cannot find the localized image"
#endif
