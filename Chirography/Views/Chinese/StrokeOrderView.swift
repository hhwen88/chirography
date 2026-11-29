import Foundation
import Combine
import SwiftUI
import UIKit

struct StrokeOrderCanvas: UIViewRepresentable {
    let strokes: [[CGPoint]]
    let currentStep: Int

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
        view.setNeedsDisplay()
    }

    final class Coordinator {}
}

final class StrokeOrderUIView: UIView {
    var strokes: [[CGPoint]] = []
    var currentStep: Int = 0

    override func draw(_ rect: CGRect) {
        UIColor.white.setFill()
        UIRectFill(rect)
        let inset = rect.insetBy(dx: rect.width * 0.12, dy: rect.height * 0.10)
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
                               lineWidth: max(3, size * 0.018),
                               completedColor: UIColor(red: 0.20, green: 0.20, blue: 0.22, alpha: 0.78),
                               currentStep: currentStep)
    }
}

struct StrokeOrderView: View {
    @State private var character = "永"
    @State private var step = 0
    @State private var playing = false

    private let timer = Timer.publish(every: 0.9, on: .main, in: .common).autoconnect()

    private var strokes: [[CGPoint]] {
        guard character.count == 1 else { return [] }
        return StrokeOrderStore.shared.strokes(for: character)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                TextField(L("stroke.placeholder"), text: $character)
                    .textFieldStyle(.roundedBorder)
                    .font(.title2)
                    .multilineTextAlignment(.center)
                    .onChange(of: character) { _ in
                        if character.count > 1 { character = String(character.prefix(1)) }
                        step = 0
                        playing = false
                    }

                if strokes.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "questionmark.circle")
                            .font(.system(size: 40))
                            .foregroundStyle(.secondary)
                        Text(L("stroke.unavailable"))
                            .foregroundStyle(.secondary)
                        Text(L("stroke.coverage"))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .frame(height: 300)
                } else {
                    StrokeOrderCanvas(strokes: strokes, currentStep: step)
                        .aspectRatio(1, contentMode: .fit)
                        .background(Color(uiColor: .secondarySystemBackground))
                        .cornerRadius(12)

                    Text(step < 0
                         ? L("stroke.step", strokes.count, strokes.count)
                         : L("stroke.step", step + 1, strokes.count))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 18) {
                        Button { previous() } label: {
                            Label(L("stroke.prev"), systemImage: "chevron.left")
                        }
                        Button { playing.toggle() } label: {
                            Label(playing ? L("stroke.pause") : L("stroke.play"),
                                  systemImage: playing ? "pause.fill" : "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(AppTheme.chineseAccent)
                        Button { next() } label: {
                            Label(L("stroke.next"), systemImage: "chevron.right")
                        }
                    }
                    .buttonStyle(.bordered)

                    NavigationLink {
                        ChineseCreationView(initialText: character, isTrace: true)
                    } label: {
                        Label(L("stroke.copybook"), systemImage: "doc.text")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AppTheme.chineseAccent)
                }
            }
            .padding()
        }
        .background(AppTheme.chineseBackground)
        .navigationTitle(L("stroke.title"))
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) { LineSwitchMenu() }
        }
        .onReceive(timer) { _ in
            guard playing, !strokes.isEmpty else { return }
            if step >= strokes.count - 1 {
                playing = false
                step = -1
            } else {
                step += 1
            }
        }
        .onChange(of: strokes.count) { _ in step = 0 }
    }

    private func previous() {
        playing = false
        if step <= 0 { step = -1 } else { step -= 1 }
    }

    private func next() {
        playing = false
        if step >= strokes.count - 1 { step = -1 } else { step += 1 }
    }
}
