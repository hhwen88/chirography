import Foundation
import SwiftUI

@main
struct ChirographyApp: App {
    @StateObject private var appState: AppState = .shared
    @StateObject private var language: LanguageManager = .shared
    @StateObject private var settings: SettingsManager = .shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
                .environmentObject(language)
                .environmentObject(settings)
        }
    }
}
