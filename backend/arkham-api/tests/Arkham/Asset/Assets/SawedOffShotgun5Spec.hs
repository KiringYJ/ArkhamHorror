module Arkham.Asset.Assets.SawedOffShotgun5Spec (spec) where

import Arkham.Asset.Cards qualified as Assets
import Arkham.Investigator.Cards (rolandBanks)
import TestImport.New

spec :: Spec
spec = describe "Sawed-Off Shotgun (5)" do
  it "deals the failure margin to the investigator engaged with the target" . gameTest $ \self -> do
    withProp @"combat" 1 self
    roland <- addInvestigator rolandBanks
    shotgun <- self `putAssetIntoPlay` Assets.sawedOffShotgun5
    location <- testLocation
    enemy <- testEnemy & prop @"fight" 4 & prop @"health" 5
    roland `moveTo` location
    enemy `spawnAt` location
    self `moveTo` location
    setChaosTokens [Zero]
    [doFight] <- self `getActionsFrom` shotgun
    self `useAbility` doFight
    chooseTarget enemy
    startSkillTest
    applyResults
    applyAllDamage
    roland.damage `shouldReturn` 3
    self.damage `shouldReturn` 0
    enemy.damage `shouldReturn` 0
