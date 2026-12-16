import Foundation
import SwiftUI

/// 临摹评分结果：分数、鼓励、改进建议。
struct TraceResultView: View {
    let evaluation: TraceEvaluation
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    ZStack {
                        Circle()
                            .stroke(Color.accentColor.opacity(0.2), lineWidth: 14)
                            .frame(width: 150, height: 150)
                        Circle()
                            .trim(from: 0, to: CGFloat(evaluation.score) / 100)
                            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                            .frame(width: 150, height: 150)
                            .rotationEffect(.degrees(-90))
                        VStack {
                            Text("\(evaluation.score)")
                                .font(.system(size: 48, weight: .bold))
                            Text(L("trace.score.unit"))
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.top, 20)

                    Text(evaluation.encouragement)
                        .font(.title3)
                        .fontWeight(.semibold)
                        .multilineTextAlignment(.center)
                        .foregroundColor(Color.accentColor)

                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("trace.suggestions"))
                            .font(.headline)
                        ForEach(evaluation.suggestions, id: \.self) { tip in
                            HStack(alignment: .top) {
                                Image(systemName: "lightbulb.fill")
                                    .foregroundColor(.orange)
                                Text(tip)
                                    .font(.body)
                                Spacer()
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color(uiColor: .secondarySystemBackground))
                    .cornerRadius(12)

                    HStack(spacing: 30) {
                        VStack {
                            Text(String(format: "%.0f%%", evaluation.coverage * 100))
                                .font(.title2).fontWeight(.bold)
                            Text(L("trace.coverage")).font(.caption).foregroundColor(.secondary)
                        }
                        VStack {
                            Text(String(format: "%.0f%%", evaluation.alignment * 100))
                                .font(.title2).fontWeight(.bold)
                            Text(L("trace.alignment")).font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle(L("trace.result"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("common.done")) { dismiss() }
                }
            }
        }
        .modifier(AdaptiveInfoSheetDetents())
    }
}

/// 评分 / 进度这类信息弹窗：iPhone 用半屏抽屉，iPad 必须用系统默认的居中 form sheet。
/// 关键：一旦显式设置 presentationDetents，iPadOS 也会把弹窗改成贴底抽屉，因此 regular 宽度类不能设置。
private struct AdaptiveInfoSheetDetents: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        Group {
            if sizeClass == .compact {
                content.presentationDetents([.medium, .large])
            } else {
                content
            }
        }
    }
}

/// 成长曲线：历史成绩、平均分、连续练习天数。
struct TraceProgressView: View {
    @Environment(\.dismiss) private var dismiss
    private let scorer = TracingScorer.shared

    private var recent: [TraceScore] { scorer.recent(20) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    HStack(spacing: 16) {
                        StatCard(title: L("progress.average"), value: "\(scorer.averageScore())", icon: "star.fill")
                        StatCard(title: L("progress.streak"), value: "\(scorer.streakDays())", icon: "flame.fill")
                        StatCard(title: L("progress.total"), value: "\(scorer.scores.count)", icon: "number")
                    }

                    if recent.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "chart.line.uptrend.xyaxis")
                                .font(.system(size: 44))
                                .foregroundColor(.secondary)
                            Text(L("progress.empty"))
                                .foregroundColor(.secondary)
                        }
                        .frame(height: 200)
                    } else {
                        VStack(alignment: .leading) {
                            Text(L("progress.chart"))
                                .font(.headline)
                            ScoreChart(scores: recent)
                                .frame(height: 180)
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text(L("progress.history"))
                                .font(.headline)
                            ForEach(recent.reversed().prefix(10)) { record in
                                HStack {
                                    Text(record.character)
                                        .font(.title3)
                                        .frame(width: 30)
                                    Text(record.date, style: .date)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Text("\(record.score)")
                                        .fontWeight(.bold)
                                        .foregroundColor(record.score >= 75 ? .green : .orange)
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle(L("progress.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("common.done")) { dismiss() }
                }
            }
        }
        .modifier(AdaptiveInfoSheetDetents())
    }
}

private struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon).foregroundColor(.accentColor)
            Text(value).font(.title2).fontWeight(.bold)
            Text(title).font(.caption).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(uiColor: .secondarySystemBackground))
        .cornerRadius(12)
    }
}

/// 简易成绩折线图（纯 SwiftUI Path 绘制，无需第三方库）。
private struct ScoreChart: View {
    let scores: [TraceScore]

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let pts = normalizedPoints(width: w, height: h)
            ZStack {
                VStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { _ in
                        Divider()
                        Spacer()
                    }
                }
                if pts.count > 1 {
                    Path { path in
                        path.move(to: pts[0])
                        for p in pts.dropFirst() { path.addLine(to: p) }
                    }
                    .stroke(Color.accentColor, lineWidth: 2.5)
                    ForEach(pts, id: \.x) { p in
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 6, height: 6)
                            .position(p)
                    }
                }
            }
        }
    }

    private func normalizedPoints(width: CGFloat, height: CGFloat) -> [CGPoint] {
        guard !scores.isEmpty else { return [] }
        let stepX = width / CGFloat(max(1, scores.count - 1))
        return scores.enumerated().map { index, record in
            let x = scores.count == 1 ? width / 2 : CGFloat(index) * stepX
            let y = height - (CGFloat(record.score) / 100) * height
            return CGPoint(x: x, y: y)
        }
    }
}
