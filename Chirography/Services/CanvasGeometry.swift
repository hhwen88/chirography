import Foundation
import UIKit

/// 创作画布的参考几何。
///
/// 笔迹 InkPoint 存的是归一化坐标（0...1），渲染时按当前画布 rect 展开。
/// 若画布比例随设备旋转而变（iPad 横屏 4:3、竖屏 3:4），同一组笔迹就会被
/// 拉伸或压扁。解决思路：给创作区一个固定参考比例，旋转时只做等比缩放，
/// 笔迹按参考 rect 展开，屏幕与导出共用同一几何，从而不变形。
enum CanvasGeometry {

    /// 创作内容区的参考比例（宽:高）。取接近 A4 竖幅的比例，适合书法作品。
    static let referenceAspect: CGFloat = 1.0 / 1.414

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
