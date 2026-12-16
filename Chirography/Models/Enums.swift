import Foundation
import UIKit
import SwiftUI
import CoreText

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
    case gold

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .black: return L("ink.black")
        case .cinnabar: return L("ink.cinnabar")
        case .indigo: return L("ink.indigo")
        case .gold: return L("ink.gold")
        }
    }

    var uiColor: UIColor {
        switch self {
        case .black: return UIColor(red: 0.10, green: 0.10, blue: 0.11, alpha: 1)
        case .cinnabar: return UIColor(red: 196/255, green: 75/255, blue: 60/255, alpha: 1)
        case .indigo: return UIColor(red: 0.16, green: 0.28, blue: 0.45, alpha: 1)
        // 泥金：偏亮的暖金，写在红纸/深色纸上对比清晰，接近传统春联金墨。
        case .gold: return UIColor(red: 212/255, green: 168/255, blue: 66/255, alpha: 1)
        }
    }
}

/// 汉字书法纸张：按毛笔书写对吸墨性、晕染和笔锋表现的要求分类。
/// 旧版 rice / antique / dark 仍可解码，但不在选项中显示，启动时自动归位。
enum ChinesePaper: String, CaseIterable, Identifiable, Codable {
    case shengXuan
    case shuXuan
    case banShengShu
    case maobian
    case yuanshu
    case gaoli
    case card
    case ink
    case coupletRed

    // 旧数据兼容，不出现在选择器中。
    case legacyRice = "rice"
    case legacyAntique = "antique"
    case legacyDark = "dark"

    static var allCases: [ChinesePaper] {
        [.shengXuan, .shuXuan, .banShengShu, .maobian, .yuanshu, .gaoli, .card, .ink, .coupletRed]
    }

    var id: String { rawValue }

    var normalized: ChinesePaper {
        switch self {
        case .legacyRice: return .banShengShu
        case .legacyAntique: return .maobian
        case .legacyDark: return .ink
        default: return self
        }
    }

    init(_ texture: PaperTexture) {
        switch texture {
        case .rice, .cream: self = .banShengShu
        case .antique: self = .maobian
        case .gray: self = .card
        case .ink: self = .ink
        }
    }

    var displayName: String {
        switch self {
        case .shengXuan: return L("chinese.paper.shengXuan")
        case .shuXuan: return L("chinese.paper.shuXuan")
        case .banShengShu, .legacyRice: return L("chinese.paper.banShengShu")
        case .maobian, .legacyAntique: return L("chinese.paper.maobian")
        case .yuanshu: return L("chinese.paper.yuanshu")
        case .gaoli: return L("chinese.paper.gaoli")
        case .card: return L("chinese.paper.card")
        case .ink, .legacyDark: return L("chinese.paper.ink")
        case .coupletRed: return L("chinese.paper.coupletRed")
        }
    }

    var paperDescription: String {
        switch self {
        case .shengXuan: return L("chinese.paper.desc.shengXuan")
        case .shuXuan: return L("chinese.paper.desc.shuXuan")
        case .banShengShu, .legacyRice: return L("chinese.paper.desc.banShengShu")
        case .maobian, .legacyAntique: return L("chinese.paper.desc.maobian")
        case .yuanshu: return L("chinese.paper.desc.yuanshu")
        case .gaoli: return L("chinese.paper.desc.gaoli")
        case .card: return L("chinese.paper.desc.card")
        case .ink, .legacyDark: return L("chinese.paper.desc.ink")
        case .coupletRed: return L("chinese.paper.desc.coupletRed")
        }
    }

    var uiColor: UIColor {
        switch self {
        case .shengXuan: return UIColor(red: 250/255, green: 248/255, blue: 243/255, alpha: 1)
        case .shuXuan: return UIColor(red: 251/255, green: 249/255, blue: 241/255, alpha: 1)
        case .banShengShu, .legacyRice:
            return UIColor(red: 250/255, green: 247/255, blue: 240/255, alpha: 1)
        case .maobian, .legacyAntique:
            return UIColor(red: 238/255, green: 224/255, blue: 191/255, alpha: 1)
        case .yuanshu: return UIColor(red: 243/255, green: 231/255, blue: 203/255, alpha: 1)
        case .gaoli: return UIColor(red: 245/255, green: 240/255, blue: 225/255, alpha: 1)
        case .card: return UIColor(red: 246/255, green: 246/255, blue: 244/255, alpha: 1)
        case .ink, .legacyDark: return UIColor(red: 0.11, green: 0.12, blue: 0.13, alpha: 1)
        // 春联红纸：万年红/大红，略带暖意，金墨或黑墨书写对比清晰。
        case .coupletRed: return UIColor(red: 0.78, green: 0.15, blue: 0.13, alpha: 1)
        }
    }

    /// 映射到现有渲染色板，避免改动渲染管线。
    var texture: PaperTexture {
        switch self {
        case .shengXuan, .shuXuan, .banShengShu, .legacyRice: return .rice
        case .maobian, .legacyAntique, .gaoli: return .antique
        case .yuanshu: return .cream
        case .card: return .gray
        case .ink, .legacyDark: return .ink
        case .coupletRed: return .rice
        }
    }

    var isDark: Bool { self == .ink || self == .legacyDark }

    var ink: UIColor {
        isDark ? UIColor(red: 0.90, green: 0.89, blue: 0.84, alpha: 1) : InkColor.black.uiColor
    }

    /// 对应的纸面纹理：宣纸纤维 / 竹纸颗粒 / 卡纸平滑 / 深色纸浅纤维。
    var grain: PaperGrain {
        switch self {
        case .shengXuan, .shuXuan, .banShengShu, .gaoli, .legacyRice: return .xuan
        case .maobian, .yuanshu, .legacyAntique: return .bamboo
        case .card: return .laid
        case .ink, .legacyDark: return .dark
        // 春联红纸表面施胶、纤维极细，接近卡纸的平滑质地，金墨边缘清晰。
        case .coupletRed: return .laid
        }
    }

    /// 吸墨强度 0...1：决定墨迹洇渗范围与边缘浓淡，生宣洇、熟宣和卡纸不洇。
    var inkAbsorption: CGFloat {
        switch self {
        case .shengXuan: return 0.95
        case .banShengShu, .legacyRice: return 0.62
        case .shuXuan: return 0.30
        case .maobian, .legacyAntique: return 0.48
        case .yuanshu: return 0.40
        case .gaoli: return 0.55
        case .card: return 0.08
        case .ink, .legacyDark: return 0.12
        // 春联红纸施胶不洇，金墨浮于纸面、边缘利落。
        case .coupletRed: return 0.10
        }
    }
}

/// 拉丁书法纸张：按平尖笔/点尖笔对边缘清晰度、防洇和透背的要求分类。
/// 旧版 pure / cream / gray 仍可解码，但不在选项中显示，启动时自动归位。
enum WesternPaper: String, CaseIterable, Identifiable, Codable {
    case cotton
    case parchment
    case tracing
    case watercolor
    case marker
    case card

    // 旧数据兼容，不出现在选择器中。
    case legacyPure = "pure"
    case legacyCream = "cream"
    case legacyGray = "gray"

    static var allCases: [WesternPaper] {
        [.cotton, .parchment, .tracing, .watercolor, .marker, .card]
    }

    var id: String { rawValue }

    var normalized: WesternPaper {
        switch self {
        case .legacyPure, .legacyCream: return .cotton
        case .legacyGray: return .marker
        default: return self
        }
    }

    var displayName: String {
        switch self {
        case .cotton, .legacyPure, .legacyCream: return L("western.paper.cotton")
        case .parchment: return L("western.paper.parchment")
        case .tracing: return L("western.paper.tracing")
        case .watercolor: return L("western.paper.watercolor")
        case .marker, .legacyGray: return L("western.paper.marker")
        case .card: return L("western.paper.card")
        }
    }

    var paperDescription: String {
        switch self {
        case .cotton, .legacyPure, .legacyCream: return L("western.paper.desc.cotton")
        case .parchment: return L("western.paper.desc.parchment")
        case .tracing: return L("western.paper.desc.tracing")
        case .watercolor: return L("western.paper.desc.watercolor")
        case .marker, .legacyGray: return L("western.paper.desc.marker")
        case .card: return L("western.paper.desc.card")
        }
    }

    var uiColor: UIColor {
        switch self {
        case .cotton, .legacyPure: return UIColor(red: 252/255, green: 250/255, blue: 245/255, alpha: 1)
        case .legacyCream: return UIColor(red: 250/255, green: 245/255, blue: 232/255, alpha: 1)
        case .parchment: return UIColor(red: 247/255, green: 238/255, blue: 218/255, alpha: 1)
        case .tracing: return UIColor(red: 238/255, green: 242/255, blue: 244/255, alpha: 1)
        case .watercolor: return UIColor(red: 245/255, green: 242/255, blue: 233/255, alpha: 1)
        case .marker, .legacyGray: return UIColor(red: 250/255, green: 250/255, blue: 248/255, alpha: 1)
        case .card: return UIColor(red: 246/255, green: 246/255, blue: 243/255, alpha: 1)
        }
    }

    /// 对应的纸面纹理：棉浆细纹 / 羊皮斑驳 / 描图冷色 / 水彩颗粒 / 卡纸平滑。
    var grain: PaperGrain {
        switch self {
        case .cotton, .legacyPure, .legacyCream: return .cotton
        case .parchment: return .parchment
        case .tracing: return .tracing
        case .watercolor: return .watercolor
        case .marker, .legacyGray, .card: return .laid
        }
    }

    /// 吸墨强度 0...1：水彩纸洇墨明显，描图纸与卡纸几乎不洇。
    var inkAbsorption: CGFloat {
        switch self {
        case .cotton, .legacyPure, .legacyCream: return 0.38
        case .parchment: return 0.18
        case .tracing: return 0.03
        case .watercolor: return 0.62
        case .marker, .legacyGray: return 0.12
        case .card: return 0.06
        }
    }
}

/// 拉丁书法六大核心类型。rawValue 保留旧数据兼容：italic / copperplate 原样解码。
enum NibStyle: String, CaseIterable, Identifiable, Codable {
    case roman
    case uncial
    case gothic
    case italic
    case copperplate
    case modern

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .roman: return L("guide.script.roman")
        case .uncial: return L("guide.script.uncial")
        case .gothic: return L("guide.script.gothic")
        case .italic: return L("guide.script.italic")
        case .copperplate: return L("guide.script.copperplate")
        case .modern: return L("guide.script.modern")
        }
    }

    /// 紧凑卡片用的短名，避免书体选择区占用过多空间。
    var shortDisplayName: String {
        switch self {
        case .roman: return L("guide.script.roman.short")
        case .uncial: return L("guide.script.uncial.short")
        case .gothic: return L("guide.script.gothic.short")
        case .italic: return L("guide.script.italic.short")
        case .copperplate: return L("guide.script.copperplate.short")
        case .modern: return L("guide.script.modern.short")
        }
    }

    var description: String {
        switch self {
        case .roman: return L("guide.script.roman.desc")
        case .uncial: return L("guide.script.uncial.desc")
        case .gothic: return L("guide.script.gothic.desc")
        case .italic: return L("guide.script.italic.desc")
        case .copperplate: return L("guide.script.copperplate.desc")
        case .modern: return L("guide.script.modern.desc")
        }
    }

    /// 该书体的传统书写工具。Latin 不用中文毛笔，而是平尖笔/点尖笔/毛笔笔。
    var recommendedInstrument: WesternInstrument {
        switch self {
        case .copperplate: return .pointed
        case .modern: return .brush
        default: return .broadEdge
        }
    }

    var iconName: String {
        switch self {
        case .roman: return "doc.text"
        case .uncial: return "circle"
        case .gothic: return "textformat"
        case .italic: return "italic"
        case .copperplate: return "pencil.tip"
        case .modern: return "paintbrush"
        }
    }

    /// 相对基准笔宽：尖笔类更细，现代毛笔笔更粗。
    var widthFactor: CGFloat {
        switch self {
        case .roman: return 1.0
        case .uncial: return 1.05
        case .gothic: return 0.95
        case .italic: return 1.0
        case .copperplate: return 0.82
        case .modern: return 1.15
        }
    }

    /// 是否显示倾斜角滑块。
    var supportsSlant: Bool {
        self == .italic || self == .copperplate || self == .modern
    }

    var exampleText: String {
        switch self {
        case .roman: return "ABC abc 123"
        case .uncial: return "ABCD EFGH"
        case .gothic: return "abcdefghijklmn"
        case .italic: return "abcdefghijklmnopqrstuvwxyz"
        case .copperplate: return "Aa Bb Cc Dd"
        case .modern: return "hello calligraphy"
        }
    }

    /// 系统可用字体候选；找不到时由渲染器回退到系统字体。
    var exampleFontNames: [String] {
        switch self {
        case .roman: return ["Times New Roman", "Georgia"]
        case .uncial: return ["Palatino", "Georgia"]
        case .gothic: return ["Georgia-Bold", "TimesNewRomanPS-BoldMT"]
        case .italic: return ["Georgia-Italic", "Applevetica"]
        case .copperplate: return ["Snell Roundhand", "Georgia-Italic"]
        case .modern: return ["Snell Roundhand", "Georgia-Italic"]
        }
    }
}

/// Latin 书写的三类传统工具：
/// - 平尖笔（broad-edge）：罗马体、安色尔、哥特、意大利体
/// - 点尖笔（pointed pen / dip pen）：铜版体、斯宾塞体等
/// - 毛笔笔（brush pen）：现代花体 / brush lettering
/// 这里没有中文书法的「毛笔 / 软笔 / 硬笔」概念。
enum WesternInstrument: String, CaseIterable, Identifiable, Codable {
    case broadEdge
    case pointed
    case brush

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .broadEdge: return L("western.pen.broad")
        case .pointed: return L("western.pen.pointed")
        case .brush: return L("western.pen.brush")
        }
    }

    var shortDisplayName: String {
        switch self {
        case .broadEdge: return L("western.pen.broad.short")
        case .pointed: return L("western.pen.pointed.short")
        case .brush: return L("western.pen.brush.short")
        }
    }

    var iconName: String {
        switch self {
        case .broadEdge: return "pencil"
        case .pointed: return "pencil.tip"
        case .brush: return "paintbrush"
        }
    }

    var brushStyle: BrushStyle {
        switch self {
        case .broadEdge: return .italic
        case .pointed: return .copperplate
        case .brush: return .brush
        }
    }

    var baseWidth: CGFloat {
        switch self {
        case .broadEdge: return 6.0
        case .pointed: return 4.2
        case .brush: return 8.0
        }
    }
}

enum BrushStyle: String, CaseIterable, Codable {
    case fountain  // 硬笔：近等宽、圆头、压力影响很小
    case brush     // 毛笔：压力决定粗细，起收笔有锋，快速轻压带飞白
    case soft      // 软笔：压力敏感但出墨均匀，无飞白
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

/// 装裱材质：决定绫绢/卡纸/木框的配色与纹理质感。
/// 仅用于视觉合成，不影响书写层。
enum MountMaterial: String, CaseIterable, Identifiable, Codable {
    case silkGray     // 灰色绫绢
    case silkBlue     // 靛蓝绫绢
    case silkBrown    // 赭石绫绢
    case brocadeRed   // 朱红织锦
    case linen        // 麻布素裱
    case woodDark     // 深木框
    case woodNatural  // 原木框
    case gold         // 描金仿古

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .silkGray: return L("mount.silkGray")
        case .silkBlue: return L("mount.silkBlue")
        case .silkBrown: return L("mount.silkBrown")
        case .brocadeRed: return L("mount.brocadeRed")
        case .linen: return L("mount.linen")
        case .woodDark: return L("mount.woodDark")
        case .woodNatural: return L("mount.woodNatural")
        case .gold: return L("mount.gold")
        }
    }

    /// 绫绢/卡纸主色。
    var silkColor: UIColor {
        switch self {
        case .silkGray: return UIColor(red: 0.62, green: 0.64, blue: 0.65, alpha: 1)
        case .silkBlue: return UIColor(red: 0.30, green: 0.40, blue: 0.52, alpha: 1)
        case .silkBrown: return UIColor(red: 0.52, green: 0.40, blue: 0.30, alpha: 1)
        case .brocadeRed: return UIColor(red: 0.55, green: 0.18, blue: 0.16, alpha: 1)
        case .linen: return UIColor(red: 0.74, green: 0.70, blue: 0.62, alpha: 1)
        case .woodDark: return UIColor(red: 0.28, green: 0.20, blue: 0.15, alpha: 1)
        case .woodNatural: return UIColor(red: 0.62, green: 0.46, blue: 0.30, alpha: 1)
        case .gold: return UIColor(red: 0.72, green: 0.57, blue: 0.26, alpha: 1)
        }
    }

    /// 内框细金线/压边颜色。
    var accentColor: UIColor {
        switch self {
        case .gold: return UIColor(red: 0.90, green: 0.76, blue: 0.38, alpha: 1)
        case .woodDark: return UIColor(red: 0.62, green: 0.52, blue: 0.38, alpha: 1)
        default: return UIColor(red: 0.85, green: 0.80, blue: 0.68, alpha: 1)
        }
    }

    /// 是否为木框质感（木纹方向纹理）。
    var isWood: Bool {
        switch self {
        case .woodDark, .woodNatural: return true
        default: return false
        }
    }

    /// 是否为织锦（几何暗纹）。
    var isBrocade: Bool { self == .brocadeRed }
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

    var displayName: String { rawValue == 0 ? L("seal.zhuWen") : L("seal.baiWen") }
}

// MARK: - 书法字体风格

/// 可选的汉字书法字体风格。
/// 优先使用随 App 内置的开源书法字体（Info.plist 的 UIAppFonts 注册），
/// 这些字体在 iOS 真机上真实存在；系统字体只作为兜底。
/// 内置字体来自 Google Fonts，SIL OFL 1.1 授权，见 Resources/Fonts/OFL.txt。
enum CalligraphyStyle: String, CaseIterable, Identifiable, Codable {
    case kai       // 楷书
    case xing      // 行书
    case li        // 隶书
    case zhuan     // 篆书
    case cao       // 草书
    case song      // 宋体
    case hei       // 黑体
    case fangsong  // 仿宋
    case maobi     // 毛笔（粗楷）

    var id: String { rawValue }

    /// 可供用户选择的书体。maobi（毛笔）是书写工具而非书体，不出现在下拉选项中；
    /// 保留该 case 是为了兼容旧数据里的 rawValue，避免解码失败。
    static var selectableCases: [CalligraphyStyle] {
        [.kai, .xing, .li, .zhuan, .cao, .song, .hei, .fangsong]
    }

    var displayName: String {
        switch self {
        case .kai: return L("style.kai")
        case .xing: return L("style.xing")
        case .li: return L("style.li")
        case .zhuan: return L("style.zhuan")
        case .cao: return L("style.cao")
        case .song: return L("style.song")
        case .hei: return L("style.hei")
        case .fangsong: return L("style.fangsong")
        case .maobi: return L("style.maobi")
        }
    }

    /// 字体名候选（PostScript 名优先，其后是系统字体名），按顺序尝试。
    /// 内置字体的 PostScript 名与 Info.plist UIAppFonts 注册的文件对应。
    var fontNames: [String] {
        switch self {
        case .kai:      return ["MaShanZheng-Regular", "Kaiti SC", "STKaiti"]
        case .xing:     return ["ZhiMangXing-Regular", "STXingkai"]
        case .li:       return ["ZCOOLXiaoWei-Regular", "STLiTi", "Baoli SC"]
        case .zhuan:    return ["LongCang-Regular", "STKaiti"]
        case .cao:      return ["LiuJianMaoCao-Regular", "STXingkai"]
        case .song:     return ["Songti SC", "STSong", "SimSun"]
        case .hei:      return ["PingFang SC", "Heiti SC", "STHeiti"]
        case .fangsong: return ["STFangsong", "FangSong"]
        case .maobi:    return ["MaShanZheng-Regular", "STKaiti", "Kaiti SC"]
        }
    }

    /// 首次使用时从 bundle 主动注册内置字体，避免 UIAppFonts 延迟加载导致
    /// 第一次 UIFont(name:) 返回 nil。多次注册系统会自动去重，安全可重复调用。
    static func registerBundledFonts() {
        let files = ["ZhiMangXing", "MaShanZheng", "LiuJianMaoCao",
                     "LongCang", "ZCOOLXiaoWei"]
        for name in files {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf"),
                  let data = try? Data(contentsOf: url) else { continue }
            if let provider = CGDataProvider(data: data as CFData),
               let font = CGFont(provider) {
                CTFontManagerRegisterGraphicsFont(font, nil)
            }
        }
    }

    func uiFont(size: CGFloat) -> UIFont {
        for name in fontNames {
            if let font = UIFont(name: name, size: size) { return font }
        }
        // 兜底：用系统字体的字重/斜体区分，避免所有书体都变成同一个系统字体。
        // 不使用 UIFontDescriptor.SymbolicTraits.traitTight 等 SDK 间不稳定成员。
        switch self {
        case .xing, .cao: return UIFont.italicSystemFont(ofSize: size)
        case .maobi, .hei: return UIFont.systemFont(ofSize: size, weight: .bold)
        case .li, .zhuan: return UIFont.systemFont(ofSize: size, weight: .semibold)
        case .fangsong: return UIFont.systemFont(ofSize: size, weight: .light)
        case .kai, .song: return UIFont.systemFont(ofSize: size)
        }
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
