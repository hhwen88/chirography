import Foundation
import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case zhHans
    case zhHant
    case english

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return L("settings.language.system")
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        case .english: return "English"
        }
    }

    private var lprojName: String? {
        switch self {
        case .system: return nil
        case .zhHans: return "zh-Hans"
        case .zhHant: return "zh-Hant"
        case .english: return "en"
        }
    }

    var bundle: Bundle? {
        guard let name = lprojName,
              let path = Bundle.main.path(forResource: name, ofType: "lproj") else { return nil }
        return Bundle(path: path)
    }
}

final class LanguageManager: ObservableObject {
    static let shared = LanguageManager()

    @Published var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: "chirography.language")
        }
    }

    init() {
        let raw = UserDefaults.standard.string(forKey: "chirography.language") ?? ""
        self.language = AppLanguage(rawValue: raw) ?? .system
    }

    /// 真正生效的语言是否为中文：显式中文一律中文，显式英文一律英文，
    /// 跟随系统时以系统首选语言列表首个中文/非中文为准。
    var effectiveLanguageIsChinese: Bool {
        switch language {
        case .zhHans, .zhHant:
            return true
        case .english:
            return false
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? ""
            return preferred.hasPrefix("zh")
        }
    }

    /// 语言对应的默认产品线：中文 → 汉字书法，英文 → Latin 书法。
    var preferredLine: ProductLine {
        effectiveLanguageIsChinese ? .chinese : .western
    }

    /// 真正用于取字符串的 lproj 名称。跟随系统时必须显式解析，
    /// 否则会退回主包（开发语言为简体中文），导致英文系统仍显示中文。
    private var effectiveLprojName: String {
        switch language {
        case .zhHans: return "zh-Hans"
        case .zhHant: return "zh-Hant"
        case .english: return "en"
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? ""
            guard preferred.hasPrefix("zh") else { return "en" }
            let traditional = preferred.contains("hant") || preferred.contains("tw")
                || preferred.contains("hk") || preferred.contains("mo")
            return traditional ? "zh-Hant" : "zh-Hans"
        }
    }

    private var effectiveBundle: Bundle {
        let name = effectiveLprojName
        if let path = Bundle.main.path(forResource: name, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle
        }
        return Bundle.main
    }

    func localized(_ key: String) -> String {
        let preferred = effectiveBundle
        let value = NSLocalizedString(key, bundle: preferred, comment: "")
        if value != key { return value }
        return NSLocalizedString(key, bundle: Bundle.main, comment: "")
    }
}

/// 全局本地化快捷函数。首次使用时自动绑定 LanguageManager.shared。
func L(_ key: String) -> String {
    LanguageManager.shared.localized(key)
}

func L(_ key: String, _ arguments: CVarArg...) -> String {
    String(format: L(key), arguments: arguments)
}
