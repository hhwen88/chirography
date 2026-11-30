import Foundation
import UIKit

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
                       keepGuides: keepGuides)
    }

    static func chinese(paper: UIColor, frame: ChineseFrame) -> ArtworkOptions {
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
                       keepGuides: false)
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

        let padding = options.framePadding
        let outputSize = CGSize(width: contentSize.width + padding * 2,
                                height: contentSize.height + padding * 2)
        let contentRect = CGRect(x: padding, y: padding,
                                 width: contentSize.width, height: contentSize.height)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        format.scale = 1

        return UIGraphicsImageRenderer(size: outputSize, format: format).image { renderer in
            let context = renderer.cgContext
            options.paperColor.setFill()
            context.fill(CGRect(origin: .zero, size: outputSize))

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

            if options.frameLineWidth > 0 {
                context.setStrokeColor(options.frameLineColor.cgColor)
                context.setLineWidth(options.frameLineWidth)
                if options.ovalCrop {
                    let inset = options.frameLineWidth
                    let oval = CGPath(ellipseIn: contentRect.insetBy(dx: inset, dy: inset), transform: nil)
                    context.addPath(oval)
                    context.strokePath()
                } else {
                    context.stroke(CGRect(x: padding / 2, y: padding / 2,
                                          width: outputSize.width - padding,
                                          height: outputSize.height - padding))
                }
            }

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
            .font: UIFont.systemFont(ofSize: fontSize),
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

        if style == .baiWen {
            red.setFill()
            context?.fill(sealRect)
        } else {
            context?.setStrokeColor(red.cgColor)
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
            .font: UIFont(name: "Kaiti SC", size: fontSize)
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
