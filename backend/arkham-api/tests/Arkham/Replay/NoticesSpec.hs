module Arkham.Replay.NoticesSpec (spec) where

import Arkham.Campaigns.GuardiansOfTheAbyss.Helpers (readEvidence)
import Arkham.ChaosBag.Base (ChaosBag (..))
import Arkham.ChaosBagStepState qualified as Bag
import Arkham.Classes.HasGame (getGame)
import Arkham.Debug.SkillTest
import Arkham.GameEnv (runWithEnv)
import Arkham.Log (logEntryBody)
import Arkham.Message qualified as Msg
import Control.Monad.State.Strict qualified as State
import TestImport.New

-- Refusals go through the game logger, not the question queue.
captureRefusal :: TestAppT () -> TestAppT ()
captureRefusal attempt = do
  entries <- newIORef []
  previous <- State.gets testGameLogger
  let observe msg = do
        previous msg
        case msg of
          ClientLogEntry entry -> modifyIORef' entries (logEntryBody entry :)
          _ -> pure ()
  State.modify' \env -> env {testGameLogger = observe}
  attempt
  State.modify' \env -> env {testGameLogger = previous}
  bodies <- readIORef entries
  bodies `shouldSatisfy` notNull
  traceI18n bodies

spec :: Spec
spec = describe "Notices, evidence and starting experience" do
  it "rejects an empty bag, an invalid count and a draw already in progress" . gameTest $ \self -> do
    env <- get
    let reveal n bag = runReaderT (runWithEnv $ void $ runMessage (Msg.DebugRevealChaosTokens self.id n) bag) env
    captureRefusal $ reveal 1 emptyChaosBag
    captureRefusal $ reveal 0 emptyChaosBag
    captureRefusal $ reveal 1 emptyChaosBag {chaosBagChoice = Just (Bag.Undecided Bag.Draw)}

  it "requires a target value and refuses overlapping tests" . gameTest $ \self -> do
    let start = DebugSkillTestSpec self.id (DebugTestFixed 2) Nothing Nothing Nothing DebugDifficultyOfTarget
    captureRefusal $ run $ Msg.DebugBeginSkillTest start
    setChaosTokens [Zero]
    sid <- getRandom
    run $ beginSkillTest sid self SkillIntellect 0
    captureRefusal $ run $ Msg.DebugBeginSkillTest start

  for_ ["83031b", "83032b", "83033b", "83034b", "83035b", "83036b"] \code ->
    it ("reads evidence " <> show code) . scenarioTest "83001" $ \_ -> do
      runQueueT $ readEvidence code
      prompts <- withQueue ([],)
      prompts `shouldSatisfy` notNull
      traceI18n prompts

  for_ (["08125", "11095", "53013"] :: [CardCode]) \code ->
    it ("reports starting experience from " <> show code) . gameTest $ \self -> do
      def <- maybe (fail "Unknown deck card") pure (lookupCardDef code)
      card <- genPlayerCard def
      let start = Msg.InitDeck $ Msg.InitDeckAttrs self.id Nothing Nothing (Deck [card])
      That scene <- gameMode <$> getGame
      batchSent <- dispatchReplay scene start
      let reports = [xp | Msg.DeferPastSimultaneousAsk _ batch <- batchSent, Msg.ReportXp xp <- batch]
      reports `shouldSatisfy` notNull
      traceI18n reports
