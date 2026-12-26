module Base.Api.Handler.Registration
  ( registrationToUser
  , postApiV1RegistrationR
  , getApiV1AdminRegistrationInvitesR
  , postApiV1AdminRegistrationInvitesR
  , deleteApiV1AdminRegistrationInvitesR
  ) where

import Auth.Digest (digestOf)
import Auth.Feature qualified as Feature
import Crypto.BCrypt
import Crypto.Random (getRandomBytes)
import Data.Aeson qualified as Aeson
import Data.Aeson.Types (parseMaybe)
import Data.ByteString.Base16 qualified as B16
import Data.Text qualified as T
import Data.Text.Encoding qualified as TE
import Data.Time.Clock (UTCTime)
import Data.UUID qualified as UUID
import Database.Persist.Sql (Single (..), SqlPersistT, rawExecute, rawExecuteCount, rawSql)
import Database.PostgreSQL.Simple (sqlState)
import Import
import Network.HTTP.Types.Status (status403, status409)
import Types
import UnliftIO.Exception (catch, throwIO)

registrationToUser :: Registration -> Handler User
registrationToUser Registration {..} = do
  mdigest <-
    liftIO
      $ hashPasswordUsingPolicy
        slowerBcryptHashingPolicy
        (TE.encodeUtf8 registrationPassword)
  case mdigest of
    Nothing -> error "could not hash password"
    Just digest ->
      pure
        $ User
          registrationUsername
          registrationEmail
          (TE.decodeUtf8 digest)
          False
          False
          False
          ""
          False

postApiV1RegistrationR :: Handler Token
postApiV1RegistrationR = do
  registration@Registration {..} <- requireCheckJsonBody
  when (any (T.null . T.strip) [registrationUsername, registrationEmail, registrationPassword])
    $ invalidArgs ["Username, email and password are required"]
  enabled <- invitationsEnabled
  userId <- register registration enabled `catch` \err ->
    if sqlState err == "23505"
      then sendStatusJSON status409 $ object
        [ "code" .= ("registrationConflict" :: Text)
        , "message" .= ("Username or email already taken" :: Text)
        ]
      else throwIO err
  Token <$> userIdToToken userId
 where
  register registration False = registrationToUser registration >>= runDB . insert
  register registration True = do
    code <- maybe invitationRequired pure
      $ mfilter validCode (registrationInvitationCode registration)
    -- Reject invalid links before hashing the password. Deletion and account
    -- insertion share one transaction, so a rejected registration keeps its
    -- invitation. Concurrent attempts cannot both delete the same row.
    runDB $ do
      removed <- rawExecuteCount
        "DELETE FROM registration_invitations WHERE code_digest = ? AND expires_at > CURRENT_TIMESTAMP"
        [toPersistValue $ digestOf code]
      unless (removed == 1) $ lift invitationRequired
      insert =<< lift (registrationToUser registration)

invitationsEnabled :: Handler Bool
invitationsEnabled = (== InviteOnlyRegistration) <$> getsApp (appRegistrationMode . appSettings)

invitationRequired :: Handler a
invitationRequired = sendStatusJSON status403 $ object
  ["code" .= ("registrationInvitationRequired" :: Text)]

validCode :: Text -> Bool
validCode code = T.length code == 64 && T.all isLowerHex code
 where
  isLowerHex c = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')

requireInvitationsEnabled :: Handler ()
requireInvitationsEnabled = do
  enabled <- invitationsEnabled
  unless enabled $ sendStatusJSON status403 $ object
    ["code" .= ("registrationInvitationsDisabled" :: Text)]

withInvitationManager :: (UserId -> Bool -> SqlPersistT Handler a) -> Handler a
withInvitationManager action = do
  userId <- getRequestUserId
  runDB $ do
    -- Hold the same user row that the grant update writes. A concurrent
    -- revocation either removes the newly created link or prevents creation.
    users <- rawSql "SELECT ?? FROM users WHERE id = ? FOR SHARE" [toPersistValue userId]
    case users of
      [Entity _ user] -> do
        let admin = userAdmin user
        unless (admin || Feature.hasFeature Feature.registrationInvites (userFeatures user))
          $ lift $ permissionDenied "That feature is not enabled for your account"
        action userId admin
      _ -> lift notFound

getApiV1AdminRegistrationInvitesR :: Handler Aeson.Value
getApiV1AdminRegistrationInvitesR = do
  addHeader "Cache-Control" "no-store"
  enabled <- invitationsEnabled
  invitations <- withInvitationManager $ \userId admin ->
    if enabled
      then rawSql
        "SELECT id::text, expires_at FROM registration_invitations WHERE expires_at > CURRENT_TIMESTAMP AND (? OR created_by = ?) ORDER BY expires_at, id"
        [toPersistValue admin, toPersistValue userId]
      else pure []
  pure $ object
    [ "enabled" .= enabled
    , "invitations" .= map renderInvitation invitations
    ]
 where
  renderInvitation :: (Single Text, Single UTCTime) -> Aeson.Value
  renderInvitation (Single invitationId, Single invitationExpiry) = object
    ["id" .= invitationId, "expiresAt" .= invitationExpiry]

postApiV1AdminRegistrationInvitesR :: Handler Aeson.Value
postApiV1AdminRegistrationInvitesR = do
  addHeader "Cache-Control" "no-store"
  requireInvitationsEnabled
  void (requireCheckJsonBody :: Handler Aeson.Object)
  code <- TE.decodeUtf8 . B16.encode <$> liftIO (getRandomBytes 32)
  created <- withInvitationManager $ \userId admin -> do
    rawExecute
      "DELETE FROM registration_invitations WHERE expires_at <= CURRENT_TIMESTAMP AND (? OR created_by = ?)"
      [toPersistValue admin, toPersistValue userId]
    rawSql
      "INSERT INTO registration_invitations (code_digest, expires_at, created_by) VALUES (?, CURRENT_TIMESTAMP + interval '7 days', ?) RETURNING id::text"
      [toPersistValue $ digestOf code, toPersistValue userId]
  case created of
    [Single invitationId] -> pure $ object ["id" .= (invitationId :: Text), "code" .= code]
    _ -> liftIO $ fail "Expected one created registration invitation"

deleteApiV1AdminRegistrationInvitesR :: Handler ()
deleteApiV1AdminRegistrationInvitesR = do
  addHeader "Cache-Control" "no-store"
  requireInvitationsEnabled
  payload <- requireCheckJsonBody :: Handler Aeson.Object
  invitationId <- maybe (invalidArgs ["A valid invitation ID is required"]) pure
    $ UUID.fromText =<< parseMaybe (Aeson..: "id") payload
  withInvitationManager $ \userId admin -> rawExecute
    "DELETE FROM registration_invitations WHERE id = ?::uuid AND (? OR created_by = ?)"
    [toPersistValue $ UUID.toText invitationId, toPersistValue admin, toPersistValue userId]
