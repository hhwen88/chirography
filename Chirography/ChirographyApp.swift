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
    // openWindow 在 App 环境中可用于 Scene 的 commands 闭包（iOS 16+ 多窗口标准写法）。
    @Environment(\.openWindow) private var openWindow

    init() {
        // 主动注册内置书法字体，保证字帖/临摹的描红字形立即生效。
        CalligraphyStyle.registerBundledFonts()
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                // 语言变化时重建整棵视图树：大量视图只调用全局 L() 而不观察
                // LanguageManager，单靠 @EnvironmentObject 无法让它们刷新。
                // 这里显式改变 identity，确保所有导航标题、Tab、设置与作品集
                // 立即按新语言重新渲染。
                RootView()
                    .id(language.language)
                    .environmentObject(appState)
                    .environmentObject(language)
                    .environmentObject(settings)
                    .environmentObject(session)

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
            // 放在 ZStack 上：RootView 因语言变化被重建时，这个 onChange 仍然保留，
            // 能可靠地把产品线按语言归位（英文 → Latin，中文 → 汉字书法）。
            .onChange(of: language.language) { _ in
                appState.applyLanguagePreferenceIfNeeded()
            }
            .onChange(of: scenePhase) { phase in
                if phase == .background {
                    if settings.biometricsEnabled { unlocked = false }
                }
            }
        }
        // iPadOS 外接键盘 / 菜单命令：新建独立书写窗口、快速切换产品线。
        .commands {
            CommandMenu(L("menu.window")) {
                Button {
                    openWindow(id: "chirography.writer")
                } label: {
                    Label(L("menu.newWindow"), systemImage: "rectangle.on.rectangle")
                }
                .keyboardShortcut("n", modifiers: .command)
            }
            CommandMenu(L("menu.switchLine")) {
                ForEach(ProductLine.allCases) { line in
                    Button {
                        appState.selectLine(line)
                    } label: {
                        lineMenuLabel(for: line)
                    }
                    .keyboardShortcut(line == .chinese ? "1" : "2", modifiers: .command)
                }
            }
        }
        // 独立书写窗口：iPadOS 上可同时打开多个，各自保留当前创作页。
        // 与主窗口共享 AppState / Settings / Session 单例，纸笔参数一致。
        WindowGroup(id: "chirography.writer") {
            NavigationStack {
                WriterWindowView()
            }
            .id(language.language)
            .tint(Color(uiColor: settings.themeColor.uiColor))
            .environmentObject(appState)
            .environmentObject(language)
            .environmentObject(settings)
            .environmentObject(session)
        }
    }

    /// 把产品线菜单项标题/图标拆到局部变量，避免 commands 里出现
    /// 与 RootView 侧边栏相同的三元 Label 类型检查超时。
    private func lineMenuLabel(for line: ProductLine) -> some View {
        let title: String = line == .chinese ? L("line.chinese") : L("line.western")
        let iconName: String = appState.line == line ? "checkmark" : "circle"
        return Label(title, systemImage: iconName)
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

/// 独立书写窗口的内容：直接落到当前产品线的创作页。
/// 用 NavigationStack 包裹，创作页的导航标题与工具栏才能正常显示。
private struct WriterWindowView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        Group {
            if appState.line == .chinese {
                ChineseCreationView()
            } else {
                WesternCreationView()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
