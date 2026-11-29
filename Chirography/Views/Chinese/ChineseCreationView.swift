import Foundation
import SwiftUI
import UIKit

struct ChineseCreationView: View {
    var initialText: String = ""
    var isTrace: Bool = false

    @EnvironmentObject private var settings: SettingsManager

    @State private var strokes: [InkStroke] = []
    @State private var redoStrokes: [InkStroke] = []
    @State private var ink: InkColor = .black
    @State private var paper: ChinesePaper = .rice
    @State private var frame: ChineseFrame = .none
    @State private var signature = ""
    @State private var signatureVertical = true
    @State private var signaturePosition = CGPoint(x: 0.18, y: 0.72)
    @State private var sealText = ""
    @State private var sealPosition = CGPoint(x: 0.22, y: 0.84)
    @State private var sealStyle: SealStyle = .zhuWen
    @State private var showingOverlaySheet = false
    @State private var shareItem: ShareItem?
    @State private var canvasSize: CGSize = CGSize(width: 1000, height: 1200)

    private var traceCharacters: [String] {
        Array(initialText.filter { !$0.isWhitespace }.prefix(30)).map { String($0) }
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                InkCanvasView(strokes: $strokes,
                              brushStyle: .brush,
                              inkColor: ink,
                              baseWidth: 9,
                              sensitivity: CGFloat(settings.sensitivity),
                              paperColor: paper.uiColor)

                if isTrace && !traceCharacters.isEmpty {
                    traceOverlay
                        .allowsHitTesting(false)
                }

                if !signature.isEmpty {
                    signatureOverlay
                }

                if sealText.count >= 2 {
                    sealOverlay
                }
            }
            .coordinateSpace(name: "canvas")
            .background(paper == .dark ? Color.black : Color(uiColor: paper.uiColor))
            .onAppear { canvasSize = geometry.size }
            .onChange(of: geometry.size) { newSize in canvasSize = newSize }
        }
        .navigationTitle(L("create.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Picker(L("create.brush"), selection: $ink) {
                        ForEach(InkColor.allCases) { color in
                            Text(color.displayName).tag(color)
                        }
                    }
                    Picker(L("create.bg"), selection: $paper) {
                        ForEach(ChinesePaper.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    Picker(L("create.frame"), selection: $frame) {
                        ForEach(ChineseFrame.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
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

                Button { showingOverlaySheet = true } label: {
                    Label(L("create.signature"), systemImage: "pencil.and.outline")
                }

                Menu {
                    Button(L("common.save")) { saveToGallery() }
                    Button(L("common.png")) { exportPNG() }
                    Button(L("common.pdf")) { exportPDF() }
                } label: {
                    Label(L("common.share"), systemImage: "square.and.arrow.up")
                }
            }
        }
        .sheet(isPresented: $showingOverlaySheet) { overlayEditor }
        .sheet(item: $shareItem) { item in ShareSheet(items: [item.url]) }
    }

    private var traceOverlay: some View {
        VStack(spacing: 0) {
            ForEach(0..<max(1, (traceCharacters.count + 4) / 5), id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<5) { column in
                        let index = row * 5 + column
                        if index < traceCharacters.count {
                            Text(traceCharacters[index])
                                .font(.system(size: 58, weight: .light))
                                .foregroundColor(Color(uiColor: InkColor.cinnabar.uiColor.withAlphaComponent(0.16)))
                                .frame(width: 70, height: 70)
                        } else {
                            Color.clear.frame(width: 70, height: 70)
                        }
                    }
                }
            }
        }
    }

    private var signatureOverlay: some View {
        Text(signatureVertical
             ? Array(signature).map(String.init).joined(separator: "\n")
             : signature)
            .multilineTextAlignment(.center)
            .font(.system(size: max(14, canvasSize.width * 0.022)))
            .foregroundColor(Color(uiColor: paper == .dark
                                   ? UIColor(red: 0.90, green: 0.89, blue: 0.84, alpha: 1)
                                   : InkColor.black.uiColor))
            .position(x: signaturePosition.x * canvasSize.width,
                      y: signaturePosition.y * canvasSize.height)
            .gesture(DragGesture(coordinateSpace: .named("canvas"))
                .onChanged { value in
                    signaturePosition = CGPoint(
                        x: min(1, max(0, value.location.x / max(1, canvasSize.width))),
                        y: min(1, max(0, value.location.y / max(1, canvasSize.height))))
                })
    }

    private var sealOverlay: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4)
                .stroke(Color(uiColor: InkColor.cinnabar.uiColor),
                        lineWidth: sealStyle == .baiWen ? 0 : 2)
            if sealStyle == .baiWen {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(uiColor: InkColor.cinnabar.uiColor))
            }
            Text(String(sealText.prefix(4)))
                .font(.system(size: max(12, canvasSize.width * 0.022)))
                .foregroundColor(sealStyle == .baiWen
                                 ? Color(uiColor: paper.uiColor)
                                 : Color(uiColor: InkColor.cinnabar.uiColor))
        }
        .frame(width: max(44, canvasSize.width * 0.10),
               height: max(44, canvasSize.width * 0.10))
        .position(x: sealPosition.x * canvasSize.width,
                  y: sealPosition.y * canvasSize.height)
        .gesture(DragGesture(coordinateSpace: .named("canvas"))
            .onChanged { value in
                sealPosition = CGPoint(
                    x: min(1, max(0, value.location.x / max(1, canvasSize.width))),
                    y: min(1, max(0, value.location.y / max(1, canvasSize.height))))
            })
    }

    private var overlayEditor: some View {
        NavigationStack {
            Form {
                Section(L("create.signature")) {
                    TextField(L("create.signature.placeholder"), text: $signature)
                    Picker("", selection: $signatureVertical) {
                        Text(L("create.vertical")).tag(true)
                        Text(L("create.horizontal")).tag(false)
                    }
                    .pickerStyle(.segmented)
                }
                Section(L("create.seal")) {
                    TextField(L("create.seal.text"), text: $sealText)
                    Picker("", selection: $sealStyle) {
                        ForEach(SealStyle.allCases) { style in
                            Text(style.displayName).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    Text(L("create.tip"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(L("create.signature"))
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("common.done")) { showingOverlaySheet = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func artwork() -> UIImage? {
        let size = canvasSize.width > 10 ? canvasSize : CGSize(width: 1000, height: 1200)
        let canvas = InkRenderer.image(strokes: strokes, size: size, background: paper.uiColor)
        var options = ArtworkOptions.chinese(paper: paper.uiColor, frame: frame)
        options.signature = signature
        options.signatureVertical = signatureVertical
        options.signaturePosition = signaturePosition
        options.sealText = sealText
        options.sealPosition = sealPosition
        options.sealStyle = sealStyle
        return ExportCompositor.compose(canvas: canvas, options: options)
    }

    private func saveToGallery() {
        guard let image = artwork() else { return }
        let title = initialText.isEmpty ? "创作" : String(initialText.prefix(12))
        _ = GalleryStore.shared.save(image: image, line: .chinese, title: title)
    }

    private func exportPNG() {
        guard let image = artwork(),
              let data = image.pngData(),
              let url = try? FileSaver.temporaryFile(data: data,
                                                     name: "墨引书法-作品",
                                                     fileExtension: "png") else { return }
        shareItem = ShareItem(url: url)
    }

    private func exportPDF() {
        guard let image = artwork() else { return }
        let data = ExportCompositor.pdfData(image: image)
        if let url = try? FileSaver.temporaryFile(data: data,
                                                  name: "墨引书法-作品",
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
