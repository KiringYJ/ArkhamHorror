module Main where

import Common
import Controller
import Control.Concurrent (takeMVar)
import Control.Monad (unless)
import Data.Aeson
import qualified Data.ByteString.Char8 as B
import qualified Data.ByteString.Lazy as BL
import Network.HTTP.Client
import Network.HTTP.Types
import Network.Wai.Handler.Warp (testWithApplication)
import System.Directory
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
