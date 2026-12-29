import SwiftUI

@main
struct ShelfTalkApp: App {
    @State private var store: ShelfStore
    @State private var chat: ChatSession
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let store = ShelfStore()
        _store = State(initialValue: store)
        _chat = State(initialValue: ChatSession(tools: ShelfTools(store: store)))
    }

    var body: some Scene {
        WindowGroup {
            TabView {
                Tab("Assistant", systemImage: "bubble.left.and.text.bubble.right") {
                    ChatScreen(chat: chat)
                }
                Tab("Shelf", systemImage: "books.vertical") {
                    ShelfScreen(store: store)
                }
                .badge(store.unfinishedCount)
            }
        }
        .onChange(of: scenePhase) { old, new in
            // iOS may take the listening socket of a suspended app, so it is opened again on the way back.
            if old == .background, new != .background {
                chat.resume()
            }
        }
    }
}
