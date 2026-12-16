import Foundation
import UIKit
import SwiftUI

/// 作品集分类：我的作品（App 内创作）/ 书展（导入作品与内置经典）。
enum WorkCategory: String, CaseIterable, Identifiable, Codable {
    case mine
    case exhibition

    var id: String { rawValue }
}

struct Work: Identifiable {
    let id: UUID
    let createdAt: Date
    let line: String
    let title: String
    let imageFile: String

    /// 作品所属分类。旧数据缺省为「我的作品」。
    var category: WorkCategory
    /// 书体分类（CalligraphyStyle.rawValue）。空串表示未标注。
    var style: String
    /// 用户自定义分类标签，可用于筛选与检索。
    var tag: String
    /// 内置书展作品的 JSON id；非 nil 时图片由 FeaturedWorkRenderer 本地渲染。
    var builtinID: String?
    /// 内置作品的作者与正文，供详情展示和关键词检索。
    var author: String
    var content: String

    init(id: UUID, createdAt: Date, line: String, title: String, imageFile: String,
         category: WorkCategory = .mine, style: String = "", tag: String = "",
         builtinID: String? = nil, author: String = "", content: String = "") {
        self.id = id
        self.createdAt = createdAt
        self.line = line
        self.title = title
        self.imageFile = imageFile
        self.category = category
        self.style = style
        self.tag = tag
        self.builtinID = builtinID
        self.author = author
        self.content = content
    }
}

extension Work: Codable {
    enum CodingKeys: String, CodingKey {
        case id, createdAt, line, title, imageFile, category, style
        case tag, builtinID, author, content
    }

    /// 兼容旧版本作品记录：新增字段可能不存在，解码时给默认值，
    /// 避免整份 works.json 解码失败导致历史作品全部丢失。
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.createdAt = try c.decode(Date.self, forKey: .createdAt)
        self.line = try c.decode(String.self, forKey: .line)
        self.title = try c.decode(String.self, forKey: .title)
        self.imageFile = try c.decode(String.self, forKey: .imageFile)
        self.category = (try? c.decodeIfPresent(WorkCategory.self, forKey: .category)) ?? .mine
        self.style = (try? c.decodeIfPresent(String.self, forKey: .style)) ?? ""
        self.tag = (try? c.decodeIfPresent(String.self, forKey: .tag)) ?? ""
        self.builtinID = (try? c.decodeIfPresent(String.self, forKey: .builtinID)) ?? nil
        self.author = (try? c.decodeIfPresent(String.self, forKey: .author)) ?? ""
        self.content = (try? c.decodeIfPresent(String.self, forKey: .content)) ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(line, forKey: .line)
        try c.encode(title, forKey: .title)
        try c.encode(imageFile, forKey: .imageFile)
        try c.encode(category, forKey: .category)
        try c.encode(style, forKey: .style)
        try c.encode(tag, forKey: .tag)
        try c.encode(builtinID, forKey: .builtinID)
        try c.encode(author, forKey: .author)
        try c.encode(content, forKey: .content)
    }
}

/// 内置书展作品数据源。所有文本均为公有领域，运行时渲染成作品图。
struct FeaturedWork: Codable, Identifiable {
    let id: String
    let uuid: String
    let title: String
    let author: String
    let theme: String
    let style: String
    let text: String
}

struct FeaturedWorkData: Codable {
    let version: Int
    let works: [FeaturedWork]
}

final class GalleryStore: ObservableObject {
    static let shared = GalleryStore()

    /// 作品总列表：用户作品 + 未被隐藏的内置作品。
    @Published private(set) var works: [Work] = []
    /// 仅用户自己保存/导入的作品，供荣誉勋章统计使用。
    private(set) var userWorks: [Work] = []

    /// 全部分类中出现过的标签，编辑作品时作为快捷选项。
    var availableTags: [String] {
        Array(Set((userWorks + featuredWorks).map { $0.tag }.filter { !$0.isEmpty })).sorted()
    }

    private let indexURL: URL
    private let worksDirectory: URL
    private let hiddenKey = "chirography.gallery.hiddenFeatured"
    private var featuredWorks: [Work] = []
    private var hiddenFeaturedIDs: Set<String> = []

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask)[0]
        let root = base.appendingPathComponent("Chirography", isDirectory: true)
        self.worksDirectory = root.appendingPathComponent("Works", isDirectory: true)
        self.indexURL = root.appendingPathComponent("works.json")
        try? FileManager.default.createDirectory(at: worksDirectory,
                                                 withIntermediateDirectories: true,
                                                 attributes: nil)
        loadHidden()
        loadFeatured()
        load()
        rebuild()
    }

    func image(for work: Work) -> UIImage? {
        if work.builtinID != nil {
            return FeaturedWorkRenderer.image(for: work)
        }
        let url = worksDirectory.appendingPathComponent(work.imageFile)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    @discardableResult
    func save(image: UIImage, line: ProductLine, title: String,
              category: WorkCategory = .mine, style: String = "") -> Work? {
        persist(image: image, line: line.rawValue, title: title,
                category: category, style: style, tag: "")
    }

    /// 从相册/拍照导入作品到「书展」。
    @discardableResult
    func importImage(_ image: UIImage, title: String,
                     style: String = "", tag: String = "") -> Work? {
        persist(image: image, line: ProductLine.chinese.rawValue, title: title,
                category: .exhibition, style: style, tag: tag)
    }

    private func persist(image: UIImage, line: String, title: String,
                         category: WorkCategory, style: String, tag: String) -> Work? {
        let id = UUID()
        let work = Work(id: id,
                        createdAt: Date(),
                        line: line,
                        title: title,
                        imageFile: id.uuidString + ".png",
                        category: category,
                        style: style,
                        tag: tag)
        guard let data = image.pngData() else { return nil }
        let url = worksDirectory.appendingPathComponent(work.imageFile)
        do {
            try data.write(to: url, options: .atomic)
            userWorks.insert(work, at: 0)
            persist()
            rebuild()
            return work
        } catch {
            return nil
        }
    }

    func delete(_ work: Work) {
        // 内置作品不落盘，隐藏后不再展示，随时可在设置里恢复。
        if let builtin = work.builtinID {
            hiddenFeaturedIDs.insert(builtin)
            persistHidden()
            rebuild()
            return
        }
        let url = worksDirectory.appendingPathComponent(work.imageFile)
        try? FileManager.default.removeItem(at: url)
        userWorks.removeAll { $0.id == work.id }
        persist()
        rebuild()
    }

    /// 恢复所有被隐藏的内置书展作品。
    func restoreHiddenFeatured() {
        hiddenFeaturedIDs.removeAll()
        persistHidden()
        rebuild()
    }

    /// 仅清空用户自己的作品，内置书展作品保留。
    func deleteAll() {
        for work in userWorks {
            let url = worksDirectory.appendingPathComponent(work.imageFile)
            try? FileManager.default.removeItem(at: url)
        }
        userWorks.removeAll()
        persist()
        rebuild()
    }

    func rename(_ work: Work, to newTitle: String) {
        update(work, title: newTitle, category: nil, style: nil, tag: nil)
    }

    /// 更新用户作品元数据（标题 / 分类 / 书体 / 自定义标签）。nil 表示保持原值。
    func update(_ work: Work, title: String? = nil,
                category: WorkCategory? = nil, style: String? = nil,
                tag: String? = nil) {
        guard work.builtinID == nil,
              let index = userWorks.firstIndex(where: { $0.id == work.id }) else { return }
        let current = userWorks[index]
        let trimmedTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let newTitle = (trimmedTitle?.isEmpty == false) ? trimmedTitle! : current.title
        let trimmedTag = tag?.trimmingCharacters(in: .whitespacesAndNewlines)
        let newTag = (trimmedTag?.isEmpty == false) ? trimmedTag! : ""
        let updated = Work(id: current.id,
                           createdAt: current.createdAt,
                           line: current.line,
                           title: newTitle,
                           imageFile: current.imageFile,
                           category: category ?? current.category,
                           style: style ?? current.style,
                           tag: newTag,
                           builtinID: nil,
                           author: current.author,
                           content: current.content)
        userWorks[index] = updated
        persist()
        rebuild()
    }

    private func rebuild() {
        let visible = featuredWorks.filter { !hiddenFeaturedIDs.contains($0.builtinID ?? "") }
        works = (userWorks + visible).sorted { $0.createdAt > $1.createdAt }
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let decoded = try? decoder.decode([Work].self, from: data) else { return }
        userWorks = decoded
            .filter { $0.builtinID == nil }
            .sorted { $0.createdAt > $1.createdAt }
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(userWorks) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }

    private func loadHidden() {
        hiddenFeaturedIDs = Set(UserDefaults.standard.stringArray(forKey: hiddenKey) ?? [])
    }

    private func persistHidden() {
        UserDefaults.standard.set(Array(hiddenFeaturedIDs), forKey: hiddenKey)
    }

    private func loadFeatured() {
        var candidates = [
            Bundle.main.url(forResource: "featuredWorks", withExtension: "json",
                            subdirectory: "Gallery"),
            Bundle.main.url(forResource: "featuredWorks", withExtension: "json",
                            subdirectory: "Resources/Gallery"),
            Bundle.main.url(forResource: "featuredWorks", withExtension: "json")
        ].compactMap { $0 }
        if let all = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) {
            candidates.append(contentsOf: all.filter { $0.lastPathComponent == "featuredWorks.json" })
        }
        var seen = Set<String>()
        for url in candidates where seen.insert(url.path).inserted {
            guard let data = try? Data(contentsOf: url),
                  let decoded = try? JSONDecoder().decode(FeaturedWorkData.self, from: data),
                  !decoded.works.isEmpty else { continue }
            featuredWorks = decoded.works.enumerated().compactMap { index, item in
                guard let identifier = UUID(uuidString: item.uuid) else { return nil }
                return Work(id: identifier,
                            createdAt: Date.distantPast.addingTimeInterval(Double(index)),
                            line: ProductLine.chinese.rawValue,
                            title: item.title,
                            imageFile: "",
                            category: .exhibition,
                            style: item.style,
                            tag: item.theme,
                            builtinID: item.id,
                            author: item.author,
                            content: item.text)
            }
            break
        }
    }
}
