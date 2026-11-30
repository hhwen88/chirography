import Foundation
import SwiftUI
import UIKit

struct WesternCreationView: View {
    var guideConfig: GuideSheetConfiguration

    @State private var showGuide: Bool

    @EnvironmentObject private var settings: SettingsManager

    init(showGuide: Bool = false, guideConfig: GuideSheetConfiguration = .default) {
        self.guideConfig = guideConfig
        _showGuide = State(initialValue: showGuide)
    }

    @State private var strokes: [InkStroke] = []
    @State private var redoStrokes: [InkStroke] = []
    @State private var nib: NibStyle = .italic
    @State private var paper: WesternPaper = .pure
    @State private var frame: WesternFrame = .thin
    @State private var exportSize: ExportCanvasSize = .original
    @State private var keepGuides = false
    @State private var showingExportSheet = false
    @State private var shareItem: ShareItem?
    @State private var saveConfirmation = false
    @State private var canvasSize: CGSize = CGSize(width: 1000, height: 1200)

    private var guideImage: UIImage? {
        guard showGuide else { return nil }
        return GuideSheetRenderer.canvasGuideImage(config: guideConfig, size: canvasSize)
    }

    var body: some View {
        GeometryReader { geometry in
            InkCanvasView(strokes: $strokes,
                          brushStyle: nib == .italic ? .italic : .copperplate,
                          inkColor: .black,
                          baseWidth: nib == .italic ? 9 : 7,
                          sensitivity: CGFloat(settings.sensitivity),
                          paperColor: paper.uiColor,
                          guideImage: guideImage)
                .onAppear { canvasSize = geometry.size }
                .onChange(of: geometry.size) { newSize in canvasSize = newSize }
        }
        .background(Color(uiColor: paper.uiColor))
        .navigationTitle(L("western.create.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Picker(L("western.pen"), selection: $nib) {
                        ForEach(NibStyle.allCases) { style in
                            Text(style.displayName).tag(style)
                        }
                    }
                    Picker(L("create.bg"), selection: $paper) {
                        ForEach(WesternPaper.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    Picker(L("create.frame"), selection: $frame) {
                        ForEach(WesternFrame.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    Toggle(L("guide.showLines"), isOn: $showGuide)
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

    private var exportSheet: some View {
        NavigationStack {
            Form {
                Picker("", selection: $exportSize) {
                    ForEach(ExportCanvasSize.allCases) { size in
                        Text(size.displayName).tag(size)
                    }
                }
                .pickerStyle(.segmented)

                Toggle(L("guide.keepLines"), isOn: $keepGuides)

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
        let canvas = InkRenderer.image(strokes: strokes, size: size, background: paper.uiColor)
        let options = ArtworkOptions.western(paper: paper.uiColor,
                                             frame: frame,
                                             target: exportSize.targetSize,
                                             guides: guideImage,
                                             keepGuides: keepGuides && showGuide)
        return ExportCompositor.compose(canvas: canvas, options: options)
    }

    private func saveToGallery() {
        guard let image = artwork() else { return }
        _ = GalleryStore.shared.save(image: image, line: .western, title: nib.displayName)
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
