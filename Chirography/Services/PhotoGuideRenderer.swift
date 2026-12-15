import Foundation
import UIKit
import CoreImage

/// 把用户拍摄/选取的照片处理成临摹底图：
/// 等比铺满画布、灰度化、整体淡化，让字迹清晰又能透出用户写上去的墨迹。
///
/// 与范字/引导线一样作为 guideImage 交给 InkCanvasView，画在纸纹之后、笔迹之前，
/// 保证用户墨迹压在照片之上；导出时按开关决定是否一起合成。
enum PhotoGuideRenderer {

    /// 按目标画布尺寸生成灰度淡化底图。
    /// - Parameters:
    ///   - photo: 用户选中的原始照片（相机或相册，可能已裁剪）。
    ///   - size: 目标画布像素尺寸（与屏幕/导出共用同一 canvasSize）。
    static func image(from photo: UIImage, size: CGSize) -> UIImage? {
        guard size.width > 1, size.height > 1 else { return nil }

        // 先转灰度图（保持原图像素尺寸，方向归一为 .up）。
        let gray: UIImage? = {
            guard let ci = CIImage(image: photo) else { return nil }
            let mono = ci.applyingFilter("CIColorMonochrome", parameters: [
                kCIInputColorKey: CIColor(color: .white),
                kCIInputIntensityKey: 1.0
            ])
            guard let cg = CIContext().createCGImage(mono, from: mono.extent) else { return nil }
            return UIImage(cgImage: cg, scale: photo.scale, orientation: .up)
        }()
        let drawImage = gray ?? photo

        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = UIScreen.main.scale
        let targetRect = CGRect(origin: .zero, size: size)
        let fillRect = aspectFillRect(for: drawImage.size, in: size)

        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext
            // 半透明白打底：照片再淡也不会把纸张底色压黑，墨迹仍清晰可读。
            UIColor.white.withAlphaComponent(0.55).setFill()
            context.fill(targetRect)
            // UIImage 只有 draw(in:) 与 draw(in:blendMode:alpha:)，没有 draw(in:alpha:) 重载。
            drawImage.draw(in: fillRect, blendMode: .normal, alpha: gray == nil ? 0.38 : 0.42)
        }
    }

    /// aspectFill：短边贴齐、长边居中裁掉溢出部分，四边不留空白。
    private static func aspectFillRect(for source: CGSize, in target: CGSize) -> CGRect {
        guard source.width > 0, source.height > 0 else {
            return CGRect(origin: .zero, size: target)
        }
        let scale = max(target.width / source.width, target.height / source.height)
        let w = source.width * scale
        let h = source.height * scale
        return CGRect(x: (target.width - w) / 2,
                      y: (target.height - h) / 2,
                      width: w, height: h)
    }
}
