import Foundation
import UIKit

struct CopybookConfiguration {
    var text: String
    var grid: GridStyle
    var rows: Int
    var cols: Int
    var paper: PaperSize
    var traceAlpha: CGFloat

    static let `default` = CopybookConfiguration(
        text: "永和九年岁在癸丑暮春之初",
        grid: .tian, rows: 4, cols: 5, paper: .a4, traceAlpha: 0.28
    )

    var characters: [String] {
        Array(text.filter { !$0.isWhitespace }.prefix(200)).map { String($0) }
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
        UIColor.white.setFill()
        context.fill(bounds)

        let header = NSString(string: "墨引书法 · \(config.grid.displayName)")
        header.draw(at: CGPoint(x: 36, y: 26), withAttributes: [
            .font: UIFont.systemFont(ofSize: 11),
            .foregroundColor: UIColor(red: 0.55, green: 0.55, blue: 0.55, alpha: 1)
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
        let gridColor = UIColor(red: 0.78, green: 0.72, blue: 0.66, alpha: 1)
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
                    drawCharacter(characters[index], in: cell, color: traceColor)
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

    private static func drawCharacter(_ character: String, in cell: CGRect, color: UIColor) {
        let fontSize = min(cell.width, cell.height) * 0.76
        let font = UIFont(name: "Kaiti SC", size: fontSize)
            ?? UIFont(name: "STKaiti", size: fontSize)
            ?? UIFont.systemFont(ofSize: fontSize)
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
