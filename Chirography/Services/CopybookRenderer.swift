import Foundation
import UIKit

struct CopybookConfiguration {
    var text: String
    var grid: GridStyle
    var cols: Int
    var paper: PaperSize
    var traceAlpha: CGFloat
    var style: CalligraphyStyle
    var texture: PaperTexture

    /// 文本上限 500 字。
    static let maxCharacters = 500

    static let `default` = CopybookConfiguration(
        text: "永和九年岁在癸丑暮春之初",
        grid: .tian, cols: 5, paper: .a4, traceAlpha: 0.28,
        style: .kai, texture: .rice
    )

    var characters: [String] {
        Array(text.filter { !$0.isWhitespace }.prefix(CopybookConfiguration.maxCharacters)).map { String($0) }
    }

    /// 行数由列数与字数自动适配：A4 每页约 8 行，字数不足以铺满时按需要取最小行数。
    var rows: Int {
        let capacityPerPage = cols * 8
        if characters.count <= capacityPerPage {
            return max(4, Int(ceil(Double(max(1, characters.count)) / Double(max(1, cols)))))
        }
        return 8
    }

    var perPage: Int { max(1, rows * cols) }

    var pages: [[String]] {
        let all = characters
        guard !all.isEmpty else { return [] }
        var result: [[String]] = []
        var index = 0
        while index < all.count {
            let end = min(index + perPage, all.count)
            result.append(Array(all[index..<end]))
            index = end
        }
        return result
    }
}

/// 中国线字帖渲染：Core Graphics 矢量格线 + Core Text 字形描红，PDF 不失真。
enum CopybookRenderer {
    static func pdfData(config: CopybookConfiguration) -> Data {
        let bounds = CGRect(origin: .zero, size: config.paper.pointSize)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds, format: UIGraphicsPDFRendererFormat())
        let pages = config.pages
        return renderer.pdfData { rendererContext in
            let context = rendererContext.cgContext
            if pages.isEmpty {
                rendererContext.beginPage()
                drawBlankPage(context, bounds: bounds, config: config)
                return
            }
            for (index, page) in pages.enumerated() {
                rendererContext.beginPage()
                drawPage(context, bounds: bounds, config: config, characters: page, pageIndex: index)
            }
        }
    }

    static func previewImage(config: CopybookConfiguration, maxWidth: CGFloat) -> UIImage? {
        let paper = config.paper.pointSize
        let scale = min(maxWidth / paper.width, 3)
        let size = CGSize(width: paper.width * scale, height: paper.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let ctx = renderer.cgContext
            ctx.scaleBy(x: scale, y: scale)
            let bounds = CGRect(origin: .zero, size: paper)
            let page = config.pages.first ?? []
            drawPage(ctx, bounds: bounds, config: config, characters: page, pageIndex: 0)
        }
    }

    private static func drawBlankPage(_ context: CGContext, bounds: CGRect, config: CopybookConfiguration) {
        UIColor.white.setFill()
        context.fill(bounds)
        let title = NSString(string: "墨引书法")
        title.draw(at: CGPoint(x: 36, y: 28),
                   withAttributes: [.font: UIFont.systemFont(ofSize: 12),
                                    .foregroundColor: UIColor.gray])
    }

    private static func drawPage(_ context: CGContext, bounds: CGRect,
                                 config: CopybookConfiguration,
                                 characters: [String], pageIndex: Int) {
        config.texture.uiColor.setFill()
        context.fill(bounds)

        let headerColor = config.texture == .ink
            ? UIColor(red: 0.85, green: 0.85, blue: 0.82, alpha: 1)
            : UIColor(red: 0.55, green: 0.55, blue: 0.55, alpha: 1)
        let header = NSString(string: "墨引书法 · \(config.grid.displayName)")
        header.draw(at: CGPoint(x: 36, y: 26), withAttributes: [
            .font: UIFont.systemFont(ofSize: 11),
            .foregroundColor: headerColor
        ])
        let pageNumber = NSString(string: "\(pageIndex + 1)")
        pageNumber.draw(at: CGPoint(x: bounds.width - 52, y: 26), withAttributes: [
            .font: UIFont.systemFont(ofSize: 11),
            .foregroundColor: UIColor.gray
        ])

        let margin: CGFloat = 36
        let top: CGFloat = 52
        let gridRect = CGRect(x: margin, y: top,
                              width: bounds.width - margin * 2,
                              height: bounds.height - top - margin)
        let cellWidth = gridRect.width / CGFloat(max(1, config.cols))
        let cellHeight = gridRect.height / CGFloat(max(1, config.rows))
        let gridColor = config.texture == .ink
            ? UIColor(red: 0.45, green: 0.42, blue: 0.38, alpha: 1)
            : UIColor(red: 0.78, green: 0.72, blue: 0.66, alpha: 1)
        let traceColor = UIColor(red: 196/255, green: 75/255, blue: 60/255,
                                 alpha: config.traceAlpha)

        for row in 0..<max(1, config.rows) {
            for col in 0..<max(1, config.cols) {
                let index = row * max(1, config.cols) + col
                let cell = CGRect(x: gridRect.minX + CGFloat(col) * cellWidth,
                                  y: gridRect.minY + CGFloat(row) * cellHeight,
                                  width: cellWidth, height: cellHeight)
                drawGrid(context, cell: cell, style: config.grid, color: gridColor)
                if index < characters.count {
                    drawCharacter(characters[index], in: cell, color: traceColor, style: config.style)
                }
            }
        }
    }

    private static func drawGrid(_ context: CGContext, cell: CGRect,
                                 style: GridStyle, color: UIColor) {
        let width: CGFloat = 0.8
        line(context, from: CGPoint(x: cell.minX, y: cell.minY),
             to: CGPoint(x: cell.maxX, y: cell.minY), color: color, width: width)
        line(context, from: CGPoint(x: cell.minX, y: cell.maxY),
             to: CGPoint(x: cell.maxX, y: cell.maxY), color: color, width: width)
        line(context, from: CGPoint(x: cell.minX, y: cell.minY),
             to: CGPoint(x: cell.minX, y: cell.maxY), color: color, width: width)
        line(context, from: CGPoint(x: cell.maxX, y: cell.minY),
             to: CGPoint(x: cell.maxX, y: cell.maxY), color: color, width: width)

        guard style != .blank else { return }
        line(context, from: CGPoint(x: cell.midX, y: cell.minY),
             to: CGPoint(x: cell.midX, y: cell.maxY), color: color, width: width)
        line(context, from: CGPoint(x: cell.minX, y: cell.midY),
             to: CGPoint(x: cell.maxX, y: cell.midY), color: color, width: width)
        if style == .mi {
            line(context, from: CGPoint(x: cell.minX, y: cell.minY),
                 to: CGPoint(x: cell.maxX, y: cell.maxY), color: color, width: width * 0.8)
            line(context, from: CGPoint(x: cell.maxX, y: cell.minY),
                 to: CGPoint(x: cell.minX, y: cell.maxY), color: color, width: width * 0.8)
        }
    }

    private static func line(_ context: CGContext, from: CGPoint, to: CGPoint,
                             color: UIColor, width: CGFloat) {
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(width)
        context.strokeLineSegments(between: [from, to])
    }

    private static func drawCharacter(_ character: String, in cell: CGRect,
                                      color: UIColor, style: CalligraphyStyle) {
        let fontSize = min(cell.width, cell.height) * 0.76
        let font = style.uiFont(size: fontSize)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color
        ]
        let string = NSString(string: character)
        let textSize = string.size(withAttributes: attributes)
        let origin = CGPoint(x: cell.midX - textSize.width / 2,
                             y: cell.midY - textSize.height / 2)
        string.draw(at: origin, withAttributes: attributes)
    }
}
