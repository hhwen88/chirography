import Foundation
import SwiftUI

private func appVersion() -> String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
}

private func settingsFooter(_ text: String) -> some View {
    Text(text)
        .font(.footnote)
        .foregroundColor(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 2)
}

private var settingsDivider: some View {
    Divider()
        .padding(.leading, 52)
        .padding(.vertical, 4)
}

@ViewBuilder
private func settingsRow<Accessory: View>(
    icon: String,
    color: Color,
    title: String,
    subtitle: String? = nil,
    @ViewBuilder accessory: () -> Accessory
) -> some View {
    HStack(spacing: 12) {
        Image(systemName: icon)
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(color)
            .frame(width: 26, alignment: .center)

        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.body)
                .foregroundColor(.primary)
            if let subtitle = subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

        Spacer(minLength: 8)
        accessory()
    }
    .padding(.vertical, 10)
    .padding(.horizontal, 10)
    .contentShape(Rectangle())
}

@ViewBuilder
private func settingsNavigationRow<Destination: View>(
    title: String,
    icon: String,
    color: Color,
    @ViewBuilder destination: () -> Destination
) -> some View {
    NavigationLink {
        destination()
    } label: {
        settingsRow(icon: icon, color: color, title: title) {
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
        }
    }
    .buttonStyle(.plain)
}

private struct SettingsCard<Content: View>: View {
    let title: String
    let systemImage: String
    let accent: Color
    let content: Content

    init(title: String, systemImage: String, accent: Color,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.accent = accent
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(accent)
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(.secondary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 6)

            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: UIColor.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color(uiColor: UIColor.separator).opacity(0.25), lineWidth: 0.5)
        )
        .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
    }
}

struct SettingsView: View {
    @EnvironmentObject private var language: LanguageManager
    @EnvironmentObject private var settings: SettingsManager
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var session: SessionState
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var authMessage = ""
    @State private var showAuthAlert = false

    private var accent: Color { Color(uiColor: settings.themeColor.uiColor) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                brandCard

                if sizeClass == .regular {
                    // iPad 宽屏：偏好/书写 与 隐私/法律分成左右两列，减少纵向滚动。
                    HStack(alignment: .top, spacing: 18) {
                        VStack(alignment: .leading, spacing: 18) {
                            generalCard
                            writingCard
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        VStack(alignment: .leading, spacing: 18) {
                            securityCard
                            legalCard
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 18) {
                        generalCard
                        writingCard
                        securityCard
                        legalCard
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 36)
        }
        .background(Color(uiColor: UIColor.systemGroupedBackground))
        .navigationTitle("")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) { LineSwitchMenu() }
        }
        .alert(L("settings.security"), isPresented: $showAuthAlert) {
            Button(L("common.done"), role: .cancel) {}
        } message: {
            Text(authMessage)
        }
    }

    // MARK: - 设置分组卡片（宽屏分栏与窄屏单列共用）

    private var generalCard: some View {
        SettingsCard(title: L("settings.section.general"),
                     systemImage: "gearshape",
                     accent: accent) {
            languageMenu
            settingsDivider
            themeMenu
            settingsDivider
            paperMenu
            settingsFooter(L("settings.general.tip"))
        }
    }

    private var writingCard: some View {
        SettingsCard(title: L("settings.section.writing"),
                     systemImage: "pencil.tip",
                     accent: accent) {
            instrumentMenu
            settingsDivider
            strokeWidthControl
            settingsDivider
            sensitivityControl
            settingsDivider
            canvasFillMenu
            settingsFooter(L("settings.writing.tip"))
        }
    }

    private var securityCard: some View {
        SettingsCard(title: L("settings.section.security"),
                     systemImage: "lock",
                     accent: accent) {
            biometricRow
            settingsFooter(L("settings.biometrics.tip"))
        }
    }

    private var legalCard: some View {
        SettingsCard(title: L("settings.section.legal"),
                     systemImage: "info.circle",
                     accent: accent) {
            settingsNavigationRow(title: L("settings.guide"),
                                  icon: "book.closed",
                                  color: .blue) {
                LegalTextView(title: L("settings.guide"), resourceName: "guide")
            }
            settingsDivider
            settingsNavigationRow(title: L("settings.privacy"),
                                  icon: "hand.raised",
                                  color: .teal) {
                LegalTextView(title: L("settings.privacy"), resourceName: "privacy")
            }
            settingsDivider
            settingsNavigationRow(title: L("settings.terms"),
                                  icon: "doc.text",
                                  color: .indigo) {
                LegalTextView(title: L("settings.terms"), resourceName: "terms")
            }
            settingsDivider
            settingsNavigationRow(title: L("settings.contact"),
                                  icon: "envelope",
                                  color: .orange) {
                contactView
            }
            settingsDivider
            settingsNavigationRow(title: L("settings.about"),
                                  icon: "info.circle",
                                  color: .purple) {
                AboutView()
            }
            settingsFooter(L("settings.legal.tip"))
        }
    }

    private var brandCard: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [accent, accent.opacity(0.65)],
                                         startPoint: .topLeading,
                                         endPoint: .bottomTrailing))
                Text("墨")
                    .font(.system(size: 30, weight: .semibold, design: .serif))
                    .foregroundColor(.white)
            }
            .frame(width: 58, height: 58)
            .shadow(color: accent.opacity(0.24), radius: 8, x: 0, y: 3)

            VStack(alignment: .leading, spacing: 4) {
                Text(L("app.name"))
                    .font(.title3.weight(.semibold))
                    .foregroundColor(.primary)
                Text(L("about.subtitle"))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Text("\(L("about.version")) \(appVersion())")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: UIColor.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color(uiColor: UIColor.separator).opacity(0.25), lineWidth: 0.5)
        )
        .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
    }

    private var languageMenu: some View {
        Menu {
            ForEach(AppLanguage.allCases) { item in
                Button {
                    language.language = item
                } label: {
                    HStack {
                        Text(item.displayName)
                        if item == language.language {
                            Spacer(minLength: 12)
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            settingsRow(icon: "globe", color: .blue, title: L("settings.language")) {
                HStack(spacing: 4) {
                    Text(language.language.displayName)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var themeMenu: some View {
        Menu {
            ForEach(AppThemeColor.allCases) { theme in
                Button {
                    settings.themeColor = theme
                } label: {
                    HStack {
                        Circle()
                            .fill(Color(uiColor: theme.uiColor))
                            .frame(width: 12, height: 12)
                        Text(theme.displayName)
                        if theme == settings.themeColor {
                            Spacer(minLength: 12)
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            settingsRow(icon: "paintbrush", color: accent, title: L("settings.appearance")) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(accent)
                        .frame(width: 12, height: 12)
                    Text(settings.themeColor.displayName)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var paperMenu: some View {
        if appState.line == .western {
            westernPaperMenu
        } else {
            chinesePaperMenu
        }
    }

    private var chinesePaperMenu: some View {
        Menu {
            ForEach(ChinesePaper.allCases) { item in
                Button {
                    settings.chinesePaper = item
                } label: {
                    HStack {
                        Text(item.displayName)
                        if item == settings.chinesePaper {
                            Spacer(minLength: 12)
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            settingsRow(icon: "doc.text", color: .brown,
                        title: L("chinese.paper.title"),
                        subtitle: settings.chinesePaper.paperDescription) {
                HStack(spacing: 4) {
                    Text(settings.chinesePaper.displayName)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var westernPaperMenu: some View {
        Menu {
            ForEach(WesternPaper.allCases) { item in
                Button {
                    session.snapshot.westernPaper = item
                } label: {
                    HStack {
                        Text(item.displayName)
                        if item == session.snapshot.westernPaper {
                            Spacer(minLength: 12)
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            settingsRow(icon: "doc.text", color: .brown,
                        title: L("western.paper.title"),
                        subtitle: session.snapshot.westernPaper.paperDescription) {
                HStack(spacing: 4) {
                    Text(session.snapshot.westernPaper.displayName)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var instrumentMenu: some View {
        if appState.line == .western {
            Menu {
                ForEach(WesternInstrument.allCases) { item in
                    Button {
                        settings.westernInstrument = item
                    } label: {
                        HStack {
                            Text(item.displayName)
                            if item == settings.westernInstrument {
                                Spacer(minLength: 12)
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                settingsRow(icon: "pencil.tip", color: accent,
                            title: L("western.pen.title"),
                            subtitle: L("western.pen.tip")) {
                    HStack(spacing: 4) {
                        Text(settings.westernInstrument.displayName)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .buttonStyle(.plain)
        } else {
            Menu {
                ForEach(WritingInstrument.allCases) { item in
                    Button {
                        settings.instrument = item
                    } label: {
                        HStack {
                            Text(item.displayName)
                            if item == settings.instrument {
                                Spacer(minLength: 12)
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                settingsRow(icon: "pencil.tip", color: accent, title: L("settings.write")) {
                    HStack(spacing: 4) {
                        Text(settings.instrument.displayName)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var strokeWidthControl: some View {
        VStack(spacing: 6) {
            settingsRow(icon: "lineweight", color: .indigo,
                        title: L("pen.width")) {
                Text("\(settings.strokeWidthScale, specifier: "%.1f")×")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundColor(accent)
            }
            HStack(spacing: 10) {
                Image(systemName: "minus")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                Slider(value: $settings.strokeWidthScale, in: 0.6...1.8, step: 0.2)
                    .tint(accent)
                Image(systemName: "plus")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 4)
        }
    }

    private var sensitivityControl: some View {
        VStack(spacing: 6) {
            settingsRow(icon: "waveform.path.ecg", color: .teal,
                        title: L("settings.sensitivity")) {
                Text("\(settings.sensitivity, specifier: "%.1f")×")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundColor(accent)
            }
            HStack(spacing: 10) {
                Image(systemName: "minus")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                Slider(value: $settings.sensitivity, in: 0.4...2.5, step: 0.1)
                    .tint(accent)
                Image(systemName: "plus")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 4)
        }
    }

    /// 画布铺满方式：铺满屏幕 / 保持比例 / 随方向自适应。
    /// 用 Menu 承载三档，副标题给出当前档位的取舍说明，避免再增加一行说明文字。
    private var canvasFillMenu: some View {
        Menu {
            ForEach(CanvasFillMode.allCases) { mode in
                Button {
                    settings.canvasFillMode = mode
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(mode.displayName)
                            Text(mode.hint)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        if mode == settings.canvasFillMode {
                            Spacer(minLength: 8)
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            settingsRow(icon: "rectangle.expand.vertical",
                        color: accent,
                        title: L("settings.canvasFill"),
                        subtitle: settings.canvasFillMode.hint) {
                HStack(spacing: 4) {
                    Text(settings.canvasFillMode.displayName)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var biometricRow: some View {
        settingsRow(icon: "faceid", color: .green, title: L("settings.biometrics")) {
            Toggle("", isOn: $settings.biometricsEnabled)
                .labelsHidden()
                .tint(accent)
        }
        .onChange(of: settings.biometricsEnabled) { newValue in
            if newValue { requestBiometricEnable() }
        }
    }

    @ViewBuilder
    private var contactView: some View {
        if ContactSupport.canSend() {
            ContactMailView(recipient: ContactSupport.email,
                            subject: L("contact.subject"),
                            body: ContactSupport.defaultBody())
            .navigationTitle(L("settings.contact"))
            .navigationBarTitleDisplayMode(.inline)
        } else {
            VStack(spacing: 16) {
                Image(systemName: "envelope.circle")
                    .font(.system(size: 44))
                    .foregroundColor(accent)
                Text(ContactSupport.email)
                    .font(.headline)
                if let url = ContactSupport.mailtoURL() {
                    Link(L("contact.openMail"), destination: url)
                        .buttonStyle(.borderedProminent)
                        .tint(accent)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(28)
            .background(Color(uiColor: UIColor.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding()
            .navigationTitle(L("settings.contact"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func requestBiometricEnable() {
        Task { @MainActor in
            let ok = await BiometricAuth.authenticate(reason: L("auth.reason.enable"))
            if !ok {
                settings.biometricsEnabled = false
                authMessage = L("auth.failed")
            } else {
                authMessage = L("auth.enabled")
            }
            showAuthAlert = true
        }
    }
}

struct AboutView: View {
    @EnvironmentObject private var settings: SettingsManager

    private var accent: Color { Color(uiColor: settings.themeColor.uiColor) }

    private var licenseText: String {
        let candidates = [
            Bundle.main.url(forResource: "ARPHICPL", withExtension: "TXT", subdirectory: "StrokeData"),
            Bundle.main.url(forResource: "ARPHICPL", withExtension: "TXT", subdirectory: "Resources/StrokeData"),
            Bundle.main.url(forResource: "ARPHICPL", withExtension: "TXT")
        ].compactMap { $0 }
        for url in candidates {
            if let text = try? String(contentsOf: url, encoding: .utf8) { return text }
        }
        return "Arphic Public License"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SettingsCard(title: L("settings.about"),
                             systemImage: "info.circle",
                             accent: accent) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L("app.name"))
                            .font(.title3.weight(.semibold))
                        Text(L("about.subtitle"))
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        Text("\(L("about.version")) \(appVersion())  ·  app.chirography")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }

                SettingsCard(title: L("settings.privacy"),
                             systemImage: "hand.raised",
                             accent: accent) {
                    Text(L("about.privacy"))
                        .font(.body)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                    settingsDivider
                    Text(L("about.strokes", StrokeOrderStore.shared.characterCount))
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 6)
                    Text(L("about.fonts"))
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 10)
                }

                SettingsCard(title: L("about.license"),
                             systemImage: "doc.text",
                             accent: accent) {
                    DisclosureGroup(L("about.license")) {
                        Text(licenseText)
                            .font(.caption)
                            .textSelection(.enabled)
                            .padding(.top, 6)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 36)
        }
        .background(Color(uiColor: UIColor.systemGroupedBackground))
        .navigationTitle(L("settings.about"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
