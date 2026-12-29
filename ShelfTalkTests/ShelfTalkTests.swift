import Foundation
import Testing
@testable import ShelfTalk

@MainActor
struct ShelfTalkTests {
    private let file = URL.temporaryDirectory.appending(path: "\(UUID()).json")

    private func call(_ tools: ShelfTools, _ name: String, _ arguments: String = "{}") throws -> String {
        try tools.call(name, arguments: Data(arguments.utf8))
    }

    @Test func addedBookIsSavedAndListed() throws {
        let tools = ShelfTools(store: ShelfStore(file: file))
        _ = try call(tools, "add_book", #"{"title":" Piranesi ","author":"Susanna Clarke"}"#)
        #expect(try call(tools, "list_books").contains("\"Piranesi\""))
        #expect(ShelfStore(file: file).books.last?.title == "Piranesi")
    }

    @Test func sameBookIsRefusedInAnyCase() throws {
        let tools = ShelfTools(store: ShelfStore(file: file))
        #expect(throws: ToolFailure.alreadyOnShelf("GILEAD")) {
            try call(tools, "add_book", #"{"title":"GILEAD","author":"marilynne robinson"}"#)
        }
    }

    @Test func finishingChangesOnlyThatBook() throws {
        let store = ShelfStore(file: file)
        let before = store.books
        _ = try call(ShelfTools(store: store), "finish_book", #"{"id":"\#(before[0].id)"}"#)
        #expect(store.books[0].isFinished)
        #expect(store.books[1] == before[1])
    }

    @Test(arguments: [
        ("add_book", "{}"), ("add_book", #"{"title":"  ","author":"A"}"#), ("add_book", "not json"),
        ("finish_book", #"{"id":"1"}"#),
    ])
    func badArgumentsChangeNothing(name: String, arguments: String) {
        let store = ShelfStore(file: file)
        let before = store.books
        #expect(throws: ToolFailure.badArguments) { try call(ShelfTools(store: store), name, arguments) }
        #expect(store.books == before)
    }

    @Test func unknownIdAndToolAreRefused() {
        let tools = ShelfTools(store: ShelfStore(file: file))
        #expect(throws: ToolFailure.noSuchBook) { try call(tools, "finish_book", #"{"id":"\#(UUID())"}"#) }
        #expect(throws: ToolFailure.unknownTool("wipe")) { try call(tools, "wipe") }
    }

    @Test func onlyTheAppsOwnPageMayCallTools() {
        #expect(ChatSession.isOwnPage(scheme: "http", host: "localhost", port: 4610, isMainFrame: true))
        #expect(!ChatSession.isOwnPage(scheme: "https", host: "openrouter.ai", port: 0, isMainFrame: true))
        #expect(!ChatSession.isOwnPage(scheme: "http", host: "localhost", port: 8080, isMainFrame: true))
        #expect(!ChatSession.isOwnPage(scheme: "http", host: "localhost", port: 4610, isMainFrame: false))
    }

    @Test func serverServesOnlyItsFiles() {
        let page = PageServer.response(to: "GET /?code=1&state=2 HTTP/1.1\r\nHost: localhost\r\n\r\n", siteKey: "tpk_test")
        #expect(page.status == "200 OK")
        #expect(String(decoding: page.body, as: UTF8.self).contains("data-site-key=\"tpk_test\""))
        #expect(PageServer.response(to: "GET /../shelf.json HTTP/1.1\r\n\r\n").status == "404 Not Found")
        #expect(PageServer.response(to: "POST / HTTP/1.1\r\n\r\n").status == "405 Method Not Allowed")
    }

    /// Returning from the background opens the server again, twice in a row when the app is switched quickly.
    @Test(.timeLimit(.minutes(1))) func restartedServerStillAnswers() async throws {
        let server = PageServer(port: 4611)
        try await withCheckedThrowingContinuation { opened in server.start { opened.resume(with: $0) } }
        server.start { _ in }
        try await withCheckedThrowingContinuation { opened in server.start { opened.resume(with: $0) } }
        let (body, response) = try await URLSession.shared.data(from: URL(string: "http://localhost:4611/")!)
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        #expect(String(decoding: body, as: UTF8.self).contains("<aiconnect-chat"))
    }
}
