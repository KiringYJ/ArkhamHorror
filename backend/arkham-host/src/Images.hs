{-# LANGUAGE CPP #-}

module Images
  ( Images, web, migrate, revision, schema, sourceKey
  , loadImages, prepare, checkoutAvailable, reconnect
  , snapshot, frontendIdentity, cleanupWorktrees
  ) where

import Common (Problem (GhcrAuth), atomic, needBuild, problem, withTempDir)
import Control.Exception (catch, evaluate, throwIO)
import Control.Monad (foldM, forM, forM_, unless, when)
import Crypto.Hash (Context, Digest, SHA256, hashFinalize, hashInit, hashUpdate, hashlazy)
import Data.Aeson (FromJSON (..), eitherDecodeFileStrict, encode, object, withObject, (.:), (.=))
import Data.ByteArray (convert)
import qualified Data.ByteString as B
import qualified Data.ByteString.Char8 as C
import qualified Data.ByteString.Lazy as L
import qualified Data.ByteString.Lazy.Char8 as LC
import Data.List (intercalate, sort, stripPrefix)
import qualified Data.Set as Set
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import Docker (checked, docker, explain, ghcrDenied, publicImage)
import System.Directory
import System.Exit (ExitCode (..))
import System.FilePath
import System.IO (IOMode (ReadMode), withBinaryFile)
import System.IO.Error (catchIOError)
import System.Process
import System.Timeout (timeout)
#ifndef mingw32_HOST_OS
import Data.Bits ((.&.))
import System.Posix.Files (fileMode, getFileStatus)
#endif

data Images = Images
  { revision :: String
  , schema :: String
  , sourceKey :: String
  , web :: String
  , migrate :: String
  }

release :: Images
release = Images "2dac6776766981d36a9a51d6f8276726aee227fc" "0.1.66" ""
  "ghcr.io/kiringyj/arkham-horror@sha256:98b8433b8593c0e2b618fc5847f8cd752623e6b0fb9ee55a7dced969a194e704"
  "ghcr.io/kiringyj/arkham-horror@sha256:9de6447148d1df52d3ec35b5ee0565fbcfdb0e207cc5bc3039f53842a9e0b5f3"

postgres :: String
postgres = "postgres@sha256:e7642ac3e515e24afb33f63eb6a21f3326e4c0ae6110129f5ef206ee48502c93"

releaseSource :: String
releaseSource = "https://github.com/KiringYJ/ArkhamHorror.git#" ++ revision release

localTags :: Images -> Images
localTags images = images
  { web = "arkham-room-web:" ++ tag, migrate = "arkham-room-migrate:" ++ tag }
 where
  tag | null (sourceKey images) = "sha-" ++ revision images
      | otherwise = "worktree-" ++ sourceKey images

hex :: String -> Bool
hex = all (`elem` ("0123456789abcdef" :: String))

validSchema :: String -> Bool
validSchema s = length parts == 3 && all (\p -> not (T.null p) && T.all (\c -> c >= '0' && c <= '9') p) parts
 where parts = T.splitOn "." (T.pack s)

-- Keep the existing installation's worktree-build.json format. Tags are
-- derived from validated metadata, never read as arbitrary Docker arguments.
instance FromJSON Images where
  parseJSON = withObject "Worktree" $ \obj -> do
    rev <- obj .: "revision"
    ver <- obj .: "schema"
    key <- obj .: "source_key"
    unless (length rev == 40 && hex rev && validSchema ver && length key == 64 && hex key) $
      fail "Invalid worktree metadata"
    pure $ localTags (Images rev ver key "" "")

selection, built :: FilePath -> FilePath
selection root = root </> "config" </> "worktree-build.json"
built root = root </> "config" </> ("built-" ++ revision release)

loadRelease :: FilePath -> IO Images
loadRelease root = do
  local <- doesFileExist (built root)
  pure $ if local then localTags release else release

loadImages :: FilePath -> IO Images
loadImages root = do
  saved <- doesFileExist (selection root)
  if saved
    then eitherDecodeFileStrict (selection root) >>= either (const (problem "本機原始碼建置的設定無法讀取。")) pure
    else loadRelease root

schemaFile :: FilePath
schemaFile = "backend/arkham-api/library/Base/Api/Types/Capabilities.hs"

checkout :: FilePath -> FilePath
checkout = takeDirectory . takeDirectory . takeDirectory

checkoutAvailable :: FilePath -> IO Bool
checkoutAvailable app = do
  let root = checkout app
  and <$> sequence [doesPathExist (root </> ".git"), doesFileExist (root </> "Dockerfile"),
                    doesFileExist (root </> schemaFile)]

gitOutput :: FilePath -> [String] -> IO B.ByteString
gitOutput root args = do
  let command = (proc "git" (["-C", root] ++ args)) {std_in = NoStream, std_out = CreatePipe}
  result <- timeout 60000000 $ withCreateProcess command $ \_ out _ ph -> do
    bytes <- maybe (fail "Missing Git output") B.hGetContents out
    code <- waitForProcess ph
    pure (code, bytes)
  case result of
    Just (ExitSuccess, bytes) -> pure bytes
    _ -> fail "Cannot read Git checkout"

stageCheckout :: FilePath -> FilePath -> IO Images
stageCheckout root dest = flip catchIOError (\_ -> problem "無法讀取本機遊戲原始碼。請確認已安裝 Git，並保留完整的專案。") $ do
  rev <- C.unpack . C.strip <$> gitOutput root ["rev-parse", "HEAD"]
  names <- gitOutput root
    [ "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--"
    , ".dockerignore", "Dockerfile", "backend", "contracts", "frontend", "mcp"
    , "infra/migrate.Dockerfile", "migrations", "migrate.sh", "prod.nginxconf"
    , "setup.sql", "start.sh", "web-entrypoint.sh", ":(exclude)backend/arkham-host"
    , ":(exclude)frontend/translation-private"
    ]
  files <- forM (filter (not . B.null) (B.split 0 names)) $
    either (const (fail "Invalid filename encoding")) (pure . T.unpack) . TE.decodeUtf8'
  snapshot root dest rev files

-- All three builds must use exactly the same bytes, including uncommitted edits.
snapshot :: FilePath -> FilePath -> String -> [FilePath] -> IO Images
snapshot root dest rev names = do
  unless (length rev == 40 && hex rev) $ problem "無法確認遊戲版本。"
  let files = Set.toAscList (Set.fromList names)
  forM_ files $ \path -> unless (not (null path) && isRelative path && not (hasDrive path) &&
      all (\s -> s /= ".." && s /= ".") (splitDirectories path)) $
    problem "本機建置的檔案路徑不正確。"
  -- Reject links in parent directories too, including links replacing a
  -- formerly tracked directory. Check each parent once in large checkouts.
  let parents = Set.fromList [dir | p <- files, dir <- init (scanl1 (</>) (splitDirectories p))]
  forM_ parents $ \dir -> rejectLink (root </> dir)
  digest <- foldM stage (hashUpdate hashInit (C.pack rev)) files
  contents <- B.readFile (dest </> schemaFile)
  let (_, found) = B.breakSubstring "schemaRevision = \"" contents
      ver = C.unpack (C.takeWhile (/= '"') (B.drop (B.length "schemaRevision = \"") found))
  unless (validSchema ver) $ problem "無法讀取本機遊戲的資料格式版本。"
  pure $ localTags (Images rev ver (finish digest) "" "")
 where
  stage ctx path = do
    let source = root </> path
        target = dest </> path
    rejectLink source
    exists <- doesFileExist source
    if not exists then pure ctx else do
      createDirectoryIfMissing True (takeDirectory target)
      copyFile source target
#ifdef mingw32_HOST_OS
      let mode = 0
#else
      mode <- fromIntegral . (.&. 0o111) . fileMode <$> getFileStatus target
#endif
      addFile ctx path (B.singleton mode) target

rejectLink :: FilePath -> IO ()
rejectLink path = do
  exists <- doesPathExist path
  when exists $ do
    link <- pathIsSymbolicLink path
    when link $ problem "請勿在建置資料夾放入符號連結。"

finish :: Context SHA256 -> String
finish = show . hashFinalize

addFile :: Context SHA256 -> FilePath -> B.ByteString -> FilePath -> IO (Context SHA256)
addFile ctx path mode file = withBinaryFile file ReadMode $ \h -> do
  bytes <- L.hGetContents h
  let key = TE.encodeUtf8 (T.pack path) <> B.singleton 0 <> mode
      digest = convert (hashlazy bytes :: Digest SHA256) :: B.ByteString
  evaluate $ hashUpdate ctx (key <> digest)

frontendIdentity :: FilePath -> Images -> IO String
frontendIdentity native images = do
  let seed = intercalate "\n" [revision images, sourceKey images, web images]
  rejectLink native
  files <- collect ""
  finish <$> foldM (\ctx p -> addFile ctx p B.empty (native </> p))
    (hashUpdate hashInit (C.pack seed)) files
 where
  collect parent = do
    entries <- sort <$> listDirectory (native </> parent)
    fmap concat $ forM entries $ \name -> do
      let path = if null parent then name else parent ++ "/" ++ name
          file = native </> path
      rejectLink file
      dir <- doesDirectoryExist file
      if dir then collect path else pure [path]

type Note = String -> IO ()

present :: String -> IO Bool
present image = (== ExitSuccess) . fst <$> docker 30 False "檢查映像" ["image","inspect",image]

pull :: Note -> Bool -> String -> String -> IO ()
pull note canBuild image title = do
  cached <- present image
  unless cached $ do
    note $ "正在下載" ++ title ++ "，下載進度可看啟動視窗。"
    let args = ["pull","--platform","linux/amd64",image]
    if canBuild
      then do
        (code, err) <- docker 2700 True ("下載" ++ title) args
        unless (code == ExitSuccess) $ do
          let reason = C.unpack err
          if ghcrDenied reason
            then throwIO $ GhcrAuth "GHCR 拒絕下載私有映像。請確認 Docker 的登入帳號與套件讀取權限。"
            else needBuild $ "無法下載" ++ title ++ "。" ++ explain reason
      else publicImage note 2700 ("下載" ++ title) args

labels :: Images -> [(String, String)]
labels images =
  [ ("org.opencontainers.image.revision", revision images)
  , ("io.arkhamhorror.schemaRevision", schema images)
  ] ++ [("io.arkhamhost.source", sourceKey images) | not (null (sourceKey images))]

verify :: Images -> String -> IO ()
verify images image = do
  let fields = labels images
      template = intercalate "|" ["{{index .Config.Labels " ++ show k ++ "}}" | (k,_) <- fields]
  actual <- checked 30 False "核對版本" ["image","inspect","--format",template,image]
  unless (C.unpack (C.strip actual) == intercalate "|" (map snd fields)) $
    problem "映像版本與指定的 Git 提交或資料格式不符，沒有啟動。"

ownerLabel :: String
ownerLabel = "io.arkhamhost.project"

buildImage :: String -> Note -> Images -> Int -> String -> [String] -> FilePath -> IO ()
buildImage owner note images seconds tag args context = do
  let owned = [(ownerLabel, owner) | not (null (sourceKey images))]
      metadata = concat [["--label", k ++ "=" ++ v] | (k,v) <- owned ++ labels images]
  publicImage note seconds "從原始碼建置" $
    ["buildx","build","--platform","linux/amd64","--load","--progress","plain"] ++
    args ++ metadata ++ ["--tag",tag,context]

buildPair :: String -> Note -> Images -> FilePath -> IO ()
buildPair owner note images source =
  forM_ [(migrate images,"infra/migrate.Dockerfile","資料庫工具"), (web images,"Dockerfile","遊戲")] $
    \(image, file, title) -> do
      cached <- present image
      unless cached $ do
        note $ "正在從原始碼建置" ++ title ++ "，進度可看啟動視窗。"
        let dockerfile = if null (sourceKey images) then file else source </> file
        buildImage owner note images 28800 image ["--file",dockerfile] source
      verify images image

localizedTag :: String -> String
localizedTag key = "arkham-room-tw:" ++ take 24 key

localize :: String -> FilePath -> Note -> Images -> Maybe FilePath -> IO Images
localize owner native note images source = do
  key <- frontendIdentity native images
  let image = localizedTag key
  cached <- present image
  unless cached $ do
    context <- maybe (needBuild "本機繁中網頁映像已移除，請重新建置。") pure source
    note "第一次要編譯繁中遊戲網頁，可能需要幾分鐘。進度顯示在啟動視窗。"
    buildImage owner note images 5400 image
      [ "--build-context", "game-source=" ++ context
      , "--build-arg", "GAME=" ++ web images
      , "--label", "io.arkhamhost.translation=" ++ key ] native
  verify images image
  info <- checked 30 False "核對繁中網頁版本"
    ["image","inspect","--format","{{index .Config.Labels \"io.arkhamhost.translation\"}}",image]
  unless (C.unpack (C.strip info) == key) $ problem "繁中映像版本與本機檔案不符，未啟動。"
  note "繁中網頁已就緒。"
  pure images {web = image}

-- Selecting the release for one launch leaves the stored worktree intact.
prepare :: String -> FilePath -> FilePath -> Note -> String -> IO Images
prepare owner app root note action = do
  pull note False postgres "資料庫"
  images <- if action == "release" then loadRelease root else loadImages root
  available <- checkoutAvailable app
  if action == "build"
    then if available then fromCheckout else fromRelease True
    else if null (sourceKey images) then fromRelease False else do
      key <- frontendIdentity native images
      cached <- and <$> mapM present [web images, migrate images, localizedTag key]
      if cached then do
        mapM_ (verify images) [web images, migrate images]
        localize owner native note images Nothing
      else if available then fromCheckout else fromRelease False
 where
  native = app </> "native"
  fromCheckout = do
    note "正在讀取本機工作樹。"
    tmp <- getTemporaryDirectory
    withTempDir tmp $ \source -> do
      images <- stageCheckout (checkout app) source
      buildPair owner note images source
      ready <- localize owner native note images (Just source)
      atomic (selection root) $ LC.unpack $ encode $ object
        ["revision" .= revision images, "schema" .= schema images, "source_key" .= sourceKey images]
      pure ready
  fromRelease build = do
    images <- if build then do
      let tags = localTags release
      buildPair owner note tags releaseSource
      atomic (built root) (revision release)
      pure tags
    else do
      selected <- loadRelease root
      pair <- if web selected == web release then pure release else do
        cached <- and <$> mapM present [web selected, migrate selected]
        if cached then pure selected else removeFile (built root) >> pure release
      forM_ [(migrate pair, "資料庫工具"), (web pair, "遊戲映像")] $ \(image, title) -> do
        pull note True image title
        verify pair image
      pure pair
    localize owner native note images (Just releaseSource)

-- Several rooms can share an engine. Repository names alone do not prove ownership.
cleanupWorktrees :: ([String] -> IO B.ByteString) -> Note -> String -> Images -> IO ()
cleanupWorktrees run note owner current =
  unless (null (sourceKey current)) $ bestEffort $ do
    rows <- run ["image","ls","--no-trunc","--filter","label=" ++ ownerLabel ++ "=" ++ owner,
                 "--format","{{.Repository}}:{{.Tag}} {{.ID}}"]
    forM_ (lines (C.unpack rows)) $ \row -> case words row of
      [tag, ident] | Just digest <- stripPrefix "sha256:" ident, valid digest ->
        bestEffort (retire tag ident)
      _ -> pure ()
 where
  warn = note "部分舊版映像無法安全清除，將在下次啟動本機版本時重試。"
  bestEffort action = catchIOError (catch action (\(_ :: Problem) -> warn)) (const warn)
  valid key = length key == 64 && hex key
  template = intercalate "|" ("{{.Id}}" :
    ["{{index .Config.Labels " ++ show k ++ "}}" |
      k <- [ownerLabel, "io.arkhamhost.source", "io.arkhamhost.translation"]])
  inspect tag = C.strip <$> run ["image","inspect","--format",template,tag]
  retire tag ident = do
    before <- inspect tag
    case map C.unpack (C.split '|' before) of
      [actual, project, key, translation]
        | actual == ident, project == owner, valid key
        , tag /= web current, tag /= migrate current
        , tag /= web (localTags current)
        , tag == "arkham-room-migrate:worktree-" ++ key ||
          tag == "arkham-room-web:worktree-" ++ key ||
          (valid translation && tag == localizedTag translation) -> do
            refs <- run ["ps","--all","--quiet","--filter","ancestor=" ++ ident]
            when (B.null (C.strip refs)) $ do
              latest <- inspect tag
              when (latest == before) $ do
                _ <- run ["image","rm","--no-prune",tag]
                pure ()
      _ -> pure ()

reconnect :: Images -> String -> IO Images
reconnect images cid = do
  unless (length cid >= 12 && length cid <= 64 && hex cid) $
    problem "無法辨識目前遊戲，請先備份並關房。"
  image <- C.unpack . C.strip <$> checked 30 False "辨識已啟動的遊戲映像"
    ["container","inspect","--format","{{.Config.Image}}",cid]
  case stripPrefix "arkham-room-tw:" image of
    Just key | length key == 24 && hex key -> do
      verify images image
      pure images {web = image}
    _ -> problem "目前執行的是其他版本，請先備份並關房。"
