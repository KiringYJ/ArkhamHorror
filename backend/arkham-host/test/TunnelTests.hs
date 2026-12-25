{-# LANGUAGE CPP #-}
module TunnelTests (runTests) where

import Common (Problem (..))
import Control.Exception (try)
import Control.Monad (forM_, unless)
import Data.Either (isLeft)
import Data.List (isInfixOf)
import Tunnel
#ifndef mingw32_HOST_OS
import Common (problem, withTempDir)
import Control.Concurrent (threadDelay)
import Control.Exception (finally)
import Data.IORef
import System.Directory
import System.FilePath
import System.Timeout (timeout)
#endif

check :: String -> Bool -> IO ()
check title passed = unless passed $ fail title

reject :: IO () -> IO ()
reject action = do
  result <- try action :: IO (Either Problem ())
  check "Expected a closed tunnel and a user-visible error" (isLeft result)

runTests :: IO ()
runTests = do
  check "Normalize and deduplicate approved recipients" $
    recipients "A+b@example.com， C@EXAMPLE.net\na+b@EXAMPLE.com" ==
    Right ["a+b@example.com", "c@example.net"]
  forM_ ["", " ", "*@domain.test", "a@domain.test --config", "b@@example.org",
         "1@a.io 2@a.io 3@a.io 4@a.io 5@a.io", "a@x", "a.@example.com", "-x@a.io",
         "x@a-.net", "x@-a.net", "x@y.22", "x..y@example.org", replicate 65 'x' ++ "@example.org"] $
    \input -> check "Reject invalid invite lists" $ isLeft (recipients input)
  let login = "https://login.trycloudflare.com/authorize"
  check "Accept only the protected login redirect" $ gate 302 (login ++ "?state=test") == Right True
  forM_ ["https://login.trycloudflare.com.example.org/authorize", login ++ "/other",
         "http://login.trycloudflare.com/authorize", "https://login.trycloudflare.com@fake/authorize"] $
    \location -> check "Reject lookalike login redirect" $ gate 302 location == Right False
  check "Never retry an exposed game" $ isLeft (gate 200 "")
  check "Retry a transient gateway error" $ gate 502 "" == Right False
  let game = "http://127.0.0.1:3000"
      args = arguments "test.yml" game ["a@example.org","b@example.org"]
  check "Always scope the tunnel to both invited addresses" $
    drop 6 args == ["--url", game, "--allowed-mail", "a@example.org", "--allowed-mail", "b@example.org"]
  t <- newTunnel
  paused <- try (start t "" game "a@example.org")
  check "Production sharing rejects valid invitations during suspension" $
    case paused of
      Left (Problem message) -> "#1752" `isInfixOf` message
      _ -> False
  check "Suspended sharing stays private" . (== Just ("",0)) =<< current t
  forM_ ["https://example.org", "http://127.0.0.1:3000@other", "http://127.0.0.1:0"] $
    \origin -> reject $ startWith (\_ _ -> fail "Downloaded for an invalid origin")
      (\_ _ -> fail "Probed an invalid origin") t "" origin "a@example.org"
  check "Invalid invitations stay private" . (== Just ("",0)) =<< current t
#ifndef mingw32_HOST_OS
  temp <- getTemporaryDirectory
  withTempDir temp $ \root -> flip finally (close t) $ do
    createDirectory (root </> "config")
    let file = root </> "test-client"
        url = "https://private-test.trycloudflare.com"
        linesOk = ["INF | Your protected quick Tunnel has been created! |",
                   "INF | " ++ url ++ " |", "INF | Authentication: One-Time PIN (using Cloudflare Access) |",
                   "INF | Allowed recipients: 2 addresses |", "INF | Local origin: " ++ game ++ " |",
                   "INF Registered tunnel connection connIndex=0"]
        launch logs ending probe = do
          writeFile file $ unlines ["#!/bin/sh", "cat >&2 <<'LOG'", unlines logs ++ "LOG", ending]
          permissions <- getPermissions file
          setPermissions file (setOwnerExecutable True permissions)
          startWith (\_ _ -> pure file) (\_ -> probe) t root game "a@example.org b@example.org"
        private = check "Failed tunnel must be torn down" . (== Just ("",0)) =<< current t
        running = "exec sleep 30"
    seen <- newIORef False
    launch linesOk running $ \target -> do
      private
      writeIORef seen True
      pure (target == url)
    check "External verification precedes announcing the URL" =<< readIORef seen
    check "Publish only a verified tunnel" . (== Just (url,2)) =<< current t
    close t
    private
    reject $ launch linesOk running (\_ -> problem "拒絕連線。")
    private
    reject $ launch linesOk running (\_ -> close t >> pure True)
    private
    launch linesOk "while [ ! -f crash ]; do sleep 0.02; done" (const $ pure True)
    writeFile (root </> "crash") ""
    let waitForExit = do
          info <- current t
          unless (info == Nothing) $ threadDelay 10000 >> waitForExit
    check "Report the unexpected exit once" . (== Just ()) =<< timeout 3000000 waitForExit
    private
    let noProbe _ = fail "A malformed banner reached the gate"
    forM_ [0 .. length linesOk-1] $ \i -> do
      reject $ launch (take i linesOk ++ drop (i+1) linesOk) "exit 0" noProbe
      private
    forM_ ["https://login.trycloudflare.com", url ++ ".other", url ++ "@other"] $ \target ->
      reject $ launch (target : take 1 linesOk ++ drop 2 linesOk) "exit 0" noProbe
    result <- timeout 5000000 $ reject $
      launch ("Your quick Tunnel has been created!" : linesOk) running noProbe
    check "Stop an unprotected tunnel immediately" $ result == Just ()
    private
#endif
