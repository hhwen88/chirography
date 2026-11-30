import Foundation
import SwiftUI

struct GuideSheetView: View {
    @EnvironmentObject private var settings: SettingsManager

    @State private var script: NibStyle = .italic
    @State private var xHeight: Double = 34
    @State private var slant: Double = 8
    @State private var lettersPerRow = 12
    @State private var margin: Double = 44
    @State private var showExamples = true
    @State private var preview: UIImage?
    @State private var shareItem: ShareItem?
    @State private var printAlert = false

    private var config: GuideSheetConfiguration {
        GuideSheetConfiguration(script: script, xHeight: CGFloat(xHeight),
                                slantDegrees: CGFloat(slant),
                                lettersPerRow: lettersPerRow,
                                margin: CGFloat(margin),
                                paper: settings.paperSize,
                                showExamples: showExamples)
    }

    var body: some View {
        GeometryReader { geometry in
            Group {
                if geometry.size.width >= 760 {
                    HStack(alignment: .top, spacing: 20) {
                        configurationPanel.frame(width: 330)
                        previewPanel.frame(maxWidth: .infinity, maxHeight: .infinity)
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
        .background(AppTheme.westernBackground)
        .navigationTitle(L("guide.title"))
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) { LineSwitchMenu() }
        }
        .onAppear(perform: refreshPreview)
        .onChange(of: script) { _ in refreshPreview() }
        .onChange(of: xHeight) { _ in refreshPreview() }
        .onChange(of: slant) { _ in refreshPreview() }
        .onChange(of: lettersPerRow) { _ in refreshPreview() }
        .onChange(of: margin) { _ in refreshPreview() }
        .onChange(of: showExamples) { _ in refreshPreview() }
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
            Picker(L("guide.script"), selection: $script) {
                Text(L("guide.italic")).tag(NibStyle.italic)
                Text(L("guide.copperplate")).tag(NibStyle.copperplate)
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading) {
                Text("\(L("guide.xheight"))  \(Int(xHeight)) pt")
                Slider(value: $xHeight, in: 18...64, step: 1)
            }

            if script == .italic {
                VStack(alignment: .leading) {
                    Text("\(L("guide.slant"))  \(Int(slant))°")
                    Slider(value: $slant, in: 5...15, step: 1)
                }
            }

            Stepper(value: $lettersPerRow, in: 6...24) {
                HStack { Text(L("guide.perRow")); Spacer(); Text("\(lettersPerRow)") }
            }

            VStack(alignment: .leading) {
                Text("\(L("guide.margin"))  \(Int(margin)) pt")
                Slider(value: $margin, in: 20...80, step: 2)
            }

            Toggle(L("guide.examples"), isOn: $showExamples)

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
            .tint(Color(uiColor: settings.themeColor.uiColor))

            NavigationLink {
                WesternCreationView(showGuide: true, guideConfig: config)
            } label: {
                Label(L("guide.onScreen"), systemImage: "pencil.tip")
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
                    .shadow(color: .black.opacity(0.10), radius: 10, y: 4)
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func refreshPreview() {
        preview = GuideSheetRenderer.previewImage(config: config, maxWidth: 760)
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
