import Foundation
import UIKit

/// 将采集到的笔迹点序列转换为真实墨迹。
///
/// 真实感管线：
///  1. 用真实时间戳计算运笔速度（旧存档回退到点距估算），快慢直接影响墨量与粗细；
///  2. 起笔藏锋顿笔、行笔铺毫、收笔出锋，按笔具类型分别建模；
///  3. 毛笔/软笔拆成多股笔毫叠加，中心浓、边缘淡，避免"实心色块"；
///  4. 按纸张吸墨强度生成洇渗层，宣纸洇、卡纸不洇；
///  5. 飞白改为沿笔毫分叉的多股断续丝痕，而非中线上的白线；
///  6. 平尖/点尖的笔尖方向由 Apple Pencil 的方位角驱动，不再硬编码 45°。
enum InkRenderer {

    // MARK: - 笔迹度量

    private struct StrokeMetrics {
        let points: [CGPoint]
        let normals: [CGPoint]
        let halves: [CGFloat]
        let speeds: [CGFloat]
        let directions: [CGFloat]
    }

    /// 公开入口：主轮廓路径（单个笔尖）。多毫与洇渗由 draw(stroke:...) 叠加。
    static func path(for stroke: InkStroke, in rect: CGRect) -> CGPath? {
        guard let metrics = metrics(for: stroke, in: rect) else { return nil }
        return outline(points: metrics.points, halves: metrics.halves,
                       normals: metrics.normals, offset: 0, widthScale: 1)
    }

    private static func metrics(for stroke: InkStroke, in rect: CGRect) -> StrokeMetrics? {
        let raw = stroke.points.map {
            CGPoint(x: rect.minX + $0.x * rect.width,
                    y: rect.minY + $0.y * rect.height)
        }
        guard raw.count >= 2 else { return nil }

        let speeds = speedSamples(stroke.points, raw: raw)
        let forces = effectiveForces(stroke.points, speeds: speeds)
        let azimuth = stroke.points.first?.azimuth ?? 0.5

        var normals: [CGPoint] = []
        var directions: [CGFloat] = []
        var halves: [CGFloat] = []
        for i in raw.indices {
            let previous = raw[max(0, i - 1)]
            let next = raw[min(raw.count - 1, i + 1)]
            let dx = next.x - previous.x
            let dy = next.y - previous.y
            let length = max(0.0001, hypot(dx, dy))
            // UIKit 坐标系 y 向下，法线取 (-dy, dx)。
            normals.append(CGPoint(x: -dy / length, y: dx / length))
            directions.append(atan2(dy, dx))
            halves.append(width(at: i, total: raw.count, stroke: stroke,
                                force: forces[i], speed: speeds[i],
                                direction: directions[i], azimuth: azimuth) / 2)
        }
        return StrokeMetrics(points: raw, normals: normals, halves: halves,
                             speeds: speeds, directions: directions)
    }

    /// 真实时间戳速度（pt/s）归一化到 0...1；无时间戳的旧存档用点距比例回退。
    private static func speedSamples(_ points: [InkPoint], raw: [CGPoint]) -> [CGFloat] {
        guard points.count >= 2 else { return Array(repeating: 0, count: points.count) }
        let hasTime = points.last!.timestamp > points.first!.timestamp + 0.0001
        let averageStep = averageStepDistance(raw)
        return points.indices.map { i in
            let lower = max(0, i - 1)
            let upper = min(points.count - 1, i + 1)
            let distance = hypot(raw[upper].x - raw[lower].x,
                                 raw[upper].y - raw[lower].y)
            let dt = points[upper].timestamp - points[lower].timestamp
            let speed: CGFloat
            if hasTime && dt > 0.0001 {
                speed = distance / CGFloat(dt)
            } else {
                speed = distance / max(0.001, averageStep) * 120
            }
            // 约 800pt/s 视为快速运笔。
            return min(1, max(0, speed / 800))
        }
    }

    /// 压力三点平滑 + 速度补偿：慢按更粗更浓，快扫更细更淡；
    /// 手指/普通触控笔原本固定的 0.52 基线由此获得轻重变化。
    private static func effectiveForces(_ points: [InkPoint], speeds: [CGFloat]) -> [CGFloat] {
        let base = smoothedForces(points)
        let adjusted = base.indices.map { i -> CGFloat in
            let speed = speeds[i]
            return min(1, max(0.04, base[i] * (1 - 0.30 * speed) + 0.13 * (1 - speed)))
        }
        // 再平滑一次，消除速度补偿带来的阶梯感。
        return adjusted.indices.map { i in
            if i == 0 || i == adjusted.count - 1 { return adjusted[i] }
            return (adjusted[i - 1] + adjusted[i] * 2 + adjusted[i + 1]) / 4
        }
    }

    private static func smoothedForces(_ points: [InkPoint]) -> [CGFloat] {
        guard !points.isEmpty else { return [] }
        return points.indices.map { i in
            if i == 0 || i == points.count - 1 { return points[i].force }
            return (points[i - 1].force + points[i].force * 2 + points[i + 1].force) / 4
        }
    }

    private static func averageStepDistance(_ points: [CGPoint]) -> CGFloat {
        guard points.count >= 2 else { return 1 }
        var sum: CGFloat = 0
        for i in 1..<points.count {
            sum += hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y)
        }
        return max(0.001, sum / CGFloat(points.count - 1))
    }

    /// 起笔藏锋顿笔、收笔出锋/圆头，按笔具分别建模。
    private static func taperEnvelope(style: BrushStyle, t: CGFloat) -> CGFloat {
        let leadIn: CGFloat
        let leadOut: CGFloat
        switch style {
        case .brush:
            leadIn = min(1, max(0.20, t * 16))
            leadOut = min(1, max(0.055, (1 - t) * 10))
        case .soft:
            leadIn = min(1, max(0.34, t * 12))
            leadOut = min(1, max(0.24, (1 - t) * 9))
        case .copperplate:
            leadIn = min(1, max(0.09, t * 18))
            leadOut = min(1, max(0.07, (1 - t) * 14))
        case .italic:
            leadIn = min(1, max(0.72, t * 22))
            leadOut = min(1, max(0.64, (1 - t) * 18))
        case .fountain:
            leadIn = min(1, max(0.86, t * 26))
            leadOut = min(1, max(0.82, (1 - t) * 22))
        }
        return leadIn * leadOut
    }

    private static func width(at index: Int, total: Int, stroke: InkStroke,
                              force: CGFloat, speed: CGFloat,
                              direction: CGFloat, azimuth: CGFloat) -> CGFloat {
        let t = CGFloat(index) / CGFloat(max(1, total - 1))
        let taper = taperEnvelope(style: stroke.brushStyle, t: t)
        let tilt = 1.10 - 0.18 * stroke.points[index].altitude
        switch stroke.brushStyle {
        case .fountain:
            // 硬笔：笔尖刚性大，近等宽圆头；仅保留极轻微压力反馈。
            return stroke.baseWidth * (0.88 + 0.12 * force) * taper
        case .brush:
            // 毛笔：起笔顿锋有轻微加压峰，压力铺毫，倾斜展锋，快行略细。
            let dab = 1 + 0.17 * exp(-pow((t - 0.055) / 0.04, 2))
            return stroke.baseWidth * (0.16 + 1.18 * force) * taper * tilt * dab * (1 - 0.12 * speed)
        case .soft:
            // 软笔（秀丽笔）：出墨均匀，无飞白，速度影响轻微。
            return stroke.baseWidth * (0.38 + 0.86 * force) * taper * (1 - 0.06 * speed)
        case .copperplate:
            // 点尖：压力幅度最大，起收笔尖细。
            return stroke.baseWidth * (0.08 + 1.42 * force) * taper
        case .italic:
            // 平尖：粗细由行笔方向与真实握笔方位共同决定。
            let nibAngle = azimuth * 2 * CGFloat.pi - CGFloat.pi
            let response = abs(sin(direction - nibAngle))
            return stroke.baseWidth * (0.20 + 0.80 * response) * taper * (0.96 + 0.04 * force)
        }
    }

    // MARK: - 轮廓与笔毫

    /// 由中心点、法线与半宽生成闭合轮廓；offset / widthScale 用于拆分笔毫。
    private static func outline(points: [CGPoint], halves: [CGFloat],
                                normals: [CGPoint], offset: CGFloat,
                                widthScale: CGFloat) -> CGPath? {
        guard points.count >= 2 else { return nil }
        var left: [CGPoint] = []
        var right: [CGPoint] = []
        for i in points.indices {
            let normal = normals[i]
            let half = halves[i] * widthScale
            let shift = offset * halves[i] * 2
            let cx = points[i].x + normal.x * shift
            let cy = points[i].y + normal.y * shift
            left.append(CGPoint(x: cx + normal.x * half, y: cy + normal.y * half))
            right.append(CGPoint(x: cx - normal.x * half, y: cy - normal.y * half))
        }
        let path = CGMutablePath()
        appendSmooth(path, points: left, moveToStart: true)
        if let rightEnd = right.last {
            path.addLine(to: rightEnd)
        }
        appendSmooth(path, points: Array(right.reversed()), moveToStart: false)
        path.closeSubpath()
        return path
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

    /// 笔毫分层：外侧淡墨先画，中心浓墨后画，形成中锋浓、边缘淡的层次。
    /// offset 以主笔全宽为单位，widthScale 以主笔半宽为单位。
    private static func layers(for style: BrushStyle) -> [(offset: CGFloat, width: CGFloat, alpha: CGFloat)] {
        switch style {
        case .brush:
            return [(-0.72, 0.16, 0.30), (0.72, 0.16, 0.30),
                    (-0.42, 0.35, 0.58), (0.42, 0.35, 0.58),
                    (0, 1, 0.96)]
        case .soft:
            return [(-0.55, 0.26, 0.44), (0.55, 0.26, 0.44), (0, 1, 0.92)]
        default:
            return [(0, 1, 1)]
        }
    }

    // MARK: - 绘制

    static func draw(stroke: InkStroke, in rect: CGRect, paperColor: UIColor,
                     absorption: CGFloat = 0.3) {
        guard let metrics = metrics(for: stroke, in: rect),
              let context = UIGraphicsGetCurrentContext() else { return }
        let ink = stroke.inkColor.uiColor

        // 洇渗层：按纸种吸墨强度外扩轮廓并降低透明度，宣纸明显、卡纸几乎不可见。
        if absorption > 0.02 {
            let spread = 1 + 0.46 * absorption
            let bleedHalves = metrics.halves.map { $0 * spread }
            if let bleed = outline(points: metrics.points, halves: bleedHalves,
                                   normals: metrics.normals, offset: 0, widthScale: 1) {
                context.saveGState()
                context.setFillColor(ink.withAlphaComponent(0.05 + 0.17 * absorption).cgColor)
                context.setShadow(offset: .zero,
                                  blur: 1.2 + 5 * absorption,
                                  color: ink.withAlphaComponent(0.14 * absorption).cgColor)
                context.addPath(bleed)
                context.fillPath()
                context.restoreGState()
            }
        }

        // 多毫叠加：每层单独生成轮廓并按其浓度填充。
        for layer in layers(for: stroke.brushStyle) {
            guard let path = outline(points: metrics.points, halves: metrics.halves,
                                     normals: metrics.normals,
                                     offset: layer.offset, widthScale: layer.width) else { continue }
            context.saveGState()
            context.setFillColor(ink.withAlphaComponent(layer.alpha).cgColor)
            context.addPath(path)
            context.fillPath()
            context.restoreGState()
        }

        // 飞白：仅毛笔在轻压快速段出现，沿法线分叉成多股断续丝痕。
        if stroke.brushStyle == .brush {
            drawDryBrush(stroke: stroke, metrics: metrics, paperColor: paperColor)
        }
    }

    private static func drawDryBrush(stroke: InkStroke, metrics: StrokeMetrics,
                                     paperColor: UIColor) {
        guard let context = UIGraphicsGetCurrentContext(),
              stroke.points.count >= 2 else { return }
        let paper = paperColor.withAlphaComponent(0.62)
        let baseLine = max(0.45, stroke.baseWidth * 0.055)
        // 确定性伪随机：同一笔每次重绘得到相同飞白，不会闪烁。
        var seed = UInt64(truncatingIfNeeded: stroke.id.hashValue)
        func nextRandom() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(seed >> 11) / CGFloat(1 << 53)
        }
        for i in 1..<stroke.points.count where stroke.points[i].force < 0.30 && metrics.speeds[i] > 0.32 {
            let a = metrics.points[i - 1]
            let b = metrics.points[i]
            let normal = metrics.normals[i]
            let strands = 2 + Int(nextRandom() * 2)
            for _ in 0..<strands {
                guard nextRandom() > 0.28 else { continue }
                let lateral = (nextRandom() - 0.5) * metrics.halves[i] * 1.6
                let from = CGPoint(x: a.x + normal.x * lateral,
                                   y: a.y + normal.y * lateral)
                let to = CGPoint(x: b.x + normal.x * lateral,
                                 y: b.y + normal.y * lateral)
                context.saveGState()
                context.setLineWidth(baseLine * (0.5 + 1.3 * nextRandom()))
                context.setLineCap(.round)
                context.setStrokeColor(paper.cgColor)
                context.beginPath()
                context.move(to: from)
                context.addLine(to: to)
                context.strokePath()
                context.restoreGState()
            }
        }
    }

    static func image(strokes: [InkStroke], size: CGSize, background: UIColor,
                      scale: CGFloat = 0, grain: PaperGrain = .xuan,
                      absorption: CGFloat = 0.3,
                      guideImage: UIImage? = nil) -> UIImage {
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
            // 范字/引导线必须画在笔迹之下：之前导出把它叠在 canvas 之后，
            // 结果范字盖住临摹墨迹，与屏幕上的层次相反。
            guideImage?.draw(in: rect)
            for stroke in strokes {
                draw(stroke: stroke, in: rect, paperColor: background, absorption: absorption)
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
