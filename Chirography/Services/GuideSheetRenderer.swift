import Foundation
import UIKit

struct GuideSheetConfiguration {
    var script: NibStyle
    var xHeight: CGFloat
    var slantDegrees: CGFloat
    var lettersPerRow: Int
    var margin: CGFloat
    var paper: PaperSize
    var showExamples: Bool

    static let `default` = GuideSheetConfiguration(
        script: .italic, xHeight: 34, slantDegrees: 8,
        lettersPerRow: 12, margin: 44, paper: .a4, showExamples: true
    )

    var exampleText: String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyz")
        return String(alphabet.prefix(max(1, min(26, lettersPerRow))))
    }
}

/// 欧美线引导线纸渲染：Italic 倾斜平行线组 / Copperplate 水平平行线组，矢量 PDF。
enum GuideSheetRenderer {
    static func pdfData(config: GuideSheetConfiguration) -> Data {
        let bounds = CGRect(origin: .zero, size: config.paper.pointSize)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds, format: UIGraphicsPDFRendererFormat())
        return renderer.pdfData { rendererContext in
            rendererContext.beginPage()
            drawPage(rendererContext.cgContext, bounds: bounds, config: config)
        }
    }

    static func previewImage(config: GuideSheetConfiguration, maxWidth: CGFloat) -> UIImage? {
        let paper = config.paper.pointSize
        let scale = min(maxWidth / paper.width, 3)
        let size = CGSize(width: paper.width * scale, height: paper.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            renderer.cgContext.scaleBy(x: scale, y: scale)
            drawPage(renderer.cgContext, bounds: CGRect(origin: .zero, size: paper), config: config)
        }
    }

    /// 创作画布上的辅助线（不导出，除非用户明确要求）。
    static func canvasGuideImage(config: GuideSheetConfiguration, size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let ctx = renderer.cgContext
            let bounds = CGRect(origin: .zero, size: size)
            let margin = min(config.margin, size.width * 0.12)
            let xHeight = min(max(10, config.xHeight), size.height / 18)
            let rowStep = xHeight * 1.45 + 6
            let lineColor = UIColor(red: 0.55, green: 0.62, blue: 0.68, alpha: 0.42)
            var baseline = margin + xHeight * 1.6
            while baseline < size.height - margin {
                drawGroup(ctx, baseline: baseline, xHeight: xHeight,
                          config: config, left: margin, right: size.width - margin,
                          color: lineColor)
                baseline += rowStep
            }
        }
    }

    private static func drawPage(_ context: CGContext, bounds: CGRect, config: GuideSheetConfiguration) {
        UIColor.white.setFill()
        context.fill(bounds)

        let margin = max(12, config.margin)
        let xHeight = min(max(14, config.xHeight), (bounds.height - margin * 2) / 12)
        let rowStep = xHeight * 1.45 + 8
        let lineColor = UIColor(red: 0.72, green: 0.75, blue: 0.78, alpha: 1)
        let exampleColor = UIColor(red: 0.86, green: 0.87, blue: 0.88, alpha: 1)
        let left = margin
        let right = bounds.width - margin

        var baseline = margin + xHeight * 1.7
        while baseline + xHeight * 0.6 < bounds.height - margin {
            drawGroup(context, baseline: baseline, xHeight: xHeight,
                      config: config, left: left, right: right, color: lineColor)
            if config.showExamples {
                let fontName = config.script == .copperplate ? "Snell Roundhand" : "Georgia-Italic"
                let font = UIFont(name: fontName, size: xHeight * 1.05)
                    ?? UIFont.italicSystemFont(ofSize: xHeight * 1.05)
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: font, .foregroundColor: exampleColor
                ]
                let text = NSString(string: config.exampleText)
                let slantOffset = config.script == .italic
                    ? tan(config.slantDegrees * CGFloat.pi / 180) * xHeight * 0.6 : 0
                text.draw(at: CGPoint(x: left + 2, y: baseline - xHeight * 1.05 - slantOffset),
                          withAttributes: attributes)
            }
            baseline += rowStep
        }
    }

    private static func drawGroup(_ context: CGContext, baseline: CGFloat, xHeight: CGFloat,
                                  config: GuideSheetConfiguration, left: CGFloat, right: CGFloat,
                                  color: UIColor) {
        let ascender = baseline - xHeight * 1.6
        let xLine = baseline - xHeight
        let descender = baseline + xHeight * 0.6
        let slant = config.script == .italic
            ? tan(config.slantDegrees * CGFloat.pi / 180) : 0
        let dx = (right - left) * slant

        // Italic 线组向右上倾斜；Copperplate 保持水平。
        line(context, from: CGPoint(x: left, y: ascender),
             to: CGPoint(x: right, y: ascender - dx), color: color, width: 0.7)
        line(context, from: CGPoint(x: left, y: xLine),
             to: CGPoint(x: right, y: xLine - dx), color: color, width: 0.7)
        line(context, from: CGPoint(x: left, y: baseline),
             to: CGPoint(x: right, y: baseline - dx), color: color, width: 1.0)
        line(context, from: CGPoint(x: left, y: descender),
             to: CGPoint(x: right, y: descender - dx), color: color, width: 0.7)
    }

    private static func line(_ context: CGContext, from: CGPoint, to: CGPoint,
                             color: UIColor, width: CGFloat) {
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(width)
        context.strokeLineSegments(between: [from, to])
    }
}
