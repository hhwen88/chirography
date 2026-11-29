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
        case .system: return "System"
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

    func localized(_ key: String) -> String {
        let preferred = language.bundle ?? Bundle.main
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
