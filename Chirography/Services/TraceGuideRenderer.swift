import Foundation
import UIKit

/// 描红范字底图。
///
/// 关键：范字与辅助格必须画在「用户笔迹之下」。之前范字是叠在画布之上的
/// SwiftUI 图层，ZStack 后添加的视图盖住了 InkCanvasView，导致临摹笔迹看起来
/// 像沉在范字底下。把它改成画布的 guideImage，由 InkCanvasUIView.draw 按
/// 「纸纹 → 范字/格线 → 已写笔迹 → 当前笔」的顺序合成，层次才符合真实临摹。
enum TraceGuideRenderer {

    /// 范字底图只随字帖/书体/格型/尺寸变化，写字时笔迹每变一笔都会触发 body 重算，
    /// 必须缓存，否则每帧重绘格线与文字会明显拖慢落笔。
    private static var cache: [String: UIImage] = [:]
    private static let cacheLimit = 12

    static func image(characters: [String],
                      columns: Int,
                      grid: GridStyle,
                      alpha: CGFloat,
                      style: CalligraphyStyle,
                      size: CGSize) -> UIImage? {
        guard !characters.isEmpty, size.width > 1, size.height > 1 else { return nil }
        let key = "\(characters.joined())|\(columns)|\(grid.rawValue)|\(alpha)|\(style.rawValue)|\(Int(size.width))x\(Int(size.height))"
        if let cached = cache[key] { return cached }

        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = UIScreen.main.scale
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext
            let cols = max(1, columns)
            let rows = max(1, (characters.count + cols - 1) / cols)
            // 关键：格子尺寸必须能完整放进画布。之前的 max(44, ...) 下限会在
            // 窄屏/多列时让 gridWidth 超过画布宽，originX 变负，第一格被裁到
            // 画布左侧之外，看起来「缺少边框」。只做算术下限，不做视觉下限。
            let cell = max(1, min(size.width / CGFloat(cols), size.height / CGFloat(rows)))
            let gridWidth = cell * CGFloat(cols)
            let gridHeight = cell * CGFloat(rows)
            let originX = max(0, (size.width - gridWidth) / 2)
            let originY = max(0, (size.height - gridHeight) / 2)

            let gridColor = UIColor(red: 0.78, green: 0.66, blue: 0.56, alpha: 0.68)
            let borderWidth: CGFloat = 1.0
            context.setStrokeColor(gridColor.cgColor)
            context.setLineWidth(borderWidth)

            // 统一绘制网格线：每条线只描一次，保证深浅一致。
            // 之前每格各画一次外框，相邻格共享的边被描两遍偏深，而最上/最左的外围线
            // 只描一遍偏淡——第一格的上边框因此看起来「缺失」。这里改成 cols+1 条
            // 竖线 + rows+1 条横线，端点内缩半个线宽，避免画布边缘把线裁掉。
            let minX = originX + borderWidth / 2
            let minY = originY + borderWidth / 2
            let maxX = originX + gridWidth - borderWidth / 2
            let maxY = originY + gridHeight - borderWidth / 2
            var gridLines: [CGPoint] = []
            for c in 0...cols {
                let x = min(maxX, max(minX, originX + CGFloat(c) * cell))
                gridLines.append(CGPoint(x: x, y: minY))
                gridLines.append(CGPoint(x: x, y: maxY))
            }
            for r in 0...rows {
                let y = min(maxY, max(minY, originY + CGFloat(r) * cell))
                gridLines.append(CGPoint(x: minX, y: y))
                gridLines.append(CGPoint(x: maxX, y: y))
            }
            context.strokeLineSegments(between: gridLines)

            for row in 0..<rows {
                for column in 0..<cols {
                    let index = row * cols + column
                    let rect = CGRect(x: originX + CGFloat(column) * cell,
                                      y: originY + CGFloat(row) * cell,
                                      width: cell, height: cell)

                    // 田字/米字辅助线。
                    if grid != .blank {
                        context.saveGState()
                        context.setStrokeColor(gridColor.withAlphaComponent(0.45).cgColor)
                        context.setLineWidth(0.6)
                        var segments = [
                            CGPoint(x: rect.midX, y: rect.minY), CGPoint(x: rect.midX, y: rect.maxY),
                            CGPoint(x: rect.minX, y: rect.midY), CGPoint(x: rect.maxX, y: rect.midY)
                        ]
                        if grid == .mi {
                            segments.append(contentsOf: [
                                CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY),
                                CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.minX, y: rect.maxY)
                            ])
                        }
                        context.strokeLineSegments(between: segments)
                        context.restoreGState()
                    }

                    guard index < characters.count else { continue }
                    let font = style.uiFont(size: cell * 0.92)
                    let paragraph = NSMutableParagraphStyle()
                    paragraph.alignment = .center
                    let attributes: [NSAttributedString.Key: Any] = [
                        .font: font,
                        .foregroundColor: UIColor(red: 196 / 255, green: 75 / 255, blue: 60 / 255,
                                                  alpha: min(1, max(0, alpha))),
                        .paragraphStyle: paragraph
                    ]
                    let textHeight = min(cell, font.lineHeight * 1.15)
                    let textRect = CGRect(x: rect.minX,
                                          y: rect.midY - textHeight / 2,
                                          width: cell, height: textHeight)
                    (characters[index] as NSString).draw(in: textRect, withAttributes: attributes)
                }
            }
        }
        if cache.count >= cacheLimit { cache.removeAll() }
        cache[key] = image
        return image
    }
}
