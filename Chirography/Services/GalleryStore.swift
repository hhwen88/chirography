import Foundation
import UIKit
import SwiftUI

struct Work: Codable, Identifiable {
    let id: UUID
    let createdAt: Date
    let line: String
    let title: String
    let imageFile: String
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
    func save(image: UIImage, line: ProductLine, title: String) -> Work? {
        let id = UUID()
        let work = Work(id: id,
                        createdAt: Date(),
                        line: line.rawValue,
                        title: title,
                        imageFile: id.uuidString + ".png")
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
        guard let index = works.firstIndex(where: { $0.id == work.id }) else { return }
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var updated = works[index]
        updated = Work(id: updated.id, createdAt: updated.createdAt,
                       line: updated.line, title: trimmed, imageFile: updated.imageFile)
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
