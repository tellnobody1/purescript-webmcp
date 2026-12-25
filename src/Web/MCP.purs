-- | Register JavaScript tools on a document's WebMCP model context.
module Web.MCP (ModelContext, modelContext, Tool, Execute, registerTool) where

import Prelude
import Control.Promise (Promise, fromAff, toAffE)
import Data.Argonaut.Core (Json)
import Data.Maybe (Maybe)
import Data.Nullable (Nullable, toMaybe)
import Effect (Effect)
import Effect.AbortController (AbortSignal)
import Effect.Aff (Aff)
import Effect.Uncurried (EffectFn2, mkEffectFn2)
import Prim.Row (class Lacks, class Union)
import Record as Record
import Type.Proxy (Proxy(..))
import Web.HTML (HTMLDocument)

foreign import data ModelContext :: Type
foreign import modelContextImpl :: HTMLDocument -> Effect (Nullable ModelContext)

-- | Returns Nothing when the document does not expose WebMCP.
modelContext :: HTMLDocument -> Effect (Maybe ModelContext)
modelContext doc = toMaybe <$> modelContextImpl doc

-- | Extra fields such as annotations and outputSchema are passed through.
type Tool r = { name :: String, description :: String, inputSchema :: Json | r }

-- | The browser supplies a separate cancellation signal for each call.
type Execute = Json -> { signal :: AbortSignal } -> Aff Json

foreign import registerToolImpl :: forall r options.
  ModelContext ->
  Tool (execute :: EffectFn2 Json { signal :: AbortSignal } (Promise Json) | r) ->
  Record options -> Effect (Promise Unit)

-- | Pass {} for the document lifetime or { signal } to unregister on abort.
-- | Registration failures and callback failures are propagated to their callers.
registerTool :: forall r options rest.
  Lacks "execute" r => Union options rest (signal :: AbortSignal) =>
  ModelContext -> Tool r -> Execute -> Record options -> Aff Unit
registerTool context tool execute options = do
  let callback = mkEffectFn2 \input invocation -> fromAff (execute input invocation)
  toAffE (registerToolImpl context (Record.insert (Proxy :: Proxy "execute") callback tool) options)
