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
            let cell = max(44, min(size.width / CGFloat(cols), size.height / CGFloat(rows)))
            let gridWidth = cell * CGFloat(cols)
            let gridHeight = cell * CGFloat(rows)
            let originX = (size.width - gridWidth) / 2
            let originY = (size.height - gridHeight) / 2

            let gridColor = UIColor(red: 0.82, green: 0.72, blue: 0.64, alpha: 0.5)
            context.setStrokeColor(gridColor.cgColor)
            context.setLineWidth(0.8)

            for row in 0..<rows {
                for column in 0..<cols {
                    let index = row * cols + column
                    let rect = CGRect(x: originX + CGFloat(column) * cell,
                                      y: originY + CGFloat(row) * cell,
                                      width: cell, height: cell)

                    // 外框：每一行每一列都画，与之前的 SwiftUI 网格保持一致。
                    context.stroke(rect)

                    // 田字/米字辅助线。
                    if grid != .blank {
                        context.saveGState()
                        context.setStrokeColor(gridColor.withAlphaComponent(0.75).cgColor)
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
