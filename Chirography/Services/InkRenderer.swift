import Foundation
import UIKit

/// 将采集到的笔迹点序列转换为可变宽度的平滑闭合轮廓，并在 CGContext 上绘制。
/// 真实感要点：
///  - 压力做三点平滑，消除手抖造成的粗细跳变；
///  - 轮廓用二次贝塞尔拟合中点，取代折线，笔画边缘顺滑；
///  - 起笔渐入、收笔出锋（毛笔）或圆头（硬笔），运笔越快笔画略细；
///  - 飞白只在毛笔快速轻压段出现，模拟枯笔丝痕。
/// 五种笔触共用一套几何管线，仅在宽度映射上区分。
enum InkRenderer {
    static func path(for stroke: InkStroke, in rect: CGRect) -> CGPath? {
        let raw = stroke.points.map {
            CGPoint(x: rect.minX + $0.x * rect.width,
                    y: rect.minY + $0.y * rect.height)
        }
        guard raw.count >= 2 else { return nil }

        let forces = smoothedForces(stroke.points)
        let averageStep = averageStepDistance(raw)
        let halves = raw.indices.map { i -> CGFloat in
            let dx: CGFloat
            let dy: CGFloat
            if i == 0 {
                dx = raw[1].x - raw[0].x
                dy = raw[1].y - raw[0].y
            } else if i == raw.count - 1 {
                dx = raw[i].x - raw[i - 1].x
                dy = raw[i].y - raw[i - 1].y
            } else {
                dx = raw[i + 1].x - raw[i - 1].x
                dy = raw[i + 1].y - raw[i - 1].y
            }
            let speed = speedFactor(raw, at: i, averageStep: averageStep)
            return width(at: i, total: raw.count, stroke: stroke,
                         force: forces[i], speed: speed, dx: dx, dy: dy) / 2
        }

        var left: [CGPoint] = []
        var right: [CGPoint] = []
        for i in raw.indices {
            let previous = raw[max(0, i - 1)]
            let next = raw[min(raw.count - 1, i + 1)]
            let dx = next.x - previous.x
            let dy = next.y - previous.y
            let length = max(0.0001, hypot(dx, dy))
            // 法线（UIKit 坐标系，y 向下）
            let nx = -dy / length
            let ny = dx / length
            let w = halves[i]
            left.append(CGPoint(x: raw[i].x + nx * w, y: raw[i].y + ny * w))
            right.append(CGPoint(x: raw[i].x - nx * w, y: raw[i].y - ny * w))
        }

        let outline = CGMutablePath()
        appendSmooth(outline, points: left, moveToStart: true)
        if let rightEnd = right.last {
            outline.addLine(to: rightEnd)
        }
        appendSmooth(outline, points: Array(right.reversed()), moveToStart: false)
        outline.closeSubpath()
        return outline
    }

    /// 用相邻点中点作为曲线端点、采样点作为控制点，消除多边形棱角。
    private static func appendSmooth(_ path: CGMutablePath, points: [CGPoint], moveToStart: Bool) {
        guard points.count >= 2 else { return }
        if moveToStart {
            path.move(to: points[0])
        }
        if points.count == 2 {
            path.addLine(to: points[1])
            return
        }
        var i = 1
        while i < points.count - 1 {
            let midpoint = CGPoint(x: (points[i].x + points[i + 1].x) / 2,
                                   y: (points[i].y + points[i + 1].y) / 2)
            path.addQuadCurve(to: midpoint, control: points[i])
            i += 1
        }
        path.addLine(to: points[points.count - 1])
    }

    /// 三点移动平均：中点权重更高，减轻手抖与采样噪声。
    private static func smoothedForces(_ points: [InkPoint]) -> [CGFloat] {
        guard !points.isEmpty else { return [] }
        return points.indices.map { i in
            if i == 0 || i == points.count - 1 { return points[i].force }
            return (points[i - 1].force + points[i].force * 2 + points[i + 1].force) / 4
        }
    }

    /// 相邻采样点平均间距，作为运笔速度的基准尺度。
    private static func averageStepDistance(_ points: [CGPoint]) -> CGFloat {
        guard points.count >= 2 else { return 1 }
        var sum: CGFloat = 0
        for i in 1..<points.count {
            sum += hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y)
        }
        return max(0.001, sum / CGFloat(points.count - 1))
    }

    /// 局部点距越大表示运笔越快，笔画略细（0.82...1.08）。
    private static func speedFactor(_ points: [CGPoint], at index: Int, averageStep: CGFloat) -> CGFloat {
        guard points.count >= 3 else { return 1 }
        let previous = points[max(0, index - 1)]
        let next = points[min(points.count - 1, index + 1)]
        let distance = hypot(next.x - previous.x, next.y - previous.y)
        let ratio = distance / averageStep
        return max(0.82, min(1.08, 1.12 - 0.14 * ratio))
    }

    private static func width(at index: Int, total: Int, stroke: InkStroke,
                              force: CGFloat, speed: CGFloat,
                              dx: CGFloat, dy: CGFloat) -> CGFloat {
        let t = CGFloat(index) / CGFloat(max(1, total - 1))
        // 起笔渐入。
        let leadIn = min(1, 0.32 + t * 8)
        // 收笔：毛笔出锋最尖，软笔次之，硬笔保持圆头。
        let leadOut: CGFloat
        switch stroke.brushStyle {
        case .brush: leadOut = min(1, max(0.10, (1 - t) * 6))
        case .soft: leadOut = min(1, max(0.34, (1 - t) * 7))
        default: leadOut = min(1, max(0.62, (1 - t) * 10))
        }
        let taper = leadIn * leadOut

        switch stroke.brushStyle {
        case .fountain:
            // 硬笔：笔尖刚性大，近等宽圆头；仅保留极轻微压力反馈。
            return stroke.baseWidth * (0.86 + 0.14 * force) * taper
        case .brush:
            // 毛笔：压力决定铺毫宽度，倾斜时笔锋略展开，快速行笔略细。
            let tilt = 1.16 - 0.24 * stroke.points[index].altitude
            return stroke.baseWidth * (0.18 + 1.16 * force) * taper * tilt * speed
        case .soft:
            // 软笔（秀丽笔）：出墨均匀，压力响应居中，无飞白，速度影响轻微。
            return stroke.baseWidth * (0.40 + 0.86 * force) * taper * (0.94 + 0.06 * speed)
        case .copperplate:
            return stroke.baseWidth * (0.12 + 1.30 * force) * taper
        case .italic:
            let direction = atan2(dy, dx)
            let nibAngle = -CGFloat.pi / 4
            let response = abs(sin(direction - nibAngle))
            return stroke.baseWidth * (0.22 + 0.78 * response) * taper
        }
    }

    static func draw(stroke: InkStroke, in rect: CGRect, paperColor: UIColor) {
        guard let path = path(for: stroke, in: rect) else { return }
        let color = stroke.inkColor.uiColor
        if let context = UIGraphicsGetCurrentContext() {
            context.saveGState()
            context.setFillColor(color.cgColor)
            context.addPath(path)
            context.fillPath()
            context.restoreGState()
        }

        // 飞白：仅毛笔的快速轻压段出现，沿笔画方向留丝状纸色，模拟枯笔。
        if stroke.brushStyle == .brush {
            let pts = stroke.points
            let paper = paperColor.withAlphaComponent(0.52)
            paper.setStroke()
            let baseLine = max(0.5, stroke.baseWidth * 0.085)
            for i in 1..<pts.count where pts[i].force < 0.28 {
                let a = CGPoint(x: rect.minX + pts[i - 1].x * rect.width,
                                y: rect.minY + pts[i - 1].y * rect.height)
                let b = CGPoint(x: rect.minX + pts[i].x * rect.width,
                                y: rect.minY + pts[i].y * rect.height)
                if let context = UIGraphicsGetCurrentContext() {
                    // 压力越小飞白越宽、越明显。
                    let strength = 1 - pts[i].force / 0.28
                    context.setLineWidth(baseLine * (0.6 + strength))
                    context.setLineCap(.round)
                    context.setStrokeColor(paper.cgColor)
                    context.strokeLineSegments(between: [a, b])
                }
            }
        }
    }

    static func image(strokes: [InkStroke], size: CGSize, background: UIColor,
                      scale: CGFloat = 0, grain: PaperGrain = .xuan) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        format.scale = scale > 0 ? scale : 2
        let rect = CGRect(origin: .zero, size: size)
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext
            context.setFillColor(background.cgColor)
            context.fill(rect)
            // 纸纹先画、笔迹后画：与屏幕画布一致，纹理不会盖住墨迹。
            let paperImage = PaperTextureRenderer.image(color: background,
                                                        grain: grain,
                                                        size: size,
                                                        scale: scale > 0 ? scale : 2)
            paperImage.draw(in: rect)
            for stroke in strokes {
                draw(stroke: stroke, in: rect, paperColor: background)
            }
        }
    }

    /// 绘制笔顺中线；step 表示当前高亮第几条（0-based，-1 表示全部完成）。
    /// 逐笔绘制笔顺。currentProgress 控制「当前笔」已写出比例（0...1），
    /// 实现真实的起笔—行笔—收笔过程；currentStep < 0 表示整字写完。
    static func drawMedian(_ points: [[CGPoint]], in rect: CGRect,
                           color: UIColor, lineWidth: CGFloat,
                           completedColor: UIColor, currentStep: Int,
                           currentProgress: CGFloat = 1) {
        for (index, strokePoints) in points.enumerated() where strokePoints.count >= 2 {
            // 决定该笔要画出的点数：已完成的笔画全画，当前笔按进度画，未到的笔画不画。
            var visible = strokePoints.count
            if currentStep >= 0 {
                if index < currentStep {
                    visible = strokePoints.count
                } else if index == currentStep {
                    let ratio = min(1, max(0, currentProgress))
                    visible = max(2, Int(ceil(CGFloat(strokePoints.count) * ratio)))
                } else {
                    continue
                }
            }
            visible = min(visible, strokePoints.count)

            let path = CGMutablePath()
            let first = strokePoints[0]
            path.move(to: CGPoint(x: rect.minX + first.x * rect.width,
                                  y: rect.minY + first.y * rect.height))
            if visible > 1 {
                for p in strokePoints[1..<visible] {
                    path.addLine(to: CGPoint(x: rect.minX + p.x * rect.width,
                                             y: rect.minY + p.y * rect.height))
                }
            }
            let isCurrent = index == currentStep
            let strokeColor = (currentStep < 0 || isCurrent) ? color : completedColor
            if let context = UIGraphicsGetCurrentContext() {
                context.setStrokeColor(strokeColor.cgColor)
                context.setLineWidth(lineWidth)
                context.setLineCap(.round)
                context.setLineJoin(.round)
                context.beginPath()
                context.addPath(path)
                context.strokePath()
            }
        }
    }
}
