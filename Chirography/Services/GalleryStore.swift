import Foundation
import UIKit
import SwiftUI

/// 作品集分类：我的作品（App 内创作）/ 书展（拍照或导入的线下作品）。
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

    init(id: UUID, createdAt: Date, line: String, title: String, imageFile: String,
         category: WorkCategory = .mine, style: String = "") {
        self.id = id
        self.createdAt = createdAt
        self.line = line
        self.title = title
        self.imageFile = imageFile
        self.category = category
        self.style = style
    }
}

extension Work: Codable {
    enum CodingKeys: String, CodingKey {
        case id, createdAt, line, title, imageFile, category, style
    }

    /// 兼容旧版本作品记录：category / style 字段可能不存在，解码时给默认值，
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
    }
}

final class GalleryStore: ObservableObject {
    static let shared = GalleryStore()

    @Published private(set) var works: [Work] = []

    private let indexURL: URL
    private let worksDirectory: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask)[0]
        let root = base.appendingPathComponent("Chirography", isDirectory: true)
        self.worksDirectory = root.appendingPathComponent("Works", isDirectory: true)
        self.indexURL = root.appendingPathComponent("works.json")
        try? FileManager.default.createDirectory(at: worksDirectory,
                                                 withIntermediateDirectories: true,
                                                 attributes: nil)
        load()
    }

    func image(for work: Work) -> UIImage? {
        let url = worksDirectory.appendingPathComponent(work.imageFile)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    @discardableResult
    func save(image: UIImage, line: ProductLine, title: String,
              category: WorkCategory = .mine, style: String = "") -> Work? {
        persist(image: image, line: line.rawValue, title: title,
                category: category, style: style)
    }

    /// 从相册/拍照导入作品到「书展」。
    @discardableResult
    func importImage(_ image: UIImage, title: String, style: String = "") -> Work? {
        persist(image: image, line: ProductLine.chinese.rawValue, title: title,
                category: .exhibition, style: style)
    }

    private func persist(image: UIImage, line: String, title: String,
                         category: WorkCategory, style: String) -> Work? {
        let id = UUID()
        let work = Work(id: id,
                        createdAt: Date(),
                        line: line,
                        title: title,
                        imageFile: id.uuidString + ".png",
                        category: category,
                        style: style)
        guard let data = image.pngData() else { return nil }
        let url = worksDirectory.appendingPathComponent(work.imageFile)
        do {
            try data.write(to: url, options: .atomic)
            works.insert(work, at: 0)
            persist()
            return work
        } catch {
            return nil
        }
    }

    func delete(_ work: Work) {
        let url = worksDirectory.appendingPathComponent(work.imageFile)
        try? FileManager.default.removeItem(at: url)
        works.removeAll { $0.id == work.id }
        persist()
    }

    func deleteAll() {
        for work in works {
            let url = worksDirectory.appendingPathComponent(work.imageFile)
            try? FileManager.default.removeItem(at: url)
        }
        works.removeAll()
        persist()
    }

    func rename(_ work: Work, to newTitle: String) {
        update(work, title: newTitle, category: nil, style: nil)
    }

    /// 更新作品元数据（标题 / 分类 / 书体）。nil 表示保持原值。
    func update(_ work: Work, title: String? = nil,
                category: WorkCategory? = nil, style: String? = nil) {
        guard let index = works.firstIndex(where: { $0.id == work.id }) else { return }
        let current = works[index]
        let trimmedTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let newTitle = (trimmedTitle?.isEmpty == false) ? trimmedTitle! : current.title
        let updated = Work(id: current.id,
                           createdAt: current.createdAt,
                           line: current.line,
                           title: newTitle,
                           imageFile: current.imageFile,
                           category: category ?? current.category,
                           style: style ?? current.style)
        works[index] = updated
        persist()
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let decoded = try? decoder.decode([Work].self, from: data) else { return }
        works = decoded.sorted { $0.createdAt > $1.createdAt }
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(works) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }
}
