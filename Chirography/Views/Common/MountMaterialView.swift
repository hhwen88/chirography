import Foundation
import SwiftUI
import UIKit

/// 屏幕预览的装裱层：只在内容区外围的环带绘制绫绢/织锦/木框与卡纸开窗，
/// 内容区保持透明（由下层纸张与笔迹填充），绝不用半透明层盖住墨迹。
struct MountMaterialView: UIViewRepresentable {
    var material: MountMaterial
    var frame: ChineseFrame
    var inset: CGFloat
    var darkPaper: Bool

    func makeUIView(context: Context) -> MountMaterialUIView {
        let view = MountMaterialUIView()
        view.isOpaque = false
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: MountMaterialUIView, context: Context) {
        view.material = material
        view.frameStyle = frame
        view.inset = inset
        view.darkPaper = darkPaper
        view.setNeedsDisplay()
    }
}

final class MountMaterialUIView: UIView {
    var material: MountMaterial = .silkGray
    var frameStyle: ChineseFrame = .scroll
    var inset: CGFloat = 0
    var darkPaper: Bool = false

    override func draw(_ rect: CGRect) {
        guard inset > 1,
              rect.width > inset * 2 + 2, rect.height > inset * 2 + 2,
              let context = UIGraphicsGetCurrentContext() else { return }
        let contentRect = rect.insetBy(dx: inset, dy: inset)

        // 裁剪到外框环带（外框矩形挖去内容窗口），中心完全不绘制。
        let ring = CGMutablePath()
        ring.addRect(rect)
        ring.addRect(contentRect)
        context.saveGState()
        context.addPath(ring)
        context.clip(using: .evenOdd)

        // 1) 外框底色：木框更深一档，整体带受光渐变。
        let frameColor = material.isWood ? material.silkColor.darker(0.78) : material.silkColor
        drawLinearFill(context, rect: rect,
                       from: frameColor.lighter(1.10), to: frameColor.darker(0.86))

        // 2) 绫绢主裱：比外框内收，叠加真实织纹。
        let silkInset = rect.width * 0.014
        let silkRect = rect.insetBy(dx: silkInset, dy: silkInset)
        drawLinearFill(context, rect: silkRect,
                       from: material.silkColor.lighter(1.06),
                       to: material.silkColor.darker(0.94))
        MountTextureRenderer.drawTexture(context, rect: silkRect, material: material)

        // 3) 卡纸开窗：围绕内容窗口的浅米色卡纸，带渐变厚度。
        let matInset = min(inset * 0.42, min(contentRect.width, contentRect.height) * 0.03)
        let matRect = contentRect.insetBy(dx: -matInset, dy: -matInset)
        drawLinearFill(context, rect: matRect,
                       from: UIColor(red: 0.96, green: 0.94, blue: 0.88, alpha: 1),
                       to: UIColor(red: 0.89, green: 0.86, blue: 0.78, alpha: 1))
        context.setStrokeColor(UIColor(red: 0.72, green: 0.67, blue: 0.56, alpha: 0.8).cgColor)
        context.setLineWidth(max(1, rect.width * 0.0008))
        context.stroke(matRect)

        // 4) 开窗内阴影：卡纸在内容边缘投下的厚度。
        drawInnerShadow(context, rect: contentRect, width: matInset)
        context.restoreGState()

        // 5) 框线：外框倒角 + 内容窗金线，画在环带之上。
        context.setStrokeColor(UIColor.black.withAlphaComponent(0.32).cgColor)
        context.setLineWidth(max(1, rect.width * 0.0022))
        context.stroke(rect.insetBy(dx: 1, dy: 1))
        context.setStrokeColor(UIColor.white.withAlphaComponent(0.20).cgColor)
        context.setLineWidth(max(1, rect.width * 0.0012))
        context.stroke(rect.insetBy(dx: 2.5, dy: 2.5))

        context.setStrokeColor(material.accentColor.cgColor)
        context.setLineWidth(max(1, rect.width * 0.0012))
        context.stroke(contentRect.insetBy(dx: -1, dy: -1))
        context.setStrokeColor(UIColor.black.withAlphaComponent(0.18).cgColor)
        context.setLineWidth(max(1, rect.width * 0.0008))
        context.stroke(contentRect.insetBy(dx: 1.5, dy: 1.5))
    }

    private func drawLinearFill(_ context: CGContext, rect: CGRect,
                                from start: UIColor, to end: UIColor) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                        colors: [start.cgColor, end.cgColor] as CFArray,
                                        locations: [0, 1]) else {
            start.setFill()
            context.fill(rect)
            return
        }
        context.saveGState()
        context.clip(to: rect)
        context.drawLinearGradient(gradient,
                                   start: CGPoint(x: rect.minX, y: rect.minY),
                                   end: CGPoint(x: rect.maxX, y: rect.maxY),
                                   options: [])
        context.restoreGState()
    }

    private func drawInnerShadow(_ context: CGContext, rect: CGRect, width: CGFloat) {
        guard width > 0 else { return }
        let colors = [UIColor.black.withAlphaComponent(0.24).cgColor,
                      UIColor.black.withAlphaComponent(0).cgColor]
        func gradient(from start: CGPoint, to end: CGPoint, drawRect: CGRect) {
            guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                     colors: colors as CFArray, locations: [0, 1]) else { return }
            context.saveGState()
            context.clip(to: drawRect)
            context.drawLinearGradient(g, start: start, end: end, options: [])
            context.restoreGState()
        }
        gradient(from: CGPoint(x: rect.minX, y: rect.minY),
                 to: CGPoint(x: rect.minX - width, y: rect.minY),
                 drawRect: CGRect(x: rect.minX - width, y: rect.minY, width: width, height: rect.height))
        gradient(from: CGPoint(x: rect.maxX, y: rect.minY),
                 to: CGPoint(x: rect.maxX + width, y: rect.minY),
                 drawRect: CGRect(x: rect.maxX, y: rect.minY, width: width, height: rect.height))
        gradient(from: CGPoint(x: rect.minX, y: rect.minY),
                 to: CGPoint(x: rect.minX, y: rect.minY - width),
                 drawRect: CGRect(x: rect.minX, y: rect.minY - width, width: rect.width, height: width))
        gradient(from: CGPoint(x: rect.minX, y: rect.maxY),
                 to: CGPoint(x: rect.minX, y: rect.maxY + width),
                 drawRect: CGRect(x: rect.minX, y: rect.maxY, width: rect.width, height: width))
    }
}

private extension UIColor {
    func darker(_ factor: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: min(1, r * factor), green: min(1, g * factor),
                      blue: min(1, b * factor), alpha: a)
    }

    func lighter(_ factor: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: min(1, r * factor), green: min(1, g * factor),
                      blue: min(1, b * factor), alpha: a)
    }
}
