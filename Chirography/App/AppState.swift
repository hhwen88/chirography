import Foundation
import SwiftUI

enum ProductLine: String, CaseIterable, Identifiable {
    case chinese
    case western

    var id: String { rawValue }
}

/// 书写工具：硬笔 / 毛笔 / 软笔。
/// 只影响笔迹手感，不改变纸面与导出尺寸。
enum WritingInstrument: String, CaseIterable, Identifiable, Codable {
    case fountain
    case brush
    case soft

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .fountain: return L("pen.fountain")
        case .brush: return L("pen.brush")
        case .soft: return L("pen.soft")
        }
    }

    var iconName: String {
        switch self {
        case .fountain: return "pencil"
        case .brush: return "paintbrush"
        case .soft: return "pencil.tip"
        }
    }

    var brushStyle: BrushStyle {
        switch self {
        case .fountain: return .fountain
        case .brush: return .brush
        case .soft: return .soft
        }
    }

    /// 归一化基准笔宽（导出时按画布尺寸缩放）。
    var baseWidth: CGFloat {
        switch self {
        case .fountain: return 3.4
        case .brush: return 12
        case .soft: return 7.5
        }
    }
}

final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var line: ProductLine {
        didSet {
            UserDefaults.standard.set(line.rawValue, forKey: "chirography.line")
        }
    }

    private init() {
        let defaults = UserDefaults.standard
        let raw = defaults.string(forKey: "chirography.line") ?? ""
        // 只有新版本里用户真正手动点过切换菜单才保留；否则一律按语言归位，
        // 避免旧版本遗留的「英文界面 + 汉字书法」中英混杂状态。
        if defaults.bool(forKey: "chirography.line.manual.v2"),
           let stored = ProductLine(rawValue: raw) {
            self.line = stored
        } else {
            self.line = LanguageManager.shared.preferredLine
        }
    }

    /// 用户手动切换产品线；切换语言时仍会按语言重新归位。
    func selectLine(_ line: ProductLine) {
        self.line = line
        UserDefaults.standard.set(true, forKey: "chirography.line.manual.v2")
    }

    /// 语言变化时调用：英文一律 Latin，中文一律汉字书法。
    /// 用户仍可手动切换产品线，但下次切换语言会重新按语言归位，避免出现中英混杂界面。
    func applyLanguagePreferenceIfNeeded() {
        let preferred = LanguageManager.shared.preferredLine
        if line != preferred { line = preferred }
    }
}

enum PaperSize: String, CaseIterable, Identifiable, Codable {
    case a4
    case letter

    var id: String { rawValue }

    var displayName: String { L(rawValue == "a4" ? "size.a4" : "size.letter") }

    var pointSize: CGSize {
        switch self {
        case .a4: return CGSize(width: 595.28, height: 841.89)
        case .letter: return CGSize(width: 612, height: 792)
        }
    }
}

enum ExportFormat: String, CaseIterable, Identifiable {
    case png
    case pdf

    var id: String { rawValue }
}

final class SettingsManager: ObservableObject {
    static let shared = SettingsManager()

    @Published var paperSize: PaperSize {
        didSet { UserDefaults.standard.set(paperSize.rawValue, forKey: "chirography.paper") }
    }

    @Published var exportFormat: ExportFormat {
        didSet { UserDefaults.standard.set(exportFormat.rawValue, forKey: "chirography.export") }
    }

    @Published var sensitivity: Double {
        didSet { UserDefaults.standard.set(sensitivity, forKey: "chirography.sensitivity") }
    }

    /// 笔迹粗细倍率：作用于所有书写笔具的基准笔宽，用户在临摹/创作界面的笔具菜单里直接调。
    /// 0.6× 细笔小字，1.6× 粗笔大字；默认 1.0 保持原有手感。
    @Published var strokeWidthScale: Double {
        didSet { UserDefaults.standard.set(strokeWidthScale, forKey: "chirography.stroke.width") }
    }

    /// 汉字书法纸张：生宣/熟宣/半生熟宣/毛边纸/元书纸/高丽纸/卡纸/深色纸。
    @Published var chinesePaper: ChinesePaper {
        didSet {
            UserDefaults.standard.set(chinesePaper.rawValue, forKey: "chirography.chinese.paper")
            UserDefaults.standard.set(chinesePaper.texture.rawValue, forKey: "chirography.texture")
        }
    }

    /// 兼容渲染层的通用色板；由 chinesePaper 推导，不再单独存储。
    var paperTexture: PaperTexture { chinesePaper.texture }

    @Published var themeColor: AppThemeColor {
        didSet { UserDefaults.standard.set(themeColor.rawValue, forKey: "chirography.theme") }
    }

    @Published var biometricsEnabled: Bool {
        didSet { UserDefaults.standard.set(biometricsEnabled, forKey: "chirography.biometrics") }
    }

    @Published var instrument: WritingInstrument {
        didSet { UserDefaults.standard.set(instrument.rawValue, forKey: "chirography.instrument") }
    }

    /// Latin 专用笔具：平尖笔 / 点尖笔 / 毛笔笔，不复用中文书法的硬笔/毛笔/软笔。
    @Published var westernInstrument: WesternInstrument {
        didSet { UserDefaults.standard.set(westernInstrument.rawValue, forKey: "chirography.western.instrument") }
    }

    /// 创作画布铺满方式：默认铺满屏幕；用户可在设置里切回「保持比例」或「随方向自适应」。
    @Published var canvasFillMode: CanvasFillMode {
        didSet { UserDefaults.standard.set(canvasFillMode.rawValue, forKey: "chirography.canvas.fill") }
    }

    private init() {
        let d = UserDefaults.standard
        self.paperSize = PaperSize(rawValue: d.string(forKey: "chirography.paper") ?? "") ?? .a4
        self.exportFormat = ExportFormat(rawValue: d.string(forKey: "chirography.export") ?? "") ?? .png
        let stored = d.double(forKey: "chirography.sensitivity")
        self.sensitivity = d.object(forKey: "chirography.sensitivity") == nil ? 1.0 : stored
        let storedWidth = d.double(forKey: "chirography.stroke.width")
        self.strokeWidthScale = d.object(forKey: "chirography.stroke.width") == nil
            ? 1.0 : min(1.8, max(0.6, storedWidth))
        let legacyTexture = PaperTexture(rawValue: d.string(forKey: "chirography.texture") ?? "") ?? .rice
        if let raw = d.string(forKey: "chirography.chinese.paper"),
           let stored = ChinesePaper(rawValue: raw) {
            self.chinesePaper = stored.normalized
        } else {
            self.chinesePaper = ChinesePaper(legacyTexture)
        }
        self.themeColor = AppThemeColor(rawValue: d.string(forKey: "chirography.theme") ?? "") ?? .cinnabar
        self.biometricsEnabled = d.object(forKey: "chirography.biometrics") == nil
            ? false : d.bool(forKey: "chirography.biometrics")
        self.instrument = WritingInstrument(rawValue: d.string(forKey: "chirography.instrument") ?? "")
            ?? .brush
        self.westernInstrument = WesternInstrument(rawValue: d.string(forKey: "chirography.western.instrument") ?? "")
            ?? .broadEdge
        self.canvasFillMode = CanvasFillMode(rawValue: d.string(forKey: "chirography.canvas.fill") ?? "") ?? .fill
    }
}

/// 用户最近一次的可编辑状态。全部本地持久化，不上传。
/// 使用单一 Codable 快照，避免逐字段 UserDefaults 读写造成状态漂移。
struct SessionSnapshot: Codable {
    var copyText: String = CopybookConfiguration.default.text
    var copyGrid: GridStyle = .tian
    var copyCols: Int = 5
    var copyTraceAlpha: Double = 0.28
    var copyStyle: CalligraphyStyle = .kai

    var strokeCharacter: String = "永"

    var traceStyle: CalligraphyStyle = .kai
    var traceGrid: GridStyle = .tian
    var traceAlpha: Double = 0.28

    var chineseInk: InkColor = .black
    var chineseFrame: ChineseFrame = .none
    var mountMaterial: MountMaterial = .silkGray
    var signature: String = ""
    var signatureVertical: Bool = true
    var signatureX: CGFloat = 0.18
    var signatureY: CGFloat = 0.72
    /// 落款缩放倍率。用可选值兼容旧快照：旧数据缺字段时解码为 nil，按 1.0 处理，
    /// 避免新增字段让整个 SessionSnapshot 解码失败、用户设置全部丢失。
    var signatureScale: CGFloat? = nil
    var sealText: String = ""
    var sealX: CGFloat = 0.22
    var sealY: CGFloat = 0.84
    /// 印章缩放倍率，同样兼容旧快照。
    var sealScale: CGFloat? = nil
    var sealStyle: SealStyle = .zhuWen

    var westernNib: NibStyle = .italic
    var westernPaper: WesternPaper = .cotton
    var westernFrame: WesternFrame = .thin
    var westernExportSize: ExportCanvasSize = .original
    var westernKeepGuides: Bool = false
    var westernShowGuides: Bool = true

    /// 旧快照里的 pure / cream / gray 自动归位到专业纸种。
    func normalizedForCurrentSchema() -> SessionSnapshot {
        var copy = self
        copy.westernPaper = westernPaper.normalized
        return copy
    }
}

final class SessionState: ObservableObject {
    static let shared = SessionState()

    private let storeKey = "chirography.session.v1"
    @Published var snapshot: SessionSnapshot {
        didSet { persist() }
    }

    private init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: "chirography.session.v1"),
           let decoded = try? JSONDecoder().decode(SessionSnapshot.self, from: data) {
            self.snapshot = decoded.normalizedForCurrentSchema()
        } else {
            self.snapshot = SessionSnapshot()
        }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(data, forKey: storeKey)
    }
}

struct AppTheme {
    static let chineseBackground = Color(uiColor: UIColor(red: 250/255, green: 247/255, blue: 242/255, alpha: 1))
    static let chineseAccent = Color(uiColor: UIColor(red: 196/255, green: 75/255, blue: 60/255, alpha: 1))
    static let westernBackground = Color.white
    static let westernAccent = Color(uiColor: UIColor(red: 44/255, green: 62/255, blue: 80/255, alpha: 1))

    static func background(for line: ProductLine) -> Color {
        line == .chinese ? chineseBackground : westernBackground
    }

    static func accent(for line: ProductLine) -> Color {
        line == .chinese ? chineseAccent : westernAccent
    }
}
