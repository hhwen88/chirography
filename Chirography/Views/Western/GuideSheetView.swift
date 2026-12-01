import Foundation
import SwiftUI

struct GuideSheetView: View {
    @EnvironmentObject private var settings: SettingsManager
    @EnvironmentObject private var session: SessionState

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
                    HStack(alignment: .top, spacing: 16) {
                        configurationPanel
                            .frame(width: 340)
                        previewPanel
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    VStack(spacing: 8) {
                        // 与汉字字帖页一致：窄屏先滚动配置区，预览区保留主要高度。
                        ScrollView {
                            configurationPanel
                        }
                        .frame(maxHeight: min(420, geometry.size.height * 0.48))

                        Divider()

                        previewPanel
                            .frame(maxHeight: .infinity)
                    }
                }
            }
            .padding(12)
        }
        .background(Color(uiColor: settings.paperTexture.uiColor.withAlphaComponent(0.22)))
        // 左上角不再显示「引导线纸生成」长标题，只保留工具条图标。
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                InstrumentPickerMenu()
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                LineSwitchMenu()
            }
        }
        .onAppear {
            script = session.snapshot.westernNib
            refreshPreview()
        }
        .onChange(of: script) { newValue in
            session.snapshot.westernNib = newValue
            refreshPreview()
        }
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
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(L("guide.section.style"), systemImage: "paintbrush")
            styleGrid
            scriptNote

            sectionHeader(L("guide.section.layout"), systemImage: "ruler")
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(L("guide.xheight"))
                        Spacer()
                        Text("\(Int(xHeight)) pt").foregroundColor(.secondary)
                    }
                    Slider(value: $xHeight, in: 18...64, step: 1)
                }

                if script.supportsSlant {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(L("guide.slant"))
                            Spacer()
                            Text("\(Int(slant))°").foregroundColor(.secondary)
                        }
                        Slider(value: $slant, in: 0...15, step: 1)
                    }
                }

                HStack(spacing: 12) {
                    Text(L("guide.perRow"))
                    Spacer()
                    Stepper("\(lettersPerRow)", value: $lettersPerRow, in: 6...24)
                        .labelsHidden()
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(L("guide.margin"))
                        Spacer()
                        Text("\(Int(margin)) pt").foregroundColor(.secondary)
                    }
                    Slider(value: $margin, in: 20...80, step: 2)
                }

                Picker(L("settings.paper"), selection: $settings.paperSize) {
                    ForEach(PaperSize.allCases) { paper in
                        Text(paper.displayName).tag(paper)
                    }
                }
                .pickerStyle(.segmented)

                Toggle(L("guide.examples"), isOn: $showExamples)
            }
            .font(.subheadline)
            .padding(12)
            .background(Color(uiColor: .secondarySystemBackground))
            .cornerRadius(12)

            sectionHeader(L("guide.section.actions"), systemImage: "square.and.arrow.up")
            actionButtons
        }
    }

    private var styleGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8),
                            GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(NibStyle.allCases) { item in
                styleCard(item)
            }
        }
    }

    private func styleCard(_ item: NibStyle) -> some View {
        let selected = item == script
        let accent = Color(uiColor: settings.themeColor.uiColor)
        return Button { script = item } label: {
            VStack(spacing: 4) {
                Image(systemName: item.iconName)
                    .font(.system(size: 20))
                Text(item.displayName)
                    .font(.caption2)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .padding(.vertical, 4)
            .background(selected ? accent.opacity(0.14) : Color(uiColor: .secondarySystemBackground))
            .cornerRadius(10)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(selected ? accent : Color(uiColor: .separator),
                            lineWidth: selected ? 1.5 : 0.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.displayName)
    }

    private var scriptNote: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                Text(L("guide.section.note"))
                    .font(.caption.weight(.semibold))
            }
            Text(script.description)
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(Color(uiColor: .secondarySystemBackground).opacity(0.65))
        .cornerRadius(10)
    }

    @ViewBuilder
    private var actionButtons: some View {
        HStack(spacing: 6) {
            NavigationLink {
                WesternCreationView(showGuide: true, guideConfig: config)
            } label: {
                actionButton(title: L("guide.onScreen"), systemImage: "pencil.tip")
            }
            .buttonStyle(.bordered)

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

    private func sectionHeader(_ title: String, systemImage: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .foregroundColor(Color(uiColor: settings.themeColor.uiColor))
            Text(title)
                .font(.subheadline.weight(.semibold))
            Spacer()
        }
    }

    @ViewBuilder
    private var previewPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(L("guide.preview"), systemImage: "doc.text")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(script.displayName) · \(config.paper.displayName)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            ZStack {
                if let preview {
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
            .padding(8)
            .background(Color.white)
            .cornerRadius(10)
        }
        .padding(10)
        .background(Color(uiColor: .secondarySystemBackground).opacity(0.45))
        .cornerRadius(14)
    }

    private func refreshPreview() {
        preview = GuideSheetRenderer.previewImage(config: config, maxWidth: 760)
    }

    private func exportPNG() {
        guard let image = GuideSheetRenderer.previewImage(config: config, maxWidth: 1800),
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
