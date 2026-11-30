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
    /// 落款书体：与画布预览一致，跟随当前书法体。
    var signatureStyle: CalligraphyStyle = .kai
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
            // 宣纸纤维纹理：极低透明度的细纤维，空白纸面呈现纸质感，墨迹几乎不受影响。
            drawPaperGrain(context, rect: contentRect, darkPaper: isDarkPaper(options.paperColor))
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
                              style: options.signatureStyle,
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

    /// 多层实物装裱：外框（木/漆）→ 高光暗边 → 绫绢/织锦主裱 → 织纹 →
    /// 卡纸开窗 → 开窗内阴影 → 内金线。各层叠加以模拟真实厚度与材质。
    private static func drawMount(_ context: CGContext, rect: CGRect,
                                  contentRect: CGRect, material: MountMaterial) {
        // 1) 外框：木框用深一档色，整体带轻微渐变模拟受光。
        let frameColor = material.isWood ? material.silkColor.darker(0.78) : material.silkColor
        drawLinearFill(context, rect: rect, from: frameColor.lighter(1.10), to: frameColor.darker(0.86))

        // 2) 外框内侧黑色压边 + 白色高光，形成立体倒角。
        context.setStrokeColor(UIColor.black.withAlphaComponent(0.32).cgColor)
        context.setLineWidth(max(1, rect.width * 0.0022))
        context.stroke(rect.insetBy(dx: 1, dy: 1))
        context.setStrokeColor(UIColor.white.withAlphaComponent(0.20).cgColor)
        context.setLineWidth(max(1, rect.width * 0.0012))
        context.stroke(rect.insetBy(dx: 2.5, dy: 2.5))

        // 3) 绫绢主裱区域（比外框内收）。
        let silkInset = rect.width * 0.014
        let silkRect = rect.insetBy(dx: silkInset, dy: silkInset)
        drawLinearFill(context, rect: silkRect,
                       from: material.silkColor.lighter(1.06),
                       to: material.silkColor.darker(0.94))
        drawMountTexture(context, rect: silkRect, material: material)
        // 主裱四周压暗一圈，模拟绫绢包边折痕。
        context.setStrokeColor(material.silkColor.darker(0.72).cgColor)
        context.setLineWidth(max(1, rect.width * 0.001))
        context.stroke(silkRect.insetBy(dx: 1, dy: 1))
        context.setStrokeColor(UIColor.white.withAlphaComponent(0.14).cgColor)
        context.stroke(silkRect.insetBy(dx: 2.5, dy: 2.5))

        // 4) 卡纸开窗：浅米色卡纸围绕内容，带渐变厚度。
        let matInset = min(contentRect.width, contentRect.height) * 0.028
        let matRect = contentRect.insetBy(dx: -matInset, dy: -matInset)
        drawLinearFill(context, rect: matRect,
                       from: UIColor(red: 0.96, green: 0.94, blue: 0.88, alpha: 1),
                       to: UIColor(red: 0.90, green: 0.87, blue: 0.79, alpha: 1))
        context.setStrokeColor(UIColor(red: 0.72, green: 0.67, blue: 0.56, alpha: 0.8).cgColor)
        context.setLineWidth(max(1, rect.width * 0.0008))
        context.stroke(matRect)

        // 5) 开窗内阴影：卡纸在内容上投下的四边厚度。
        drawInnerShadow(context, rect: contentRect, width: matInset * 1.05)

        // 6) 内容窗内金线/压边。
        context.setStrokeColor(material.accentColor.cgColor)
        context.setLineWidth(max(1, rect.width * 0.0012))
        context.stroke(contentRect.insetBy(dx: -1, dy: -1))
        context.setStrokeColor(UIColor.black.withAlphaComponent(0.18).cgColor)
        context.setLineWidth(max(1, rect.width * 0.0008))
        context.stroke(contentRect.insetBy(dx: 1.5, dy: 1.5))
    }

    /// 线性渐变填充（左上受光 → 右下背光），模拟材质受光。
    private static func drawLinearFill(_ context: CGContext, rect: CGRect,
                                       from start: UIColor, to end: UIColor) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                        colors: [start.cgColor, end.cgColor] as CFArray,
                                        locations: [0, 1]) else {
            start.setFill(); context.fill(rect); return
        }
        context.saveGState()
        context.clip(to: rect)
        context.drawLinearGradient(gradient,
                                   start: CGPoint(x: rect.minX, y: rect.minY),
                                   end: CGPoint(x: rect.maxX, y: rect.maxY),
                                   options: [])
        context.restoreGState()
    }

    private static func drawMountTexture(_ context: CGContext, rect: CGRect, material: MountMaterial) {
        context.saveGState()
        context.clip(to: rect)
        if material.isWood {
            // 木纹：水平深浅细线 + 稀疏年轮结节。
            let count = Int(rect.height / 5)
            for i in 0..<max(1, count) {
                let y = rect.minY + CGFloat(i) * 5
                let alpha: CGFloat = (i % 4 == 0) ? 0.13 : (i % 2 == 0 ? 0.07 : 0.035)
                context.setStrokeColor(UIColor.black.withAlphaComponent(alpha).cgColor)
                context.setLineWidth(i % 4 == 0 ? 1.4 : 0.8)
                context.strokeLineSegments(between: [
                    CGPoint(x: rect.minX, y: y),
                    CGPoint(x: rect.maxX, y: y + CGFloat((i % 5) - 2) * 1.2)
                ])
            }
            context.setStrokeColor(UIColor.black.withAlphaComponent(0.06).cgColor)
            context.setLineWidth(1)
            for k in 0..<3 {
                let cx = rect.minX + rect.width * CGFloat(k + 1) / 4
                let cy = rect.minY + rect.height * (0.3 + 0.2 * CGFloat(k % 2))
                let ring = CGPath(ellipseIn: CGRect(x: cx - 18, y: cy - 8, width: 36, height: 16), transform: nil)
                context.beginPath()
                context.addPath(ring)
                context.strokePath()
            }
        } else if material.isBrocade {
            // 织锦：双向斜纹交叉成菱形格。
            let step: CGFloat = 20
            context.setStrokeColor(UIColor.white.withAlphaComponent(0.10).cgColor)
            context.setLineWidth(1)
            var x = rect.minX - rect.height
            while x < rect.maxX + rect.height {
                context.strokeLineSegments(between: [
                    CGPoint(x: x, y: rect.minY), CGPoint(x: x + rect.height, y: rect.maxY)])
                context.strokeLineSegments(between: [
                    CGPoint(x: x, y: rect.maxY), CGPoint(x: x + rect.height, y: rect.minY)])
                x += step
            }
        } else if material == .linen {
            // 麻布：横竖交织粗纹。
            context.setStrokeColor(UIColor.black.withAlphaComponent(0.07).cgColor)
            context.setLineWidth(0.8)
            var y = rect.minY
            while y < rect.maxY {
                context.strokeLineSegments(between: [CGPoint(x: rect.minX, y: y), CGPoint(x: rect.maxX, y: y)])
                y += 4
            }
            context.setStrokeColor(UIColor.white.withAlphaComponent(0.06).cgColor)
            var x = rect.minX
            while x < rect.maxX {
                context.strokeLineSegments(between: [CGPoint(x: x, y: rect.minY), CGPoint(x: x, y: rect.maxY)])
                x += 4
            }
        } else if material == .gold {
            // 描金仿古：斜向细金线。
            context.setStrokeColor(UIColor(red: 0.95, green: 0.82, blue: 0.45, alpha: 0.22).cgColor)
            context.setLineWidth(0.9)
            var x = rect.minX - rect.height
            while x < rect.maxX {
                context.strokeLineSegments(between: [
                    CGPoint(x: x, y: rect.minY), CGPoint(x: x + rect.height, y: rect.maxY)])
                x += 12
            }
        } else {
            // 绫绢：细密斜纹 + 轻微横向织纹。
            context.setStrokeColor(UIColor.white.withAlphaComponent(0.075).cgColor)
            context.setLineWidth(0.8)
            var x = rect.minX - rect.height
            while x < rect.maxX {
                context.strokeLineSegments(between: [
                    CGPoint(x: x, y: rect.minY), CGPoint(x: x + rect.height, y: rect.maxY)])
                x += 5
            }
            context.setStrokeColor(UIColor.black.withAlphaComponent(0.035).cgColor)
            var yy = rect.minY
            while yy < rect.maxY {
                context.strokeLineSegments(between: [CGPoint(x: rect.minX, y: yy), CGPoint(x: rect.maxX, y: yy)])
                yy += 3
            }
        }
        context.restoreGState()
    }

    /// 内容窗口四周的内投影，模拟卡纸盖在画面上的厚度。
    /// 宣纸纤维：细短斜纹 + 稀疏斑点，透明度极低，仅营造纸感不改变墨色。
    private static func drawPaperGrain(_ context: CGContext, rect: CGRect, darkPaper: Bool) {
        context.saveGState()
        context.clip(to: rect)
        let fiber = darkPaper
            ? UIColor.white.withAlphaComponent(0.035)
            : UIColor(red: 0.55, green: 0.48, blue: 0.38, alpha: 0.045)
        context.setStrokeColor(fiber.cgColor)
        context.setLineWidth(0.6)
        // 确定性排布（无随机数，避免每次导出跳变；用互质数打散）。
        let cols = max(1, Int(rect.width / 11))
        let rows = max(1, Int(rect.height / 11))
        for r in 0..<rows {
            for c in 0..<cols {
                let hash = (c * 37 + r * 61 + c * r) % 97
                guard hash % 3 == 0 else { continue }
                let fx = rect.minX + CGFloat(c) * 11 + CGFloat(hash % 5)
                let fy = rect.minY + CGFloat(r) * 11 + CGFloat(hash % 7)
                let len: CGFloat = 2.5 + CGFloat(hash % 4)
                context.strokeLineSegments(between: [
                    CGPoint(x: fx, y: fy),
                    CGPoint(x: fx + len, y: fy + len * 0.4)
                ])
            }
        }
        context.restoreGState()
    }

    private static func isDarkPaper(_ color: UIColor) -> Bool {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.299 * r + 0.587 * g + 0.114 * b < 0.4
    }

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

    /// 落款以钤印形式绘制：朱砂边框 + 朱砂文字，字体跟随当前书法体，与画布预览一致。
    private static func drawSignature(_ text: String, vertical: Bool, style: CalligraphyStyle,
                                      position: CGPoint, in rect: CGRect, paper: UIColor) {
        let fontSize = max(11, min(rect.width, rect.height) * 0.026)
        let font = style.uiFont(size: fontSize)
        let red = UIColor(red: 196/255, green: 75/255, blue: 60/255, alpha: 0.90)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: red
        ]
        let center = CGPoint(x: rect.minX + position.x * rect.width,
                             y: rect.minY + position.y * rect.height)
        let chars = Array(text)
        let padX = fontSize * 0.30
        let padY = fontSize * 0.34
        let borderWidth = max(1.2, fontSize * 0.12)

        // 先算印章外框，再画朱砂边框和文字。
        let box: CGRect
        if vertical {
            let lineH = fontSize * 1.16
            let w = fontSize + padX * 2
            let h = CGFloat(chars.count) * lineH + padY * 2
            box = CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
        } else {
            let size = NSString(string: text).size(withAttributes: attributes)
            let w = size.width + padX * 2
            let h = size.height + padY * 2
            box = CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
        }

        let context = UIGraphicsGetCurrentContext()
        context?.setStrokeColor(red.cgColor)
        context?.setLineWidth(borderWidth)
        context?.stroke(box.insetBy(dx: borderWidth / 2, dy: borderWidth / 2))

        if vertical {
            let lineH = fontSize * 1.16
            for (index, character) in chars.enumerated() {
                let glyph = NSString(string: String(character))
                let gw = glyph.size(withAttributes: attributes).width
                let point = CGPoint(x: box.minX + padX + (fontSize - gw) / 2,
                                    y: box.minY + padY + CGFloat(index) * lineH)
                glyph.draw(at: point, withAttributes: attributes)
            }
        } else {
            let string = NSString(string: text)
            let size = string.size(withAttributes: attributes)
            string.draw(at: CGPoint(x: box.minX + padX, y: box.minY + padY),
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

    /// 返回按 factor 提亮后的颜色（factor>1），上限截断到 1。
    func lighter(_ factor: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: min(1, r * factor), green: min(1, g * factor),
                      blue: min(1, b * factor), alpha: a)
    }
}
