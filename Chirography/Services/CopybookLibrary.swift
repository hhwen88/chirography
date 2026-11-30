import Foundation

/// 单个字帖条目。
struct CopybookEntry: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let category: String
    let style: String
    let level: Int
    let text: String
    let desc: String

    var calligraphyStyle: CalligraphyStyle {
        CalligraphyStyle(rawValue: style) ?? .kai
    }
}

/// 字帖库容器 —— 对应 Resources/Copybooks/copybooks.json。
/// 日后维护：直接替换该 JSON 文件，重新打包即可发布新的字帖库。
struct CopybookLibraryData: Codable {
    let version: Int
    let books: [CopybookEntry]
}

final class CopybookLibrary {
    static let shared = CopybookLibrary()

    let allBooks: [CopybookEntry]
    let categories: [String]

    init() {
        var loaded: [CopybookEntry] = []
        let explicit = [
            Bundle.main.url(forResource: "copybooks", withExtension: "json", subdirectory: "Copybooks"),
            Bundle.main.url(forResource: "copybooks", withExtension: "json", subdirectory: "Resources/Copybooks"),
            Bundle.main.url(forResource: "copybooks", withExtension: "json")
        ].compactMap { $0 }

        var candidates = explicit
        if let all = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) {
            candidates.append(contentsOf: all.filter { $0.lastPathComponent == "copybooks.json" })
        }

        var seen = Set<String>()
        for url in candidates where seen.insert(url.path).inserted {
            if let data = try? Data(contentsOf: url),
               let decoded = try? JSONDecoder().decode(CopybookLibraryData.self, from: data),
               !decoded.books.isEmpty {
                loaded = decoded.books
                break
            }
        }
        self.allBooks = loaded
        var cats: [String] = []
        for book in loaded where !cats.contains(book.category) {
            cats.append(book.category)
        }
        self.categories = cats
    }

    func books(in category: String) -> [CopybookEntry] {
        allBooks.filter { $0.category == category }
    }
}
