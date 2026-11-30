import Foundation
import UIKit

/// 内置笔顺数据：GB2312 一级常用字前 3500 字，数据来自 hanzi-writer-data（Arphic Public License）。
/// 坐标已归一化为 0...1000 的整数，加载时转为 0...1 的 CGPoint。
final class StrokeOrderStore {
    static let shared = StrokeOrderStore()

    /// 笔顺坐标在原始数据里绝大多数是 Int，但有 9 个字混入了浮点（如 743.75）。
    /// 若用 [[[Int]]] 解码，任何一个浮点都会让整份 JSON 解码失败，导致全部字查不到。
    /// 因此统一按 Double 解码，既容纳整数也容纳小数。
    private let data: [String: [[[Double]]]]
    let characterCount: Int
    /// 数据是否成功从 bundle 加载。
    let isDataLoaded: Bool
    /// 诊断信息：数据是否成功从 bundle 加载，供「笔顺」界面提示用户。
    let loadDiagnosis: String

    init() {
        var loaded: [String: [[[Double]]]] = [:]
        var diag = ""

        // XcodeGen 在不同版本下可能把资源放到 bundle 根、StrokeData/ 或 Resources/StrokeData/。
        // 用 enumerate 兜底：递归找出所有名为 stroke_data.json 的文件，确保一定能加载。
        var candidates: [URL] = []
        let explicit = [
            Bundle.main.url(forResource: "stroke_data", withExtension: "json", subdirectory: "StrokeData"),
            Bundle.main.url(forResource: "stroke_data", withExtension: "json", subdirectory: "Resources/StrokeData"),
            Bundle.main.url(forResource: "stroke_data", withExtension: "json")
        ]
        candidates.append(contentsOf: explicit.compactMap { $0 })
        if let all = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) {
            candidates.append(contentsOf: all.filter { $0.lastPathComponent == "stroke_data.json" })
        }
        if let all = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: "StrokeData") {
            candidates.append(contentsOf: all.filter { $0.lastPathComponent == "stroke_data.json" })
        }
        // 最后一层兜底：递归遍历 bundle 资源目录。
        // XcodeGen / Xcode 版本差异会改变资源落点，这里保证数据文件一定能被找到。
        if let root = Bundle.main.resourceURL,
           let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) {
            while let url = enumerator.nextObject() as? URL {
                if url.lastPathComponent == "stroke_data.json" { candidates.append(url) }
            }
        }

        var seen = Set<String>()
        for url in candidates where seen.insert(url.path).inserted {
            guard let found = try? Data(contentsOf: url) else { continue }
            // 统一按 Double 解码：JSONDecoder 会把整数数字自动转为 Double，
            // 因此既能容纳整数坐标，也能容纳混入的小数坐标（9 个字）。
            guard let decoded = try? JSONDecoder().decode([String: [[[Double]]]].self, from: found),
                  !decoded.isEmpty else { continue }
            loaded = decoded
            diag = "已加载 \(decoded.count) 字"
            break
        }
        if loaded.isEmpty {
            diag = "未找到内置笔顺数据（bundle 路径异常）"
        }

        self.data = loaded
        self.characterCount = loaded.count
        self.isDataLoaded = !loaded.isEmpty
        self.loadDiagnosis = diag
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
                // hanzi-writer-data 的 y 轴自下而上，UIKit 画布 y 轴自上而下，必须翻转。
                return CGPoint(x: CGFloat(point[0]) / 1000, y: 1 - CGFloat(point[1]) / 1000)
            }
        }
    }

    /// 从内置数据中随机取 N 个有数据的常用字，供练习推荐。
    func randomCharacters(_ count: Int) -> [String] {
        Array(data.keys).shuffled().prefix(max(0, count)).map { String($0) }
    }
}
