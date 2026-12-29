import Foundation

enum ToolFailure: LocalizedError, Equatable {
    case unknownTool(String)
    case badArguments
    case alreadyOnShelf(String)
    case noSuchBook

    var errorDescription: String? {
        switch self {
        case .unknownTool(let name): "There is no tool named \(name)."
        case .badArguments: "The arguments do not match the tool's schema."
        case .alreadyOnShelf(let title): "\(title) is already on the shelf."
        case .noSuchBook: "No book has that id. Call list_books for the current ids."
        }
    }
}

/// The tools the visitor's model may call. Their definitions, for the model, are in Web/bridge.js.
/// Arguments come from a model, so each call decodes and checks them before it touches the shelf.
struct ShelfTools {
    let store: ShelfStore

    private struct NewBook: Decodable { let title: String; let author: String }
    private struct Finished: Decodable { let id: UUID }

    /// Runs one call and returns its result as JSON for the model.
    func call(_ name: String, arguments: Data) throws -> String {
        switch name {
        case "list_books":
            return try json(store.books)

        case "add_book":
            let new: NewBook = try decode(arguments)
            let title = new.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let author = new.author.trimmingCharacters(in: .whitespacesAndNewlines)
            guard (1...200).contains(title.count), (1...200).contains(author.count) else {
                throw ToolFailure.badArguments
            }
            guard !store.books.contains(where: {
                $0.title.localizedCaseInsensitiveCompare(title) == .orderedSame
                    && $0.author.localizedCaseInsensitiveCompare(author) == .orderedSame
            }) else {
                throw ToolFailure.alreadyOnShelf(title)
            }
            let book = Book(title: title, author: author)
            try store.add(book)
            return try json(book)

        case "finish_book":
            let finished: Finished = try decode(arguments)
            guard store.books.contains(where: { $0.id == finished.id }) else { throw ToolFailure.noSuchBook }
            try store.setFinished(true, id: finished.id)
            return try json(store.books.first { $0.id == finished.id })

        default:
            throw ToolFailure.unknownTool(name)
        }
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        do { return try JSONDecoder().decode(T.self, from: data) } catch { throw ToolFailure.badArguments }
    }

    private func json(_ value: some Encodable) throws -> String {
        String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    }
}
