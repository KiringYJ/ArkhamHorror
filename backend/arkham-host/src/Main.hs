{-# LANGUAGE CPP #-}
module Main where

import Common
import Controller
import Control.Concurrent
import Control.Concurrent.Async (race_, withAsync, link)
import Control.Exception
import Control.Monad
import qualified Data.ByteString.Char8 as C
import Data.Char (isDigit, isHexDigit)
import Data.List (stripPrefix)
import GHC.IO.Handle.Lock
import Network.Socket
import Network.Wai.Handler.Warp hiding (run)
import System.Directory
import System.Environment
import System.Exit
import System.FilePath
import System.IO
import System.IO.Error (catchIOError)
import qualified Tunnel
#ifndef mingw32_HOST_OS
import System.Posix.Files (setFileCreationMask)
#endif

main :: IO ()
main = withSocketsDo $ do
#ifndef mingw32_HOST_OS
  void (setFileCreationMask 0o077)
#endif
  hSetEncoding stdout utf8
  args <- getArgs
  home <- case filter (/= "--no-browser") args of
    [] -> defaultHome
    ["--data-dir",path] | isAbsolute path -> pure path
    _ -> die "Usage: arkham-host [--no-browser] [--data-dir ABSOLUTE_PATH]"
  runPanel home ("--no-browser" `notElem` args)

defaultHome :: IO FilePath
#ifdef mingw32_HOST_OS
defaultHome = (</> "ArkhamHost") <$> getEnv "LOCALAPPDATA"
#else
defaultHome = (</> ".local/share/arkham-host") <$> getHomeDirectory
#endif

runPanel :: FilePath -> Bool -> IO ()
runPanel home openBrowser = do
  createDirectoryIfMissing True home
  let entry = home </> "control.url.txt"
      browse url = when openBrowser $ catchIOError (openPath url) (const (pure ()))
  withBinaryFile (home </> "instance.lock") AppendMode $ \lock -> do
    primary <- hTryLock lock ExclusiveLock
    if primary
      then catch (serve home entry browse) $ \(_ :: Problem) ->
        die "Could not initialize the host. Check the saved configuration and database key before retrying."
      else do
        url <- catchIOError (readFile' entry) (const (pure ""))
        if validEntry url then browse url else die "Another host manager is starting."

validEntry :: String -> Bool
validEntry url = case stripPrefix "http://127.0.0.1:" url of
  Nothing -> False
  Just rest -> case span isDigit rest of
    (digits,'/':'#':key) -> not (null digits) && length digits <= 5 && length key == 64 && all isHexDigit key
    _ -> False

serve :: FilePath -> FilePath -> (String -> IO ()) -> IO ()
serve home entry browse = do
  app <- canonicalizePath "backend/arkham-host/app"
  dist <- canonicalizePath "frontend/dist-host"
  room <- newRoom app home
  let listenLocal sock = do
        bind sock (SockAddrInet 0 (tupleToHostAddress (127,0,0,1)))
        listen sock 16
        port <- socketPort sock
        key <- token 32
        let host = "127.0.0.1:" ++ show port
            url = "http://" ++ host ++ "/#" ++ key
            notify = do
              atomic entry url
              putStrLn "Keep this window open. Do not share the private admin URL."
              putStrLn url
              hFlush stdout
              browse url
            settings = setBeforeMainLoop notify $ setTimeout 10 defaultSettings
            run = runSettingsSocket settings sock (application dist (C.pack host) (C.pack key) room)
        withAsync (watch room) $ \watcher -> do
          link watcher
          race_ run (takeMVar (done room) >> threadDelay 300000)
      cleanup = finally (Tunnel.close (tunnel room)) (catchIOError (removeFile entry) (const (pure ())))
  finally (bracket (socket AF_INET Stream defaultProtocol) close listenLocal) cleanup
