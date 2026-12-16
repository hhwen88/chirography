import Foundation
import SwiftUI

struct RootView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var settings: SettingsManager
    @Environment(\.horizontalSizeClass) private var sizeClass
    // 语言切换会重建 RootView；用 SceneStorage 保留当前位置，避免被踢回首页。
    @SceneStorage("chirography.selectedTab") private var selection = 0
    @SceneStorage("chirography.sidebarSelection") private var sidebarRaw = ""
    /// iPad 详情列的显式导航路径。字帖里点「开始临摹」会把创作页 push 到这条栈上，
    /// 若不显式清空，切换侧栏栏目时被 push 的临摹页会残留在栈内挡住新页面。
    @State private var detailPath = NavigationPath()
    /// iPad 描红页不再 push 到导航栈，而是作为详情根视图临时替换字帖页；
    /// 点任意侧栏栏目即清空它，确保从临摹页一键回到正常栏目。
    @State private var traceConfig: CopybookConfiguration?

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

    /// 描红根视图与普通栏目使用不同 id，强制换栈，避免复用任何残留覆盖层。
    private var detailID: String {
        traceConfig == nil ? currentDestination.rawValue : currentDestination.rawValue + "-trace"
    }

    @ViewBuilder
    private func detailView(_ dest: Destination) -> some View {
        switch dest {
        case .copybook:
            if let traceConfig {
                ChineseCreationView(initialText: traceConfig.text,
                                    isTrace: true,
                                    traceStyle: traceConfig.style,
                                    traceTexture: traceConfig.texture,
                                    traceGrid: traceConfig.grid,
                                    traceAlpha: traceConfig.traceAlpha,
                                    traceCols: traceConfig.cols,
                                    onExitTrace: { self.traceConfig = nil })
            } else {
                CopybookView { config in
                    // 只切根视图，不 push：侧栏始终可点，切换栏目立即生效。
                    self.traceConfig = config
                }
            }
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
                    // 默认侧栏在 iPad 上约占屏幕 1/3，而菜单只有 6~8 行短条目，会留下大片空白。
                    // 直接指定首选列宽（iOS 16+ 可用），展开时更紧凑，仍可正常收起/展开。
                    // 180pt 只容纳图标 + 短标题（最长约四个汉字），进一步减少空白。
                    sidebarList
                        .navigationSplitViewColumnWidth(180)
                } detail: {
                    NavigationStack(path: $detailPath) {
                        detailView(currentDestination)
                    }
                    // 关键修复：iPad 的所有功能页共用一个 NavigationStack，切换 destination
                    // 时 SwiftUI 只替换 root 视图、复用同一个导航栈实例。创作页残留的 sheet /
                    // 覆盖层 / 导航状态会盖到新页面上，导致「荣誉勋章」按钮与作品卡片点不到
                    // （第一次进作品集正常、从创作切回来才失效）。以 destination 为 id 强制
                    // 销毁旧栈并新建干净栈，彻底清除残留；iPhone 每 tab 独立栈无此问题。
                    .id(detailID)
                }
                // 侧栏栏目切换 + 产品线切换时，把详情栈里 push 出来的子页面一并清掉。
                // 典型场景：字帖 ->「开始临摹」push 创作页后，再点「笔顺 / 创作 / 作品集 /
                // 设置」。只换 root 不够，push 栈不清空，临摹页会盖在新栏目之上。
                // detailPath 用 id + onChange 双重保证：id 换栈、onChange 清空显式路径。
                .onChange(of: currentDestination) { _ in
                    detailPath = NavigationPath()
                    traceConfig = nil
                }
                .onChange(of: appState.line) { _ in
                    detailPath = NavigationPath()
                    traceConfig = nil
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

    /// iPad 侧边栏。独立成计算属性，避免 NavigationSplitView 的 content 闭包里
    /// 同时塞入 List + Binding + ForEach + 三元 Label 导致编译器类型检查超时。
    ///
    /// 这里刻意不用 `List(selection:)`：iOS 上它的 content-builder 重载只接受
    /// `Binding<Set<SelectionValue>>?`（多选），单选 non-optional 版是 macOS 13+
    /// 专属，传 `Binding<String?>` 又无法匹配多选重载——无论哪种写法都会在 iOS
    /// 编译期报 "unavailable in iOS"。改为手动管理选中态，detail 由
    /// `currentDestination`（派生自 sidebarRaw）驱动，彻底避开重载歧义。
    @ViewBuilder
    private var sidebarList: some View {
        List {
            Section {
                ForEach(ProductLine.allCases) { line in
                    sidebarLineRow(for: line)
                }
            } header: {
                Text(L("line.switch"))
            }
            Section {
                ForEach(availableDestinations) { dest in
                    Button {
                        // 点侧栏即清空详情 push 栈：即使当前栏目未变（例如临摹页
                        // 是从字帖 push 出来的，sidebarRaw 仍是 copybook），点任意
                        // 栏目都必须回到干净的 root，绝不让临摹页残留遮挡。
                        detailPath = NavigationPath()
                        traceConfig = nil
                        sidebarRaw = dest.rawValue
                    } label: {
                        Label(L(dest.titleKey), systemImage: dest.icon)
                            .foregroundColor(
                                currentDestination.rawValue == dest.rawValue
                                    ? Color(uiColor: settings.themeColor.uiColor)
                                    : Color.primary
                            )
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .navigationTitle(L("app.name"))
    }

    /// 产品线切换行：把标题与图标的两个三元表达式拆到局部变量，
    /// 使 Label 只接收简单 String 参数。
    @ViewBuilder
    private func sidebarLineRow(for line: ProductLine) -> some View {
        let title: String = line == .chinese ? L("line.chinese") : L("line.western")
        let iconName: String = appState.line == line ? "checkmark.circle.fill" : "circle"
        Button {
            appState.selectLine(line)
        } label: {
            Label(title, systemImage: iconName)
        }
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
            Divider()
            StrokeWidthControl(scale: $settings.strokeWidthScale)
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

/// 笔迹粗细档位控件。用「− / ＋」按钮按 0.2× 步进调节，而不是在 Menu 里放 Slider：
/// iOS 的 Menu 弹层会在拖动 Slider 时提前关闭，档位按钮点按稳定、iPad/iPhone 一致。
/// 该控件同时被中文与 Latin 笔具菜单复用，作用于 SettingsManager 的全局倍率。
struct StrokeWidthControl: View {
    @Binding var scale: Double

    private let step: Double = 0.2
    private let minimum: Double = 0.6
    private let maximum: Double = 1.8

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(L("pen.width"))
                Spacer()
                Text("\(scale, specifier: "%.1f")×")
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            }
            HStack(spacing: 12) {
                Button {
                    scale = min(maximum, max(minimum, scale - step))
                } label: {
                    Image(systemName: "minus.circle")
                        .imageScale(.large)
                }
                .disabled(scale <= minimum)
                .accessibilityLabel(L("pen.width.decrease"))

                // 七档刻度示意：当前档位点放大并用主题色高亮，其余为灰色小点。
                HStack(spacing: 5) {
                    ForEach(0..<7) { index in
                        let level = minimum + Double(index) * step
                        let isCurrent = abs(level - scale) < 0.05
                        Circle()
                            .fill(isCurrent ? Color.accentColor : Color.secondary.opacity(0.35))
                            .frame(width: isCurrent ? 9 : 6, height: isCurrent ? 9 : 6)
                    }
                }

                Button {
                    scale = min(maximum, max(minimum, scale + step))
                } label: {
                    Image(systemName: "plus.circle")
                        .imageScale(.large)
                }
                .disabled(scale >= maximum)
                .accessibilityLabel(L("pen.width.increase"))
            }
        }
        .padding(.vertical, 4)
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
            Divider()
            StrokeWidthControl(scale: $settings.strokeWidthScale)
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
