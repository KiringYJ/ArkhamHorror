module Auth.Digest (digestOf) where

import Crypto.Hash.SHA256 qualified as SHA256
import Data.ByteString.Base16 qualified as B16
import Relude

digestOf :: Text -> Text
digestOf = decodeUtf8 . B16.encode . SHA256.hash . encodeUtf8
