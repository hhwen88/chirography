import Foundation
import UIKit

/// 纸张质感分类：按视觉特征归并，屏幕画布与导出共用同一套纹理。
/// 纹理只影响纸面观感，不改变墨色，也不覆盖笔迹（始终在笔迹之下绘制）。
enum PaperGrain: String {
    case xuan        // 宣纸：细长纤维 + 云纹 + 抄纸帘纹
    case bamboo      // 毛边纸 / 元书纸 / 高丽纸：偏黄、短纤维、颗粒
    case cotton      // 棉浆纸：细腻、柔和不匀
    case parchment   // 羊皮纸：暖色斑驳、边缘偏深
    case watercolor  // 水彩纸：明显颗粒与凹凸
    case laid        // 卡纸 / Marker 纸：平滑硬朗、极淡颗粒
    case tracing     // 描图纸：冷色、极淡纹理
    case dark        // 深色纸：深底浅纤维
}

/// 生成并缓存纸张纹理图。屏幕画布每帧重绘，因此纹理必须缓存为位图后一次合成，
/// 不能在 draw(_:) 里逐条画纤维，否则书写时会卡顿。
final class PaperTextureCache {
    static let shared = PaperTextureCache()

    private var storage: [String: UIImage] = [:]
    private let lock = NSLock()

    /// 命中缓存直接返回；尺寸或纸色变化时才重新生成。
    func image(color: UIColor, grain: PaperGrain, size: CGSize, scale: CGFloat = 0) -> UIImage {
        let w = Int(size.width.rounded())
        let h = Int(size.height.rounded())
        let key = "\(grain.rawValue)|\(hex(color))|\(w)x\(h)|\(Int(scale))"
        lock.lock()
        if let cached = storage[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let image = PaperTextureRenderer.image(color: color, grain: grain, size: size, scale: scale)
        lock.lock()
        // 只保留最近若干张，避免旋转屏幕 / 反复切换纸张后缓存无限增长。
        if storage.count > 8 { storage.removeAll() }
        storage[key] = image
        lock.unlock()
        return image
    }

    private func hex(_ color: UIColor) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02x%02x%02x", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}

enum PaperTextureRenderer {

    /// 生成一张包含底色与纹理的纸张位图。
    /// - scale: 0 表示使用屏幕比例，导出时可传 2 提高清晰度。
    static func image(color: UIColor, grain: PaperGrain, size: CGSize, scale: CGFloat = 0) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        format.scale = scale > 0 ? scale : 2
        let rect = CGRect(origin: .zero, size: size)
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext
            context.setFillColor(color.cgColor)
            context.fill(rect)
            drawGrain(context, rect: rect, color: color, grain: grain)
        }
    }

    /// 在已填充底色的 context 上叠加纸纹。供导出渲染器直接调用。
    static func drawGrain(_ context: CGContext, rect: CGRect, color: UIColor, grain: PaperGrain) {
        guard rect.width > 1, rect.height > 1 else { return }
        let dark = brightness(color) < 0.4
        context.saveGState()
        context.clip(to: rect)

        drawClouds(context, rect: rect, dark: dark, grain: grain)
        if grain == .xuan || grain == .bamboo {
            drawLaidLines(context, rect: rect, dark: dark, grain: grain)
        }
        drawFibers(context, rect: rect, dark: dark, grain: grain)
        drawSpeckles(context, rect: rect, dark: dark, grain: grain)
        drawEdgeShade(context, rect: rect, dark: dark, grain: grain)

        context.restoreGState()
    }

    // MARK: - 云纹：纸浆分布不均造成的柔和明暗

    private static func drawClouds(_ context: CGContext, rect: CGRect, dark: Bool, grain: PaperGrain) {
        let strength: CGFloat
        switch grain {
        case .laid, .tracing: strength = 0.020
        case .parchment: strength = 0.075
        case .watercolor, .bamboo: strength = 0.060
        default: strength = 0.045
        }
        let tint = dark
            ? UIColor.white.withAlphaComponent(strength)
            : UIColor(red: 0.42, green: 0.35, blue: 0.25, alpha: strength)
        let radius = max(rect.width, rect.height)
        for i in 0..<7 {
            let cx = rect.minX + rect.width * frac(CGFloat(i) * 0.37 + 0.13)
            let cy = rect.minY + rect.height * frac(CGFloat(i) * 0.61 + 0.29)
            let r = radius * (0.32 + frac(CGFloat(i) * 0.23) * 0.34)
            radial(context, cx: cx, cy: cy, radius: r, color: tint)
        }
    }

    // MARK: - 帘纹：手工宣纸抄纸时竹帘留下的极淡横纹

    private static func drawLaidLines(_ context: CGContext, rect: CGRect, dark: Bool, grain: PaperGrain) {
        let alpha: CGFloat = dark ? 0.030 : (grain == .bamboo ? 0.032 : 0.024)
        context.setStrokeColor(UIColor(red: 0.40, green: 0.34, blue: 0.25, alpha: alpha).cgColor)
        context.setLineWidth(0.5)
        let step: CGFloat = grain == .bamboo ? 7 : 5
        var y = rect.minY + 2
        while y < rect.maxY {
            context.strokeLineSegments(between: [
                CGPoint(x: rect.minX, y: y), CGPoint(x: rect.maxX, y: y)
            ])
            y += step
        }
    }

    // MARK: - 纤维：宣纸长纤维、竹纸短纤维、棉浆纸细纤维

    private static func drawFibers(_ context: CGContext, rect: CGRect, dark: Bool, grain: PaperGrain) {
        let spacing: CGFloat
        let length: CGFloat
        let alpha: CGFloat
        switch grain {
        case .xuan:
            spacing = 9;  length = 5.5; alpha = dark ? 0.045 : 0.055
        case .bamboo:
            spacing = 8;  length = 3.5; alpha = dark ? 0.050 : 0.070
        case .cotton:
            spacing = 11; length = 4.0; alpha = dark ? 0.035 : 0.040
        case .parchment:
            spacing = 10; length = 4.5; alpha = dark ? 0.050 : 0.060
        case .watercolor:
            spacing = 7;  length = 3.0; alpha = dark ? 0.060 : 0.075
        case .laid:
            spacing = 16; length = 2.2; alpha = dark ? 0.025 : 0.028
        case .tracing:
            spacing = 18; length = 2.0; alpha = dark ? 0.018 : 0.020
        case .dark:
            spacing = 10; length = 4.2; alpha = 0.060
        }

        let fiber = dark
            ? UIColor.white.withAlphaComponent(alpha)
            : UIColor(red: 0.40, green: 0.34, blue: 0.26, alpha: alpha)
        context.setStrokeColor(fiber.cgColor)
        context.setLineWidth(grain == .watercolor ? 0.8 : 0.6)
        context.setLineCap(.round)

        let cols = max(1, Int(rect.width / spacing))
        let rows = max(1, Int(rect.height / spacing))
        for r in 0..<rows {
            for c in 0..<cols {
                let h = hash(c, r)
                guard h % 3 == 0 else { continue }
                let fx = rect.minX + CGFloat(c) * spacing + CGFloat(h % 5)
                let fy = rect.minY + CGFloat(r) * spacing + CGFloat((h >> 3) % 6)
                let len = length * (0.6 + CGFloat(h % 4) * 0.2)
                // 纤维以浅斜角交错，避免规则网格感。
                let dy = (h % 2 == 0) ? len * 0.45 : -len * 0.35
                context.strokeLineSegments(between: [
                    CGPoint(x: fx, y: fy),
                    CGPoint(x: fx + len, y: fy + dy)
                ])
            }
        }
    }

    // MARK: - 颗粒：纸浆点、水彩纸凹凸

    private static func drawSpeckles(_ context: CGContext, rect: CGRect, dark: Bool, grain: PaperGrain) {
        let step: CGFloat
        let alpha: CGFloat
        switch grain {
        case .watercolor: step = 6;  alpha = dark ? 0.055 : 0.070
        case .bamboo:     step = 8;  alpha = dark ? 0.040 : 0.050
        case .parchment:  step = 9;  alpha = dark ? 0.045 : 0.055
        case .cotton:     step = 11; alpha = dark ? 0.028 : 0.032
        case .laid, .tracing: return
        default:          step = 12; alpha = dark ? 0.025 : 0.030
        }
        let color = dark
            ? UIColor.white.withAlphaComponent(alpha)
            : UIColor(red: 0.38, green: 0.32, blue: 0.24, alpha: alpha)
        context.setFillColor(color.cgColor)
        let cols = max(1, Int(rect.width / step))
        let rows = max(1, Int(rect.height / step))
        for r in 0..<rows {
            for c in 0..<cols {
                let h = hash(c + 17, r + 31)
                guard h % 4 == 0 else { continue }
                let size = CGFloat(0.7 + CGFloat(h % 3) * 0.4)
                let x = rect.minX + CGFloat(c) * step + CGFloat(h % 4)
                let y = rect.minY + CGFloat(r) * step + CGFloat((h >> 5) % 4)
                context.fill(CGRect(x: x, y: y, width: size, height: size))
            }
        }
    }

    // MARK: - 边缘暗角：纸张边缘受光更少，形成极轻的厚度感

    private static func drawEdgeShade(_ context: CGContext, rect: CGRect, dark: Bool, grain: PaperGrain) {
        let alpha: CGFloat
        switch grain {
        case .laid, .tracing: alpha = 0.025
        case .parchment: alpha = 0.075
        default: alpha = 0.045
        }
        let colors = [UIColor.black.withAlphaComponent(0).cgColor,
                      UIColor.black.withAlphaComponent(alpha).cgColor]
        guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: colors as CFArray, locations: [0, 1]) else { return }
        let band = min(26, min(rect.width, rect.height) * 0.06)
        func shade(_ clip: CGRect, from: CGPoint, to: CGPoint) {
            context.saveGState()
            context.clip(to: clip)
            context.drawLinearGradient(g, start: from, end: to, options: [])
            context.restoreGState()
        }
        shade(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: band),
              from: CGPoint(x: rect.midX, y: rect.minY),
              to: CGPoint(x: rect.midX, y: rect.minY + band))
        shade(CGRect(x: rect.minX, y: rect.maxY - band, width: rect.width, height: band),
              from: CGPoint(x: rect.midX, y: rect.maxY),
              to: CGPoint(x: rect.midX, y: rect.maxY - band))
        shade(CGRect(x: rect.minX, y: rect.minY, width: band, height: rect.height),
              from: CGPoint(x: rect.minX, y: rect.midY),
              to: CGPoint(x: rect.minX + band, y: rect.midY))
        shade(CGRect(x: rect.maxX - band, y: rect.minY, width: band, height: rect.height),
              from: CGPoint(x: rect.maxX, y: rect.midY),
              to: CGPoint(x: rect.maxX - band, y: rect.midY))
    }

    // MARK: - 工具

    private static func radial(_ context: CGContext, cx: CGFloat, cy: CGFloat, radius: CGFloat, color: UIColor) {
        guard radius > 1 else { return }
        guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [color.cgColor, color.withAlphaComponent(0).cgColor] as CFArray,
                                 locations: [0, 1]) else { return }
        context.drawRadialGradient(g,
                                   startCenter: CGPoint(x: cx, y: cy), startRadius: 0,
                                   endCenter: CGPoint(x: cx, y: cy), endRadius: radius,
                                   options: [])
    }

    private static func brightness(_ color: UIColor) -> CGFloat {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.299 * r + 0.587 * g + 0.114 * b
    }

    private static func frac(_ value: CGFloat) -> CGFloat { value - floor(value) }

    /// 确定性伪随机，保证同一纸纹每次生成完全一致，不会在重绘时跳变。
    private static func hash(_ c: Int, _ r: Int) -> Int {
        var h = c &* 37 &+ r &* 61 &+ (c &* r &* 7)
        h = (h ^ (h >> 13)) &* 1274126177
        return (h ^ (h >> 16)) & 0x7fffffff
    }
}
