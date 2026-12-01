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

    /// 用户是否手动选择过产品线。未手动选择时，产品线跟随语言变化。
    private var lineExplicitlySet: Bool

    private init() {
        let defaults = UserDefaults.standard
        let raw = defaults.string(forKey: "chirography.line") ?? ""
        let explicit = defaults.bool(forKey: "chirography.line.explicit")
        if let stored = ProductLine(rawValue: raw) {
            // 旧版本没有 explicit 标记，但已有选择记录，一律视为用户显式选择。
            self.line = stored
            self.lineExplicitlySet = explicit || !raw.isEmpty
        } else {
            // 首次启动：按语言决定中文书法 / Latin 书法。
            self.line = LanguageManager.shared.preferredLine
            self.lineExplicitlySet = false
        }
    }

    /// 用户手动切换产品线：此后语言变化不再自动覆盖。
    func selectLine(_ line: ProductLine) {
        self.line = line
        self.lineExplicitlySet = true
        UserDefaults.standard.set(true, forKey: "chirography.line.explicit")
    }

    /// 语言变化时调用；仅在用户从未手动选过产品线时自动跟随语言。
    func applyLanguagePreferenceIfNeeded() {
        guard !lineExplicitlySet else { return }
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

    @Published var paperTexture: PaperTexture {
        didSet { UserDefaults.standard.set(paperTexture.rawValue, forKey: "chirography.texture") }
    }

    @Published var themeColor: AppThemeColor {
        didSet { UserDefaults.standard.set(themeColor.rawValue, forKey: "chirography.theme") }
    }

    @Published var biometricsEnabled: Bool {
        didSet { UserDefaults.standard.set(biometricsEnabled, forKey: "chirography.biometrics") }
    }

    @Published var instrument: WritingInstrument {
        didSet { UserDefaults.standard.set(instrument.rawValue, forKey: "chirography.instrument") }
    }

    private init() {
        let d = UserDefaults.standard
        self.paperSize = PaperSize(rawValue: d.string(forKey: "chirography.paper") ?? "") ?? .a4
        self.exportFormat = ExportFormat(rawValue: d.string(forKey: "chirography.export") ?? "") ?? .png
        let stored = d.double(forKey: "chirography.sensitivity")
        self.sensitivity = d.object(forKey: "chirography.sensitivity") == nil ? 1.0 : stored
        self.paperTexture = PaperTexture(rawValue: d.string(forKey: "chirography.texture") ?? "") ?? .rice
        self.themeColor = AppThemeColor(rawValue: d.string(forKey: "chirography.theme") ?? "") ?? .cinnabar
        self.biometricsEnabled = d.object(forKey: "chirography.biometrics") == nil
            ? false : d.bool(forKey: "chirography.biometrics")
        self.instrument = WritingInstrument(rawValue: d.string(forKey: "chirography.instrument") ?? "")
            ?? .brush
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
    var sealText: String = ""
    var sealX: CGFloat = 0.22
    var sealY: CGFloat = 0.84
    var sealStyle: SealStyle = .zhuWen

    var westernNib: NibStyle = .italic
    var westernPaper: WesternPaper = .pure
    var westernFrame: WesternFrame = .thin
    var westernExportSize: ExportCanvasSize = .original
    var westernKeepGuides: Bool = false
    var westernShowGuides: Bool = true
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
            self.snapshot = decoded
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
