import Foundation
import UIKit
import CoreImage

/// 把用户拍摄/选取的照片处理成临摹底图：
/// 等比铺满画布、灰度化、整体淡化，让字迹清晰又能透出用户写上去的墨迹。
///
/// 与范字/引导线一样作为 guideImage 交给 InkCanvasView，画在纸纹之后、笔迹之前，
/// 保证用户墨迹压在照片之上；导出时按开关决定是否一起合成。
enum PhotoGuideRenderer {

    /// 按目标画布尺寸生成淡化底图。
    /// - Parameters:
    ///   - photo: 用户选中的原始照片（相机或相册，可能已裁剪）。
    ///   - size: 目标画布像素尺寸（与屏幕/导出共用同一 canvasSize）。
    ///   - originalColor: true 保留照片原色，false（默认）转灰度，便于衬托墨迹。
    static func image(from photo: UIImage, size: CGSize, originalColor: Bool = false) -> UIImage? {
        guard size.width > 1, size.height > 1 else { return nil }

        // 原色模式只把方向归一为 .up，不做任何灰度/滤镜处理。
        let uprightPhoto = upright(photo)
        let drawImage: UIImage = {
            guard !originalColor else { return uprightPhoto }
            // 灰度图（保持原图像素尺寸，方向归一为 .up）。
            guard let ci = CIImage(image: photo) else { return uprightPhoto }
            let mono = ci.applyingFilter("CIColorMonochrome", parameters: [
                kCIInputColorKey: CIColor(color: .white),
                kCIInputIntensityKey: 1.0
            ])
            guard let cg = CIContext().createCGImage(mono, from: mono.extent) else { return uprightPhoto }
            return UIImage(cgImage: cg, scale: photo.scale, orientation: .up)
        }()

        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = UIScreen.main.scale
        let targetRect = CGRect(origin: .zero, size: size)
        let fillRect = aspectFillRect(for: drawImage.size, in: size)

        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext
            // 灰度模式用半透明白打底避免压黑纸张；原色模式尽量保留原图清晰度，
            // 只留极淡底色防止纯黑区域吃掉墨迹。
            UIColor.white.withAlphaComponent(originalColor ? 0.12 : 0.55).setFill()
            context.fill(targetRect)
            // 原色模式接近原图不透明度，不再做明显淡化；灰度模式维持原有衬托效果。
            let alpha: CGFloat = originalColor ? 0.92 : 0.42
            // UIImage 只有 draw(in:) 与 draw(in:blendMode:alpha:)，没有 draw(in:alpha:) 重载。
            drawImage.draw(in: fillRect, blendMode: .normal, alpha: alpha)
        }
    }

    /// 把带方向信息的照片重绘为 .up，避免直接 draw(in:) 时原色照片横竖颠倒。
    private static func upright(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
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
