import Foundation
import UIKit

struct InkPoint: Codable {
    /// 归一化坐标 0...1，便于画布缩放与导出尺寸无关。
    var x: CGFloat
    var y: CGFloat
    /// 归一化压力 0...1。
    var force: CGFloat
    /// 归一化倾斜 0...1（1 = 笔杆垂直于纸面）。
    var altitude: CGFloat
}

struct InkStroke: Identifiable, Codable {
    let id: UUID
    var points: [InkPoint]
    var colorKey: String
    var baseWidth: CGFloat
    var style: String

    init(id: UUID = UUID(), points: [InkPoint], color: InkColor, baseWidth: CGFloat, style: BrushStyle) {
        self.id = id
        self.points = points
        self.colorKey = color.rawValue
        self.baseWidth = baseWidth
        self.style = style.rawValue
    }

    var inkColor: InkColor {
        InkColor(rawValue: colorKey) ?? .black
    }

    var brushStyle: BrushStyle {
        BrushStyle(rawValue: style) ?? .brush
    }
}
