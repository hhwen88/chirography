import Foundation
import UIKit

/// 内置笔顺数据：GB2312 一级常用字前 3500 字，数据来自 hanzi-writer-data（Arphic Public License）。
/// 坐标已归一化为 0...1000 的整数，加载时转为 0...1 的 CGPoint。
final class StrokeOrderStore {
    static let shared = StrokeOrderStore()

    private let data: [String: [[[Int]]]]
    let characterCount: Int

    init() {
        var loaded: [String: [[[Int]]]] = [:]
        let candidates = [
            Bundle.main.url(forResource: "stroke_data", withExtension: "json", subdirectory: "StrokeData"),
            Bundle.main.url(forResource: "stroke_data", withExtension: "json")
        ].compactMap { $0 }

        for url in candidates {
            if let found = try? Data(contentsOf: url),
               let decoded = try? JSONDecoder().decode([String: [[[Int]]]].self, from: found) {
                loaded = decoded
                break
            }
        }
        self.data = loaded
        self.characterCount = loaded.count
    }

    func hasData(for character: String) -> Bool {
        data[character] != nil
    }

    /// 按笔顺返回每条笔画的中线点（归一化 0...1）。
    func strokes(for character: String) -> [[CGPoint]] {
        guard let raw = data[character] else { return [] }
        return raw.map { stroke in
            stroke.compactMap { point in
                guard point.count >= 2 else { return nil }
                return CGPoint(x: CGFloat(point[0]) / 1000, y: CGFloat(point[1]) / 1000)
            }
        }
    }
}
