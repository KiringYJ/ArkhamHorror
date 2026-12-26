module Arkham.Game.CollectionSpec (spec) where

import Arkham.Classes.HasGame (getGame)
import Arkham.Game.Settings qualified as Settings
import Arkham.Homebrew.AgesUnwound.CardDefs.Locations qualified as Locations
import Arkham.Message.Lifted.Choose (chooseCollectionCards, collectionCardDefs)
import Data.Aeson qualified as Aeson
import Data.Aeson.KeyMap qualified as KM
import Data.Text qualified as T
import Entity.Answer (Answer (..), QuestionResponse (..), Reply (..), handleAnswerPure)
import TestImport.New

spec :: Spec
spec = describe "collection card pool" do
  it "defaults missing settings in old saves" . gameTest $ \_ -> do
    Aeson.fromJSON (Aeson.object []) `shouldBe` Aeson.Success Settings.defaultSettings

  it "loads legacy saves only when they require no runtime card definitions" . gameTest $ \_ -> do
    g <- getGame
    case Aeson.toJSON g of
      Aeson.Object fields -> do
        let decodeWith cards = Aeson.fromJSON @Game $ Aeson.Object $ KM.insert "gameCustomCards" cards fields
        decodeWith (Aeson.object []) `shouldSatisfy` \case
          Aeson.Success _ -> True
          _ -> False
        decodeWith (Aeson.object ["unsupported" Aeson..= Aeson.object []]) `shouldSatisfy` \case
          Aeson.Error _ -> True
          _ -> False
      _ -> expectationFailure "Expected an object for a saved game"

  it "deduplicates printed cards and validates compact choices by index" . gameTest $ \self -> do
    defs <- collectionCardDefs
    let code = "01039"
        source = TestSource mempty
    def <- case filter ((== code) . toCardCode) defs of
      [card] -> pure card
      _ -> error "Expected one collection entry for the printed card"
    runQueueT $ chooseCollectionCards self.id source [def, def]
    runMessages
    current <- getGame
    pid <- getPlayer self.id
    let question = ChooseFromCollection self.id source [code]
    lookup pid (gameQuestion current) `shouldBe` Just question
    length (Aeson.encode question) `shouldSatisfy` (< 500)
    restored <- case Aeson.fromJSON (Aeson.toJSON current) of
      Aeson.Error err -> error err
      Aeson.Success g -> pure g
    liftIO (handleAnswerPure restored pid (Answer $ QuestionResponse 0 (Just pid) Nothing)) >>= \case
      Handled msgs -> msgs `shouldSatisfy` elem (HandleTargetChoice self.id source $ CardCodeTarget code)
      Unhandled err -> expectationFailure $ show err
    for_ [-1, 1] \choiceIndex ->
      liftIO (handleAnswerPure restored pid (Answer $ QuestionResponse choiceIndex (Just pid) Nothing)) >>= \case
        Handled msgs -> do
          msgs `shouldSatisfy` elem (Ask pid question)
          msgs `shouldSatisfy` notElem (HandleTargetChoice self.id source $ CardCodeTarget code)
        Unhandled err -> expectationFailure $ show err
    let legacy =
          restored
            { gameQuestion =
                singletonMap pid
                  $ ChooseOne [CardLabel code False [HandleTargetChoice self.id source $ CardCodeTarget code]]
            }
    liftIO (handleAnswerPure legacy pid (Answer $ QuestionResponse 0 (Just pid) Nothing)) >>= \case
      Handled msgs -> msgs `shouldSatisfy` elem (Run [HandleTargetChoice self.id source $ CardCodeTarget code])
      Unhandled err -> expectationFailure $ show err

  for_ [Locations.secretsLongForgotten_193, Locations.secretsLongForgotten_194] \def ->
    it ("defers the collection search until horror is assigned: " <> show (toCardCode def)) . gameTest $ \self -> do
      location <- testLocationWithDef def id
      let ability = UseCardAbility self.id (toSource location) 1 [] NoPayment
      run ability
      g <- getGame
      let searchOptions =
            [ messages
            | q <- toList (gameQuestion g)
            , ChooseOne options <- [stripQuestionWrappers q]
            , Label label messages <- options
            , "searchForASkill" `T.isSuffixOf` label
            ]
      case searchOptions of
        [messages] -> do
          length messages `shouldBe` 2
          messages `shouldSatisfy` elem (DoStep 1 ability)
        _ -> expectationFailure "expected a horror-and-search option"
      chooseOptionMatching "take horror and search" \case
        Label label _ -> "searchForASkill" `T.isSuffixOf` label
        _ -> False
      self.horror `shouldReturn` 0
      chooseOnlyOption "assign the horror"
      self.horror `shouldReturn` 1
      afterHorror <- getGame
      let collectionChoices =
            [ options
            | q <- toList (gameQuestion afterHorror)
            , ChooseOne options <- [stripQuestionWrappers q]
            ]
      collectionChoices `shouldSatisfy` \case
        [options] -> notNull options && all (\case CardLabel {} -> True; _ -> False) options
        _ -> False
