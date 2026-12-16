import Foundation
import SwiftUI

/// 荣誉勋章 —— 临摹用户画像。
/// 汇总本机的临摹成绩与作品元数据，全部在设备端计算，不上传、不联网。
/// 展示：临摹准确性、练习进步、书法段位、熟悉书体、临摹字数、创作作品数。
struct UserProfileView: View {
    @Environment(\.dismiss) private var dismiss
    private let scorer = TracingScorer.shared
    @ObservedObject private var gallery = GalleryStore.shared

    private var scores: [TraceScore] { scorer.scores }
    private var recent: [TraceScore] { scorer.recent(20) }

    /// 临摹过的不同字数（去重）。
    private var tracedCharacterCount: Int {
        Set(scores.map { $0.character }).count
    }

    /// 创作作品数：仅统计「我的作品」，书展导入的线下作品不计入。
    private var createdWorkCount: Int {
        gallery.userWorks.filter { $0.category == .mine }.count
    }

    /// 平均覆盖度（0...100）。
    private var avgCoverage: Int {
        guard !scores.isEmpty else { return 0 }
        let sum = scores.reduce(0.0) { $0 + $1.coverage }
        return Int((sum / Double(scores.count) * 100).rounded())
    }

    /// 平均对位度（0...100）。
    private var avgAlignment: Int {
        guard !scores.isEmpty else { return 0 }
        let sum = scores.reduce(0.0) { $0 + $1.alignment }
        return Int((sum / Double(scores.count) * 100).rounded())
    }

    /// 书法段位：由平均得分与练习次数综合评定，0 表示初学。
    private var rankLevel: Int {
        let avg = scorer.averageScore()
        let count = scores.count
        if count == 0 { return 0 }
        if avg >= 93 && count >= 10 { return 4 }
        if avg >= 85 && count >= 8 { return 3 }
        if avg >= 75 && count >= 5 { return 2 }
        if avg >= 60 && count >= 3 { return 1 }
        return 0
    }

    private var rankTitle: String {
        switch rankLevel {
        case 4: return L("profile.rank.master")
        case 3: return L("profile.rank.advanced")
        case 2: return L("profile.rank.intermediate")
        case 1: return L("profile.rank.elementary")
        default: return L("profile.rank.beginner")
        }
    }

    /// 熟悉书体：按作品里各书体出现次数降序，兼容未标注书体的旧数据。
    private var familiarStyles: [StyleCount] {
        var counts: [String: Int] = [:]
        // 内置书展作品不是用户创作，不能计入熟悉书体统计。
        for work in gallery.userWorks where !work.style.isEmpty {
            counts[work.style, default: 0] += 1
        }
        return counts.map { StyleCount(name: styleName($0.key), count: $0.value) }
                     .sorted { $0.count > $1.count }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    medalHeader

                    SectionCard(title: L("profile.accuracy")) {
                        HStack(spacing: 12) {
                            MetricTile(title: L("trace.score"),
                                       value: "\(scorer.averageScore())",
                                       unit: L("trace.score.unit"),
                                       icon: "star.fill")
                            MetricTile(title: L("trace.coverage"),
                                       value: "\(avgCoverage)",
                                       unit: "%",
                                       icon: "scope")
                            MetricTile(title: L("trace.alignment"),
                                       value: "\(avgAlignment)",
                                       unit: "%",
                                       icon: "target")
                        }
                    }

                    SectionCard(title: L("profile.rank")) {
                        HStack(spacing: 12) {
                            Image(systemName: "rosette")
                                .font(.system(size: 40))
                                .foregroundColor(.accentColor)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(rankTitle)
                                    .font(.title3).fontWeight(.semibold)
                                Text("\(L("progress.average")) \(scorer.averageScore())  ·  \(L("progress.total")) \(scores.count)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                        }
                    }

                    SectionCard(title: L("profile.progress")) {
                        HStack(spacing: 12) {
                            MetricTile(title: L("progress.streak"),
                                       value: "\(scorer.streakDays())",
                                       unit: L("profile.daysUnit"),
                                       icon: "flame.fill")
                            MetricTile(title: L("progress.total"),
                                       value: "\(scores.count)",
                                       unit: L("profile.timesUnit"),
                                       icon: "number")
                            MetricTile(title: L("profile.tracedChars"),
                                       value: "\(tracedCharacterCount)",
                                       unit: L("profile.charUnit"),
                                       icon: "character")
                        }
                        if recent.isEmpty {
                            Text(L("progress.empty"))
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 4)
                        } else {
                            Text(L("profile.recentTrend"))
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 4)
                            ProfileScoreChart(scores: recent)
                                .frame(height: 150)
                        }
                    }

                    SectionCard(title: L("profile.familiarStyles")) {
                        if familiarStyles.isEmpty {
                            Text(L("profile.noStyles"))
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            ForEach(familiarStyles, id: \.name) { item in
                                HStack {
                                    Text(item.name)
                                    Spacer()
                                    Text("\(item.count) \(L("profile.timesUnit"))")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }

                    SectionCard(title: L("profile.createdWorks")) {
                        HStack(spacing: 12) {
                            MetricTile(title: L("gallery.mine"),
                                       value: "\(createdWorkCount)",
                                       unit: L("profile.workUnit"),
                                       icon: "photo.stack")
                        }
                    }
                }
                .padding()
            }
            .navigationTitle(L("profile.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("common.done")) { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }

    private var medalHeader: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.12))
                    .frame(width: 92, height: 92)
                Image(systemName: "rosette")
                    .font(.system(size: 46))
                    .foregroundColor(.accentColor)
            }
            Text(L("profile.headline"))
                .font(.title2).fontWeight(.semibold)
            Text(L("profile.subtitle"))
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func styleName(_ raw: String) -> String {
        CalligraphyStyle(rawValue: raw)?.displayName ?? raw
    }
}

/// 书体使用次数（Identifiable，便于列表渲染）。
private struct StyleCount: Identifiable {
    let name: String
    let count: Int
    var id: String { name }
}

/// 通用分组卡片。
private struct SectionCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(uiColor: .secondarySystemBackground))
        .cornerRadius(12)
    }
}

/// 单项指标：图标 + 数值 + 单位 + 名称。
private struct MetricTile: View {
    let title: String
    let value: String
    let unit: String
    let icon: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .foregroundColor(.accentColor)
            HStack(spacing: 2) {
                Text(value)
                    .font(.title2).fontWeight(.bold)
                Text(unit)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
        .background(Color(uiColor: .systemBackground))
        .cornerRadius(10)
    }
}

/// 近期成绩折线图（纯 SwiftUI Path 绘制）。
private struct ProfileScoreChart: View {
    let scores: [TraceScore]

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let points = chartPoints(width: width, height: height)
            ZStack {
                VStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { _ in
                        Divider()
                        Spacer()
                    }
                }
                if points.count > 1 {
                    Path { path in
                        path.move(to: points[0])
                        for point in points.dropFirst() { path.addLine(to: point) }
                    }
                    .stroke(Color.accentColor, lineWidth: 2.5)
                    ForEach(points, id: \.x) { point in
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 6, height: 6)
                            .position(point)
                    }
                }
            }
        }
    }

    private func chartPoints(width: CGFloat, height: CGFloat) -> [CGPoint] {
        guard !scores.isEmpty else { return [] }
        let stepX = width / CGFloat(max(1, scores.count - 1))
        return scores.enumerated().map { index, record in
            let x = scores.count == 1 ? width / 2 : CGFloat(index) * stepX
            let y = height - (CGFloat(record.score) / 100) * height
            return CGPoint(x: x, y: y)
        }
    }
}
