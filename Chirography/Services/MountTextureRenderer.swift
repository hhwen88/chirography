import Foundation
import UIKit

/// 装裱材质纹理：屏幕预览与导出共用同一套绘制逻辑，保证所见即所得。
/// 只画材质本身的织纹/木纹，不负责配色与框线（由调用方叠加）。
enum MountTextureRenderer {

    static func drawTexture(_ context: CGContext, rect: CGRect, material: MountMaterial) {
        guard rect.width > 1, rect.height > 1 else { return }
        context.saveGState()
        context.clip(to: rect)
        switch material {
        case .silkGray, .silkBlue, .silkBrown:
            drawSilk(context, rect: rect)
        case .brocadeRed:
            drawBrocade(context, rect: rect)
        case .linen:
            drawLinen(context, rect: rect)
        case .woodDark, .woodNatural:
            drawWood(context, rect: rect)
        case .gold:
            drawGold(context, rect: rect)
        }
        context.restoreGState()
    }

    // MARK: - 绫绢：细密斜纹经纬交织 + 横向织纹

    private static func drawSilk(_ context: CGContext, rect: CGRect) {
        // 经线（右上斜）与纬线（右下斜）交叉，形成真实绫绢的斜纹组织。
        let step: CGFloat = 4.5
        context.setStrokeColor(UIColor.white.withAlphaComponent(0.11).cgColor)
        context.setLineWidth(0.75)
        var x = rect.minX - rect.height
        while x < rect.maxX + rect.height {
            context.strokeLineSegments(between: [
                CGPoint(x: x, y: rect.minY),
                CGPoint(x: x + rect.height, y: rect.maxY)
            ])
            x += step
        }
        context.setStrokeColor(UIColor.black.withAlphaComponent(0.055).cgColor)
        var x2 = rect.minX - rect.height
        while x2 < rect.maxX + rect.height {
            context.strokeLineSegments(between: [
                CGPoint(x: x2, y: rect.maxY),
                CGPoint(x: x2 + rect.height, y: rect.minY)
            ])
            x2 += step
        }
        // 横向弱纹，模拟缎面柔和光泽的方向性。
        context.setStrokeColor(UIColor.white.withAlphaComponent(0.05).cgColor)
        context.setLineWidth(0.6)
        var y = rect.minY
        while y < rect.maxY {
            context.strokeLineSegments(between: [
                CGPoint(x: rect.minX, y: y), CGPoint(x: rect.maxX, y: y)
            ])
            y += 3.2
        }
    }

    // MARK: - 织锦：双向斜纹底 + 菱形团花暗纹

    private static func drawBrocade(_ context: CGContext, rect: CGRect) {
        drawSilk(context, rect: rect)
        let step: CGFloat = 26
        context.setStrokeColor(UIColor(red: 0.95, green: 0.82, blue: 0.60, alpha: 0.16).cgColor)
        context.setLineWidth(0.9)
        var y = rect.minY - step
        while y < rect.maxY + step {
            var x = rect.minX - step
            while x < rect.maxX + step {
                let cx = x + step / 2
                let cy = y + step / 2
                let half = step * 0.36
                let diamond = [
                    CGPoint(x: cx, y: cy - half), CGPoint(x: cx + half, y: cy),
                    CGPoint(x: cx, y: cy + half), CGPoint(x: cx - half, y: cy),
                    CGPoint(x: cx, y: cy - half)
                ]
                context.strokeLineSegments(between: Array(diamond[0...1]))
                context.strokeLineSegments(between: Array(diamond[1...2]))
                context.strokeLineSegments(between: Array(diamond[2...3]))
                context.strokeLineSegments(between: Array(diamond[3...4]))
                x += step
            }
            y += step
        }
    }

    // MARK: - 麻布：粗经纬交织，交错处明暗交替

    private static func drawLinen(_ context: CGContext, rect: CGRect) {
        let step: CGFloat = 5
        context.setLineWidth(1.0)
        var row = 0
        var y = rect.minY
        while y < rect.maxY {
            context.setStrokeColor(UIColor.black.withAlphaComponent(row % 2 == 0 ? 0.10 : 0.055).cgColor)
            context.strokeLineSegments(between: [
                CGPoint(x: rect.minX, y: y), CGPoint(x: rect.maxX, y: y)
            ])
            y += step
            row += 1
        }
        var col = 0
        var x = rect.minX
        while x < rect.maxX {
            context.setStrokeColor(UIColor.white.withAlphaComponent(col % 2 == 0 ? 0.09 : 0.045).cgColor)
            context.strokeLineSegments(between: [
                CGPoint(x: x, y: rect.minY), CGPoint(x: x, y: rect.maxY)
            ])
            x += step
            col += 1
        }
    }

    // MARK: - 木框：深浅年轮线 + 稀疏木射线 + 结节

    private static func drawWood(_ context: CGContext, rect: CGRect) {
        context.setLineWidth(1.0)
        var i = 0
        var y = rect.minY
        while y < rect.maxY {
            let wave = sin(CGFloat(i) * 0.55) * 2.2 + sin(CGFloat(i) * 0.17) * 3.0
            context.setStrokeColor(UIColor.black.withAlphaComponent(i % 4 == 0 ? 0.13 : 0.055).cgColor)
            context.strokeLineSegments(between: [
                CGPoint(x: rect.minX, y: y),
                CGPoint(x: rect.maxX, y: y + wave)
            ])
            y += 3.5 + CGFloat(i % 3)
            i += 1
        }
        // 木射线：纵向细亮线。
        context.setStrokeColor(UIColor.white.withAlphaComponent(0.07).cgColor)
        for k in 0..<8 {
            let x = rect.minX + rect.width * CGFloat(k + 1) / 9
            context.setLineWidth(k % 2 == 0 ? 0.8 : 0.5)
            context.strokeLineSegments(between: [
                CGPoint(x: x, y: rect.minY), CGPoint(x: x + 1.5, y: rect.maxY)
            ])
        }
        // 结节：局部椭圆年轮，避免规则重复。
        for k in 0..<2 {
            let cx = rect.minX + rect.width * (k == 0 ? 0.28 : 0.74)
            let cy = rect.minY + rect.height * (k == 0 ? 0.38 : 0.68)
            for ring in 1...3 {
                let r = CGFloat(ring) * 7
                let path = CGPath(ellipseIn: CGRect(x: cx - r, y: cy - r * 0.45,
                                                   width: r * 2, height: r * 0.9), transform: nil)
                context.setStrokeColor(UIColor.black.withAlphaComponent(0.08 / CGFloat(ring)).cgColor)
                context.beginPath()
                context.addPath(path)
                context.strokePath()
            }
        }
    }

    // MARK: - 描金仿古：斜向金线 + 细密云纹点

    private static func drawGold(_ context: CGContext, rect: CGRect) {
        let gold = UIColor(red: 0.95, green: 0.82, blue: 0.45, alpha: 0.22)
        context.setStrokeColor(gold.cgColor)
        context.setLineWidth(0.9)
        var x = rect.minX - rect.height
        while x < rect.maxX {
            context.strokeLineSegments(between: [
                CGPoint(x: x, y: rect.minY), CGPoint(x: x + rect.height, y: rect.maxY)
            ])
            x += 10
        }
        // 云纹点：稀疏金色团点，模拟描金漆面的不均匀。
        context.setFillColor(UIColor(red: 0.98, green: 0.86, blue: 0.55, alpha: 0.18).cgColor)
        let cols = max(1, Int(rect.width / 24))
        let rows = max(1, Int(rect.height / 24))
        for r in 0..<rows {
            for c in 0..<cols {
                let h = (c * 31 + r * 53 + c * r) % 101
                guard h % 5 == 0 else { continue }
                let px = rect.minX + CGFloat(c) * 24 + CGFloat(h % 9)
                let py = rect.minY + CGFloat(r) * 24 + CGFloat((h >> 3) % 9)
                let side = CGFloat(1.2 + CGFloat(h % 3))
                context.fill(CGRect(x: px, y: py, width: side, height: side))
            }
        }
    }
}
