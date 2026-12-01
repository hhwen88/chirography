import Foundation
import SwiftUI

struct RootView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var settings: SettingsManager
    // 语言切换会重建 RootView；用 SceneStorage 保留当前 Tab，避免被踢回首页。
    @SceneStorage("chirography.selectedTab") private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            if appState.line == .chinese {
                NavigationStack {
                    CopybookView()
                }
                .tabItem { Label(L("tab.copybook"), systemImage: "doc.text") }
                .tag(0)

                NavigationStack {
                    StrokeOrderView()
                }
                .tabItem { Label(L("tab.stroke"), systemImage: "character") }
                .tag(1)

                NavigationStack {
                    ChineseCreationView()
                }
                .tabItem { Label(L("tab.create"), systemImage: "pencil.tip") }
                .tag(2)
            } else {
                NavigationStack {
                    GuideSheetView()
                }
                .tabItem { Label(L("tab.guide"), systemImage: "square.grid.2x2") }
                .tag(0)

                NavigationStack {
                    WesternCreationView()
                }
                .tabItem { Label(L("tab.create"), systemImage: "pencil.tip") }
                .tag(2)
            }

            NavigationStack {
                GalleryView()
            }
            .tabItem { Label(L("tab.gallery"), systemImage: "photo.stack") }
            .tag(3)

            NavigationStack {
                SettingsView()
            }
            .tabItem { Label(L("tab.settings"), systemImage: "gearshape") }
            .tag(4)
        }
        // 全局强调色统一取用户在「设置」里选的主题色，确保所有页面的
        // Button / Picker / NavigationLink / .accentColor 一律跟随。
        .tint(Color(uiColor: settings.themeColor.uiColor))
        .onChange(of: appState.line) { _ in
            selection = 0
        }
    }
}

/// 左上角的「笔」选择：硬笔 / 毛笔 / 软笔。
/// 放在所有书写界面的导航行首，选择后影响实际笔迹宽度、压力响应与飞白。
struct InstrumentPickerMenu: View {
    @EnvironmentObject private var settings: SettingsManager

    var body: some View {
        Menu {
            Picker(L("pen.title"), selection: $settings.instrument) {
                ForEach(WritingInstrument.allCases) { item in
                    Text(item.displayName).tag(item)
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: settings.instrument.iconName)
                Text(L("pen.title"))
                Image(systemName: "chevron.down")
                    .font(.caption2)
            }
        }
        .accessibilityLabel(L("pen.title"))
    }
}

/// Latin 专用笔具菜单：平尖笔 / 点尖笔 / 毛笔笔。
/// 不显示中文书法的硬笔/毛笔/软笔，避免把「毛笔」误当成 Latin 传统工具。
struct WesternInstrumentPickerMenu: View {
    @EnvironmentObject private var settings: SettingsManager

    var body: some View {
        Menu {
            Picker(L("western.pen.title"), selection: $settings.westernInstrument) {
                ForEach(WesternInstrument.allCases) { item in
                    Text(item.displayName).tag(item)
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: settings.westernInstrument.iconName)
                Text(settings.westernInstrument.shortDisplayName)
                Image(systemName: "chevron.down")
                    .font(.caption2)
            }
        }
        .accessibilityLabel(L("western.pen.title"))
    }
}

struct LineSwitchMenu: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        Menu {
            ForEach(ProductLine.allCases) { line in
                Button {
                    appState.selectLine(line)
                } label: {
                    Label(line == .chinese ? L("line.chinese") : L("line.western"),
                          systemImage: appState.line == line ? "checkmark" : "circle")
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: appState.line == .chinese ? "brush" : "pencil")
                Text(appState.line == .chinese ? L("line.chinese") : L("line.western"))
                Image(systemName: "chevron.down")
                    .font(.caption)
            }
        }
        .accessibilityLabel(L("line.switch"))
    }
}
