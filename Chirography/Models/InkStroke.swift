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
    /// 笔杆方位角 0...1（0.5 = 默认书写角度）。旧存档缺失时自动取 0.5。
    var azimuth: CGFloat = 0.5
    /// 相对本笔起笔的时间（秒）。旧存档缺失时为 0，渲染层回退到点距估算速度。
    var timestamp: TimeInterval = 0

    private enum CodingKeys: String, CodingKey {
        case x, y, force, altitude, azimuth, timestamp
    }

    init(x: CGFloat, y: CGFloat, force: CGFloat, altitude: CGFloat,
         azimuth: CGFloat = 0.5, timestamp: TimeInterval = 0) {
        self.x = x
        self.y = y
        self.force = force
        self.altitude = altitude
        self.azimuth = azimuth
        self.timestamp = timestamp
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        x = try container.decode(CGFloat.self, forKey: .x)
        y = try container.decode(CGFloat.self, forKey: .y)
        force = try container.decode(CGFloat.self, forKey: .force)
        altitude = try container.decodeIfPresent(CGFloat.self, forKey: .altitude) ?? 1
        azimuth = try container.decodeIfPresent(CGFloat.self, forKey: .azimuth) ?? 0.5
        timestamp = try container.decodeIfPresent(TimeInterval.self, forKey: .timestamp) ?? 0
    }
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
