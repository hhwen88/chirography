import Foundation
import SwiftUI
import UIKit

/// 基于 UITouch / Apple Pencil 的自定义书写画布。
/// 直接采集压力与倾斜，避免 PencilKit 默认笔工具无法表达毛笔/点尖粗细变化的问题。
struct InkCanvasView: UIViewRepresentable {
    @Binding var strokes: [InkStroke]
    var brushStyle: BrushStyle
    var inkColor: InkColor
    var baseWidth: CGFloat
    var sensitivity: CGFloat
    var paperColor: UIColor
    var paperGrain: PaperGrain = .xuan
    /// 纸张吸墨强度 0...1，由选用的汉字/拉丁纸种决定，传给墨迹渲染层。
    var inkAbsorption: CGFloat = 0.4
    var guideImage: UIImage?
    var onStrokeEnd: (() -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> InkCanvasUIView {
        let view = InkCanvasUIView()
        view.isMultipleTouchEnabled = false
        view.isOpaque = true
        view.contentMode = .redraw
        view.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ view: InkCanvasUIView, context: Context) {
        context.coordinator.parent = self
        view.strokes = strokes
        view.brushStyle = brushStyle
        view.inkColor = inkColor
        view.baseWidth = baseWidth
        view.sensitivity = sensitivity
        view.paperColor = paperColor
        view.paperGrain = paperGrain
        view.inkAbsorption = inkAbsorption
        view.guideImage = guideImage
        view.setNeedsDisplay()
    }

    final class Coordinator {
        var parent: InkCanvasView
        init(_ parent: InkCanvasView) { self.parent = parent }
    }
}

final class InkCanvasUIView: UIView {
    var coordinator: InkCanvasView.Coordinator?
    var strokes: [InkStroke] = []
    var current: InkStroke?
    var brushStyle: BrushStyle = .brush
    var inkColor: InkColor = .black
    var baseWidth: CGFloat = 9
    var sensitivity: CGFloat = 1
    var paperColor: UIColor = .white
    var paperGrain: PaperGrain = .xuan
    /// 纸张吸墨强度 0...1，由选用的汉字/拉丁纸种决定，传给墨迹渲染层。
    var inkAbsorption: CGFloat = 0.4
    var guideImage: UIImage?
    /// 本笔起笔的绝对时间戳，用于计算真实运笔速度。
    var strokeStartTime: TimeInterval = 0

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // 关键修复：书写画布要独占触摸，否则横笔画会被 NavigationStack 的
        // 交互式返回手势 / 父级滑动手势抢走，造成"写一横界面就被拖走"。
        disableAncestorGestures()
    }

    private func disableAncestorGestures() {
        var view: UIView? = self
        while let current = view {
            if let recognizers = current.gestureRecognizers {
                for recognizer in recognizers {
                    // 只禁用「系统边缘侧滑返回」这类会拖走横笔画的手势。
                    // 旧实现把祖先上所有非 tap 手势一律禁用，连挂在共同父视图上的
                    // 落款/印章 DragGesture、MagnificationGesture 也一起误杀，
                    // 导致 iPad 上落款移不动、不易选中、无法缩放。
                    // 普通 pan/pinch 必须保留，否则叠加层交互全部失效。
                    if recognizer is UIScreenEdgePanGestureRecognizer {
                        recognizer.isEnabled = false
                    }
                }
            }
            view = current.superview
        }
        // 关闭系统侧滑返回。
        var responder: UIResponder? = self
        while let next = responder?.next {
            responder = next
            if let nav = responder as? UINavigationController {
                nav.interactivePopGestureRecognizer?.isEnabled = false
                break
            }
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        current = newStroke(with: touch)
        setNeedsDisplay()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, var stroke = current else { return }
        let samples: [UITouch]
        if let event = event {
            let coalesced = event.coalescedTouches(for: touch) ?? [touch]
            samples = coalesced.isEmpty ? [touch] : coalesced
        } else {
            samples = [touch]
        }
        for sample in samples {
            stroke.points.append(point(from: sample))
        }
        current = stroke
        setNeedsDisplay()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, var stroke = current else { return }
        stroke.points.append(point(from: touch))
        guard stroke.points.count >= 2 else {
            current = nil
            setNeedsDisplay()
            return
        }
        coordinator?.parent.strokes.append(stroke)
        current = nil
        coordinator?.parent.onStrokeEnd?()
        setNeedsDisplay()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        current = nil
        setNeedsDisplay()
    }

    /// 已完成笔迹缓存为位图：多毫与洇渗让每笔路径数增加约 6 倍，
    /// 若每次触摸都重绘全部笔迹会随笔画数量累积掉帧。缓存后每帧只重绘当前一笔。
    private var inkCache: UIImage?
    private var inkCacheKey: String = ""

    private func cacheKey(for rect: CGRect) -> String {
        let lastID = strokes.last?.id.uuidString ?? "none"
        return "\(Int(rect.width.rounded()))x\(Int(rect.height.rounded()))|" +
               "\(strokes.count)|\(lastID)|\(inkAbsorption)|\(paperColor.hashValue)"
    }

    private func rebuildInkCache(rect: CGRect) -> UIImage? {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        return UIGraphicsImageRenderer(size: rect.size, format: format).image { renderer in
            renderer.cgContext.translateBy(x: -rect.minX, y: -rect.minY)
            for stroke in strokes {
                InkRenderer.draw(stroke: stroke, in: rect, absorption: inkAbsorption)
            }
        }
    }

    override func draw(_ rect: CGRect) {
        paperColor.setFill()
        UIRectFill(rect)
        // 纸张纹理必须先于引导线与笔迹绘制，绝不能用半透明层覆盖已写笔迹，
        // 否则会像之前装裱层那样把墨迹盖模糊。纹理图已缓存，逐帧只做一次合成。
        let texture = PaperTextureCache.shared.image(color: paperColor,
                                                     grain: paperGrain,
                                                     size: rect.size)
        texture.draw(in: rect)
        if let guideImage = guideImage {
            guideImage.draw(in: rect)
        }

        let key = cacheKey(for: rect)
        if key != inkCacheKey {
            inkCache = rebuildInkCache(rect: rect)
            inkCacheKey = key
        }
        inkCache?.draw(in: rect)

        if let current = current {
            InkRenderer.draw(stroke: current, in: rect, absorption: inkAbsorption)
        }
    }

    private func newStroke(with touch: UITouch) -> InkStroke {
        strokeStartTime = touch.timestamp
        return InkStroke(points: [point(from: touch)],
                         color: inkColor,
                         baseWidth: baseWidth,
                         style: brushStyle)
    }

    private func point(from touch: UITouch) -> InkPoint {
        let location = touch.location(in: self)
        let width = max(1, bounds.width)
        let height = max(1, bounds.height)
        let maximum = max(0.001, touch.maximumPossibleForce)
        let measured = touch.force / maximum
        // Apple Pencil 直接使用真实压力；手指/普通触控笔没有可靠压力值，
        // 用接近中锋书写的基准值，避免所有笔画都细如发丝。
        let baseline: CGFloat = touch.type == .pencil ? 0 : 0.52
        let raw = min(1, max(0, touch.type == .pencil ? measured : max(baseline, measured)))
        let exponent = 1 / max(0.4, min(2.5, sensitivity))
        let force = min(1, max(0.04, pow(raw, exponent)))
        let altitude = min(1, max(0, touch.altitudeAngle / (CGFloat.pi / 2)))
        // 笔杆方位：azimuthUnitVector 自 iOS 9.1 起可用；手指无方向意义时回落到默认角度。
        let vector = touch.azimuthUnitVector(in: self)
        let azimuth: CGFloat
        if touch.type == .pencil && (abs(vector.dx) > 0.001 || abs(vector.dy) > 0.001) {
            let angle = atan2(vector.dy, vector.dx)
            azimuth = min(1, max(0, (angle + CGFloat.pi) / (2 * CGFloat.pi)))
        } else {
            azimuth = 0.5
        }
        // 使用真实时间戳而非帧计数，coalescedTouches 的细分采样也能得到正确速度。
        let timestamp = max(0, touch.timestamp - strokeStartTime)
        return InkPoint(x: min(1, max(0, location.x / width)),
                        y: min(1, max(0, location.y / height)),
                        force: force,
                        altitude: altitude,
                        azimuth: azimuth,
                        timestamp: timestamp)
    }
}
