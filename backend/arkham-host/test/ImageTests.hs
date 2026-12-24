{-# LANGUAGE CPP #-}
module ImageTests (runTests) where

import Common (Problem (..), problem, withTempDir)
import Control.Exception (try)
import Control.Monad (unless)
import qualified Data.ByteString.Char8 as C
import Data.IORef
import Images
import System.Directory
import System.FilePath ((</>))
#ifndef mingw32_HOST_OS
import Control.Exception (bracket_)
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
    check (web release /= migrate release && null (sourceKey release)) "Invalid release image pair"
    writeFile (config </> ("built-" ++ revision release)) (revision release)
    local <- loadImages root
    check (web local == "arkham-room-web:sha-" ++ revision release) "Missing local release image"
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
    writeFile (native </> "Dockerfile") "FROM scratch"
    a <- frontendIdentity native release
    b <- frontendIdentity native local
    writeFile (native </> "Dockerfile") "FROM scratch\n"
    c <- frontendIdentity native release
    check (a /= b && a /= c && length a == 64) "Localized tag did not track image base and context"
#ifndef mingw32_HOST_OS
    writeFile marker (metadata key)
    cachedImages root saved local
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
      run = prepare "ahroom000000000001" root root (const (pure ()))
      fixture images translation = do
        let source = if null (sourceKey images) then "" else "|" ++ sourceKey images
        writeFile fake $ unlines
          [ "#!/bin/sh"
          , "case \"$*\" in"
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
#endif
