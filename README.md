# ShelfTalk

A small SwiftUI reading list whose assistant runs on [AI Connect](https://github.com/tensorpass/aiconnect). The model reads and changes the list by calling **Swift functions in the app**, with no MCP server and no backend. Each change waits for the user's approval.

| The assistant asks before it writes | The change lands in the native list |
| --- | --- |
| <img src="docs/approve.png" width="280" alt="An approval card for adding Piranesi by Susanna Clarke"> | <img src="docs/shelf.png" width="280" alt="The SwiftUI shelf with Piranesi on it"> |

## Run it

Built with Xcode 27.3, for iOS 18 and later. Open `ShelfTalk.xcodeproj` and run the `ShelfTalk` scheme.

- **With an AI account:** choose an account in the chat, such as OpenRouter.
- **With no account:** turn on the launch argument `-demoWallet` in the scheme. A script then plays the model's side, in debug builds only. The tools, the approval card and the bridge are the real ones; the answers are not from an AI.

`Config.swift` takes an optional TensorPass site key.

## How it works

```
AI Connect chat (WKWebView)
  └─ tools.callTool()  →  bridge.js  →  WKScriptMessageHandlerWithReply  →  ShelfTools.swift  →  ShelfStore
SwiftUI list  ←  @Observable  ←───────────────────────────────────────────────────────────────┘
```

- **`Web/bridge.js`** gives `<aiconnect-chat>` a `ToolSource`. Reading the shelf runs at once, and `add_book` and `finish_book` ask first.
- **`ShelfTools.swift`** decodes and checks the model's arguments before it touches the data. A refused call goes back to the model as a tool error.
- **`PageServer.swift`** serves the page on `http://localhost:4610`, because the sign in needs a real origin to return to. It listens on the loopback interface alone and serves three bundled files.
- **`ChatSession.swift`** owns the web view.

## What a web view needed

1. **Check who calls the bridge.** The sign in shows the provider's page in the same web view, where the message handler is still installed. The app answers only its own origin in the main frame.
2. **Return `nil` for new windows, and load nothing.** Loading the popup's address in the same view replaces the chat with `about:blank` ([aiconnect#1487](https://github.com/tensorpass/aiconnect/issues/1487)). With `nil` alone, AI Connect signs in through the page itself.
3. **Wait for the old listener before opening a new one.** The server opens again when the app returns from the background, and the port stays taken until `NWListener` reports `.cancelled`.
4. **Do not make the web view in `App.init`.** It then exists before UIKit has started, and the first touch crashed the app.

## Tests

```
xcodebuild test -project ShelfTalk.xcodeproj -scheme ShelfTalk -destination 'platform=iOS Simulator,name=iPhone 17'
```

They cover the tools, the origin check, and the page server with its restart.

## Limits

- Tested in the iOS 27.3 simulator, not on a device.
- The sign in was followed as far as OpenRouter's page. No answer from a real AI account has been tested yet.
- Google may refuse its sign in inside an embedded web view.

## Credits

`aiconnect-elements.js` is version 0.1.30 of `@tensorpass/aiconnect-elements`, under the Apache License 2.0 (`aiconnect-LICENSE.txt`).
