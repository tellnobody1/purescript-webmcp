# purescript-webmcp

Register asynchronous tools with the browser's [WebMCP imperative API](https://developer.chrome.com/docs/ai/webmcp/imperative-api). This package targets `document.modelContext.registerTool`. It reads the given document when asked, so importing the module during server rendering is safe.

## Install

Add `webmcp` to your package dependencies and pin a commit in `spago.yaml`.

```yaml
workspace:
  extraPackages:
    webmcp:
      git: https://github.com/tellnobody1/purescript-webmcp.git
      ref: <full-commit-sha>
```

## Register a tool

The example takes a document, registers a read-only tool if available, and returns an effect that unregisters it. A rejected registration fails in `Aff`.

```purescript
module Example where

import Prelude
import Data.Argonaut.Core (fromObject, fromString)
import Data.Maybe (Maybe(..))
import Effect (Effect)
import Effect.AbortController as Abort
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Foreign.Object as Object
import Web.HTML (HTMLDocument)
import Web.MCP as MCP

install :: HTMLDocument -> Aff (Effect Unit)
install doc = liftEffect (MCP.modelContext doc) >>= case _ of
  Nothing -> pure (pure unit)
  Just context -> do
    controller <- liftEffect Abort.new
    let tool =
          { name: "greet"
          , description: "Return a greeting."
          , inputSchema: fromObject (Object.singleton "type" (fromString "object"))
          , annotations: { readOnlyHint: true }
          }
    MCP.registerTool context tool (\_ _ -> pure (fromString "Hello")) { signal: Abort.signal controller }
    pure (Abort.abort controller)
```

Pass `{}` as the last argument to keep the tool registered for the document lifetime. The optional registration signal removes the tool on abort. Each invocation receives its own `{ signal }` as the callback's second argument. Use that signal to cancel work for the individual call.

Tool inputs and results are Argonaut `Json` values. Validate inputs before performing work. Additional metadata such as `annotations` and `outputSchema` passes through unchanged.

## Development

With Bun 1.5.0, PureScript 0.15.17 and Spago 1.0.6 on PATH, run `make test`. The suite uses a simulated document and real abort controllers.
