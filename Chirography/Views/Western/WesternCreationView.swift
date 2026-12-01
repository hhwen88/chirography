import Foundation
import SwiftUI
import UIKit

struct WesternCreationView: View {
    var guideConfig: GuideSheetConfiguration

    @EnvironmentObject private var settings: SettingsManager
    @EnvironmentObject private var session: SessionState

    @State private var strokes: [InkStroke] = []
    @State private var redoStrokes: [InkStroke] = []
    @State private var forceShowGuides: Bool
    @State private var showingExportSheet = false
    @State private var shareItem: ShareItem?
    @State private var saveConfirmation = false
    @State private var canvasSize: CGSize = CGSize(width: 1000, height: 1200)

    init(showGuide: Bool = false, guideConfig: GuideSheetConfiguration = .default) {
        self.guideConfig = guideConfig
        _forceShowGuides = State(initialValue: showGuide)
    }

    private var showGuide: Bool { session.snapshot.westernShowGuides }

    private var effectiveGuideConfig: GuideSheetConfiguration {
        var config = guideConfig
        config.script = session.snapshot.westernNib
        config.paperColor = session.snapshot.westernPaper.uiColor
        return config
    }

    private var guideImage: UIImage? {
        guard showGuide else { return nil }
        return GuideSheetRenderer.canvasGuideImage(config: effectiveGuideConfig, size: canvasSize)
    }

    private var paperColor: UIColor { session.snapshot.westernPaper.uiColor }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                InkCanvasView(strokes: $strokes,
                              brushStyle: settings.westernInstrument.brushStyle,
                              inkColor: .black,
                              baseWidth: settings.westernInstrument.baseWidth
                                  * session.snapshot.westernNib.widthFactor,
                              sensitivity: CGFloat(settings.sensitivity),
                              paperColor: paperColor,
                              paperGrain: session.snapshot.westernPaper.grain,
                              guideImage: guideImage)

                frameOverlay
                    .allowsHitTesting(false)
            }
            .coordinateSpace(name: "canvas")
            .onAppear {
                canvasSize = geometry.size
                if forceShowGuides { session.snapshot.westernShowGuides = true }
            }
            .onChange(of: geometry.size) { newSize in canvasSize = newSize }
        }
        .background(Color(uiColor: paperColor))
        .navigationTitle(L("western.create.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                WesternInstrumentPickerMenu()
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Picker(L("guide.script"), selection: $session.snapshot.westernNib) {
                        ForEach(NibStyle.allCases) { style in
                            Text(style.displayName).tag(style)
                        }
                    }
                    .onChange(of: session.snapshot.westernNib) { newValue in
                        settings.westernInstrument = newValue.recommendedInstrument
                    }
                    Picker(L("western.paper.title"), selection: $session.snapshot.westernPaper) {
                        ForEach(WesternPaper.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    Text(session.snapshot.westernPaper.paperDescription)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Picker(L("create.frame"), selection: $session.snapshot.westernFrame) {
                        ForEach(WesternFrame.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    Toggle(L("guide.showLines"), isOn: $session.snapshot.westernShowGuides)
                } label: {
                    Image(systemName: "paintbrush")
                }
            }

            ToolbarItemGroup(placement: .bottomBar) {
                Button { undo() } label: {
                    Label(L("common.undo"), systemImage: "arrow.uturn.backward")
                }
                .disabled(strokes.isEmpty)

                Button { redo() } label: {
                    Label(L("common.redo"), systemImage: "arrow.uturn.forward")
                }
                .disabled(redoStrokes.isEmpty)

                Button { clearCanvas() } label: {
                    Label(L("common.clear"), systemImage: "trash")
                }
                .disabled(strokes.isEmpty)

                Button {
                    saveToGallery()
                    saveConfirmation = true
                } label: {
                    Label(L("common.save"), systemImage: "square.and.arrow.down")
                }
                .tint(Color(uiColor: settings.themeColor.uiColor))

                Button { showingExportSheet = true } label: {
                    Label(L("common.share"), systemImage: "square.and.arrow.up")
                }
            }
        }
        .sheet(isPresented: $showingExportSheet) { exportSheet }
        .sheet(item: $shareItem) { item in ShareSheet(items: [item.url]) }
        .alert(L("create.saved"), isPresented: $saveConfirmation) {
            Button(L("common.done"), role: .cancel) {}
        }
    }

    @ViewBuilder
    private var frameOverlay: some View {
        let frame = session.snapshot.westernFrame
        if frame != .none {
            let inset: CGFloat = frame == .thick ? 18 : 10
            ZStack {
                if frame == .oval {
                    Ellipse()
                        .stroke(Color(uiColor: UIColor(red: 0.25, green: 0.31, blue: 0.38, alpha: 1)),
                                lineWidth: CGFloat(frame.lineWidth))
                } else {
                    RoundedRectangle(cornerRadius: frame == .thin ? 2 : 4)
                        .stroke(Color(uiColor: UIColor(red: 0.25, green: 0.31, blue: 0.38, alpha: 1)),
                                lineWidth: CGFloat(frame.lineWidth))
                }
            }
            .padding(inset)
        }
    }

    private var exportSheet: some View {
        NavigationStack {
            Form {
                Picker("", selection: $session.snapshot.westernExportSize) {
                    ForEach(ExportCanvasSize.allCases) { size in
                        Text(size.displayName).tag(size)
                    }
                }
                .pickerStyle(.segmented)

                Toggle(L("guide.keepLines"), isOn: $session.snapshot.westernKeepGuides)

                Button(L("common.save")) { saveToGallery() }
                Button(L("common.png")) { exportPNG() }
                Button(L("common.pdf")) { exportPDF() }
            }
            .navigationTitle(L("common.share"))
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("common.done")) { showingExportSheet = false }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func artwork() -> UIImage? {
        let size = canvasSize.width > 10 ? canvasSize : CGSize(width: 1000, height: 1200)
        let canvas = InkRenderer.image(strokes: strokes, size: size, background: paperColor,
                                       grain: session.snapshot.westernPaper.grain)
        let options = ArtworkOptions.western(paper: paperColor,
                                             frame: session.snapshot.westernFrame,
                                             target: session.snapshot.westernExportSize.targetSize,
                                             guides: guideImage,
                                             keepGuides: session.snapshot.westernKeepGuides && showGuide)
        return ExportCompositor.compose(canvas: canvas, options: options)
    }

    private func saveToGallery() {
        guard let image = artwork() else { return }
        _ = GalleryStore.shared.save(image: image, line: .western,
                                     title: session.snapshot.westernNib.displayName)
    }

    private func exportPNG() {
        guard let image = artwork(),
              let data = image.pngData(),
              let url = try? FileSaver.temporaryFile(data: data,
                                                     name: "Chirography-Artwork",
                                                     fileExtension: "png") else { return }
        shareItem = ShareItem(url: url)
    }

    private func exportPDF() {
        guard let image = artwork() else { return }
        let data = ExportCompositor.pdfData(image: image)
        if let url = try? FileSaver.temporaryFile(data: data,
                                                  name: "Chirography-Artwork",
                                                  fileExtension: "pdf") {
            shareItem = ShareItem(url: url)
        }
    }

    private func undo() {
        guard !strokes.isEmpty else { return }
        redoStrokes.append(strokes.removeLast())
    }

    private func redo() {
        guard !redoStrokes.isEmpty else { return }
        strokes.append(redoStrokes.removeLast())
    }

    private func clearCanvas() {
        redoStrokes.append(contentsOf: strokes)
        strokes.removeAll()
    }
}
