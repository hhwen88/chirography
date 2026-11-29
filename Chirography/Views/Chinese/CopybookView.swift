import Foundation
import SwiftUI

struct CopybookView: View {
    @EnvironmentObject private var settings: SettingsManager

    @State private var text = CopybookConfiguration.default.text
    @State private var grid: GridStyle = .tian
    @State private var rows = 4
    @State private var cols = 5
    @State private var traceAlpha: Double = 0.28
    @State private var preview: UIImage?
    @State private var shareItem: ShareItem?
    @State private var printAlert = false

    private var config: CopybookConfiguration {
        CopybookConfiguration(text: text, grid: grid, rows: rows, cols: cols,
                              paper: settings.paperSize, traceAlpha: CGFloat(traceAlpha))
    }

    var body: some View {
        GeometryReader { geometry in
            Group {
                if geometry.size.width >= 760 {
                    HStack(alignment: .top, spacing: 20) {
                        configurationPanel
                            .frame(width: 330)
                        previewPanel
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            configurationPanel
                            previewPanel
                        }
                    }
                }
            }
            .padding()
        }
        .background(AppTheme.chineseBackground)
        .navigationTitle(L("copybook.title"))
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) { LineSwitchMenu() }
        }
        .onAppear(perform: refreshPreview)
        .onChange(of: text) { _ in refreshPreview() }
        .onChange(of: grid) { _ in refreshPreview() }
        .onChange(of: rows) { _ in refreshPreview() }
        .onChange(of: cols) { _ in refreshPreview() }
        .onChange(of: traceAlpha) { _ in refreshPreview() }
        .onChange(of: settings.paperSize) { _ in refreshPreview() }
        .sheet(item: $shareItem) { item in ShareSheet(items: [item.url]) }
        .alert(L("common.print"), isPresented: $printAlert) {
            Button(L("common.done"), role: .cancel) {}
        } message: {
            Text(L("print.failed"))
        }
    }

    private var configurationPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("copybook.text"))
                .font(.headline)
            TextEditor(text: $text)
                .frame(height: 110)
                .padding(8)
                .background(Color(uiColor: .secondarySystemBackground))
                .cornerRadius(10)

            Picker(L("copybook.grid"), selection: $grid) {
                ForEach(GridStyle.allCases) { style in
                    Text(style.displayName).tag(style)
                }
            }
            .pickerStyle(.segmented)

            Stepper(value: $rows, in: 2...10) {
                HStack { Text(L("copybook.rows")); Spacer(); Text("\(rows)") }
            }
            Stepper(value: $cols, in: 2...10) {
                HStack { Text(L("copybook.cols")); Spacer(); Text("\(cols)") }
            }

            VStack(alignment: .leading) {
                Text(L("copybook.red"))
                Slider(value: $traceAlpha, in: 0.12...0.75, step: 0.01)
            }

            Picker(L("settings.paper"), selection: $settings.paperSize) {
                ForEach(PaperSize.allCases) { paper in
                    Text(paper.displayName).tag(paper)
                }
            }
            .pickerStyle(.segmented)

            HStack {
                Button(L("common.pdf")) { exportPDF() }
                Button(L("common.print")) { printDocument() }
            }
            .buttonStyle(.borderedProminent)
            .tint(AppTheme.chineseAccent)

            NavigationLink {
                ChineseCreationView(initialText: text, isTrace: true)
            } label: {
                Label(L("copybook.startTracing"), systemImage: "pencil.tip")
            }
            .buttonStyle(.bordered)
        }
    }

    @ViewBuilder
    private var previewPanel: some View {
        VStack {
            if let preview = preview {
                Image(uiImage: preview)
                    .resizable()
                    .scaledToFit()
                    .cornerRadius(4)
                    .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
            } else {
                ProgressView()
            }
            Text("\(config.characters.count) 字 · \(max(1, config.pages.count)) 页")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func refreshPreview() {
        preview = CopybookRenderer.previewImage(config: config, maxWidth: 760)
    }

    private func exportPDF() {
        let data = CopybookRenderer.pdfData(config: config)
        if let url = try? FileSaver.temporaryFile(data: data,
                                                  name: "墨引书法-字帖",
                                                  fileExtension: "pdf") {
            shareItem = ShareItem(url: url)
        }
    }

    private func printDocument() {
        let data = CopybookRenderer.pdfData(config: config)
        Task { @MainActor in
            if !PrintService.shared.printPDF(data, jobName: L("copybook.title")) {
                printAlert = true
            }
        }
    }
}
