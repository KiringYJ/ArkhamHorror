{-# LANGUAGE CPP #-}

module Images
  ( Images, web, migrate, revision, schema, sourceKey
  , loadImages, prepare, rememberRelease, sourceRelease, checkoutAvailable, reconnect
  , snapshot, frontendIdentity, cleanupWorktrees
  ) where

import Common (Problem (GhcrAuth), atomic, needBuild, problem, withTempDir)
import Control.Exception (catch, evaluate, throwIO, try)
import Control.Monad (foldM, forM, forM_, unless, when)
import Crypto.Hash (Context, Digest, SHA256, hashFinalize, hashInit, hashUpdate, hashlazy)
import Data.Aeson (FromJSON (..), decode, decodeStrict', eitherDecodeFileStrict, encode, object, withObject, (.:), (.=))
import Data.Aeson.Types (parseMaybe)
import Data.ByteArray (convert)
import qualified Data.ByteString as B
import qualified Data.ByteString.Char8 as C
import qualified Data.ByteString.Lazy as L
import qualified Data.ByteString.Lazy.Char8 as LC
import Data.List (intercalate, isPrefixOf, sort, stripPrefix)
import Data.Maybe (fromMaybe)
import qualified Data.Set as Set
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import Docker (checked, docker, explain, ghcrDenied, publicImage)
import Network.HTTP.Client qualified as HTTP
import Network.HTTP.Client.TLS (tlsManagerSettings)
import Network.HTTP.Types.Status (status200)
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
  , baseWeb :: String
  }

repository, webMain, migrateMain :: String
repository = "ghcr.io/kiringyj/arkham-horror"
webMain = repository ++ ":main"
migrateMain = repository ++ ":migrate-main"

-- Compose needs image references for inspection before the first launch.
-- An empty revision marks this pair as unresolved and cannot start a room.
pendingRelease :: Images
pendingRelease = Images "" "" "" webMain migrateMain webMain

sourceRepository :: String
sourceRepository = "https://github.com/KiringYJ/ArkhamHorror.git"

postgres :: String
postgres = "postgres@sha256:e7642ac3e515e24afb33f63eb6a21f3326e4c0ae6110129f5ef206ee48502c93"

releaseSource :: Images -> String
releaseSource images = sourceRepository ++ "#" ++ revision images

localTags :: Images -> Images
localTags images = images
  { web = localWeb, migrate = "arkham-room-migrate:" ++ tag, baseWeb = localWeb }
 where
  localWeb = "arkham-room-web:" ++ tag
  tag | null (sourceKey images) = "sha-" ++ revision images
      | otherwise = "worktree-" ++ sourceKey images

hex :: String -> Bool
hex = all (`elem` ("0123456789abcdef" :: String))

validRevision :: String -> Bool
validRevision rev = length rev == 40 && hex rev

validRegistryDigest :: String -> Bool
validRegistryDigest ref = case stripPrefix (repository ++ "@sha256:") ref of
  Just digest -> length digest == 64 && hex digest
  Nothing -> False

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
    unless (validRevision rev && validSchema ver && length key == 64 && hex key) $
      fail "Invalid worktree metadata"
    pure $ localTags (Images rev ver key "" "" "")

selection, releaseCache :: FilePath -> FilePath
selection root = root </> "config" </> "worktree-build.json"
releaseCache root = root </> "config" </> "release.json"

newtype CachedRelease = CachedRelease Images

sourceRelease :: Images -> Bool
sourceRelease images =
  null (sourceKey images) && validRevision (revision images)
  && baseWeb images == web local && migrate images == migrate local
 where
  local = localTags images

instance FromJSON CachedRelease where
  parseJSON = withObject "CachedRelease" $ \obj -> do
    rev <- obj .: "revision"
    ver <- obj .: "schema"
    game <- obj .: "web"
    tool <- obj .: "migrate"
    let images = Images rev ver "" game tool game
        registryPair = validRegistryDigest game && validRegistryDigest tool && game /= tool
    unless (validRevision rev && validSchema ver && (registryPair || sourceRelease images)) $
      fail "Invalid cached release image pair"
    pure $ CachedRelease images

loadRelease :: FilePath -> IO (Maybe Images)
loadRelease root = do
  let path = releaseCache root
  exists <- doesFileExist path
  if exists then do
    result <- eitherDecodeFileStrict path
    pure $ case result of
      Right (CachedRelease images) -> Just images
      Left _ -> Nothing
  else pure Nothing

rememberRelease :: FilePath -> Images -> IO ()
rememberRelease root images = when (null (sourceKey images) && validRevision (revision images)) $
  atomic (releaseCache root) $ LC.unpack $ encode $ object
    ["revision" .= revision images, "schema" .= schema images,
     "web" .= baseWeb images, "migrate" .= migrate images]

loadImages :: FilePath -> IO Images
loadImages root = do
  saved <- doesFileExist (selection root)
  if saved
    then eitherDecodeFileStrict (selection root) >>= either (const (problem "本機原始碼建置的設定無法讀取。")) pure
    else fromMaybe pendingRelease <$> loadRelease root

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
    , ".dockerignore", "Dockerfile", "backend", "contracts", "frontend"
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
  unless (validRevision rev) $ problem "無法確認遊戲版本。"
  let files = Set.toAscList (Set.fromList names)
  forM_ files $ \path -> unless (not (null path) && isRelative path && not (hasDrive path) &&
      all (\s -> s /= ".." && s /= ".") (splitDirectories path)) $
    problem "本機建置的檔案路徑不正確。"
  -- Reject links in parent directories too, including links replacing a
  -- formerly tracked directory. Check each parent once in large checkouts.
  let parents = Set.fromList [dir | p <- files, dir <- init (scanl1 (</>) (splitDirectories p))]
  forM_ parents $ \dir -> rejectLink (root </> dir)
  digest <- foldM stage (hashUpdate hashInit (C.pack rev)) files
  ver <- B.readFile (dest </> schemaFile) >>= schemaFrom
  pure $ localTags (Images rev ver (finish digest) "" "" "")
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

schemaFrom :: B.ByteString -> IO String
schemaFrom contents = do
  let marker = "schemaRevision = \""
      (_, found) = B.breakSubstring marker contents
      ver = C.unpack (C.takeWhile (/= '"') (B.drop (B.length marker) found))
  unless (validSchema ver) $ problem "無法讀取遊戲的資料格式版本。"
  pure ver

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
  let buildFiles = [".dockerignore", "Dockerfile", "status.cjs"]
  mapM_ (rejectLink . (native </>)) buildFiles
  rejectLink (native </> "try-decks")
  decks <- collect "try-decks"
  finish <$> foldM (\ctx p -> addFile ctx p B.empty (native </> p))
    (hashUpdate hashInit (C.pack seed)) (buildFiles ++ decks)
 where
  collect parent = do
    entries <- sort <$> listDirectory (native </> parent)
    fmap concat $ forM entries $ \name -> do
      let path = parent ++ "/" ++ name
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
  unless cached $ download note canBuild image title

download :: Note -> Bool -> String -> String -> IO ()
download note canBuild image title = do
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

revisionLabel, schemaLabel :: String
revisionLabel = "org.opencontainers.image.revision"
schemaLabel = "io.arkhamhorror.schemaRevision"

labels :: Images -> [(String, String)]
labels images =
  [ (revisionLabel, revision images)
  , (schemaLabel, schema images)
  ] ++ [("io.arkhamhost.source", sourceKey images) | not (null (sourceKey images))]

readLabels :: [String] -> String -> IO B.ByteString
readLabels fields image = do
  let template = intercalate "|" ["{{index .Config.Labels " ++ show k ++ "}}" | k <- fields]
  C.strip <$> checked 30 False "核對版本" ["image","inspect","--format",template,image]

verify :: Images -> String -> IO ()
verify images image = do
  let fields = labels images
  actual <- readLabels (map fst fields) image
  unless (C.unpack actual == intercalate "|" (map snd fields)) $
    problem "映像版本與指定的 Git 提交或資料格式不符，沒有啟動。"

publishedRelease :: Note -> IO Images
publishedRelease note = do
  -- Pull the moving tags on every release start. Compose and Buildx receive
  -- immutable references after this step, even if the publisher moves a tag.
  game <- resolve webMain "遊戲映像"
  tool <- resolve migrateMain "資料庫工具"
  gameLabels <- readLabels [revisionLabel, schemaLabel] game
  toolLabels <- readLabels [revisionLabel, schemaLabel] tool
  case map C.unpack (C.split '|' gameLabels) of
    [rev, ver] | game /= tool && toolLabels == gameLabels && validRevision rev && validSchema ver ->
      pure $ Images rev ver "" game tool game
    _ -> needBuild "遊戲與資料庫工具版本不一致。請等待完整映像發佈後重試。"
 where
  resolve tag title = do
    download note True tag title
    refs <- checked 30 False "核對映像摘要"
      ["image","inspect","--format","{{json .RepoDigests}}",tag]
    let repositoryDigests = Set.toList . Set.fromList . filter validRegistryDigest
    case repositoryDigests <$> decodeStrict' refs of
      Just [ref] -> pure ref
      _ -> needBuild "無法確認已發佈映像的唯一摘要，沒有啟動。"

-- A standalone host can still build the current source without GHCR access.
-- Resolve main once and read the schema from that exact commit.
standaloneSource :: IO Images
standaloneSource = fetchSource `catch` \(_ :: HTTP.HttpException) ->
  needBuild "無法讀取 GitHub 上的遊戲原始碼。請檢查網路，或使用本機 Git 專案。"
 where
  fetchSource = do
    client <- HTTP.newManager tlsManagerSettings
    let get url = do
          req <- HTTP.parseRequest url
          response <- HTTP.httpLbs req
            { HTTP.requestHeaders = [("User-Agent","ArkhamHost")]
            , HTTP.responseTimeout = HTTP.responseTimeoutMicro 15000000
            , HTTP.redirectCount = 0
            } client
          unless (HTTP.responseStatus response == status200) $
            needBuild "無法讀取 GitHub 上的遊戲原始碼。請稍後重試。"
          pure (HTTP.responseBody response)
    metadata <- get "https://api.github.com/repos/KiringYJ/ArkhamHorror/commits/main"
    rev <- case decode metadata >>= parseMaybe (withObject "GitHub commit" (.: "sha")) of
      Just sha | validRevision sha -> pure sha
      _ -> problem "無法確認遊戲原始碼的 Git 版本。"
    ver <- get ("https://raw.githubusercontent.com/KiringYJ/ArkhamHorror/" ++ rev ++ "/" ++ schemaFile)
      >>= schemaFrom . L.toStrict
    pure $ localTags (Images rev ver "" "" "" "")

ownerLabel :: String
ownerLabel = "io.arkhamhost.project"

buildImage :: String -> Note -> Images -> Int -> String -> [String] -> FilePath -> IO ()
buildImage owner note images seconds tag args context = do
  let owned = [(ownerLabel, owner) | not (null (sourceKey images)) || "ahtest" `isPrefixOf` owner]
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
  images <- if action == "release" then pure pendingRelease else loadImages root
  available <- checkoutAvailable app
  if action == "build"
    then if available then fromCheckout else fromSource
    else if sourceRelease images then do
      cached <- try (useCached images)
      case cached of
        Right ready -> pure ready
        Left (_ :: Problem) -> fromRelease
    else if null (sourceKey images) then fromRelease else do
      key <- frontendIdentity native images
      cached <- and <$> mapM present [web images, migrate images, localizedTag key]
      if cached then useCached images
      else if available then fromCheckout else fromRelease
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
  fromSource = do
    images <- standaloneSource
    let context = releaseSource images
    buildPair owner note images context
    localize owner native note images (Just context)
  fromRelease = do
    published <- try (publishedRelease note)
    case published of
      Right images -> localize owner native note images (Just (releaseSource images))
      Left (failure :: Problem) -> do
        cached <- loadRelease root
        case cached of
          Nothing -> throwIO failure
          Just images -> do
            ready <- useCached images `catch` \(_ :: Problem) -> throwIO failure
            note "無法取得完整的新版映像，正在使用上次通過檢查的本機版本。"
            pure ready
  useCached images = do
    mapM_ (verify images) [web images, migrate images]
    localize owner native note images Nothing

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
