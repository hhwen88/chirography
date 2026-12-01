import Foundation
import UIKit

struct GuideSheetConfiguration {
    var script: NibStyle
    var xHeight: CGFloat
    var slantDegrees: CGFloat
    var margin: CGFloat
    var paper: PaperSize
    /// 预览/导出使用的纸张底色，跟随 WesternPaper。
    var paperColor: UIColor = .white
    /// 从 Latin 字帖库选中的描摹文本；有值时引导线与导出都显示它。
    var traceText: String? = nil

    static let `default` = GuideSheetConfiguration(
        script: .italic, xHeight: 34, slantDegrees: 8,
        margin: 44, paper: .a4, traceText: nil
    )

    var isTracing: Bool {
        guard let text = traceText else { return false }
        return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 只在选中字帖时显示描摹文字；不再回退到内置示例字母。
    var sampleText: String? {
        guard isTracing, let text = traceText else { return nil }
        return text
    }

    func font(size: CGFloat) -> UIFont {
        let s = max(10, size)
        for name in script.exampleFontNames {
            if let font = UIFont(name: name, size: s) { return font }
        }
        switch script {
        case .italic, .copperplate, .modern:
            return UIFont.italicSystemFont(ofSize: s)
        case .gothic:
            return UIFont.boldSystemFont(ofSize: s)
        default:
            return UIFont.systemFont(ofSize: s)
        }
    }

    var exampleFont: UIFont { font(size: max(12, xHeight * 1.05)) }
}

/// Latin 引导线纸渲染：按六大书体绘制差异化线组，矢量 PDF + 高分辨率预览。
enum GuideSheetRenderer {
    static func pdfData(config: GuideSheetConfiguration) -> Data {
        let bounds = CGRect(origin: .zero, size: config.paper.pointSize)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds, format: UIGraphicsPDFRendererFormat())
        return renderer.pdfData { rendererContext in
            rendererContext.beginPage()
            drawPage(rendererContext.cgContext, bounds: bounds, config: config)
        }
    }

    /// 预览按逻辑点数放大后以 scale = 1 渲染，避免屏幕像素密度造成的模糊。
    static func previewImage(config: GuideSheetConfiguration, maxWidth: CGFloat) -> UIImage? {
        let paper = config.paper.pointSize
        let scale = min(max(1, maxWidth / paper.width), 4)
        let size = CGSize(width: paper.width * scale, height: paper.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            renderer.cgContext.interpolationQuality = .high
            renderer.cgContext.scaleBy(x: scale, y: scale)
            drawPage(renderer.cgContext, bounds: CGRect(origin: .zero, size: paper), config: config)
        }
    }

    /// 创作画布上的辅助线；只有选中字帖时才叠加可描摹文字。
    static func canvasGuideImage(config: GuideSheetConfiguration, size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        // 画布辅助线沿用设备像素密度，避免 1x 位图在 Retina 上发虚。
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let ctx = renderer.cgContext
            ctx.interpolationQuality = .high
            let margin = min(config.margin, size.width * 0.12)
            let xHeight = min(max(10, config.xHeight), size.height / 18)
            let rowStep = xHeight * 1.45 + 6
            let lineColor = UIColor(red: 0.36, green: 0.44, blue: 0.52, alpha: 0.48)
            var baseline = margin + xHeight * 1.6
            while baseline < size.height - margin {
                drawGroup(ctx, baseline: baseline, xHeight: xHeight,
                          config: config, left: margin, right: size.width - margin,
                          color: lineColor)
                if let text = config.sampleText {
                    drawSample(ctx, config: config, text: text, baseline: baseline,
                               xHeight: xHeight, left: margin, right: size.width - margin)
                }
                baseline += rowStep
            }
        }
    }

    private static func drawPage(_ context: CGContext, bounds: CGRect, config: GuideSheetConfiguration) {
        config.paperColor.setFill()
        context.fill(bounds)

        let margin = max(12, config.margin)
        let xHeight = min(max(14, config.xHeight), (bounds.height - margin * 2) / 12)
        let rowStep = xHeight * 1.45 + 8
        let lineColor = UIColor(red: 0.40, green: 0.46, blue: 0.53, alpha: 1)
        let left = margin
        let right = bounds.width - margin

        var baseline = margin + xHeight * 1.7
        while baseline + xHeight * 0.6 < bounds.height - margin {
            drawGroup(context, baseline: baseline, xHeight: xHeight,
                      config: config, left: left, right: right, color: lineColor)
            if let text = config.sampleText {
                drawSample(context, config: config, text: text, baseline: baseline,
                           xHeight: xHeight, left: left, right: right)
            }
            baseline += rowStep
        }
    }

    private static func drawSample(_ context: CGContext, config: GuideSheetConfiguration,
                                   text: String, baseline: CGFloat, xHeight: CGFloat,
                                   left: CGFloat, right: CGFloat) {
        let text = NSString(string: text)
        guard text.length > 0 else { return }
        let available = max(24, right - left - 8)
        let perCharacter = available / CGFloat(text.length)
        let size = min(max(12, xHeight * 1.05), perCharacter * 1.8)
        let color = config.isTracing
            ? UIColor(red: 0.24, green: 0.30, blue: 0.37, alpha: 0.78)
            : UIColor(red: 0.68, green: 0.72, blue: 0.76, alpha: 0.90)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: config.font(size: size), .foregroundColor: color
        ]
        let slantOffset = config.script.supportsSlant
            ? tan(config.slantDegrees * CGFloat.pi / 180) * xHeight * 0.6 : 0
        text.draw(at: CGPoint(x: left + 3, y: baseline - size - slantOffset),
                  withAttributes: attributes)
    }

    private static func drawGroup(_ context: CGContext, baseline: CGFloat, xHeight: CGFloat,
                                  config: GuideSheetConfiguration, left: CGFloat, right: CGFloat,
                                  color: UIColor) {
        let slant = config.script.supportsSlant
            ? tan(config.slantDegrees * CGFloat.pi / 180) : 0
        let dx = (right - left) * slant

        func draw(_ y: CGFloat, _ width: CGFloat = 0.7) {
            line(context, from: CGPoint(x: left, y: y),
                 to: CGPoint(x: right, y: y - dx), color: color, width: width)
        }

        switch config.script {
        case .roman:
            draw(baseline - xHeight * 1.8, 0.7)
            draw(baseline - xHeight, 0.7)
            draw(baseline, 1.2)
        case .uncial:
            draw(baseline - xHeight * 1.7, 0.8)
            draw(baseline - xHeight * 0.85, 0.7)
            draw(baseline, 1.1)
        case .gothic:
            draw(baseline - xHeight * 1.45, 0.9)
            draw(baseline - xHeight * 0.95, 0.7)
            draw(baseline, 1.2)
            draw(baseline + xHeight * 0.35, 0.7)
        case .italic:
            draw(baseline - xHeight * 1.6, 0.8)
            draw(baseline - xHeight, 0.8)
            draw(baseline, 1.1)
            draw(baseline + xHeight * 0.6, 0.8)
        case .copperplate:
            draw(baseline - xHeight * 1.9, 0.8)
            draw(baseline - xHeight, 0.8)
            draw(baseline, 1.2)
            draw(baseline + xHeight * 0.75, 0.8)
        case .modern:
            draw(baseline - xHeight, 0.8)
            draw(baseline, 1.1)
        }
    }

    private static func line(_ context: CGContext, from: CGPoint, to: CGPoint,
                             color: UIColor, width: CGFloat) {
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(width)
        context.strokeLineSegments(between: [from, to])
    }
}
