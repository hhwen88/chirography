import Foundation
import UIKit

/// 创作画布的铺满方式。
/// 笔迹 InkPoint 存归一化坐标（0...1），渲染时按当前画布 rect 展开。
/// 不同设备/方向下画布比例若变化，同一组笔迹会被拉伸或压扁。
/// 三种模式在「铺满屏幕」与「旋转不变形」之间取舍，默认 fill。
enum CanvasFillMode: String, CaseIterable, Identifiable, Codable {
    /// 完全铺满：画布等于可用区，观感最好；旋转后笔迹比例随屏幕变化。
    case fill
    /// 保持比例：恒为 1:1.414 竖幅并居中，旋转后笔迹绝不变形，四周有留白。
    case fit
    /// 按方向自适应：横屏用横幅、竖屏用竖幅，各方向都尽量铺满。
    case adaptive

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .fill: return L("canvas.fill.mode.fill")
        case .fit: return L("canvas.fill.mode.fit")
        case .adaptive: return L("canvas.fill.mode.adaptive")
        }
    }

    var hint: String {
        switch self {
        case .fill: return L("canvas.fill.hint.fill")
        case .fit: return L("canvas.fill.hint.fit")
        case .adaptive: return L("canvas.fill.hint.adaptive")
        }
    }
}

enum CanvasGeometry {

    /// 创作内容区的参考比例（宽:高）。取接近 A4 竖幅的比例，适合书法作品。
    static let referenceAspect: CGFloat = 1.0 / 1.414

    /// 纸张与屏幕边缘的最小留白比例。让纸张始终是一张有边界的「纸」，
    /// 纸色只作用于纸面，四周露出中性的 App 背景，避免选红纸/深色纸时整个屏幕被染色。
    /// 仅影响「无边框 + 铺满」场景；有装裱时环带本身已提供边界，不叠加此留白。
    static let minPaperMarginRatio: CGFloat = 0.035

    /// 按指定铺满模式算出内容画布尺寸。
    /// - fill: 直接返回可用区，铺满屏幕（默认）。
    /// - fit: 维持参考竖幅比例，居中留白，旋转不变形。
    /// - adaptive: 横屏取横幅比例、竖屏取竖幅比例后按比例适配。
    static func size(in available: CGSize, mode: CanvasFillMode) -> CGSize {
        guard available.width > 1, available.height > 1 else {
            return CGSize(width: 1000, height: 1414)
        }
        switch mode {
        case .fill:
            return available
        case .fit:
            return fittedSize(in: available, aspect: referenceAspect)
        case .adaptive:
            let aspect = available.width >= available.height
                ? 1.0 / referenceAspect
                : referenceAspect
            return fittedSize(in: available, aspect: aspect)
        }
    }

    /// 在给定可用尺寸内，按参考比例算出能完整放入的最大内容尺寸（居中留白）。
    static func fittedSize(in available: CGSize, aspect: CGFloat = referenceAspect) -> CGSize {
        guard available.width > 1, available.height > 1 else {
            return CGSize(width: 1000, height: 1414)
        }
        let a = max(0.2, min(2, aspect))
        if available.width / available.height > a {
            let h = available.height
            return CGSize(width: h * a, height: h)
        } else {
            let w = available.width
            return CGSize(width: w, height: w / a)
        }
    }

    /// 装裱环带宽度，按内容短边比例取，保证不同屏宽下装裱视觉厚度一致。
    static func mountInset(for ratio: CGFloat, contentShortSide: CGFloat) -> CGFloat {
        max(0, ratio * contentShortSide)
    }
}
