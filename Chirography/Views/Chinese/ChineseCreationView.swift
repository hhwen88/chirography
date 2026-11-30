import Foundation
import SwiftUI
import UIKit

struct ChineseCreationView: View {
    var initialText: String = ""
    var isTrace: Bool = false
    var traceStyle: CalligraphyStyle = .kai
    var traceTexture: PaperTexture = .rice
    var traceGrid: GridStyle = .tian
    var traceAlpha: CGFloat = 0.28

    @EnvironmentObject private var settings: SettingsManager
    @EnvironmentObject private var session: SessionState

    @State private var strokes: [InkStroke] = []
    @State private var redoStrokes: [InkStroke] = []
    @State private var showingOverlaySheet = false
    @State private var shareItem: ShareItem?
    @State private var canvasSize: CGSize = CGSize(width: 1000, height: 1200)
    @State private var traceText: String = ""
    @State private var showTraceLibrary = false
    @State private var evaluation: TraceEvaluation?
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

    private var paperColor: UIColor { settings.paperTexture.uiColor }

    private var signaturePosition: CGPoint {
        CGPoint(x: session.snapshot.signatureX * canvasSize.width,
                y: session.snapshot.signatureY * canvasSize.height)
    }

    private var sealPosition: CGPoint {
        CGPoint(x: session.snapshot.sealX * canvasSize.width,
                y: session.snapshot.sealY * canvasSize.height)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                InkCanvasView(strokes: $strokes,
                              brushStyle: settings.instrument.brushStyle,
                              inkColor: session.snapshot.chineseInk,
                              baseWidth: settings.instrument.baseWidth,
                              sensitivity: CGFloat(settings.sensitivity),
                              paperColor: paperColor)

                if isTrace && !traceCharacters.isEmpty {
                    traceOverlay
                        .allowsHitTesting(false)
                }

                frameOverlay
                    .allowsHitTesting(false)

                if !session.snapshot.signature.isEmpty {
                    signatureOverlay
                }

                if session.snapshot.sealText.count >= 2 {
                    sealOverlay
                }
            }
            .coordinateSpace(name: "canvas")
            .background(Color(uiColor: paperColor))
            .onAppear {
                canvasSize = geometry.size
                if traceText.isEmpty { traceText = initialText }
                if isTrace {
                    // 从「字帖」进入临摹时，完整继承当时选择的书体、纸质、格型与描红浓度。
                    session.snapshot.traceStyle = traceStyle
                    session.snapshot.traceGrid = traceGrid
                    session.snapshot.traceAlpha = Double(traceAlpha)
                    settings.paperTexture = traceTexture
                }
            }
            .onChange(of: geometry.size) { newSize in canvasSize = newSize }
        }
        .navigationTitle(isTrace ? L("trace.title") : L("create.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                InstrumentPickerMenu()
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Picker(L("create.brush"), selection: $session.snapshot.chineseInk) {
                        ForEach(InkColor.allCases) { color in
                            Text(color.displayName).tag(color)
                        }
                    }
                    Picker(L("create.bg"), selection: $settings.paperTexture) {
                        ForEach(PaperTexture.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    Picker(L("create.frame"), selection: $session.snapshot.chineseFrame) {
                        ForEach(ChineseFrame.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    if isTrace {
                        Picker(L("style.title"), selection: $session.snapshot.traceStyle) {
                            ForEach(CalligraphyStyle.allCases) { item in
                                Text(item.displayName).tag(item)
                            }
                        }
                        Picker(L("copybook.grid"), selection: $session.snapshot.traceGrid) {
                            ForEach(GridStyle.allCases) { item in
                                Text(item.displayName).tag(item)
                            }
                        }
                    }
                    Divider()
                    Button { showingOverlaySheet = true } label: {
                        Label(L("create.signature"), systemImage: "signature")
                    }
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
        // 用 item 绑定，避免结果与 isPresented 两个状态不同步导致空白页。
        .sheet(item: $evaluation) { result in
            TraceResultView(evaluation: result)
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
                    Button { evaluateTrace() } label: {
                        Label(L("trace.score"), systemImage: "star.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(strokes.isEmpty)
                }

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
        let cell = max(44, min(canvasSize.width / 5, canvasSize.height / 4))
        let columns = 5
        let rows = max(1, (traceCharacters.count + columns - 1) / columns)
        let gridColor = Color(uiColor: UIColor(red: 0.82, green: 0.72, blue: 0.64, alpha: 0.5))

        return VStack(spacing: 0) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<columns, id: \.self) { column in
                        let index = row * columns + column
                        ZStack {
                            Rectangle()
                                .stroke(gridColor, lineWidth: 0.8)
                            Path { path in
                                guard session.snapshot.traceGrid != .blank else { return }
                                path.move(to: CGPoint(x: cell / 2, y: 0))
                                path.addLine(to: CGPoint(x: cell / 2, y: cell))
                                path.move(to: CGPoint(x: 0, y: cell / 2))
                                path.addLine(to: CGPoint(x: cell, y: cell / 2))
                                if session.snapshot.traceGrid == .mi {
                                    path.move(to: .zero)
                                    path.addLine(to: CGPoint(x: cell, y: cell))
                                    path.move(to: CGPoint(x: cell, y: 0))
                                    path.addLine(to: CGPoint(x: 0, y: cell))
                                }
                            }
                            .stroke(gridColor.opacity(0.75), lineWidth: 0.6)
                            if index < traceCharacters.count {
                                Text(traceCharacters[index])
                                    .font(Font(session.snapshot.traceStyle.uiFont(size: cell * 0.74)))
                                    .foregroundColor(Color(uiColor: UIColor(
                                        red: 196/255, green: 75/255, blue: 60/255,
                                        alpha: CGFloat(session.snapshot.traceAlpha))))
                            }
                        }
                        .frame(width: cell, height: cell)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var frameOverlay: some View {
        let frame = session.snapshot.chineseFrame
        if frame != .none {
            let side = min(canvasSize.width, canvasSize.height)
            let inset = frame.paddingRatio * side
            ZStack {
                if frame == .mat || frame == .scroll {
                    Color(uiColor: paperColor)
                        .opacity(0.92)
                        .padding(inset * 0.45)
                }
                RoundedRectangle(cornerRadius: frame == .scroll ? 10 : 2)
                    .stroke(frameStrokeColor,
                            lineWidth: frame == .gallery ? 6 : (frame == .mat ? 3 : 2))
                    .padding(inset)
            }
        }
    }

    private var frameStrokeColor: Color {
        settings.paperTexture == .ink
            ? Color.white.opacity(0.55)
            : Color(uiColor: UIColor(red: 0.55, green: 0.42, blue: 0.30, alpha: 1))
    }

    private var signatureOverlay: some View {
        Text(session.snapshot.signatureVertical
             ? Array(session.snapshot.signature).map { String($0) }.joined(separator: "\n")
             : session.snapshot.signature)
            .multilineTextAlignment(.center)
            .font(.system(size: max(14, canvasSize.width * 0.022)))
            .foregroundColor(Color(uiColor: settings.paperTexture == .ink
                                   ? UIColor(red: 0.90, green: 0.89, blue: 0.84, alpha: 1)
                                   : InkColor.black.uiColor))
            .position(x: signaturePosition.x, y: signaturePosition.y)
            .gesture(DragGesture(coordinateSpace: .named("canvas"))
                .onChanged { value in
                    session.snapshot.signatureX = min(1, max(0, value.location.x / max(1, canvasSize.width)))
                    session.snapshot.signatureY = min(1, max(0, value.location.y / max(1, canvasSize.height)))
                })
    }

    private var sealOverlay: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4)
                .stroke(Color(uiColor: InkColor.cinnabar.uiColor),
                        lineWidth: session.snapshot.sealStyle == .baiWen ? 0 : 2)
            if session.snapshot.sealStyle == .baiWen {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(uiColor: InkColor.cinnabar.uiColor))
            }
            Text(String(session.snapshot.sealText.prefix(4)))
                .font(.system(size: max(12, canvasSize.width * 0.022)))
                .foregroundColor(session.snapshot.sealStyle == .baiWen
                                 ? Color(uiColor: paperColor)
                                 : Color(uiColor: InkColor.cinnabar.uiColor))
        }
        .frame(width: max(44, canvasSize.width * 0.10),
               height: max(44, canvasSize.width * 0.10))
        .position(x: sealPosition.x, y: sealPosition.y)
        .gesture(DragGesture(coordinateSpace: .named("canvas"))
            .onChanged { value in
                session.snapshot.sealX = min(1, max(0, value.location.x / max(1, canvasSize.width)))
                session.snapshot.sealY = min(1, max(0, value.location.y / max(1, canvasSize.height)))
            })
    }

    private var overlayEditor: some View {
        NavigationStack {
            Form {
                Section(L("create.signature")) {
                    TextField(L("create.signature.placeholder"), text: $session.snapshot.signature)
                    Picker("", selection: $session.snapshot.signatureVertical) {
                        Text(L("create.vertical")).tag(true)
                        Text(L("create.horizontal")).tag(false)
                    }
                    .pickerStyle(.segmented)
                }
                Section(L("create.seal")) {
                    TextField(L("create.seal.text"), text: $session.snapshot.sealText)
                    Picker("", selection: $session.snapshot.sealStyle) {
                        ForEach(SealStyle.allCases) { style in
                            Text(style.displayName).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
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

    private func artwork() -> UIImage? {
        let size = canvasSize.width > 10 ? canvasSize : CGSize(width: 1000, height: 1200)
        let canvas = InkRenderer.image(strokes: strokes, size: size, background: paperColor)
        var options = ArtworkOptions.chinese(paper: paperColor,
                                             frame: session.snapshot.chineseFrame)
        options.signature = session.snapshot.signature
        options.signatureVertical = session.snapshot.signatureVertical
        options.signaturePosition = signaturePosition
        options.sealText = session.snapshot.sealText
        options.sealPosition = sealPosition
        options.sealStyle = session.snapshot.sealStyle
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
