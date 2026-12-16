import Foundation
import UIKit

/// 书展内置作品的本地渲染器。
/// 所有内容来自 Resources/Gallery/featuredWorks.json 中的公有领域文本，
/// 按书体用内置开源字体写成宣纸作品，不打包任何受版权保护的书法图片。
enum FeaturedWorkRenderer {
    private static let cache = NSCache<NSString, UIImage>()
    private static let registered: Void = CalligraphyStyle.registerBundledFonts()

    static func image(for work: Work) -> UIImage? {
        guard let id = work.builtinID else { return nil }
        let key = NSString(string: id)
        if let cached = cache.object(forKey: key) { return cached }
        let style = CalligraphyStyle(rawValue: work.style) ?? .kai
        guard let image = image(title: work.title, author: work.author,
                                text: work.content, style: style) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }

    static func image(title: String, author: String,
                      text: String, style: CalligraphyStyle) -> UIImage? {
        _ = registered
        let size = CGSize(width: 900, height: 1200)
        let rect = CGRect(origin: .zero, size: size)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        format.scale = 1
        let paperColor = UIColor(red: 250/255, green: 247/255, blue: 240/255, alpha: 1)

        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext
            paperColor.setFill()
            context.fill(rect)
            PaperTextureRenderer.drawGrain(context, rect: rect,
                                           color: paperColor, grain: .xuan)

            // 细边框：模拟装裱后的卡纸开窗。
            context.setStrokeColor(UIColor(red: 0.58, green: 0.45, blue: 0.31,
                                           alpha: 0.55).cgColor)
            context.setLineWidth(2)
            context.stroke(CGRect(x: 20, y: 20,
                                  width: size.width - 40,
                                  height: size.height - 40))

            let ink = UIColor(red: 0.12, green: 0.13, blue: 0.14, alpha: 0.94)
            let bodyFont = style.uiFont(size: 46)
            let bodyAttributes: [NSAttributedString.Key: Any] = [
                .font: bodyFont, .foregroundColor: ink
            ]
            let chars = Array(text)
            let maxRows = 13
            let columnCount = max(1, min(8, (chars.count + maxRows - 1) / maxRows))
            let cellWidth: CGFloat = 58
            let cellHeight: CGFloat = 64
            let rightEdge: CGFloat = size.width - 92
            let top: CGFloat = 88

            // 中文传统竖排：从右向左，每列从上到下。
            for column in 0..<columnCount {
                let start = column * maxRows
                guard start < chars.count else { break }
                let end = min(start + maxRows, chars.count)
                let x = rightEdge - CGFloat(column + 1) * cellWidth
                for row in start..<end {
                    let glyph = NSString(string: String(chars[row]))
                    let width = glyph.size(withAttributes: bodyAttributes).width
                    let point = CGPoint(x: x + (cellWidth - width) / 2,
                                        y: top + CGFloat(row - start) * cellHeight)
                    glyph.draw(at: point, withAttributes: bodyAttributes)
                }
            }

            // 左侧落款：题名 + 作者，字号略小，避免抢正文。
            let meta = author.isEmpty ? title : title + "  " + author
            let metaChars = Array(meta)
            let metaFont = style.uiFont(size: 25)
            let metaAttributes: [NSAttributedString.Key: Any] = [
                .font: metaFont,
                .foregroundColor: UIColor(red: 0.28, green: 0.29, blue: 0.30, alpha: 0.88)
            ]
            let metaX: CGFloat = 76
            let metaTop: CGFloat = 110
            let metaStep: CGFloat = 34
            for (index, character) in metaChars.prefix(16).enumerated() {
                let glyph = NSString(string: String(character))
                let width = glyph.size(withAttributes: metaAttributes).width
                glyph.draw(at: CGPoint(x: metaX + (28 - width) / 2,
                                       y: metaTop + CGFloat(index) * metaStep),
                           withAttributes: metaAttributes)
            }

            // 朱砂印：纯图形绘制，不依赖外部素材。
            let sealRect = CGRect(x: 74, y: size.height - 154, width: 68, height: 68)
            let cinnabar = UIColor(red: 196/255, green: 75/255, blue: 60/255, alpha: 0.92)
            context.setFillColor(cinnabar.cgColor)
            context.fill(sealRect)
            let sealText = NSString(string: "墨引")
            let sealAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 24, weight: .semibold),
                .foregroundColor: UIColor.white
            ]
            let sealSize = sealText.size(withAttributes: sealAttributes)
            sealText.draw(at: CGPoint(x: sealRect.midX - sealSize.width / 2,
                                      y: sealRect.midY - sealSize.height / 2),
                          withAttributes: sealAttributes)
        }
    }
}
