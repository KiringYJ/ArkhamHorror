{-# LANGUAGE CPP #-}
{-# LANGUAGE OverloadedStrings #-}

-- Only announce a Quick Tunnel after both cloudflared and the public endpoint
-- confirm that Cloudflare Access protects the game.
module Tunnel
  ( Tunnel, newTunnel, start, close, current, recipients, shareUnavailable
  , gate, arguments, startWith
  ) where

import Common (atomic, cleanEnv, problem, sha256)
import Control.Concurrent
import Control.Exception
import Control.Monad
import qualified Data.ByteString as B
import qualified Data.ByteString.Char8 as C
import Data.Char (isAsciiLower, isDigit, toLower)
import Data.List (isInfixOf, nub, stripPrefix)
import Data.Maybe (isJust, listToMaybe, mapMaybe)
import Data.Unique (Unique, newUnique)
import Network.HTTP.Client
import Network.HTTP.Client.TLS (tlsManagerSettings)
import Network.HTTP.Types.Status (statusCode)
import System.Directory
import System.FilePath
import System.IO
import System.Process
import System.Timeout (timeout)
import Text.Read (readMaybe)
#ifdef mingw32_HOST_OS
import Foreign (Ptr, Int32, Word32, nullPtr, allocaBytes, fillBytes, pokeByteOff)
#else
import System.Posix.Signals (sigKILL, signalProcess)
#endif

splitOn :: Char -> String -> [String]
splitOn separator input = case break (== separator) input of
  (part, []) -> [part]
  (part, _ : rest) -> part : splitOn separator rest

label :: String -> Bool
label s = not (null s) && length s <= 63 && take 1 s /= "-" && last s /= '-'
  && all (\c -> isAsciiLower c || isDigit c || c == '-') s

recipients :: String -> Either String [String]
recipients input
  | length input <= 1400 && not (null addresses) && length addresses <= 4
      && all valid addresses = Right addresses
  | otherwise = Left "請填一至四個完整的電子郵件地址，以逗號或換行分隔。請勿使用萬用字元。"
 where
  addresses = nub . words $ map (\c -> if c `elem` (",;，；、" :: String) then ' ' else toLower c) input
  localPart s = not (null s) && all (\c -> isAsciiLower c || isDigit c || c `elem` ("_%'+-" :: String)) s
  valid address = case splitOn '@' address of
    [name, domain] ->
      let parts = splitOn '.' domain
      in length address <= 254 && length name <= 64 && take 1 name /= "-"
        && all localPart (splitOn '.' name) && length parts >= 2 && all label parts
        && length (last parts) >= 2 && all isAsciiLower (last parts)
    _ -> False

version :: String
version = "2026.12.2"

binaryName, expectedHash :: String
#ifdef mingw32_HOST_OS
binaryName = "cloudflared-windows-amd64.exe"
expectedHash = "6957105acaf646bd45a85f651057bde93738a7124dc41d6324f8abfe530a7264"
#else
binaryName = "cloudflared-linux-amd64"
expectedHash = "758796d8fdea3c095a6899865e50a7a80b99d12d63a6e0e881ac14dcb1da51c2"
#endif

getBinary :: Manager -> FilePath -> IO FilePath
getBinary manager root = do
  let dir = root </> "bin" </> version
      target = dir </> binaryName
      downloadFailed = problem "下載連線工具失敗。請確認 GitHub Releases 可正常存取，再按「開放邀請」。"
  createDirectoryIfMissing True dir
  exists <- doesFileExist target
  valid <- if exists then (== expectedHash) <$> sha256 target else pure False
  unless valid $ do
    req <- parseRequest $ "https://github.com/cloudflare/cloudflared/releases/download/" ++ version ++ "/" ++ binaryName
    bracketOnError (openBinaryTempFile dir "cloudflared.partial")
      (\(part, h) -> hClose h `finally` removeFile part) $ \(part, h) -> do
        let writeBody reader left = do
              chunk <- brRead reader
              unless (B.null chunk) $ do
                when (B.length chunk > left) $ problem "下載檔案大小異常，已停止。"
                B.hPut h chunk
                writeBody reader (left - B.length chunk)
        result <- timeout 65000000 (withResponse req manager $ \response -> do
          unless (statusCode (responseStatus response) == 200) downloadFailed
          writeBody (responseBody response) (128 * 1024 * 1024))
          `catch` \(_ :: HttpException) -> downloadFailed
        unless (isJust result) downloadFailed
        hClose h
        digest <- sha256 part
        unless (digest == expectedHash) $ problem "連線工具的檔案雜湊不符，已停止，未開放外部連線。"
#ifndef mingw32_HOST_OS
        permissions <- getPermissions part
        setPermissions part (setOwnerExecutable True permissions)
#endif
        renameFile part target
  pure target

-- Inspect structured banner fields, never use arbitrary URLs from log output.
quickUrl :: String -> Maybe String
quickUrl raw = do
  hostname <- stripPrefix "https://" raw
  case break (== '.') hostname of
    (name, ".trycloudflare.com") | label name && length name >= 2
      && name `notElem` ["www", "login", "api"] -> Just raw
    _ -> Nothing

data Banner = Banner
  { protected :: Bool, otp :: Bool, allowed :: Bool, origin :: Bool
  , connected :: Bool, address :: Maybe String
  }

emptyBanner :: Banner
emptyBanner = Banner False False False False False Nothing

readBanner :: String -> Int -> Banner -> String -> Either String Banner
readBanner game count previous line
  | "Your quick Tunnel has been created!" `isInfixOf` line =
      Left "連線工具沒有啟用信箱驗證，已立即關閉。"
  | otherwise = Right Banner
      { protected = protected previous || "Your protected quick Tunnel has been created!" `isInfixOf` line
      , otp = otp previous || "Authentication: One-Time PIN" `isInfixOf` line
      , allowed = allowed previous || any matchesCount fields
      , origin = origin previous || ["Local", "origin:", game] `elem` fields
      , connected = connected previous || "Registered tunnel connection" `isInfixOf` line
      , address = case listToMaybe (mapMaybe quickUrl $ words line) of
          Nothing -> address previous
          url -> url
      }
 where
  fields = map words (splitOn '|' line)
  matchesCount ["Allowed","recipients:",n,unit] = n == show count && unit `elem` ["address","addresses"]
  matchesCount _ = False

confirmed :: Banner -> Maybe String
confirmed b = guard (protected b && otp b && allowed b && origin b && connected b) >> address b

gate :: Int -> String -> Either String Bool
gate 200 _ = Left "未登入就能讀取遊戲資料，已立即停止分享。"
gate status location = Right $ status == 302 &&
  takeWhile (`notElem` ("?#" :: String)) location == "https://login.trycloudflare.com/authorize"

checkGate :: Manager -> String -> IO Bool
checkGate manager url = do
  unless (isJust $ quickUrl url) $ problem "暫時網址有誤。"
  req <- parseRequest $ url ++ "/api/v1/capabilities"
  let probe = do
        response <- httpNoBody req
          { redirectCount = 0, requestHeaders = [("Cache-Control","no-store")], cookieJar = Nothing } manager
        let location = maybe "" C.unpack (lookup "Location" $ responseHeaders response)
        either problem pure $ gate (statusCode $ responseStatus response) location
  (== Just True) <$> timeout 6000000 (probe `catch` \(_ :: HttpException) -> pure False)

arguments :: FilePath -> String -> [String] -> [String]
arguments config game addresses =
  ["tunnel", "--config", config, "--no-autoupdate", "--metrics", "127.0.0.1:0", "--url", game]
  ++ concatMap (\mail -> ["--allowed-mail", mail]) addresses

-- The session ID prevents a late probe from re-enabling a closed invitation.
data Session = Private | Starting Unique | Active Unique ProcessHandle (IO ()) (Maybe (String, Int))
newtype Tunnel = Tunnel (MVar Session)

newTunnel :: IO Tunnel
newTunnel = Tunnel <$> newMVar Private

stop :: Session -> IO ()
stop (Active _ child release _) = do
  exited <- getProcessExitCode child
  when (not $ isJust exited) (terminateProcess child) `finally` release
  done <- timeout 4000000 (waitForProcess child)
  unless (isJust done) $ do
#ifdef mingw32_HOST_OS
    terminateProcess child
#else
    getPid child >>= mapM_ (signalProcess sigKILL)
#endif
    void $ waitForProcess child
stop _ = pure ()

close :: Tunnel -> IO ()
close (Tunnel state) = modifyMVar_ state $ \s -> stop s >> pure Private

current :: Tunnel -> IO (Maybe (String, Int))
current (Tunnel state) = modifyMVar state $ \s -> case s of
  Active _ child _ (Just info) -> do
    exited <- getProcessExitCode child
    if isJust exited then stop s >> pure (Private, Nothing) else pure (s, Just info)
  _ -> pure (s, Just ("", 0))

-- Drain both streams throughout the session so a full pipe cannot stall the tunnel.
readLogs :: Handle -> String -> Int -> MVar (Either String String) -> IO ()
readLogs h game count result = loop emptyBanner
 where
  loop banner = do
    line <- C.unpack <$> C.hGetLine h
    case readBanner game count banner line of
      Left message -> void $ tryPutMVar result (Left message)
      Right next -> case confirmed next of
        Nothing -> loop next
        Just url -> do
          void $ tryPutMVar result (Right url)
          forever $ void (C.hGetLine h)

-- Re-enable after the fix for cloudflare/cloudflared#1752 has been verified
-- with sustained multiplayer play through a protected Quick Tunnel.
shareUnavailable :: Maybe String
shareUnavailable = Just "Cloudflare Quick Tunnel 的工作階段可能在驗證後數秒內失效（#1752），暫停開放邀請。遠端遊玩請直接部署到 VPS。"

start :: Tunnel -> FilePath -> String -> String -> IO ()
start tunnel root game addresses = do
  mapM_ problem shareUnavailable
  startWith getBinary checkGate tunnel root game addresses

-- Inject only the two network operations so offline tests exercise the actual
-- process lifecycle, banner parsing, gate ordering and cleanup.
startWith :: (Manager -> FilePath -> IO FilePath) -> (Manager -> String -> IO Bool)
          -> Tunnel -> FilePath -> String -> String -> IO ()
startWith download check (Tunnel state) root game raw = mask $ \restore -> do
  ident <- newUnique
  modifyMVar_ state $ \s -> stop s >> pure (Starting ident)
  let cancel = modifyMVar_ state $ \s -> case s of
        Starting k | k == ident -> pure Private
        Active k _ _ _ | k == ident -> stop s >> pure Private
        _ -> pure s
  restore (launch ident) `onException` cancel
 where
  failure = "沒有建立已驗證的連線。請檢查 Cloudflare 連線與網路限制，稍後重試。"
  launch ident = do
    addresses <- either problem pure $ recipients raw
    case stripPrefix "http://127.0.0.1:" game >>= readMaybe of
      Just (n :: Int) | n >= 1024 && n <= 65535 && game == "http://127.0.0.1:" ++ show n -> pure ()
      _ -> problem "本機遊戲網址有誤，沒有開放外部連線。"
    let count = length addresses
        config = root </> "config" </> "quick.yml"
        httpsOnly req = if secure req then pure req else problem "連線工具下載網址有誤。"
    manager <- newManager tlsManagerSettings { managerModifyRequest = httpsOnly }
    binary <- download manager root
    atomic config "{}\n"
    environment <- cleanEnv
    banner <- newEmptyMVar
    let command = (proc binary $ arguments config game addresses)
          { cwd = Just root, env = Just environment, std_in = NoStream }
    child <- modifyMVarMasked state $ \s -> case s of
      Starting k | k == ident -> do
        (p, release) <- spawn command game count banner failure
        pure (Active ident p release Nothing, p)
      _ -> problem failure
    answer <- timeout 80000000 (takeMVar banner)
    url <- maybe (problem failure) (either problem pure) answer
    let probe :: Int -> IO ()
        probe 0 = problem "無法確認外部網址的登入保護，已關閉分享。本機遊戲可繼續使用。"
        probe n = do
          exited <- getProcessExitCode child
          when (isJust exited) $ problem failure
          ok <- check manager url
          unless ok $ threadDelay 1500000 >> probe (n-1)
    probe 15
    modifyMVar_ state $ \s -> case s of
      Active k p release _ | k == ident -> do
        exited <- getProcessExitCode p
        when (isJust exited) $ problem failure
        pure $ Active k p release (Just (url, count))
      _ -> problem failure

spawn :: CreateProcess -> String -> Int -> MVar (Either String String) -> String -> IO (ProcessHandle, IO ())
spawn command game count banner failure =
  bracketOnError createPipe (\(r,w) -> hClose w `finally` hClose r) $ \(r,w) -> do
    (_,_,_,child) <- createProcess command { std_out = UseHandle w, std_err = UseHandle w }
    let abort = terminateProcess child >> void (waitForProcess child)
        finish _ = hClose r `finally` void (tryPutMVar banner (Left failure))
    release <- bindJob child `onException` abort
    void (forkFinally (readLogs r game count banner) finish) `onException` (release >> abort)
    pure (child, release)

-- Closing a Windows console can end the host without running Haskell finalizers.
-- Retain a kill-on-close job for the lifetime of the child, or fail closed.
bindJob :: ProcessHandle -> IO (IO ())
#ifdef mingw32_HOST_OS
bindJob child = do
  let ensure ok = when (ok == 0) $ problem "無法管理連線工具，已停止分享。"
      checked action = do
        ptr <- action
        when (ptr == nullPtr) $ problem "無法管理連線工具，已停止分享。"
        pure ptr
      release ptr = void $ closeHandle ptr
  pid <- getPid child >>= maybe (problem "連線工具已停止。") pure
  bracketOnError (checked $ createJob nullPtr nullPtr) release $ \job -> do
    -- Windows x64 JOBOBJECT_EXTENDED_LIMIT_INFORMATION: LimitFlags at byte 16.
    allocaBytes 144 $ \limits -> do
      fillBytes limits 0 144
      pokeByteOff limits 16 (0x2000 :: Word32)
      setJob job 9 limits 144 >>= ensure
    bracket (checked $ openProcess 0x101 0 (fromIntegral pid)) release $ \process ->
      assignJob job process >>= ensure
    pure (release job)

foreign import stdcall unsafe "CreateJobObjectW" createJob :: Ptr () -> Ptr () -> IO (Ptr ())
foreign import stdcall unsafe "SetInformationJobObject" setJob :: Ptr () -> Word32 -> Ptr () -> Word32 -> IO Int32
foreign import stdcall unsafe "OpenProcess" openProcess :: Word32 -> Int32 -> Word32 -> IO (Ptr ())
foreign import stdcall unsafe "AssignProcessToJobObject" assignJob :: Ptr () -> Ptr () -> IO Int32
foreign import stdcall unsafe "CloseHandle" closeHandle :: Ptr () -> IO Int32
#else
bindJob _ = pure (pure ())
#endif
