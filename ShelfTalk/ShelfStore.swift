import Foundation
import Observation

struct Book: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var author: String
    var isFinished = false
}

/// The reading list, saved as JSON after each change.
@Observable
final class ShelfStore {
    private(set) var books: [Book]
    @ObservationIgnored private let file: URL

    init(file: URL = .documentsDirectory.appending(path: "shelf.json")) {
        self.file = file
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([Book].self, from: data) {
            books = saved
        } else {
            books = [
                Book(title: "Gilead", author: "Marilynne Robinson"),
                Book(title: "The Left Hand of Darkness", author: "Ursula K. Le Guin", isFinished: true),
            ]
        }
    }

    var unfinishedCount: Int { books.count { !$0.isFinished } }

    func add(_ book: Book) throws {
        try save(books + [book])
    }

    func setFinished(_ isFinished: Bool, id: Book.ID) throws {
        var next = books
        guard let index = next.firstIndex(where: { $0.id == id }) else { return }
        next[index].isFinished = isFinished
        try save(next)
    }

    func remove(at offsets: IndexSet) throws {
        try save(books.enumerated().filter { !offsets.contains($0.offset) }.map(\.element))
    }

    /// Writes first, so the list on screen never shows a change the disk refused.
    private func save(_ next: [Book]) throws {
        try JSONEncoder().encode(next).write(to: file, options: .atomic)
        books = next
    }
}
