import Foundation
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var language: LanguageManager
    @EnvironmentObject private var settings: SettingsManager

    var body: some View {
        Form {
            Section(L("settings.language")) {
                Picker(L("settings.language"), selection: $language.language) {
                    ForEach(AppLanguage.allCases) { item in
                        Text(item.displayName).tag(item)
                    }
                }
                .pickerStyle(.inline)
            }

            Section(L("settings.paper")) {
                Picker(L("settings.paper"), selection: $settings.paperSize) {
                    ForEach(PaperSize.allCases) { paper in
                        Text(paper.displayName).tag(paper)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section(L("settings.format")) {
                Picker(L("settings.format"), selection: $settings.exportFormat) {
                    Text(L("common.png")).tag(ExportFormat.png)
                    Text(L("common.pdf")).tag(ExportFormat.pdf)
                }
                .pickerStyle(.segmented)
            }

            Section(L("settings.sensitivity")) {
                Slider(value: $settings.sensitivity, in: 0.4...2.5, step: 0.1)
                Text("\(settings.sensitivity, specifier: "%.1f")×")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                NavigationLink(L("settings.about")) { AboutView() }
            }
        }
        .navigationTitle(L("tab.settings"))
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) { LineSwitchMenu() }
        }
    }
}

struct AboutView: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

    private var licenseText: String {
        let urls = [
            Bundle.main.url(forResource: "ARPHICPL", withExtension: "TXT", subdirectory: "StrokeData"),
            Bundle.main.url(forResource: "ARPHICPL", withExtension: "TXT")
        ].compactMap { $0 }
        for url in urls {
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
                    .foregroundStyle(.secondary)

                Text("\(L("about.version")) \(version)  ·  app.chirography")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Divider()

                Text(L("about.privacy"))
                    .font(.body)

                Text("笔顺数据：hanzi-writer-data / Make Me A Hanzi，覆盖 \(StrokeOrderStore.shared.characterCount) 个常用字。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Text("字体：中文使用系统楷体（Kaiti SC / STKaiti），拉丁字形使用系统 Snell Roundhand / Georgia Italic；不下载外部字体。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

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
