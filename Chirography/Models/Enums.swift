import Foundation
import UIKit
import SwiftUI

enum GridStyle: String, CaseIterable, Identifiable, Codable {
    case tian
    case mi
    case blank

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .tian: return L("copybook.grid.tian")
        case .mi: return L("copybook.grid.mi")
        case .blank: return L("copybook.grid.blank")
        }
    }
}

enum InkColor: String, CaseIterable, Identifiable, Codable {
    case black
    case cinnabar
    case indigo

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .black: return "墨黑"
        case .cinnabar: return "朱砂"
        case .indigo: return "靛蓝"
        }
    }

    var uiColor: UIColor {
        switch self {
        case .black: return UIColor(red: 0.10, green: 0.10, blue: 0.11, alpha: 1)
        case .cinnabar: return UIColor(red: 196/255, green: 75/255, blue: 60/255, alpha: 1)
        case .indigo: return UIColor(red: 0.16, green: 0.28, blue: 0.45, alpha: 1)
        }
    }
}

enum ChinesePaper: String, CaseIterable, Identifiable, Codable {
    case rice
    case antique
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .rice: return "宣纸白"
        case .antique: return "仿古米黄"
        case .dark: return "深色"
        }
    }

    var uiColor: UIColor {
        switch self {
        case .rice: return UIColor(red: 250/255, green: 247/255, blue: 242/255, alpha: 1)
        case .antique: return UIColor(red: 243/255, green: 233/255, blue: 210/255, alpha: 1)
        case .dark: return UIColor(red: 0.11, green: 0.12, blue: 0.13, alpha: 1)
        }
    }

    var ink: UIColor {
        self == .dark ? UIColor(red: 0.90, green: 0.89, blue: 0.84, alpha: 1) : InkColor.black.uiColor
    }
}

enum WesternPaper: String, CaseIterable, Identifiable, Codable {
    case pure
    case cream
    case gray

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pure: return L("western.bg.pure")
        case .cream: return L("western.bg.cream")
        case .gray: return L("western.bg.gray")
        }
    }

    var uiColor: UIColor {
        switch self {
        case .pure: return .white
        case .cream: return UIColor(red: 250/255, green: 245/255, blue: 232/255, alpha: 1)
        case .gray: return UIColor(red: 0.94, green: 0.95, blue: 0.96, alpha: 1)
        }
    }
}

enum NibStyle: String, CaseIterable, Identifiable, Codable {
    case italic
    case copperplate

    var id: String { rawValue }

    var displayName: String {
        self == .italic ? L("guide.italic") : L("guide.copperplate")
    }
}

enum BrushStyle: String, CaseIterable, Codable {
    case fountain  // 钢笔：近等宽、圆头、压力影响很小
    case brush     // 毛笔：压力决定粗细，起收笔有锋，轻压带飞白
    case soft      // 软头笔：压力敏感但出墨均匀，无飞白
    case italic    // 平尖：方向决定粗细
    case copperplate // 点尖：压力决定粗细，幅度最大
}

enum ChineseFrame: String, CaseIterable, Identifiable, Codable {
    case none
    case scroll
    case gallery
    case mat
    case simple

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .none: return L("frame.none")
        case .scroll: return L("frame.scroll")
        case .gallery: return L("frame.gallery")
        case .mat: return L("frame.passepartout")
        case .simple: return L("frame.simple")
        }
    }

    var paddingRatio: CGFloat {
        switch self {
        case .none: return 0
        case .simple: return 0.05
        case .mat: return 0.12
        case .gallery: return 0.09
        case .scroll: return 0.16
        }
    }
}

enum WesternFrame: String, CaseIterable, Identifiable, Codable {
    case none
    case thin
    case thick
    case oval

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .none: return L("frame.none")
        case .thin: return L("frame.thin")
        case .thick: return L("frame.thick")
        case .oval: return L("frame.oval")
        }
    }

    var lineWidth: CGFloat {
        switch self {
        case .none: return 0
        case .oval: return 2
        case .thin: return 2
        case .thick: return 10
        }
    }
}

enum ExportCanvasSize: String, CaseIterable, Identifiable, Codable {
    case original
    case square
    case story

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .original: return L("common.none")
        case .square: return L("size.square")
        case .story: return L("size.story")
        }
    }

    var targetSize: CGSize? {
        switch self {
        case .original: return nil
        case .square: return CGSize(width: 1080, height: 1080)
        case .story: return CGSize(width: 1080, height: 1920)
        }
    }
}

enum SealStyle: Int, CaseIterable, Identifiable, Codable {
    case zhuWen = 0
    case baiWen = 1

    var id: Int { rawValue }

    var displayName: String { rawValue == 0 ? "朱文" : "白文" }
}

// MARK: - 书法字体风格

/// 可选的汉字书法字体风格。使用系统内置中文字体，找不到时回退系统字体。
enum CalligraphyStyle: String, CaseIterable, Identifiable, Codable {
    case kai      // 楷书
    case xing     // 行书
    case li       // 隶书
    case song     // 宋体
    case hei      // 黑体
    case fangsong // 仿宋
    case maobi    // 毛笔（粗楷）

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .kai: return L("style.kai")
        case .xing: return L("style.xing")
        case .li: return L("style.li")
        case .song: return L("style.song")
        case .hei: return L("style.hei")
        case .fangsong: return L("style.fangsong")
        case .maobi: return L("style.maobi")
        }
    }

    /// 系统字体名候选，按顺序尝试。
    var fontNames: [String] {
        switch self {
        case .kai: return ["Kaiti SC", "STKaiti", "KaiTi"]
        case .xing: return ["STXingkai", "Xingkai SC"]
        case .li: return ["STLiTi", "LiTi SC", "Baoli SC"]
        case .song: return ["Songti SC", "STSong", "SimSun"]
        case .hei: return ["Heiti SC", "STHeiti", "PingFang SC"]
        case .fangsong: return ["STFangsong", "FangSong"]
        case .maobi: return ["STKaiti", "Kaiti SC"]
        }
    }

    func uiFont(size: CGFloat) -> UIFont {
        for name in fontNames {
            if let font = UIFont(name: name, size: size) { return font }
        }
        // 设备未内置对应字体时，用系统字形 + 字重/斜体/宽体特征做可见区分，
        // 避免所有书体都回退成同一个系统字体。
        var traits: UIFontDescriptor.SymbolicTraits = []
        switch self {
        case .xing: traits.insert(.traitItalic)
        case .maobi, .hei: traits.insert(.traitBold)
        case .li: traits.insert(.traitExpanded)
        case .fangsong: traits.insert(.traitTight)
        case .kai, .song: break
        }
        let base = UIFont.systemFont(ofSize: size)
        if !traits.isEmpty,
           let descriptor = base.fontDescriptor.withSymbolicTraits(traits) {
            return UIFont(descriptor: descriptor, size: size)
        }
        return base
    }
}

// MARK: - 纸质

/// 纸张视觉样式（不是纸张尺寸）。
enum PaperTexture: String, CaseIterable, Identifiable, Codable {
    case rice       // 宣纸白
    case antique    // 仿古
    case cream      // 米黄
    case gray       // 浅灰
    case ink        // 深色

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .rice: return L("paper.rice")
        case .antique: return L("paper.antique")
        case .cream: return L("paper.cream")
        case .gray: return L("paper.gray")
        case .ink: return L("paper.ink")
        }
    }

    var uiColor: UIColor {
        switch self {
        case .rice: return UIColor(red: 250/255, green: 247/255, blue: 242/255, alpha: 1)
        case .antique: return UIColor(red: 243/255, green: 233/255, blue: 210/255, alpha: 1)
        case .cream: return UIColor(red: 252/255, green: 246/255, blue: 228/255, alpha: 1)
        case .gray: return UIColor(red: 238/255, green: 239/255, blue: 240/255, alpha: 1)
        case .ink: return UIColor(red: 0.11, green: 0.12, blue: 0.13, alpha: 1)
        }
    }

    var inkColor: UIColor {
        self == .ink
            ? UIColor(red: 0.90, green: 0.89, blue: 0.84, alpha: 1)
            : UIColor(red: 0.12, green: 0.13, blue: 0.14, alpha: 1)
    }
}

// MARK: - 主题色

enum AppThemeColor: String, CaseIterable, Identifiable {
    case cinnabar  // 朱砂红
    case indigo    // 靛蓝
    case green     // 青绿
    case purple    // 紫
    case gold      // 金

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .cinnabar: return L("theme.cinnabar")
        case .indigo: return L("theme.indigo")
        case .green: return L("theme.green")
        case .purple: return L("theme.purple")
        case .gold: return L("theme.gold")
        }
    }

    var uiColor: UIColor {
        switch self {
        case .cinnabar: return UIColor(red: 196/255, green: 75/255, blue: 60/255, alpha: 1)
        case .indigo: return UIColor(red: 44/255, green: 62/255, blue: 80/255, alpha: 1)
        case .green: return UIColor(red: 46/255, green: 125/255, blue: 100/255, alpha: 1)
        case .purple: return UIColor(red: 118/255, green: 78/255, blue: 150/255, alpha: 1)
        case .gold: return UIColor(red: 176/255, green: 132/255, blue: 42/255, alpha: 1)
        }
    }
}
