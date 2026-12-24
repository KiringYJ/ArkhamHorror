{-# LANGUAGE CPP, PackageImports #-}
module Common where

import Control.Exception
import Control.Monad (filterM, unless)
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
#ifdef mingw32_HOST_OS
import Foreign (Ptr, Word32, allocaArray, peekArray)
import Foreign.C (CWString, CInt(..), withCWString)
#else
import qualified System.Posix.Files as Posix
#endif

data Problem = Problem String | NeedBuild String | GhcrAuth String deriving Show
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
withTempDir parent action = do
  base <- canonicalizePath parent
  bracket (create base) (cleanup base) (action . fst)
  where
    create base = do
      path <- (base </>) . ("trial-" ++) <$> token 12
      createDirectory path
      identity <- directoryIdentity path
      pure (path, identity)
    cleanup base (path, original) = do
      resolved <- canonicalizePath path
      unless (resolved == path && takeDirectory resolved == base && resolved /= base) $
        problem "暫存資料夾路徑已變更，已保留檔案。"
      current <- directoryIdentity path
      unless (current == original) $ problem "暫存資料夾已被替換，已保留檔案。"
      removeDirectoryRecursive path

-- Never follow a replacement link when checking the directory we created.
#ifdef mingw32_HOST_OS
foreign import ccall unsafe "host_directory_identity"
  directoryId :: CWString -> Ptr Word32 -> IO CInt

directoryIdentity :: FilePath -> IO [Word32]
directoryIdentity path = withCWString path $ \name -> allocaArray 3 $ \buffer -> do
  ok <- directoryId name buffer
  unless (ok /= 0) $ problem "無法確認暫存資料夾的身分，已保留檔案。"
  peekArray 3 buffer
#else
directoryIdentity :: FilePath -> IO (Integer, Integer)
directoryIdentity path = do
  status <- Posix.getSymbolicLinkStatus path
  unless (Posix.isDirectory status) $ problem "暫存資料夾已被替換，已保留檔案。"
  pure (fromIntegral (Posix.deviceID status), fromIntegral (Posix.fileID status))
#endif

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
