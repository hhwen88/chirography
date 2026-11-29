import Foundation
import UIKit
import SwiftUI

enum GridStyle: String, CaseIterable, Identifiable {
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

enum InkColor: String, CaseIterable, Identifiable {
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

enum ChinesePaper: String, CaseIterable, Identifiable {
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

enum WesternPaper: String, CaseIterable, Identifiable {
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

enum NibStyle: String, CaseIterable, Identifiable {
    case italic
    case copperplate

    var id: String { rawValue }

    var displayName: String {
        self == .italic ? L("guide.italic") : L("guide.copperplate")
    }
}

enum BrushStyle: String {
    case brush
    case italic
    case copperplate
}

enum ChineseFrame: String, CaseIterable, Identifiable {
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

enum WesternFrame: String, CaseIterable, Identifiable {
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
        case .none, .oval: return 0
        case .thin: return 2
        case .thick: return 10
        }
    }
}

enum ExportCanvasSize: String, CaseIterable, Identifiable {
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

enum SealStyle: Int, CaseIterable, Identifiable {
    case zhuWen = 0
    case baiWen = 1

    var id: Int { rawValue }

    var displayName: String { rawValue == 0 ? "朱文" : "白文" }
}
