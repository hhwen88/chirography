import Foundation
import SwiftUI

struct CopybookView: View {
    @EnvironmentObject private var settings: SettingsManager
    @EnvironmentObject private var session: SessionState
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// iPad 上由 RootView 接管「开始临摹」：直接把创作页作为详情根视图，
    /// 绝不再 push 到共用导航栈，避免侧栏切换时被残留页挡住。iPhone 传 nil，保留 push。
    var onStartTracing: ((CopybookConfiguration) -> Void)?

    @FocusState private var textFocused: Bool
    @State private var preview: UIImage?
    @State private var shareItem: ShareItem?
    @State private var printAlert = false
    @State private var showLengthAlert = false
    @State private var showLibrary = false

    private var config: CopybookConfiguration {
        CopybookConfiguration(text: session.snapshot.copyText,
                              grid: session.snapshot.copyGrid,
                              cols: session.snapshot.copyCols,
                              paper: settings.paperSize,
                              traceAlpha: CGFloat(session.snapshot.copyTraceAlpha),
                              style: session.snapshot.copyStyle,
                              texture: settings.chinesePaper)
    }

    var body: some View {
        GeometryReader { geometry in
            // 配置与预览同处一块、垂直排布，整块铺满可用宽度。
            // iPad（regular）上让配置区横向铺开、按内容自适应高度，预览占满剩余高度，
            // 不再拆成左右两栏；iPhone 上配置区限制高度并收进滚动区，给预览留空间。
            VStack(spacing: 8) {
                if sizeClass == .regular {
                    configurationPanel
                        .frame(maxWidth: .infinity)
                } else {
                    ScrollView {
                        configurationPanel
                    }
                    .frame(maxHeight: min(340, geometry.size.height * 0.42))
                }

                Divider()

                previewPanel
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(12)
        }
        // 页面背景保持中性：纸色只体现在预览图与创作画布上。
        // 若用纸色铺整页背景，选对联红纸（深红）时整个字帖页都会泛红，影响 UI 可读性。
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(L("tab.copybook"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                InstrumentPickerMenu()
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 12) {
                    Button { showLibrary = true } label: {
                        Image(systemName: "books.vertical")
                    }
                    LineSwitchMenu()
                }
            }
        }
        .onAppear {
            // 兼容旧数据：毛笔不是书体，旧快照若选中 .maobi 归位到楷书。
            if session.snapshot.copyStyle == .maobi { session.snapshot.copyStyle = .kai }
            refreshPreview()
        }
        .onChange(of: session.snapshot.copyText) { _ in enforceLength(); refreshPreview() }
        .onChange(of: session.snapshot.copyGrid) { _ in refreshPreview() }
        .onChange(of: session.snapshot.copyCols) { _ in refreshPreview() }
        .onChange(of: session.snapshot.copyTraceAlpha) { _ in refreshPreview() }
        .onChange(of: session.snapshot.copyStyle) { _ in refreshPreview() }
        .onChange(of: settings.chinesePaper) { _ in refreshPreview() }
        .onChange(of: settings.paperSize) { _ in refreshPreview() }
        .sheet(item: $shareItem) { item in ShareSheet(items: [item.url]) }
        .sheet(isPresented: $showLibrary) {
            CopybookLibraryView { entry in
                // 字帖库只提供预置文本，书体与纸质继续沿用当前选择。
                session.snapshot.copyText = entry.text
                showLibrary = false
            }
        }
        .alert(L("copybook.toolong"), isPresented: $showLengthAlert) {
            Button(L("common.done"), role: .cancel) {}
        }
    }

    private var configurationPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextEditor(text: $session.snapshot.copyText)
                .focused($textFocused)
                .frame(height: 72)
                .padding(5)
                .background(Color(uiColor: .secondarySystemBackground))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color(uiColor: .separator), lineWidth: 0.5)
                )
                // 点击输入框后可用键盘上的「完成」主动收起键盘。
                .toolbar {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button(L("copybook.done")) { textFocused = false }
                    }
                }

            Picker(L("copybook.grid"), selection: $session.snapshot.copyGrid) {
                ForEach(GridStyle.allCases) { item in
                    Text(item.displayName).tag(item)
                }
            }
            .pickerStyle(.segmented)

            // 书体与纸质同一行。
            HStack(spacing: 10) {
                Picker(L("style.title"), selection: $session.snapshot.copyStyle) {
                    ForEach(CalligraphyStyle.selectableCases) { item in
                        Text(item.displayName).tag(item)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity)

                Divider()
                    .frame(height: 26)

                Picker(L("chinese.paper.title"), selection: $settings.chinesePaper) {
                    ForEach(ChinesePaper.allCases) { item in
                        Text(item.displayName).tag(item)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity)
            }
            .font(.subheadline)

            HStack(spacing: 12) {
                HStack {
                    Text(L("copybook.cols"))
                    Stepper("", value: $session.snapshot.copyCols, in: 1...12)
                        .labelsHidden()
                    Text("\(session.snapshot.copyCols)")
                        .frame(width: 20)
                }
                Divider().frame(height: 24)
                HStack {
                    Text(L("copybook.red"))
                    Slider(value: $session.snapshot.copyTraceAlpha, in: 0.12...0.75, step: 0.01)
                }
            }
            .font(.subheadline)

            actionButtons
        }
    }

    @ViewBuilder
    private var traceStartButton: some View {
        if let onStartTracing {
            // iPad：交给 RootView 把描红页当作详情根视图，侧栏切换永远生效。
            Button { onStartTracing(config) } label: {
                actionButton(title: L("copybook.startTracing"), systemImage: "pencil.tip")
            }
            .buttonStyle(.bordered)
        } else {
            // iPhone：原 TabView 内 push 行为不变，保留系统返回手势。
            NavigationLink {
                ChineseCreationView(initialText: config.text,
                                    isTrace: true,
                                    traceStyle: config.style,
                                    traceTexture: config.texture,
                                    traceGrid: config.grid,
                                    traceAlpha: config.traceAlpha,
                                    traceCols: config.cols)
            } label: {
                actionButton(title: L("copybook.startTracing"), systemImage: "pencil.tip")
            }
            .buttonStyle(.bordered)
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        HStack(spacing: 6) {
            traceStartButton

            Button { exportPDF() } label: {
                actionButton(title: L("common.pdf"), systemImage: "doc.richtext")
            }
            .buttonStyle(.bordered)

            Button { exportPNG() } label: {
                actionButton(title: L("common.png"), systemImage: "photo")
            }
            .buttonStyle(.bordered)

            Button { printDocument() } label: {
                actionButton(title: L("common.print"), systemImage: "printer")
            }
            .buttonStyle(.bordered)
        }
        .font(.caption2)
    }

    private func actionButton(title: String, systemImage: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: systemImage)
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 46)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var previewPanel: some View {
        VStack(spacing: 6) {
            if let preview = preview {
                Image(uiImage: preview)
                    .resizable()
                    .scaledToFit()
                    .cornerRadius(4)
                    .shadow(color: .black.opacity(0.10), radius: 8, y: 3)
            } else {
                ProgressView()
            }
            Text(L("copybook.pageInfo", config.characters.count, max(1, config.pages.count)))
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // 点击纸张预览也能收起键盘。
        .onTapGesture { textFocused = false }
    }

    private func enforceLength() {
        // 只按字数截断用户输入本身，保留换行/空格，不要过滤后再与原串比较：
        // 否则 TextEditor 里的换行会被当成「超限改动」，每输入几个字就误报超过上限。
        let chars = Array(session.snapshot.copyText)
        guard chars.count > CopybookConfiguration.maxCharacters else { return }
        session.snapshot.copyText = String(chars.prefix(CopybookConfiguration.maxCharacters))
        showLengthAlert = true
    }

    private func refreshPreview() {
        preview = CopybookRenderer.previewImage(config: config, maxWidth: 760)
    }

    private func exportPDF() {
        let data = CopybookRenderer.pdfData(config: config)
        if let url = try? FileSaver.temporaryFile(data: data,
                                                  name: L("app.name") + "-" + L("tab.copybook"),
                                                  fileExtension: "pdf") {
            shareItem = ShareItem(url: url)
        }
    }

    private func exportPNG() {
        guard let image = CopybookRenderer.previewImage(config: config, maxWidth: 1800),
              let data = image.pngData(),
              let url = try? FileSaver.temporaryFile(data: data,
                                                     name: L("app.name") + "-" + L("tab.copybook"),
                                                     fileExtension: "png") else { return }
        shareItem = ShareItem(url: url)
    }

    private func printDocument() {
        let data = CopybookRenderer.pdfData(config: config)
        Task { @MainActor in
            if !PrintService.shared.printPDF(data, jobName: L("tab.copybook")) {
                printAlert = true
            }
        }
    }
}
