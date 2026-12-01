import Foundation

/// Latin 字帖条目。标题与练习文本保持英文（这是书法练习内容本身），
/// 分类与说明使用本地化键，保证中文/英文界面都不出现混杂文案。
struct WesternCopybookEntry: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let categoryKey: String
    let style: String
    let level: Int
    let text: String
    let descKey: String

    var nibStyle: NibStyle { NibStyle(rawValue: style) ?? .italic }
    var categoryName: String { L(categoryKey) }
    var descriptionText: String { L(descKey) }
}

struct WesternCopybookData: Codable {
    let version: Int
    let books: [WesternCopybookEntry]
}

final class WesternCopybookLibrary {
    static let shared = WesternCopybookLibrary()

    let allBooks: [WesternCopybookEntry]
    let categories: [String]

    init() {
        var loaded: [WesternCopybookEntry] = []
        let explicit = [
            Bundle.main.url(forResource: "westernCopybooks", withExtension: "json", subdirectory: "Copybooks"),
            Bundle.main.url(forResource: "westernCopybooks", withExtension: "json", subdirectory: "Resources/Copybooks"),
            Bundle.main.url(forResource: "westernCopybooks", withExtension: "json")
        ].compactMap { $0 }

        var candidates = explicit
        if let all = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) {
            candidates.append(contentsOf: all.filter { $0.lastPathComponent == "westernCopybooks.json" })
        }

        var seen = Set<String>()
        for url in candidates where seen.insert(url.path).inserted {
            if let data = try? Data(contentsOf: url),
               let decoded = try? JSONDecoder().decode(WesternCopybookData.self, from: data),
               !decoded.books.isEmpty {
                loaded = decoded.books
                break
            }
        }
        self.allBooks = loaded
        var cats: [String] = []
        for book in loaded where !cats.contains(book.categoryKey) {
            cats.append(book.categoryKey)
        }
        self.categories = cats
    }

    func books(in categoryKey: String) -> [WesternCopybookEntry] {
        allBooks.filter { $0.categoryKey == categoryKey }
    }

    func books(style: NibStyle) -> [WesternCopybookEntry] {
        allBooks.filter { $0.nibStyle == style }
    }
}
