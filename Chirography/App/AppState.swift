import Foundation
import SwiftUI

enum ProductLine: String, CaseIterable, Identifiable {
    case chinese
    case western

    var id: String { rawValue }
}

final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var line: ProductLine {
        didSet {
            UserDefaults.standard.set(line.rawValue, forKey: "chirography.line")
        }
    }

    private init() {
        let raw = UserDefaults.standard.string(forKey: "chirography.line") ?? ""
        self.line = ProductLine(rawValue: raw) ?? .chinese
    }
}

enum PaperSize: String, CaseIterable, Identifiable {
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
