import Foundation
import SwiftUI

struct GuideSheetView: View {
    @EnvironmentObject private var settings: SettingsManager
    @EnvironmentObject private var session: SessionState

    @State private var script: NibStyle = .italic
    @State private var xHeight: Double = 34
    @State private var slant: Double = 8
    @State private var margin: Double = 44
    @State private var traceText = ""
    @State private var selectedCopybook = ""
    @State private var showLibrary = false
    @State private var preview: UIImage?
    @State private var shareItem: ShareItem?
    @State private var printAlert = false

    private let copybookStoreKey = "chirography.western.copybook"

    private var config: GuideSheetConfiguration {
        GuideSheetConfiguration(script: script,
                                xHeight: CGFloat(xHeight),
                                slantDegrees: CGFloat(slant),
                                margin: CGFloat(margin),
                                // Latin 引导线纸固定 A4，不再提供 A4 / Letter 切换。
                                paper: .a4,
                                paperColor: session.snapshot.westernPaper.uiColor,
                                traceText: traceText)
    }

    var body: some View {
        GeometryReader { geometry in
            Group {
                if geometry.size.width >= 760 {
                    HStack(alignment: .top, spacing: 16) {
                        configurationPanel
                            .frame(width: 300)
                        previewPanel
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    VStack(spacing: 8) {
                        ScrollView {
                            configurationPanel
                        }
                        .frame(maxHeight: min(300, geometry.size.height * 0.38))

                        Divider()

                        previewPanel
                            .frame(maxHeight: .infinity)
                    }
                }
            }
            .padding(12)
        }
        .background(Color(uiColor: session.snapshot.westernPaper.uiColor.withAlphaComponent(0.22)))
        // 左上角不显示「引导线纸生成」，只保留笔具菜单。
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                WesternInstrumentPickerMenu()
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 12) {
                    Button { showLibrary = true } label: {
                        Image(systemName: "books.vertical")
                    }
                    .accessibilityLabel(L("wlib.title"))
                    LineSwitchMenu()
                }
            }
        }
        .onAppear { restoreSelectedCopybook() }
        .onChange(of: xHeight) { _ in refreshPreview() }
        .onChange(of: slant) { _ in refreshPreview() }
        .onChange(of: margin) { _ in refreshPreview() }
        .onChange(of: traceText) { _ in refreshPreview() }
        .onChange(of: session.snapshot.westernPaper) { _ in refreshPreview() }
        .sheet(isPresented: $showLibrary) {
            WesternCopybookLibraryView { entry in
                script = entry.nibStyle
                session.snapshot.westernNib = entry.nibStyle
                settings.westernInstrument = entry.nibStyle.recommendedInstrument
                selectCopybook(entry)
                showLibrary = false
            }
        }
        .sheet(item: $shareItem) { item in ShareSheet(items: [item.url]) }
        .alert(L("common.print"), isPresented: $printAlert) {
            Button(L("common.done"), role: .cancel) {}
        } message: {
            Text(L("print.failed"))
        }
    }

    private var configurationPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(L("guide.section.style"), systemImage: "paintbrush")
            styleStrip
            scriptNote

            sectionHeader(L("guide.section.layout"), systemImage: "ruler")
            layoutCard

            if !selectedCopybook.isEmpty {
                selectedCopybookRow
            }

            sectionHeader(L("guide.section.actions"), systemImage: "square.and.arrow.up")
            actionButtons
        }
    }

    private var styleStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(NibStyle.allCases) { item in
                    styleChip(item)
                }
            }
        }
    }

    private func styleChip(_ item: NibStyle) -> some View {
        let selected = item == script
        let accent = Color(uiColor: settings.themeColor.uiColor)
        return Button {
            script = item
            session.snapshot.westernNib = item
            settings.westernInstrument = item.recommendedInstrument
            // 切换书体后自动带出该书体的第一本 Latin 字帖，保持临摹内容一致。
            selectCopybook(WesternCopybookLibrary.shared.books(style: item).first)
        } label: {
            Text(item.shortDisplayName)
                .font(.caption2.weight(selected ? .semibold : .regular))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(selected ? accent.opacity(0.16) : Color(uiColor: .secondarySystemBackground))
                .foregroundColor(selected ? accent : .primary)
                .cornerRadius(16)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(selected ? accent : Color(uiColor: .separator),
                                lineWidth: selected ? 1.2 : 0.5)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.displayName)
    }

    private var scriptNote: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "info.circle")
                .font(.caption)
                .foregroundColor(.secondary)
            Text(script.description)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var layoutCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            // x-height 与页边距同一行，均用 - / + 调节。
            HStack(spacing: 8) {
                parameterStepper(title: L("guide.xheight"),
                                 value: $xHeight, range: 18...64, step: 1,
                                 suffix: "pt")
                Divider()
                    .frame(height: 36)
                parameterStepper(title: L("guide.margin"),
                                 value: $margin, range: 20...80, step: 2,
                                 suffix: "pt")
            }

            if script.supportsSlant {
                HStack(spacing: 8) {
                    Text(L("guide.slant"))
                        .frame(width: 62, alignment: .leading)
                    Slider(value: $slant, in: 0...15, step: 1)
                    Text("\(Int(slant))°")
                        .foregroundColor(.secondary)
                        .frame(width: 32, alignment: .trailing)
                }
            }
        }
        .font(.subheadline)
        .padding(10)
        .background(Color(uiColor: .secondarySystemBackground))
        .cornerRadius(10)
    }

    private func parameterStepper(title: String, value: Binding<Double>,
                                  range: ClosedRange<Double>, step: Double,
                                  suffix: String) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
            HStack(spacing: 2) {
                Button {
                    value.wrappedValue = max(range.lowerBound, value.wrappedValue - step)
                } label: {
                    Image(systemName: "minus")
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)

                Text("\(Int(value.wrappedValue))\(suffix)")
                    .font(.caption)
                    .frame(minWidth: 46)

                Button {
                    value.wrappedValue = min(range.upperBound, value.wrappedValue + step)
                } label: {
                    Image(systemName: "plus")
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var selectedCopybookRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "bookmark.fill")
                .font(.caption)
                .foregroundColor(Color(uiColor: settings.themeColor.uiColor))
            Text(selectedCopybook)
                .font(.caption2)
                .lineLimit(1)
            Spacer()
            Button { selectCopybook(nil) } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(L("wlib.clear"))
        }
        .padding(8)
        .background(Color(uiColor: .secondarySystemBackground))
        .cornerRadius(8)
    }

    /// 四个操作放在同一行：开始临摹、PNG、PDF、打印。
    @ViewBuilder
    private var actionButtons: some View {
        HStack(spacing: 6) {
            NavigationLink {
                WesternCreationView(showGuide: true, guideConfig: config)
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: "pencil.tip")
                    Text(L("guide.startTracing"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color(uiColor: settings.themeColor.uiColor).opacity(0.16))
                .foregroundColor(Color(uiColor: settings.themeColor.uiColor))
                .cornerRadius(9)
            }
            .buttonStyle(.plain)

            Button { exportPNG() } label: {
                actionButton(title: L("common.png"), systemImage: "photo")
            }
            .buttonStyle(.bordered)

            Button { exportPDF() } label: {
                actionButton(title: L("common.pdf"), systemImage: "doc.richtext")
            }
            .buttonStyle(.bordered)

            Button { printDocument() } label: {
                actionButton(title: L("common.print"), systemImage: "printer")
            }
            .buttonStyle(.bordered)
        }
    }

    private func actionButton(title: String, systemImage: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: systemImage)
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
        .font(.caption2)
    }

    private func sectionHeader(_ title: String, systemImage: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .foregroundColor(Color(uiColor: settings.themeColor.uiColor))
                .font(.caption)
            Text(title)
                .font(.subheadline.weight(.semibold))
            Spacer()
        }
    }

    @ViewBuilder
    private var previewPanel: some View {
        VStack(spacing: 6) {
            ZStack {
                if let preview {
                    Image(uiImage: preview)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .cornerRadius(3)
                        .shadow(color: .black.opacity(0.10), radius: 6, y: 2)
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(6)
            .background(Color.white)
            .cornerRadius(10)
        }
        .padding(10)
        .background(Color(uiColor: .secondarySystemBackground).opacity(0.45))
        .cornerRadius(14)
    }

    // MARK: - 字帖选择与持久化

    private func restoreSelectedCopybook() {
        let library = WesternCopybookLibrary.shared
        if let id = UserDefaults.standard.string(forKey: copybookStoreKey),
           let book = library.allBooks.first(where: { $0.id == id }) {
            script = book.nibStyle
            session.snapshot.westernNib = book.nibStyle
            settings.westernInstrument = book.nibStyle.recommendedInstrument
            selectCopybook(book)
            return
        }
        script = session.snapshot.westernNib
        let fallback = library.books(style: script).first ?? library.allBooks.first
        selectCopybook(fallback)
    }

    private func selectCopybook(_ book: WesternCopybookEntry?) {
        guard let book else {
            traceText = ""
            selectedCopybook = ""
            UserDefaults.standard.removeObject(forKey: copybookStoreKey)
            refreshPreview()
            return
        }
        traceText = book.text
        selectedCopybook = book.title
        UserDefaults.standard.set(book.id, forKey: copybookStoreKey)
        refreshPreview()
    }

    // MARK: - 输出

    private func refreshPreview() {
        // 2400pt 逻辑宽度渲染，缩放到屏幕时保持引导线与描摹字锐利。
        preview = GuideSheetRenderer.previewImage(config: config, maxWidth: 2400)
    }

    private func exportPNG() {
        guard let image = GuideSheetRenderer.previewImage(config: config, maxWidth: 2400),
              let data = image.pngData(),
              let url = try? FileSaver.temporaryFile(data: data,
                                                      name: "Chirography-GuideSheet",
                                                      fileExtension: "png") else { return }
        shareItem = ShareItem(url: url)
    }

    private func exportPDF() {
        let data = GuideSheetRenderer.pdfData(config: config)
        if let url = try? FileSaver.temporaryFile(data: data,
                                                  name: "Chirography-GuideSheet",
                                                  fileExtension: "pdf") {
            shareItem = ShareItem(url: url)
        }
    }

    private func printDocument() {
        let data = GuideSheetRenderer.pdfData(config: config)
        Task { @MainActor in
            if !PrintService.shared.printPDF(data, jobName: L("guide.title")) {
                printAlert = true
            }
        }
    }
}
