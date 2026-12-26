{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE NoImplicitPrelude #-}

{- | Per-account feature grants: which of the not-yet-general features an
account is allowed to reach. Only admins can grant a feature.
-}
module Auth.Feature (
  Feature,
  registrationInvites,
  allFeatures,
  parseFeatures,
  renderFeatures,
  hasFeature,
) where

import Data.Text qualified as T
import Relude

-- | A feature an account may be let into. Space-separated on the row.
type Feature = Text

-- | Create and manage the account's own registration invitations.
registrationInvites :: Feature
registrationInvites = "registrationInvites"

{- | Every feature that can be granted.

A name outside this list is dropped on the way in and ignored on the way out, so
a feature that has gone general -- or been renamed -- cannot go on quietly
granting itself to whichever accounts happen to still name it.
-}
allFeatures :: [Feature]
allFeatures = [registrationInvites]

parseFeatures :: Text -> [Feature]
parseFeatures = filter (`elem` allFeatures) . T.words

renderFeatures :: [Feature] -> Text
renderFeatures = T.unwords . ordNub . filter (`elem` allFeatures)

-- | Whether a @users.features@ column grants a feature.
hasFeature :: Feature -> Text -> Bool
hasFeature feature = elem feature . parseFeatures
