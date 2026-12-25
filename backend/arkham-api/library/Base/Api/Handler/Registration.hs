module Base.Api.Handler.Registration
  ( registrationToUser
  , postApiV1RegistrationR
  , getApiV1AdminRegistrationInvitesR
  , postApiV1AdminRegistrationInvitesR
  , deleteApiV1AdminRegistrationInvitesR
  ) where

import Auth.ApiKey (digestOf)
import Crypto.BCrypt
import Crypto.Random (getRandomBytes)
import Data.Aeson qualified as Aeson
import Data.Aeson.Types (parseMaybe)
import Data.ByteString.Base16 qualified as B16
import Data.Text qualified as T
import Data.Text.Encoding qualified as TE
import Data.Time.Clock (UTCTime)
import Data.UUID qualified as UUID
import Database.Persist.Sql (Single (..), rawExecute, rawExecuteCount, rawSql)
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

getApiV1AdminRegistrationInvitesR :: Handler Aeson.Value
getApiV1AdminRegistrationInvitesR = do
  addHeader "Cache-Control" "no-store"
  enabled <- invitationsEnabled
  invitations <- if enabled
    then runDB $ rawSql
      "SELECT id::text, expires_at FROM registration_invitations WHERE expires_at > CURRENT_TIMESTAMP ORDER BY expires_at, id"
      []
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
  created <- runDB $ do
    rawExecute "DELETE FROM registration_invitations WHERE expires_at <= CURRENT_TIMESTAMP" []
    rawSql
      "INSERT INTO registration_invitations (code_digest, expires_at) VALUES (?, CURRENT_TIMESTAMP + interval '7 days') RETURNING id::text"
      [toPersistValue $ digestOf code]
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
  runDB $ rawExecute "DELETE FROM registration_invitations WHERE id = ?::uuid"
    [toPersistValue $ UUID.toText invitationId]
