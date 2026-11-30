import Foundation
import UIKit

/// 单次临摹成绩记录。
struct TraceScore: Codable, Identifiable, Hashable {
    let id: UUID
    let date: Date
    let character: String
    let score: Int          // 0...100
    let strokeCount: Int    // 用户实际笔画数
    let expectedCount: Int  // 标准笔画数
    let coverage: Double    // 覆盖度 0...1
    let alignment: Double   // 对位度 0...1

    init(id: UUID = UUID(), date: Date = Date(), character: String,
         score: Int, strokeCount: Int, expectedCount: Int,
         coverage: Double, alignment: Double) {
        self.id = id
        self.date = date
        self.character = character
        self.score = score
        self.strokeCount = strokeCount
        self.expectedCount = expectedCount
        self.coverage = coverage
        self.alignment = alignment
    }
}

/// 临摹评分结果：分数 + 改进建议 + 鼓励话语。
struct TraceEvaluation: Identifiable {
    let id: UUID
    let score: Int
    let coverage: Double
    let alignment: Double
    let suggestions: [String]
    let encouragement: String

    init(id: UUID = UUID(), score: Int, coverage: Double, alignment: Double,
         suggestions: [String], encouragement: String) {
        self.id = id
        self.score = score
        self.coverage = coverage
        self.alignment = alignment
        self.suggestions = suggestions
        self.encouragement = encouragement
    }
}

/// 临摹效果评分：用几何启发式算法，比较用户笔迹与标准字中线的覆盖与对位。
/// 完全本地计算，不上传任何数据。
final class TracingScorer {
    static let shared = TracingScorer()

    /// scores 持久化在 UserDefaults，尺寸很小。
    private let storeKey = "chirography.trace.scores"
    private var _scores: [TraceScore] = []
    var scores: [TraceScore] { _scores }

    init() { load() }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storeKey),
              let decoded = try? JSONDecoder().decode([TraceScore].self, from: data) else { return }
        _scores = decoded
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(_scores) else { return }
        UserDefaults.standard.set(data, forKey: storeKey)
    }

    func add(_ score: TraceScore) {
        _scores.append(score)
        if _scores.count > 200 { _scores.removeFirst(_scores.count - 200) }
        persist()
    }

    /// 最近 N 次成绩（时间正序），用于成长曲线。
    func recent(_ count: Int = 20) -> [TraceScore] {
        Array(_scores.suffix(count))
    }

    /// 当前连胜天数：连续有练习记录的天数。
    func streakDays() -> Int {
        let calendar = Calendar.current
        var days = Set<Date>()
        for s in _scores {
            days.insert(calendar.startOfDay(for: s.date))
        }
        var streak = 0
        var cursor = calendar.startOfDay(for: Date())
        while days.contains(cursor) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return streak
    }

    /// 平均分。
    func averageScore() -> Int {
        guard !_scores.isEmpty else { return 0 }
        return Int(_scores.reduce(0) { $0 + $1.score } / _scores.count)
    }

    /// 评估用户笔迹。standardStrokes 为标准字归一化中线点（0...1）。
    func evaluate(userStrokes: [InkStroke], standardStrokes: [[CGPoint]], character: String,
                  in rect: CGRect) -> TraceEvaluation {
        let expected = standardStrokes.count
        let actual = userStrokes.count

        // 覆盖度：把标准字每个采样点投影到用户笔迹的最近点，命中比例即覆盖度。
        let userPoints: [CGPoint] = userStrokes.flatMap { stroke in
            stroke.points.map { CGPoint(x: rect.minX + $0.x * rect.width,
                                        y: rect.minY + $0.y * rect.height) }
        }
        var hits = 0
        var total = 0
        let threshold = max(8.0, min(rect.width, rect.height) * 0.045)
        for stroke in standardStrokes {
            for p in stroke {
                let q = CGPoint(x: rect.minX + p.x * rect.width,
                                y: rect.minY + p.y * rect.height)
                total += 1
                if userPoints.contains(where: { hypot($0.x - q.x, $0.y - q.y) <= threshold }) {
                    hits += 1
                }
            }
        }
        let coverage = total > 0 ? Double(hits) / Double(total) : 0

        // 对位度：笔画数量越接近越好。
        let countDiff = abs(actual - expected)
        let alignment = expected > 0
            ? max(0, 1 - Double(countDiff) / Double(max(expected, 4)))
            : (actual > 0 ? 1 : 0)

        // 综合分：覆盖度权重更高。
        let raw = coverage * 0.7 + alignment * 0.3
        let score = max(0, min(100, Int(round(raw * 100))))

        // 改进建议（按问题严重程度排序）。
        var suggestions: [String] = []
        if coverage < 0.45 {
            suggestions.append(L("trace.tip.coverage"))
        }
        if countDiff > 0 && expected > 0 {
            if actual < expected {
                suggestions.append(L("trace.tip.fewer"))
            } else {
                suggestions.append(L("trace.tip.more"))
            }
        }
        if coverage >= 0.45 && alignment >= 0.7 {
            suggestions.append(L("trace.tip.good"))
        }
        if suggestions.isEmpty { suggestions.append(L("trace.tip.keep")) }

        let encouragement = encouragement(for: score)

        // 记录成绩。
        let record = TraceScore(character: character, score: score,
                                strokeCount: actual, expectedCount: expected,
                                coverage: coverage, alignment: alignment)
        add(record)

        return TraceEvaluation(score: score, coverage: coverage,
                               alignment: alignment, suggestions: suggestions,
                               encouragement: encouragement)
    }

    private func encouragement(for score: Int) -> String {
        switch score {
        case 90...100: return L("trace.cheer.excellent")
        case 75..<90: return L("trace.cheer.great")
        case 60..<75: return L("trace.cheer.good")
        case 40..<60: return L("trace.cheer.keep")
        default: return L("trace.cheer.nevergiveup")
        }
    }
}
