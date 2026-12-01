import Foundation
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var language: LanguageManager
    @EnvironmentObject private var settings: SettingsManager
    @EnvironmentObject private var appState: AppState
    @State private var authMessage = ""
    @State private var showAuthAlert = false

    var body: some View {
        Form {
            Section(L("settings.language")) {
                Picker(L("settings.language"), selection: $language.language) {
                    ForEach(AppLanguage.allCases) { item in
                        Text(item.displayName).tag(item)
                    }
                }
                .pickerStyle(.menu)
            }

            Section(L("settings.appearance")) {
                Picker(L("theme.title"), selection: $settings.themeColor) {
                    ForEach(AppThemeColor.allCases) { theme in
                        HStack {
                            Circle().fill(Color(uiColor: theme.uiColor)).frame(width: 14, height: 14)
                            Text(theme.displayName)
                        }
                        .tag(theme)
                    }
                }
                .pickerStyle(.menu)

                Picker(L("paper.title"), selection: $settings.paperTexture) {
                    ForEach(PaperTexture.allCases) { item in
                        Text(item.displayName).tag(item)
                    }
                }
                .pickerStyle(.menu)
            }

            Section(L("settings.write")) {
                if appState.line == .western {
                    Picker(L("western.pen.title"), selection: $settings.westernInstrument) {
                        ForEach(WesternInstrument.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    .pickerStyle(.menu)
                    Text(L("western.pen.tip"))
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    Picker(L("pen.title"), selection: $settings.instrument) {
                        ForEach(WritingInstrument.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    .pickerStyle(.menu)
                }

                Slider(value: $settings.sensitivity, in: 0.4...2.5, step: 0.1)
                Text("\(settings.sensitivity, specifier: "%.1f")×")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section(L("settings.security")) {
                Toggle(L("settings.biometrics"), isOn: $settings.biometricsEnabled)
                    .onChange(of: settings.biometricsEnabled) { newValue in
                        if newValue { requestBiometricEnable() }
                    }
                Text(L("settings.biometrics.tip"))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section(L("settings.about")) {
                NavigationLink(L("settings.guide")) {
                    LegalTextView(title: L("settings.guide"), resourceName: "guide")
                }
                NavigationLink(L("settings.privacy")) {
                    LegalTextView(title: L("settings.privacy"), resourceName: "privacy")
                }
                NavigationLink(L("settings.terms")) {
                    LegalTextView(title: L("settings.terms"), resourceName: "terms")
                }
                NavigationLink(L("settings.contact")) {
                    contactView
                }
                NavigationLink(L("settings.about")) { AboutView() }
            }
        }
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
                    .foregroundColor(.secondary)
                Text(ContactSupport.email)
                    .font(.headline)
                if let url = ContactSupport.mailtoURL() {
                    Link(L("contact.openMail"), destination: url)
                        .buttonStyle(.borderedProminent)
                }
            }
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
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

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
            VStack(alignment: .leading, spacing: 16) {
                Text(L("app.name"))
                    .font(.title)
                    .fontWeight(.semibold)

                Text(L("about.subtitle"))
                    .foregroundColor(.secondary)

                Text("\(L("about.version")) \(version)  ·  app.chirography")
                    .font(.footnote)
                    .foregroundColor(.secondary)

                Divider()

                Text(L("about.privacy"))
                    .font(.body)

                Text(L("about.strokes", StrokeOrderStore.shared.characterCount))
                    .font(.footnote)
                    .foregroundColor(.secondary)

                Text(L("about.fonts"))
                    .font(.footnote)
                    .foregroundColor(.secondary)

                DisclosureGroup(L("about.license")) {
                    Text(licenseText)
                        .font(.footnote)
                        .textSelection(.enabled)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(L("settings.about"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
