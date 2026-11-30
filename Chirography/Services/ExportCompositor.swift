import Foundation
import UIKit
import CoreGraphics

struct ArtworkOptions {
    var chinese: Bool
    var paperColor: UIColor
    var framePadding: CGFloat
    var frameLineWidth: CGFloat
    var frameLineColor: UIColor
    var ovalCrop: Bool
    var signature: String
    var signatureVertical: Bool
    /// 归一化中心点（相对画布区域）。
    var signaturePosition: CGPoint
    var sealText: String
    var sealPosition: CGPoint
    var sealStyle: SealStyle
    var targetSize: CGSize?
    var guideImage: UIImage?
    var keepGuides: Bool
    /// 中文装裱材质；nil 表示不使用装裱（西文或完全无框）。
    var mountMaterial: MountMaterial?

    static func western(paper: UIColor, frame: WesternFrame,
                        target: CGSize?, guides: UIImage?, keepGuides: Bool) -> ArtworkOptions {
        ArtworkOptions(chinese: false,
                       paperColor: paper,
                       framePadding: frame == .thick ? 18 : 8,
                       frameLineWidth: frame.lineWidth,
                       frameLineColor: UIColor(red: 0.25, green: 0.31, blue: 0.38, alpha: 1),
                       ovalCrop: frame == .oval,
                       signature: "", signatureVertical: false,
                       signaturePosition: CGPoint(x: 0.5, y: 0.5),
                       sealText: "", sealPosition: CGPoint(x: 0.5, y: 0.5),
                       sealStyle: .zhuWen,
                       targetSize: target,
                       guideImage: guides,
                       keepGuides: keepGuides,
                       mountMaterial: nil)
    }

    static func chinese(paper: UIColor, frame: ChineseFrame,
                        material: MountMaterial? = nil) -> ArtworkOptions {
        ArtworkOptions(chinese: true,
                       paperColor: paper,
                       framePadding: max(0, frame.paddingRatio) * 1000,
                       frameLineWidth: frame == .gallery ? 6 : 1,
                       frameLineColor: UIColor(red: 0.55, green: 0.42, blue: 0.30, alpha: 1),
                       ovalCrop: false,
                       signature: "", signatureVertical: true,
                       signaturePosition: CGPoint(x: 0.18, y: 0.72),
                       sealText: "", sealPosition: CGPoint(x: 0.22, y: 0.84),
                       sealStyle: .zhuWen,
                       targetSize: nil,
                       guideImage: nil,
                       keepGuides: false,
                       mountMaterial: material)
    }
}

enum ExportCompositor {
    static func compose(canvas: UIImage, options: ArtworkOptions) -> UIImage {
        let canvasSize = canvas.size
        let contentSize: CGSize
        if let target = options.targetSize {
            let scale = min(target.width / canvasSize.width,
                            target.height / canvasSize.height)
            contentSize = CGSize(width: canvasSize.width * scale,
                                 height: canvasSize.height * scale)
        } else {
            contentSize = canvasSize
        }

        // 装裱时留出更宽的边，用于绫绢、卡纸与木框的多层结构。
        let basePadding = options.framePadding
        let mountInset: CGFloat = (options.mountMaterial != nil) ? max(28, min(contentSize.width, contentSize.height) * 0.055) : 0
        let padding = basePadding + mountInset
        let outputSize = CGSize(width: contentSize.width + padding * 2,
                                height: contentSize.height + padding * 2)
        let contentRect = CGRect(x: padding, y: padding,
                                 width: contentSize.width, height: contentSize.height)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        format.scale = 1

        return UIGraphicsImageRenderer(size: outputSize, format: format).image { renderer in
            let context = renderer.cgContext

            // 1) 先画装裱底（绫绢/木框/织锦），没有装裱时退化为纯纸色。
            if let material = options.mountMaterial {
                drawMount(context, rect: CGRect(origin: .zero, size: outputSize),
                          contentRect: contentRect, material: material)
            } else {
                options.paperColor.setFill()
                context.fill(CGRect(origin: .zero, size: outputSize))
            }

            // 2) 画书写内容（可椭圆裁切）。
            context.saveGState()
            if options.ovalCrop {
                let path = CGPath(ellipseIn: contentRect, transform: nil)
                context.addPath(path)
                context.clip()
            }
            canvas.draw(in: contentRect)
            if options.keepGuides, let guides = options.guideImage {
                guides.draw(in: contentRect)
            }
            context.restoreGState()

            // 3) 内容边缘的细压线，让墨迹与裱边之间有清晰界限。
            if options.ovalCrop {
                if options.frameLineWidth > 0 {
                    context.setStrokeColor(options.frameLineColor.cgColor)
                    context.setLineWidth(options.frameLineWidth)
                    let inset = options.frameLineWidth
                    let oval = CGPath(ellipseIn: contentRect.insetBy(dx: inset, dy: inset), transform: nil)
                    context.addPath(oval)
                    context.strokePath()
                }
            } else if let material = options.mountMaterial {
                // 装裱：内侧细金线 + 稍外的暗压边，模拟卡纸开窗口。
                let inner = contentRect.insetBy(dx: -1.5, dy: -1.5)
                context.setStrokeColor(material.accentColor.cgColor)
                context.setLineWidth(max(1, outputSize.width * 0.0012))
                context.stroke(inner)
                let outer = contentRect.insetBy(dx: -mountInset * 0.42, dy: -mountInset * 0.42)
                context.setStrokeColor(UIColor.black.withAlphaComponent(0.22).cgColor)
                context.setLineWidth(max(1, outputSize.width * 0.002))
                context.stroke(outer)
            } else if options.frameLineWidth > 0 {
                context.setStrokeColor(options.frameLineColor.cgColor)
                context.setLineWidth(options.frameLineWidth)
                context.stroke(CGRect(x: padding / 2, y: padding / 2,
                                      width: outputSize.width - padding,
                                      height: outputSize.height - padding))
            }

            // 4) 落款与印章（画在内容区域内，随书写层一起）。
            if !options.signature.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                drawSignature(options.signature, vertical: options.signatureVertical,
                              position: options.signaturePosition,
                              in: contentRect, paper: options.paperColor)
            }
            if options.sealText.count >= 2 {
                drawSeal(options.sealText, position: options.sealPosition,
                         in: contentRect, style: options.sealStyle, paper: options.paperColor)
            }
        }
    }

    // MARK: - 装裱绘制

    /// 多层装裱：外木框 → 绫绢/织锦主裱 → 织纹 → 卡纸开窗阴影。
    private static func drawMount(_ context: CGContext, rect: CGRect,
                                  contentRect: CGRect, material: MountMaterial) {
        // 外框底色（木框质感用深一档颜色）。
        let frameColor = material.isWood
            ? material.silkColor.darker(0.82)
            : material.silkColor
        frameColor.setFill()
        context.fill(rect)

        // 绫绢主裱区域（比外框略内收）。
        let silkInset = rect.width * 0.012
        let silkRect = rect.insetBy(dx: silkInset, dy: silkInset)
        material.silkColor.setFill()
        context.fill(silkRect)

        // 纹理：木纹 / 织锦暗纹 / 绫绢斜纹。
        drawMountTexture(context, rect: silkRect, material: material)

        // 卡纸开窗：在内容四周画一圈浅色卡纸边，带内侧投影。
        let matInset = min(contentRect.width, contentRect.height) * 0.02
        let matRect = contentRect.insetBy(dx: -matInset, dy: -matInset)
        let matColor = UIColor(red: 0.94, green: 0.92, blue: 0.86, alpha: 1)
        matColor.setFill()
        context.fill(matRect)

        // 开窗内阴影：用半透明渐变模拟卡纸厚度。
        drawInnerShadow(context, rect: contentRect, width: matInset * 0.9)

        // 外框高光/暗边，增强立体感。
        context.setStrokeColor(UIColor.white.withAlphaComponent(0.18).cgColor)
        context.setLineWidth(max(1, rect.width * 0.0015))
        context.stroke(rect.insetBy(dx: 1, dy: 1))
        context.setStrokeColor(UIColor.black.withAlphaComponent(0.28).cgColor)
        context.stroke(rect.insetBy(dx: 2, dy: 2))
    }

    private static func drawMountTexture(_ context: CGContext, rect: CGRect, material: MountMaterial) {
        context.saveGState()
        context.clip(to: rect)
        if material.isWood {
            // 木纹：沿水平方向的深浅细线。
            let count = Int(rect.height / 6)
            for i in 0..<max(1, count) {
                let y = rect.minY + CGFloat(i) * 6
                let alpha: CGFloat = (i % 3 == 0) ? 0.10 : 0.05
                context.setStrokeColor(UIColor.black.withAlphaComponent(alpha).cgColor)
                context.setLineWidth(1)
                context.strokeLineSegments(between: [
                    CGPoint(x: rect.minX, y: y),
                    CGPoint(x: rect.maxX, y: y + CGFloat((i % 5) - 2))
                ])
            }
        } else if material.isBrocade {
            // 织锦：斜向交叉暗纹。
            let step: CGFloat = 22
            context.setStrokeColor(UIColor.white.withAlphaComponent(0.09).cgColor)
            context.setLineWidth(1)
            var x = rect.minX - rect.height
            while x < rect.maxX + rect.height {
                context.strokeLineSegments(between: [
                    CGPoint(x: x, y: rect.minY),
                    CGPoint(x: x + rect.height, y: rect.maxY)
                ])
                x += step
            }
        } else {
            // 绫绢：细密斜纹 + 轻微横向织纹。
            let step: CGFloat = 5
            context.setStrokeColor(UIColor.white.withAlphaComponent(0.055).cgColor)
            context.setLineWidth(0.8)
            var x = rect.minX - rect.height
            while x < rect.maxX {
                context.strokeLineSegments(between: [
                    CGPoint(x: x, y: rect.minY),
                    CGPoint(x: x + rect.height, y: rect.maxY)
                ])
                x += step
            }
        }
        context.restoreGState()
    }

    /// 内容窗口四周的内投影，模拟卡纸盖在画面上的厚度。
    private static func drawInnerShadow(_ context: CGContext, rect: CGRect, width: CGFloat) {
        guard width > 0 else { return }
        context.saveGState()
        // 只在窗口外侧的卡纸区域内画四条带渐变的暗边。
        let colors = [UIColor.black.withAlphaComponent(0.22).cgColor,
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
        context.restoreGState()
    }

    static func pdfData(image: UIImage) -> Data {
        let bounds = CGRect(origin: .zero, size: image.size)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds, format: UIGraphicsPDFRendererFormat())
        return renderer.pdfData { context in
            context.beginPage()
            image.draw(in: bounds)
        }
    }

    private static func isDark(_ color: UIColor) -> Bool {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return 0.299 * red + 0.587 * green + 0.114 * blue < 0.4
    }

    private static func drawSignature(_ text: String, vertical: Bool,
                                      position: CGPoint, in rect: CGRect, paper: UIColor) {
        let fontSize = max(11, min(rect.width, rect.height) * 0.035)
        let color = isDark(paper)
            ? UIColor(red: 0.90, green: 0.89, blue: 0.84, alpha: 1)
            : UIColor(red: 0.12, green: 0.13, blue: 0.14, alpha: 1)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont(name: "MaShanZheng-Regular", size: fontSize) ?? UIFont.systemFont(ofSize: fontSize),
            .foregroundColor: color
        ]
        let center = CGPoint(x: rect.minX + position.x * rect.width,
                             y: rect.minY + position.y * rect.height)
        if vertical {
            let chars = Array(text)
            for (index, character) in chars.enumerated() {
                let point = CGPoint(x: center.x - fontSize / 2,
                                    y: center.y - CGFloat(chars.count) * fontSize * 0.6
                                        + CGFloat(index) * fontSize * 1.2)
                NSString(string: String(character)).draw(at: point, withAttributes: attributes)
            }
        } else {
            let string = NSString(string: text)
            let size = string.size(withAttributes: attributes)
            string.draw(at: CGPoint(x: center.x - size.width / 2,
                                    y: center.y - size.height / 2),
                        withAttributes: attributes)
        }
    }

    private static func drawSeal(_ text: String, position: CGPoint,
                                 in rect: CGRect, style: SealStyle, paper: UIColor) {
        let side = max(34, min(rect.width, rect.height) * 0.11)
        let center = CGPoint(x: rect.minX + position.x * rect.width,
                             y: rect.minY + position.y * rect.height)
        let sealRect = CGRect(x: center.x - side / 2, y: center.y - side / 2,
                              width: side, height: side)
        let red = UIColor(red: 196/255, green: 75/255, blue: 60/255, alpha: 1)
        let context = UIGraphicsGetCurrentContext()

        // 印章做旧：轻微不规则透明，模拟钤印的朱砂浓淡。
        let stampAlpha: CGFloat = 0.88
        if style == .baiWen {
            red.withAlphaComponent(stampAlpha).setFill()
            context?.fill(sealRect)
        } else {
            context?.setStrokeColor(red.withAlphaComponent(stampAlpha).cgColor)
            context?.setLineWidth(max(2, side * 0.055))
            context?.stroke(sealRect)
        }

        let chars = Array(text.prefix(4))
        let columns = chars.count >= 3 ? 2 : 1
        let rows = chars.count >= 3 ? 2 : chars.count
        let cell = side / CGFloat(max(1, columns))
        let cellH = side / CGFloat(max(1, rows))
        let glyphColor = style == .baiWen ? paper : red
        let fontSize = min(cell, cellH) * 0.72
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont(name: "MaShanZheng-Regular", size: fontSize)
                ?? UIFont.systemFont(ofSize: fontSize),
            .foregroundColor: glyphColor
        ]
        for (index, character) in chars.enumerated() {
            let col = index / rows
            let row = index % rows
            let origin = CGPoint(x: sealRect.minX + CGFloat(col) * cell + (cell - fontSize) / 2,
                                 y: sealRect.minY + CGFloat(row) * cellH + (cellH - fontSize) / 2)
            NSString(string: String(character)).draw(at: origin, withAttributes: attrs)
        }
    }
}

private extension UIColor {
    /// 返回按 factor 变暗/变亮后的颜色（factor<1 变暗，>1 变亮）。
    func darker(_ factor: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: min(1, r * factor), green: min(1, g * factor),
                      blue: min(1, b * factor), alpha: a)
    }
}
