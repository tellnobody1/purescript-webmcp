module Test.Main (main) where

import Prelude
import Control.Promise (Promise, fromAff, toAffE)
import Data.Argonaut.Core (Json, fromString, jsonEmptyObject)
import Data.Either (isLeft)
import Data.Maybe (isNothing, Maybe(..))
import Effect (Effect)
import Effect.AbortController (AbortSignal)
import Effect.AbortController as Abort
import Effect.Aff (Aff, attempt, error, throwError)
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import Effect.Uncurried (EffectFn2, mkEffectFn2, runEffectFn2)
import Test.Spec (describe, it)
import Test.Spec.Assertions (shouldEqual)
import Test.Spec.Reporter (consoleReporter)
import Test.Spec.Runner.Node (runSpecAndExitProcess)
import Web.HTML (HTMLDocument)
import Web.MCP (ModelContext, Tool, modelContext, registerTool)

type Signal = { signal :: AbortSignal }
type Example = Tool (annotations :: { readOnlyHint :: Boolean })
type Registered = Tool
  ( annotations :: { readOnlyHint :: Boolean }
  , execute :: EffectFn2 Json Signal (Promise Json)
  )

foreign import documentWithoutTools :: Effect HTMLDocument
foreign import documentWithTools :: forall options.
  EffectFn2 Registered (Record options) (Promise Unit) -> Effect HTMLDocument

context :: forall options. (Registered -> Record options -> Aff Unit) -> Aff ModelContext
context handle = do
  doc <- liftEffect $ documentWithTools $ mkEffectFn2 \tool opts -> fromAff (handle tool opts)
  liftEffect (modelContext doc) >>= case _ of
    Nothing -> throwError (error "Expected a model context")
    Just value -> pure value

example :: Example
example =
  { name: "echo", description: "Return the input", inputSchema: jsonEmptyObject
  , annotations: { readOnlyHint: true } }

main :: Effect Unit
main = runSpecAndExitProcess [ consoleReporter ] $ describe "WebMCP" do
  it "handles a document with no WebMCP support" do
    result <- liftEffect (documentWithoutTools >>= modelContext)
    isNothing result `shouldEqual` true

  it "passes through metadata, asynchronous results and distinct abort signals" do
    lifetime <- liftEffect Abort.new
    call <- liftEffect Abort.new
    registrations <- liftEffect (Ref.new 0)
    ctx <- context \tool (options :: Signal) -> do
      liftEffect (Ref.modify_ (_ + 1) registrations)
      tool.name `shouldEqual` example.name
      tool.description `shouldEqual` example.description
      (tool.inputSchema == example.inputSchema) `shouldEqual` true
      tool.annotations `shouldEqual` example.annotations
      liftEffect (Abort.abort call)
      result <- toAffE (runEffectFn2 tool.execute jsonEmptyObject { signal: Abort.signal call })
      (result == fromString "output") `shouldEqual` true
      liftEffect (Abort.aborted options.signal) >>= flip shouldEqual false
      liftEffect (Abort.abort lifetime)
      liftEffect (Abort.aborted options.signal) >>= flip shouldEqual true
    let
      execute input { signal } = do
        (input == jsonEmptyObject) `shouldEqual` true
        liftEffect (Abort.aborted signal) >>= flip shouldEqual true
        pure (fromString "output")
      register = registerTool ctx example execute { signal: Abort.signal lifetime }
    liftEffect (Ref.read registrations) >>= flip shouldEqual 0
    register
    liftEffect (Ref.read registrations) >>= flip shouldEqual 1

  it "reports rejected registrations" do
    ctx <- context \_ _ -> throwError (error "Name already registered")
    result <- attempt (registerTool ctx example (\input _ -> pure input) {})
    isLeft result `shouldEqual` true

  it "rejects a failed execution without failing registration" do
    call <- liftEffect Abort.new
    ctx <- context \tool _ -> do
      result <- attempt $ toAffE (runEffectFn2 tool.execute jsonEmptyObject { signal: Abort.signal call })
      isLeft result `shouldEqual` true
    registerTool ctx example (\_ _ -> throwError (error "Execution failed")) {}
