{-# LANGUAGE PackageImports #-}
module Common where

import Control.Exception
import Control.Monad (filterM)
import Crypto.Hash (Digest, SHA256, hashlazy)
import "crypton" Crypto.Random (getRandomBytes)
import qualified Data.ByteString as BS
import qualified Data.ByteString.Lazy as BL
import Data.Char (toUpper)
import Data.List (isPrefixOf)
import qualified Data.Text as T
import qualified Data.Text.Encoding as T
import Numeric (showHex)
import System.Directory
import System.Environment (getEnvironment, lookupEnv)
import System.FilePath
import System.Info (os)
import System.IO

data Problem = Problem String | NeedBuild String deriving Show
instance Exception Problem

problem, needBuild :: String -> IO a
problem = throwIO . Problem
needBuild = throwIO . NeedBuild

token :: Int -> IO String
token n = concatMap hex . BS.unpack <$> getRandomBytes n
  where hex b = (if b < 16 then "0" else "") ++ showHex b ""

sha256 :: FilePath -> IO String
sha256 path = withBinaryFile path ReadMode $ \h -> do
  bytes <- BL.hGetContents h
  show <$> evaluate (hashlazy bytes :: Digest SHA256)

atomic :: FilePath -> String -> IO ()
atomic path contents = bracketOnError
  (openBinaryTempFile (takeDirectory path) ".host.tmp")
  (\(tmp,h) -> finally (hClose h) (removeFile tmp))
  $ \(tmp,h) -> do
    BS.hPut h (T.encodeUtf8 (T.pack contents))
    hClose h
    renameFile tmp path

withTempDir :: FilePath -> (FilePath -> IO a) -> IO a
withTempDir parent = bracket create removeDirectoryRecursive
  where
    create = do
      path <- (parent </>) . ("trial-" ++) <$> token 12
      createDirectory path
      pure path

cleanEnv :: IO [(String,String)]
cleanEnv = filter safe <$> getEnvironment
  where
    safe (key,_) = not (any (\prefix -> isPrefixOf prefix (map toUpper key))
                       ["AH_", "COMPOSE_", "TUNNEL_", "CLOUDFLARED_"])

dockerPath :: IO FilePath
dockerPath = do
  pf <- lookupEnv "ProgramFiles"
  local <- lookupEnv "LOCALAPPDATA"
  let candidates = [home </> "Docker/Docker/resources/bin/docker.exe" | Just home <- [pf,local]]
                ++ [home </> "Programs/DockerDesktop/resources/bin/docker.exe" | Just home <- [local]]
  paths <- if os == "mingw32" then filterM doesFileExist candidates else pure []
  case paths of
    path:_ -> pure path
    [] -> findExecutable "docker" >>= maybe (problem "找不到 Docker。請確認已安裝 Docker 和 Docker Compose。") pure
