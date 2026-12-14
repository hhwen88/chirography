import Foundation
import Combine
import SwiftUI
import UIKit

struct StrokeOrderCanvas: UIViewRepresentable {
    let strokes: [[CGPoint]]
    let currentStep: Int
    /// 当前笔画已绘制比例（0...1），驱动真实书写动画。
    var progress: CGFloat = 1

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> StrokeOrderUIView {
        let view = StrokeOrderUIView()
        view.backgroundColor = .white
        view.isOpaque = true
        return view
    }

    func updateUIView(_ view: StrokeOrderUIView, context: Context) {
        view.strokes = strokes
        view.currentStep = currentStep
        view.progress = progress
        view.setNeedsDisplay()
    }

    final class Coordinator {}
}

final class StrokeOrderUIView: UIView {
    var strokes: [[CGPoint]] = []
    var currentStep: Int = 0
    var progress: CGFloat = 1

    override func draw(_ rect: CGRect) {
        UIColor.white.setFill()
        UIRectFill(rect)
        let inset = rect.insetBy(dx: rect.width * 0.10, dy: rect.height * 0.10)
        let size = min(inset.width, inset.height)
        let square = CGRect(x: inset.midX - size / 2, y: inset.midY - size / 2,
                            width: size, height: size)

        UIColor(red: 0.85, green: 0.80, blue: 0.74, alpha: 1).setStroke()
        let grid = UIBezierPath(rect: square)
        grid.lineWidth = 1
        grid.stroke()
        let center = UIBezierPath()
        center.move(to: CGPoint(x: square.midX, y: square.minY))
        center.addLine(to: CGPoint(x: square.midX, y: square.maxY))
        center.move(to: CGPoint(x: square.minX, y: square.midY))
        center.addLine(to: CGPoint(x: square.maxX, y: square.midY))
        UIColor(red: 0.90, green: 0.86, blue: 0.81, alpha: 1).setStroke()
        center.lineWidth = 0.8
        center.stroke()

        InkRenderer.drawMedian(strokes, in: square,
                               color: UIColor(red: 196/255, green: 75/255, blue: 60/255, alpha: 1),
                               lineWidth: max(3, size * 0.022),
                               completedColor: UIColor(red: 0.20, green: 0.20, blue: 0.22, alpha: 0.80),
                               currentStep: currentStep,
                               currentProgress: progress)
    }
}

struct StrokeOrderView: View {
    @EnvironmentObject private var session: SessionState
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var step = 0
    @State private var playing = false
    /// 当前笔画已写出比例（0...1），驱动逐点书写动画。
    @State private var progress: CGFloat = 1
    /// 笔画写完后的停顿 tick 数，模拟真实运笔的起收节奏。
    @State private var holdTicks = 0
    @State private var shareItem: ShareItem?
    @State private var showCopybook = false

    private let store = StrokeOrderStore.shared
    /// 0.05 秒一帧，让笔画连续显现而非整笔跳变。
    private let timer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()
    private let quickChars = Array("永和天地人心山水日月风云一二三四")

    private var strokes: [[CGPoint]] {
        let value = session.snapshot.strokeCharacter
        guard value.count == 1 else { return [] }
        return store.strokes(for: value)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                // 输入 + 状态提示。
                VStack(spacing: 4) {
                    TextField(L("stroke.placeholder"), text: $session.snapshot.strokeCharacter)
                        .textFieldStyle(.roundedBorder)
                        .font(.title3)
                        .multilineTextAlignment(.center)
                        .onChange(of: session.snapshot.strokeCharacter) { _ in
                            if session.snapshot.strokeCharacter.count > 1 {
                                session.snapshot.strokeCharacter = String(session.snapshot.strokeCharacter.prefix(1))
                            }
                            step = 0
                            playing = false
                            progress = 1
                        }
                    Text("\(L("stroke.coverage")) · \(store.loadDiagnosis)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                // 常用字快捷选择。
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("stroke.quick"))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()),
                                             count: sizeClass == .regular ? 12 : 8), spacing: 4) {
                        ForEach(quickChars, id: \.self) { ch in
                            Button { session.snapshot.strokeCharacter = String(ch); step = 0; playing = false; progress = 1 } label: {
                                Text(String(ch))
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                                    .aspectRatio(1, contentMode: .fit)
                                    .background(session.snapshot.strokeCharacter == String(ch) ? Color.accentColor.opacity(0.2) : Color(uiColor: .secondarySystemBackground))
                                    .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !store.isDataLoaded {
                    // 数据没进 bundle：这是装载故障，优先于「暂无该字」提示，避免误导。
                    VStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 44))
                            .foregroundColor(.orange)
                        Text(L("stroke.data.missing"))
                            .foregroundColor(.secondary)
                        Text(store.loadDiagnosis)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(height: 220)
                } else if strokes.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "questionmark.circle")
                            .font(.system(size: 44))
                            .foregroundColor(.secondary)
                        Text(L("stroke.unavailable"))
                            .foregroundColor(.secondary)
                        Text(L("stroke.unavailable.detail"))
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(height: 220)
                } else {
                    // 大字笔顺演示区。iPhone 限高 250 保证下方按钮不被 TabBar 挡住；
                    // iPad 空间充足，放宽到 600，让演示字占据大部分画面。
                    StrokeOrderCanvas(strokes: strokes, currentStep: step, progress: progress)
                        .aspectRatio(1, contentMode: .fit)
                        .background(Color.white)
                        .cornerRadius(12)
                        .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
                        .frame(maxWidth: .infinity,
                               maxHeight: sizeClass == .regular ? 600 : 250)
                        .padding(.horizontal, 16)

                    Text(step < 0
                         ? L("stroke.step", strokes.count, strokes.count)
                         : L("stroke.step", step + 1, strokes.count))
                        .font(.caption)
                        .foregroundColor(.secondary)

                    // 逐笔分解条。
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(0..<strokes.count, id: \.self) { idx in
                                Button {
                                    step = idx
                                    playing = false
                                    progress = 1
                                } label: {
                                    Text("\(idx + 1)")
                                        .font(.caption2.weight(.bold))
                                        .frame(width: 28, height: 28)
                                        .background(step == idx ? Color.accentColor : Color(uiColor: .secondarySystemBackground))
                                        .foregroundColor(step == idx ? .white : .primary)
                                        .cornerRadius(8)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    HStack(spacing: 12) {
                        Button { previous() } label: {
                            Label(L("stroke.prev"), systemImage: "chevron.left")
                        }
                        Button { togglePlay() } label: {
                            Label(playing ? L("stroke.pause") : L("stroke.play"),
                                  systemImage: playing ? "pause.fill" : "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        Button { next() } label: {
                            Label(L("stroke.next"), systemImage: "chevron.right")
                        }
                    }
                    .buttonStyle(.bordered)

                    Button {
                        showCopybook = true
                    } label: {
                        Label(L("stroke.makeCopybook"), systemImage: "doc.text")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(.horizontal)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(L("stroke.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) { LineSwitchMenu() }
        }
        .onReceive(timer) { _ in
            guard playing, !strokes.isEmpty else { return }
            advancePlayback()
        }
        .sheet(item: $shareItem) { item in ShareSheet(items: [item.url]) }
        .sheet(isPresented: $showCopybook) {
            SingleCharacterCopybookSheet(character: session.snapshot.strokeCharacter)
        }
    }

    /// 播放/暂停。从头播放时重置到第一笔，暂停时保留当前进度。
    private func togglePlay() {
        if !playing {
            if step < 0 || step >= strokes.count { step = 0 }
            progress = 0
            holdTicks = 0
        }
        playing.toggle()
    }

    /// 一帧推进：按笔画点数决定运笔时长（点越多写得越慢），写完停顿后续写下一笔。
    private func advancePlayback() {
        guard step >= 0, step < strokes.count else {
            playing = false
            return
        }
        let points = strokes[step]
        // 运笔时长：短笔约 0.45s，长笔约 1.1s，体现真实书写节奏。
        let duration = min(1.1, max(0.45, 0.30 + Double(points.count) * 0.02))
        let increment: CGFloat = 0.05 / CGFloat(duration)

        if progress < 1 {
            progress = min(1, progress + increment)
            holdTicks = 0
        } else {
            // 笔画写完后停顿约 0.25s（5 帧）再起下一笔。
            holdTicks += 1
            guard holdTicks >= 5 else { return }
            holdTicks = 0
            if step >= strokes.count - 1 {
                playing = false
                step = -1       // 整字写完，显示完整字形。
                progress = 1
            } else {
                step += 1
                progress = 0
            }
        }
    }

    private func previous() {
        playing = false
        progress = 1
        holdTicks = 0
        if step <= 0 { step = -1 } else { step -= 1 }
    }

    private func next() {
        playing = false
        progress = 1
        holdTicks = 0
        if step >= strokes.count - 1 { step = -1 } else { step += 1 }
    }
}

/// 单字字帖：把某个字重复排满一页，可导出 PDF 打印练习。
struct SingleCharacterCopybookSheet: View {
    let character: String
    @Environment(\.dismiss) private var dismiss
    @State private var shareItem: ShareItem?
    @State private var cols = 5
    @State private var style: CalligraphyStyle = .kai

    private var config: CopybookConfiguration {
        let text = String(repeating: character, count: 40)
        return CopybookConfiguration(text: text, grid: .tian, cols: cols,
                                     paper: .a4, traceAlpha: 0.28,
                                     style: style, texture: .banShengShu)
    }

    var body: some View {
        NavigationStack {
            VStack {
                if let image = CopybookRenderer.previewImage(config: config, maxWidth: 600) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .shadow(color: .black.opacity(0.1), radius: 6)
                }
                HStack {
                    Picker(L("copybook.cols"), selection: $cols) {
                        ForEach(3...8, id: \.self) { n in Text("\(n)").tag(n) }
                    }
                    .pickerStyle(.menu)
                    Picker(L("style.title"), selection: $style) {
                        ForEach(CalligraphyStyle.selectableCases) { s in Text(s.displayName).tag(s) }
                    }
                    .pickerStyle(.menu)
                }
                .padding()
                Button {
                    let data = CopybookRenderer.pdfData(config: config)
                    if let url = try? FileSaver.temporaryFile(data: data,
                                                              name: L("stroke.saveName", character),
                                                              fileExtension: "pdf") {
                        shareItem = ShareItem(url: url)
                    }
                } label: {
                    Label(L("common.pdf"), systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .padding()
            }
            .navigationTitle("\(character) · \(L("stroke.makeCopybook"))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("common.done")) { dismiss() }
                }
            }
            .sheet(item: $shareItem) { item in ShareSheet(items: [item.url]) }
        }
    }
}
