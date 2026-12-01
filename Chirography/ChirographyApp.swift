import Foundation
import SwiftUI

@main
struct ChirographyApp: App {
    @StateObject private var appState: AppState = .shared
    @StateObject private var language: LanguageManager = .shared
    @StateObject private var settings: SettingsManager = .shared
    @StateObject private var session: SessionState = .shared
    @State private var unlocked = false
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // 主动注册内置书法字体，保证字帖/临摹的描红字形立即生效。
        CalligraphyStyle.registerBundledFonts()
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView()
                    .environmentObject(appState)
                    .environmentObject(language)
                    .environmentObject(settings)
                    .environmentObject(session)
                    .onChange(of: language.language) { _ in
                        // 用户未手动选过产品线时，语言切换自动决定中文 / Latin 界面。
                        appState.applyLanguagePreferenceIfNeeded()
                    }

                if settings.biometricsEnabled && !unlocked {
                    LockView {
                        unlocked = true
                    }
                    .environmentObject(language)
                }
            }
            .onAppear {
                if !settings.biometricsEnabled { unlocked = true }
            }
            .onChange(of: scenePhase) { phase in
                if phase == .background {
                    if settings.biometricsEnabled { unlocked = false }
                }
            }
        }
    }
}

/// 应用锁屏：进入后台后再次打开需生物识别解锁。
private struct LockView: View {
    let onUnlock: () -> Void
    @EnvironmentObject private var language: LanguageManager

    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground).ignoresSafeArea()
            VStack(spacing: 20) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 56))
                    .foregroundColor(.accentColor)
                Text(L("app.name"))
                    .font(.title)
                    .fontWeight(.semibold)
                Text(L("auth.lock.tip"))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Button {
                    Task { @MainActor in
                        let ok = await BiometricAuth.authenticate(reason: L("auth.reason.unlock"))
                        if ok { onUnlock() }
                    }
                } label: {
                    Label(L("auth.unlock"), systemImage: "faceid")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal, 40)
            }
        }
    }
}
