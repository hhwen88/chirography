import Foundation
import UIKit

struct CopybookConfiguration {
    var text: String
    var grid: GridStyle
    var cols: Int
    var paper: PaperSize
    var traceAlpha: CGFloat
    var style: CalligraphyStyle
    var texture: ChinesePaper

    /// 文本上限 500 字。
    static let maxCharacters = 500

    static let `default` = CopybookConfiguration(
        text: "永和九年岁在癸丑暮春之初",
        grid: .tian, cols: 5, paper: .a4, traceAlpha: 0.28,
        style: .kai, texture: .banShengShu
    )

    var characters: [String] {
        Array(text.filter { !$0.isWhitespace }.prefix(CopybookConfiguration.maxCharacters)).map { String($0) }
    }

    /// 行数由列数与字数自动适配，最少 1 行（支持 1 行 1 列的单字大字帖）。
    /// 列数为 1 时每行只放 1 字，行数等于字数，单个格子自动放大到接近正方形。
    var rows: Int {
        let safeCols = max(1, cols)
        let count = max(1, characters.count)
        let needed = Int(ceil(Double(count) / Double(safeCols)))
        // 字数未超过一页容量时，按需取行数（最少 1 行）；超出则固定 8 行分页。
        return count <= safeCols * 8 ? max(1, needed) : 8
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
        let title = NSString(string: L("app.name"))
        title.draw(at: CGPoint(x: 36, y: 28),
                   withAttributes: [.font: UIFont.systemFont(ofSize: 12),
                                    .foregroundColor: UIColor.gray])
    }

    private static func drawPage(_ context: CGContext, bounds: CGRect,
                                 config: CopybookConfiguration,
                                 characters: [String], pageIndex: Int) {
        config.texture.uiColor.setFill()
        context.fill(bounds)

        // 红纸为深红底，页眉/页码改用浅金，避免灰色文字在红底上看不清。
        let metaColor: UIColor = config.texture == .coupletRed
            ? UIColor(red: 0.96, green: 0.88, blue: 0.62, alpha: 1)
            : config.texture == .ink
                ? UIColor(red: 0.85, green: 0.85, blue: 0.82, alpha: 1)
                : UIColor(red: 0.55, green: 0.55, blue: 0.55, alpha: 1)
        let header = NSString(string: "\(L("app.name")) · \(config.grid.displayName)")
        header.draw(at: CGPoint(x: 36, y: 26), withAttributes: [
            .font: UIFont.systemFont(ofSize: 11),
            .foregroundColor: metaColor
        ])
        let pageNumber = NSString(string: "\(pageIndex + 1)")
        pageNumber.draw(at: CGPoint(x: bounds.width - 52, y: 26), withAttributes: [
            .font: UIFont.systemFont(ofSize: 11),
            .foregroundColor: metaColor
        ])

        let margin: CGFloat = 36
        let top: CGFloat = 52
        let gridRect = CGRect(x: margin, y: top,
                              width: bounds.width - margin * 2,
                              height: bounds.height - top - margin)
        let colCount = max(1, config.cols)
        let rowCount = max(1, config.rows)

        // 单列（含 1 行 1 列）时把格子约束为正方形并水平居中、垂直居中，
        // 让单字练习的格子尽量大且美观，而不是铺满整页的细长条。
        var drawRect = gridRect
        if colCount == 1 {
            let side = min(gridRect.width, gridRect.height / CGFloat(rowCount))
            let totalHeight = side * CGFloat(rowCount)
            drawRect = CGRect(x: gridRect.midX - side / 2,
                              y: gridRect.midY - totalHeight / 2,
                              width: side, height: totalHeight)
        }
        let cellWidth = drawRect.width / CGFloat(colCount)
        let cellHeight = drawRect.height / CGFloat(rowCount)
        // 红纸：格线用浅金、描红范字用米金（传统红纸写金），与朱砂红墨区分且清晰可读。
        let isRedPaper = config.texture == .coupletRed
        let gridColor: UIColor = isRedPaper
            ? UIColor(red: 0.90, green: 0.76, blue: 0.46, alpha: 0.9)
            : config.texture == .ink
                ? UIColor(red: 0.45, green: 0.42, blue: 0.38, alpha: 1)
                : UIColor(red: 0.78, green: 0.72, blue: 0.66, alpha: 1)
        let traceColor: UIColor = isRedPaper
            ? UIColor(red: 0.98, green: 0.90, blue: 0.66, alpha: config.traceAlpha)
            : UIColor(red: 196/255, green: 75/255, blue: 60/255, alpha: config.traceAlpha)

        for row in 0..<rowCount {
            for col in 0..<colCount {
                let index = row * colCount + col
                let cell = CGRect(x: drawRect.minX + CGFloat(col) * cellWidth,
                                  y: drawRect.minY + CGFloat(row) * cellHeight,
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
        // 目标：字形尽量占满格子。先用基准字号测量该书法字体的实际字形尺寸，
        // 再按格子可用空间等比放大，避免不同字体字面率不同导致字显得很小。
        let box = min(cell.width, cell.height)
        let targetSide = box * 0.92
        let probeSize: CGFloat = 100
        let probeFont = style.uiFont(size: probeSize)
        let probeAttributes: [NSAttributedString.Key: Any] = [.font: probeFont]
        let probeSizeActual = NSString(string: character).size(withAttributes: probeAttributes)
        let probeSide = max(1, max(probeSizeActual.width, probeSizeActual.height))
        // 按测量比例反推能填满 targetSide 的字号；用上限保护避免极端字体溢出。
        let scale = min(targetSide / probeSide, 2.4)
        let fontSize = min(probeSize * scale, box * 1.35)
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
