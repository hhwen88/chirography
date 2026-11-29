import Foundation
import UIKit

/// 将采集到的笔迹点序列转换为可变宽度的闭合贝塞尔/多边形路径，并在 CGContext 上绘制。
/// 三种笔触共用一套几何管线，仅在宽度映射上区分：
///  - brush:  pressure → 粗细，附带飞白
///  - italic: 平尖，宽度由运动方向与固定 nib 角度的夹角决定
///  - copperplate: 点尖，压力 → 粗细（幅度更大）
enum InkRenderer {
    static func path(for stroke: InkStroke, in rect: CGRect) -> CGPath? {
        let pts = stroke.points.map {
            CGPoint(x: rect.minX + $0.x * rect.width,
                    y: rect.minY + $0.y * rect.height)
        }
        guard pts.count >= 2 else { return nil }

        var left: [CGPoint] = []
        var right: [CGPoint] = []
        let total = pts.count

        for i in 0..<total {
            let previous = pts[max(0, i - 1)]
            let next = pts[min(total - 1, i + 1)]
            let dx = next.x - previous.x
            let dy = next.y - previous.y
            let length = max(0.0001, hypot(dx, dy))
            // 法线（UIKit 坐标系，y 向下）
            let nx = -dy / length
            let ny = dx / length
            let w = width(at: i, total: total, stroke: stroke, dx: dx, dy: dy) / 2
            left.append(CGPoint(x: pts[i].x + nx * w, y: pts[i].y + ny * w))
            right.append(CGPoint(x: pts[i].x - nx * w, y: pts[i].y - ny * w))
        }

        let path = CGMutablePath()
        path.move(to: left[0])
        for i in 1..<total { path.addLine(to: left[i]) }
        for i in stride(from: total - 1, through: 0, by: -1) { path.addLine(to: right[i]) }
        path.closeSubpath()
        return path
    }

    private static func width(at index: Int, total: Int, stroke: InkStroke, dx: CGFloat, dy: CGFloat) -> CGFloat {
        let point = stroke.points[index]
        let t = CGFloat(index) / CGFloat(max(1, total - 1))
        let taper = min(1, max(0.28, min(t * 10, (1 - t) * 10)))
        switch stroke.brushStyle {
        case .brush:
            return stroke.baseWidth * (0.32 + 0.88 * point.force) * taper
        case .copperplate:
            return stroke.baseWidth * (0.12 + 1.30 * point.force) * taper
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

        // 飞白：轻压力高速段叠加纸色细痕，模拟枯笔。
        if stroke.brushStyle == .brush {
            let pts = stroke.points
            let paper = paperColor.withAlphaComponent(0.58)
            paper.setStroke()
            let lineWidth = max(0.6, stroke.baseWidth * 0.10)
            for i in 1..<pts.count where pts[i].force < 0.24 {
                let a = CGPoint(x: rect.minX + pts[i - 1].x * rect.width,
                                y: rect.minY + pts[i - 1].y * rect.height)
                let b = CGPoint(x: rect.minX + pts[i].x * rect.width,
                                y: rect.minY + pts[i].y * rect.height)
                if let context = UIGraphicsGetCurrentContext() {
                    context.setLineWidth(lineWidth)
                    context.setLineCap(.round)
                    context.setStrokeColor(paper.cgColor)
                    context.strokeLineSegments(between: [a, b])
                }
            }
        }
    }

    static func image(strokes: [InkStroke], size: CGSize, background: UIColor, scale: CGFloat = 0) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        format.scale = scale > 0 ? scale : 2
        let rect = CGRect(origin: .zero, size: size)
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext
            context.setFillColor(background.cgColor)
            context.fill(rect)
            for stroke in strokes {
                draw(stroke: stroke, in: rect, paperColor: background)
            }
        }
    }

    /// 绘制笔顺中线；step 表示当前高亮第几条（0-based，-1 表示全部完成）。
    static func drawMedian(_ points: [[CGPoint]], in rect: CGRect,
                           color: UIColor, lineWidth: CGFloat,
                           completedColor: UIColor, currentStep: Int) {
        for (index, strokePoints) in points.enumerated() where strokePoints.count >= 2 {
            let path = CGMutablePath()
            let first = strokePoints[0]
            path.move(to: CGPoint(x: rect.minX + first.x * rect.width,
                                  y: rect.minY + first.y * rect.height))
            for p in strokePoints.dropFirst() {
                path.addLine(to: CGPoint(x: rect.minX + p.x * rect.width,
                                         y: rect.minY + p.y * rect.height))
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
