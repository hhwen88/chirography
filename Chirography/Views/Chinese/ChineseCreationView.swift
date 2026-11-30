import Foundation
import SwiftUI
import UIKit

struct ChineseCreationView: View {
    var initialText: String = ""
    var isTrace: Bool = false
    var traceStyle: CalligraphyStyle = .kai
    var traceTexture: PaperTexture = .rice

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
    @State private var traceText: String = ""
    @State private var showTraceLibrary = false
    @State private var evaluation: TraceEvaluation?
    @State private var showEvaluation = false
    @State private var showProgress = false
    @State private var showExportOptions = false
    @State private var saveConfirmation = false

    private let scorer = TracingScorer.shared

    private var activeTraceText: String {
        traceText.isEmpty ? initialText : traceText
    }

    private var traceCharacters: [String] {
        Array(activeTraceText.filter { !$0.isWhitespace }.prefix(30)).map { String($0) }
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
            .onAppear {
                canvasSize = geometry.size
                if traceText.isEmpty { traceText = initialText }
            }
            .onChange(of: geometry.size) { newSize in canvasSize = newSize }
        }
        .navigationTitle(isTrace ? L("trace.title") : L("create.title"))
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
                    Divider()
                    if isTrace {
                        Button { showTraceLibrary = true } label: {
                            Label(L("trace.change"), systemImage: "books.vertical")
                        }
                        Button { showProgress = true } label: {
                            Label(L("progress.title"), systemImage: "chart.line.uptrend.xyaxis")
                        }
                    }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            toolbar
        }
        .sheet(isPresented: $showingOverlaySheet) { overlayEditor }
        .sheet(item: $shareItem) { item in ShareSheet(items: [item.url]) }
        .sheet(isPresented: $showTraceLibrary) {
            CopybookLibraryView { entry in
                traceText = entry.text
                strokes = []
                redoStrokes = []
                showTraceLibrary = false
            }
        }
        .sheet(isPresented: $showEvaluation) {
            if let evaluation = evaluation {
                TraceResultView(evaluation: evaluation)
            }
        }
        .sheet(isPresented: $showProgress) { TraceProgressView() }
        .sheet(isPresented: $showExportOptions) { exportOptionsSheet }
        .alert(L("create.saved"), isPresented: $saveConfirmation) {
            Button(L("common.done"), role: .cancel) {}
        }
    }

    private var toolbar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Button { undo() } label: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .disabled(strokes.isEmpty)
                Button { redo() } label: {
                    Image(systemName: "arrow.uturn.forward")
                }
                .disabled(redoStrokes.isEmpty)
                Button { clearCanvas() } label: {
                    Image(systemName: "trash")
                }
                .disabled(strokes.isEmpty)

                Spacer()

                if isTrace {
                    Button {
                        evaluateTrace()
                    } label: {
                        Label(L("trace.score"), systemImage: "star.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(strokes.isEmpty)
                }

                // 明确的保存按钮。
                Button {
                    saveToGallery()
                    saveConfirmation = true
                } label: {
                    Label(L("common.save"), systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(uiColor: settings.themeColor.uiColor))

                Button { showExportOptions = true } label: {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial)
    }

    private var traceOverlay: some View {
        VStack(spacing: 0) {
            ForEach(0..<max(1, (traceCharacters.count + 4) / 5), id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<5) { column in
                        let index = row * 5 + column
                        ZStack {
                            RoundedRectangle(cornerRadius: 2)
                                .stroke(Color(uiColor: UIColor(red: 0.82, green: 0.72, blue: 0.64, alpha: 0.5)), lineWidth: 0.8)
                            if index < traceCharacters.count {
                                Text(traceCharacters[index])
                                    .font(.system(size: 46, weight: .light))
                                    .foregroundColor(Color(uiColor: InkColor.cinnabar.uiColor.withAlphaComponent(0.18)))
                            }
                        }
                        .frame(width: 60, height: 60)
                    }
                }
            }
        }
    }

    private var signatureOverlay: some View {
        Text(signatureVertical
             ? signature.map { String($0) }.joined(separator: "\n")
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
                    Button { showOverlayEditorClose() } label: {
                        Text(L("create.signature"))
                    }
                }
            }
            .navigationTitle(L("create.signature"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("common.done")) { showingOverlaySheet = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var exportOptionsSheet: some View {
        NavigationStack {
            Form {
                Section(L("export.title")) {
                    Button {
                        exportPNG()
                        showExportOptions = false
                    } label: {
                        Label(L("common.png"), systemImage: "photo")
                    }
                    Button {
                        exportPDF()
                        showExportOptions = false
                    } label: {
                        Label(L("common.pdf"), systemImage: "doc.richtext")
                    }
                }
                Section {
                    Text(L("export.both"))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle(L("common.share"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("common.done")) { showExportOptions = false }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func showOverlayEditorClose() {
        showingOverlaySheet = false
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
        let title = activeTraceText.isEmpty ? L("create.title") : String(activeTraceText.prefix(12))
        _ = GalleryStore.shared.save(image: image, line: .chinese, title: title)
    }

    private func evaluateTrace() {
        let firstChar = traceCharacters.first ?? "永"
        let standard = StrokeOrderStore.shared.strokes(for: firstChar)
        let rect = CGRect(x: 0, y: 0, width: max(1, canvasSize.width), height: max(1, canvasSize.height))
        evaluation = scorer.evaluate(userStrokes: strokes, standardStrokes: standard,
                                     character: firstChar, in: rect)
        showEvaluation = true
    }

    private func exportPNG() {
        guard let image = artwork(),
              let data = image.pngData(),
              let url = try? FileSaver.temporaryFile(data: data,
                                                     name: L("app.name") + "-" + L("common.png"),
                                                     fileExtension: "png") else { return }
        shareItem = ShareItem(url: url)
    }

    private func exportPDF() {
        guard let image = artwork() else { return }
        let data = ExportCompositor.pdfData(image: image)
        if let url = try? FileSaver.temporaryFile(data: data,
                                                  name: L("app.name") + "-" + L("common.pdf"),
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
