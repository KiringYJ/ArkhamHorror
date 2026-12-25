module Main where

import Common
import Controller
import Control.Concurrent (takeMVar)
import Control.Exception (finally)
import Control.Monad (forM_, unless, void)
import Data.Aeson
import qualified Data.ByteString.Char8 as B
import qualified Data.ByteString.Lazy as BL
import Data.IORef (readIORef)
import Data.List (stripPrefix)
import qualified Docker
import qualified Images
import Network.HTTP.Client
import Network.HTTP.Types
import Network.Wai.Handler.Warp (testWithApplication)
import System.Directory
import System.Environment (lookupEnv)
import qualified Stack
import System.FilePath
import System.Timeout (timeout)
import qualified HostStackTests
import qualified ImageTests
import qualified TunnelTests
import qualified VerifyTests

main :: IO ()
main = do
  ImageTests.runTests
  HostStackTests.runTests
  TunnelTests.runTests
  VerifyTests.runTests
  getTemporaryDirectory >>= flip withTempDir controllerTests
  expected <- lookupEnv "ARKHAM_HOST_SMOKE_REVISION"
  forM_ expected publishedStartup

-- Only the trusted post-publish job opts into Docker. Use the launcher's
-- normal release path with a fresh project and an in-memory database.
publishedStartup :: String -> IO ()
publishedStartup expected = do
  unless (Stack.isHex 40 expected) $ fail "Expected a full published commit"
  applicationDir <- canonicalizePath "app"
  temp <- getTemporaryDirectory
  withTempDir temp $ \dir -> do
    pending <- Images.loadImages dir
    s <- Stack.initialize applicationDir dir putStrLn True pending
    let project = Stack.identity s
        docker = Docker.checked 30 False "Docker smoke test"
        owned = B.lines <$> docker ["image","ls","--no-trunc","--filter",
          "label=io.arkhamhost.project=" ++ project,"--format","{{.Repository}}:{{.Tag}} {{.ID}}"]
        cleanup = do
          rows <- owned
          mapM_ B.putStrLn rows
          void $ Stack.compose s 90 "Stop test room" ["down","--timeout","15"]
          forM_ rows $ \row -> case words (B.unpack row) of
            [tag,ident] | Just key <- stripPrefix "arkham-room-tw:" tag, Stack.isHex 24 key -> do
              refs <- docker ["ps","--all","--quiet","--filter","ancestor=" ++ ident]
              actual <- docker ["image","inspect","--format",
                "{{.Id}} {{index .Config.Labels \"io.arkhamhost.project\"}}",tag]
              unless (B.null (B.strip refs) && B.words actual == map B.pack [ident,project]) $
                fail "Preserving changed or referenced smoke image"
              void $ docker ["image","rm","--no-prune",tag]
            _ -> fail "Unexpected test image"
          remaining <- owned
          unless (null remaining) $ fail "Smoke test images remain"
    putStrLn ("Published Host test project " ++ project)
    prior <- owned
    unless (null prior && Stack.trial s && maybe False (Stack.isHex 12) (stripPrefix "ahtest" project)) $
      fail "Expected an unused test project"
    flip finally cleanup $ do
      Stack.launch s "release"
      active <- Stack.images <$> readIORef (Stack.selected s)
      ready <- Stack.ready s
      unless (ready && Images.revision active == expected && null (Images.sourceKey active)) $
        fail "Host did not launch the expected published pair"
      putStrLn ("Published Host startup passed for " ++ expected)

controllerTests :: FilePath -> IO ()
controllerTests home = do
  app <- canonicalizePath "app"
  room <- newRoom app home
  let host = "127.0.0.1:4321"
      origin = "http://" <> host
      auth = [("Host",host), ("X-Host-Key","test-key")]
      post = ("Origin",origin) : (hContentType,"application/json") : auth
  writeFile (home </> "index.html") "panel"
  testWithApplication (pure (application home host "test-key" room)) $ \port -> do
    manager <- newManager defaultManagerSettings
    base <- parseRequest ("http://127.0.0.1:" ++ show port)
    let request route headers body expected = do
          let req = base { path = route, method = if BL.null body then "GET" else "POST"
                         , requestHeaders = headers, requestBody = RequestBodyLBS body }
          res <- httpLbs req manager
          unless (responseStatus res == expected) $ fail ("Unexpected HTTP status " ++ show (responseStatus res))
          pure (responseBody res)
        action a = encode (object ["action" .= (a :: String)])
    "panel" <- request "/" [("Host",host)] "" status200
    _ <- request "/state" [] "" status403
    _ <- request "/state" [("Host",host)] "" status403
    _ <- request "/state" (("Origin","https://example.org"):auth) "" status403
    _ <- request "/state" [("Host","example.org"),("X-Host-Key","test-key")] "" status403
    body <- request "/state" auth "" status200
    let contains part = B.isInfixOf part (BL.toStrict body)
    unless (contains "\"up\":false" && contains "\"public\":\"\"" &&
            not (any contains ["jwt","test-key","password"])) $ fail "Unexpected private state"
    _ <- request "/action" auth (action "exit") status403
    _ <- request "/action" post (BL.replicate 4097 32) status400
    _ <- request "/action" post "{" status400
    _ <- request "/action" post (action "backup") status409
    _ <- request "/action" post (action "unknown") status409
    _ <- request "/action" post (action "exit") status202
    Just () <- timeout 1000000 (takeMVar (done room))
    pure ()
