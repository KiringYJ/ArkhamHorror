module Arkham.Asset.Assets.ChemistrySetSpec (spec) where

import Arkham.Asset.Cards qualified as Assets
import TestImport.New

spec :: Spec
spec = describe "Chemistry Set" do
  it "discovers the additional clue only when succeeding by exactly four" . gameTest $ \self -> do
    withProp @"intellect" 5 self
    chemistrySet <- self `putAssetIntoPlay` Assets.chemistrySet
    location <- testLocation & prop @"clues" 3 & prop @"shroud" 1
    self `moveTo` location
    [doInvestigate] <- self `getActionsFrom` chemistrySet
    withEach [(MinusOne, 1), (Zero, 2), (PlusOne, 1)] $ \(token, clues) -> do
      setChaosTokens [token]
      self `useAbility` doInvestigate
      startSkillTest
      applyResults
      self.clues `shouldReturn` clues
      location.clues `shouldReturn` (3 - clues)
