import SwiftUI
import WebKit

struct ChatScreen: View {
    let chat: ChatSession

    var body: some View {
        WebView(webView: chat.webView)
            .task { chat.start() }
            .overlay {
                if let failure = chat.failure {
                    ContentUnavailableView {
                        Label("The chat did not open", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(failure)
                    } actions: {
                        Button("Try again") {
                            chat.resume()
                            chat.load()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .background(.background)
                }
            }
    }
}

private struct WebView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

struct ShelfScreen: View {
    let store: ShelfStore
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.books) { book in
                    Button {
                        attempt { try store.setFinished(!book.isFinished, id: book.id) }
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(book.title).font(.headline)
                                Text(book.author).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: book.isFinished ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(book.isFinished ? .green : .secondary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(book.title), \(book.author)")
                    .accessibilityValue(book.isFinished ? "Finished" : "To read")
                    .accessibilityAddTraits(.isButton)
                }
                .onDelete { offsets in attempt { try store.remove(at: offsets) } }
            }
            .overlay {
                if store.books.isEmpty {
                    ContentUnavailableView("No books yet", systemImage: "books.vertical",
                                           description: Text("Ask the assistant to add one."))
                }
            }
            .navigationTitle("Shelf")
            .alert("The shelf was not saved", isPresented: .constant(failure != nil)) {
                Button("OK") { failure = nil }
            } message: {
                Text(failure ?? "")
            }
        }
    }

    private func attempt(_ change: () throws -> Void) {
        do { try change() } catch { failure = error.localizedDescription }
    }
}
