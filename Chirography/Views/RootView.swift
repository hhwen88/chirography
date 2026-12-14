import Foundation
import SwiftUI

struct RootView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var settings: SettingsManager
    @Environment(\.horizontalSizeClass) private var sizeClass
    // 语言切换会重建 RootView；用 SceneStorage 保留当前位置，避免被踢回首页。
    @SceneStorage("chirography.selectedTab") private var selection = 0
    @SceneStorage("chirography.sidebarSelection") private var sidebarRaw = ""

    /// 侧边栏/标签页的 destinations。中文与 Latin 的功能集不同，按产品线过滤。
    private enum Destination: String, CaseIterable, Identifiable {
        case copybook, stroke, creation, guide, gallery, settings

        var id: String { rawValue }

        var titleKey: String {
            switch self {
            case .copybook: return "tab.copybook"
            case .stroke: return "tab.stroke"
            case .creation: return "tab.create"
            case .guide: return "tab.guide"
            case .gallery: return "tab.gallery"
            case .settings: return "tab.settings"
            }
        }

        var icon: String {
            switch self {
            case .copybook: return "doc.text"
            case .stroke: return "character"
            case .creation: return "pencil.tip"
            case .guide: return "square.grid.2x2"
            case .gallery: return "photo.stack"
            case .settings: return "gearshape"
            }
        }

        func available(for line: ProductLine) -> Bool {
            switch self {
            case .copybook, .stroke: return line == .chinese
            case .guide: return line == .western
            case .creation, .gallery, .settings: return true
            }
        }
    }

    private func defaultDestination(for line: ProductLine) -> Destination {
        line == .chinese ? .copybook : .guide
    }

    private var availableDestinations: [Destination] {
        Destination.allCases.filter { $0.available(for: appState.line) }
    }

    private var currentDestination: Destination {
        Destination(rawValue: sidebarRaw)
            .flatMap { $0.available(for: appState.line) ? $0 : nil }
            ?? defaultDestination(for: appState.line)
    }

    @ViewBuilder
    private func detailView(_ dest: Destination) -> some View {
        switch dest {
        case .copybook: CopybookView()
        case .stroke: StrokeOrderView()
        case .creation:
            if appState.line == .chinese {
                ChineseCreationView()
            } else {
                WesternCreationView()
            }
        case .guide: GuideSheetView()
        case .gallery: GalleryView()
        case .settings: SettingsView()
        }
    }

    var body: some View {
        Group {
            if sizeClass == .regular {
                // iPad：侧边栏 + 详情。宽屏上比 TabView 更充分利用空间，
                // 且产品线切换与详情导航互不干扰。
                NavigationSplitView {
                    List(selection: Binding(
                        get: { currentDestination.rawValue },
                        set: { sidebarRaw = $0 }
                    )) {
                        Section {
                            ForEach(ProductLine.allCases) { line in
                                Button {
                                    appState.selectLine(line)
                                } label: {
                                    Label(
                                        line == .chinese ? L("line.chinese") : L("line.western"),
                                        systemImage: appState.line == line
                                            ? "checkmark.circle.fill" : "circle"
                                    )
                                }
                            }
                        } header: {
                            Text(L("line.switch"))
                        }
                        Section {
                            ForEach(availableDestinations) { dest in
                                NavigationLink(value: dest.rawValue) {
                                    Label(L(dest.titleKey), systemImage: dest.icon)
                                }
                            }
                        }
                    }
                    .navigationTitle(L("app.name"))
                } detail: {
                    NavigationStack {
                        detailView(currentDestination)
                    }
                }
                .onChange(of: appState.line) { _ in
                    sidebarRaw = defaultDestination(for: appState.line).rawValue
                }
            } else {
                // iPhone：保留原 TabView 布局。
                tabView
            }
        }
        // 全局强调色统一取用户在「设置」里选的主题色，确保所有页面的
        // Button / Picker / NavigationLink / .accentColor 一律跟随。
        .tint(Color(uiColor: settings.themeColor.uiColor))
    }

    private var tabView: some View {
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
