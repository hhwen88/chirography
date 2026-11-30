import Foundation
import SwiftUI

struct CopybookView: View {
    @EnvironmentObject private var settings: SettingsManager

    @State private var text = CopybookConfiguration.default.text
    @State private var grid: GridStyle = .tian
    @State private var cols = 5
    @State private var traceAlpha: Double = 0.28
    @State private var style: CalligraphyStyle = .kai
    @State private var preview: UIImage?
    @State private var shareItem: ShareItem?
    @State private var printAlert = false
    @State private var showLengthAlert = false
    @State private var showLibrary = false

    private var config: CopybookConfiguration {
        CopybookConfiguration(text: text, grid: grid, cols: cols,
                              paper: settings.paperSize, traceAlpha: CGFloat(traceAlpha),
                              style: style, texture: settings.paperTexture)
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
                    VStack(spacing: 0) {
                        configurationPanel
                        Divider().padding(.vertical, 8)
                        previewPanel
                    }
                }
            }
            .padding(12)
        }
        .background(Color(uiColor: settings.paperTexture.uiColor.withAlphaComponent(0.35)))
        .navigationTitle(L("tab.copybook"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack {
                    Button { showLibrary = true } label: {
                        Label(L("library.title"), systemImage: "books.vertical")
                    }
                    LineSwitchMenu()
                }
            }
        }
        .onAppear(perform: refreshPreview)
        .onChange(of: text) { _ in enforceLength(); refreshPreview() }
        .onChange(of: grid) { _ in refreshPreview() }
        .onChange(of: cols) { _ in refreshPreview() }
        .onChange(of: traceAlpha) { _ in refreshPreview() }
        .onChange(of: style) { _ in refreshPreview() }
        .onChange(of: settings.paperTexture) { _ in refreshPreview() }
        .onChange(of: settings.paperSize) { _ in refreshPreview() }
        .sheet(item: $shareItem) { item in ShareSheet(items: [item.url]) }
        .sheet(isPresented: $showLibrary) {
            CopybookLibraryView { entry in
                text = entry.text
                style = entry.calligraphyStyle
                showLibrary = false
            }
        }
        .alert(L("copybook.toolong"), isPresented: $showLengthAlert) {
            Button(L("common.done"), role: .cancel) {}
        }
    }

    private var configurationPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 文本输入框：无冗余说明文字，占位符即提示。
            TextEditor(text: $text)
                .frame(height: 76)
                .padding(6)
                .background(Color(uiColor: .secondarySystemBackground))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color(uiColor: .separator), lineWidth: 0.5)
                )

            HStack {
                Text("\(config.characters.count) / \(CopybookConfiguration.maxCharacters)")
                    .font(.caption)
                    .foregroundColor(config.characters.count >= CopybookConfiguration.maxCharacters ? .red : .secondary)
                Spacer()
            }

            Picker(L("copybook.grid"), selection: $grid) {
                ForEach(GridStyle.allCases) { item in
                    Text(item.displayName).tag(item)
                }
            }
            .pickerStyle(.segmented)

            Picker(L("style.title"), selection: $style) {
                ForEach(CalligraphyStyle.allCases) { item in
                    Text(item.displayName).tag(item)
                }
            }
            .pickerStyle(.menu)

            // 列数与描红颜色同一行。
            HStack(spacing: 12) {
                HStack {
                    Text(L("copybook.cols"))
                    Stepper("", value: $cols, in: 2...12)
                        .labelsHidden()
                    Text("\(cols)")
                        .frame(width: 20)
                }
                Divider().frame(height: 24)
                HStack {
                    Text(L("copybook.red"))
                    Slider(value: $traceAlpha, in: 0.12...0.75, step: 0.01)
                }
            }
            .font(.subheadline)

            // 纸质选择。
            Picker(L("paper.title"), selection: $settings.paperTexture) {
                ForEach(PaperTexture.allCases) { item in
                    Text(item.displayName).tag(item)
                }
            }
            .pickerStyle(.menu)

            HStack(spacing: 10) {
                Button { exportPDF() } label: {
                    Label(L("common.pdf"), systemImage: "doc.richtext")
                }
                Button { printDocument() } label: {
                    Label(L("common.print"), systemImage: "printer")
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(uiColor: settings.themeColor.uiColor))

            NavigationLink {
                ChineseCreationView(initialText: text, isTrace: true, traceStyle: style, traceTexture: settings.paperTexture)
            } label: {
                Label(L("copybook.startTracing"), systemImage: "pencil.tip")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(uiColor: settings.themeColor.uiColor))
        }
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
            Text("\(config.characters.count) 字 · \(max(1, config.pages.count)) 页")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func enforceLength() {
        let count = text.filter { !$0.isWhitespace }.count
        if count > CopybookConfiguration.maxCharacters {
            text = String(text.prefix(CopybookConfiguration.maxCharacters + 20))
            showLengthAlert = true
        }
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

    private func printDocument() {
        let data = CopybookRenderer.pdfData(config: config)
        Task { @MainActor in
            if !PrintService.shared.printPDF(data, jobName: L("tab.copybook")) {
                printAlert = true
            }
        }
    }
}
