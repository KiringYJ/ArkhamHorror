module Base.Api.Handler.Registration where

import Crypto.BCrypt
import Data.Text qualified as T
import Data.Text.Encoding qualified as TE
import Database.PostgreSQL.Simple (sqlState)
import Import
import Network.HTTP.Types.Status (status409)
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
  user <- registrationToUser registration
  -- Let the unique constraints arbitrate concurrent sign-ups. Catch the
  -- violation after runDB has rolled back the failed transaction.
  userId <- runDB (insert user) `catch` \err ->
    if sqlState err == "23505"
      then sendStatusJSON status409 $ object
        [ "code" .= ("registrationConflict" :: Text)
        , "message" .= ("Username or email already taken" :: Text)
        ]
      else throwIO err
  Token <$> userIdToToken userId
