import Foundation
import SwiftUI
import UIKit

struct ChineseCreationView: View {
    var initialText: String = ""
    var isTrace: Bool = false
    var traceStyle: CalligraphyStyle = .kai
    var traceTexture: ChinesePaper = .banShengShu
    var traceGrid: GridStyle = .tian
    var traceAlpha: CGFloat = 0.28
    /// 从字帖带入的列数，决定描红网格排布；1 列时单字大格居中。
    var traceCols: Int = 5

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
    @State private var signatureName = ""
    @State private var showSignatureQuick = false
    /// 当前选中的画布叠加层；只有选中后才显示删除按钮，避免落款未选中时出现「×」。
    @State private var selectedOverlay: OverlayTarget?
    /// 当前字帖库条目索引；-1 表示自定义文本或尚未定位。
    /// 用显式状态跟踪，避免每次靠文本匹配（自定义文本永远匹配不到，按钮会永久禁用）。
    @State private var currentBookIndex: Int = -1

    private enum OverlayTarget {
        case signature
        case seal
    }

    private let scorer = TracingScorer.shared
    private let library = CopybookLibrary.shared

    private var activeTraceText: String {
        traceText.isEmpty ? initialText : traceText
    }

    /// 当前书体：旧数据里的 maobi 归位到楷书，保证字帖筛选与渲染一致。
    private var currentStyle: CalligraphyStyle { normalizedStyle(session.snapshot.traceStyle) }

    /// 与当前书体相同的字帖集合；上一组/下一组只在这个集合里移动。
    private var sameStyleBooks: [CopybookEntry] {
        let style = currentStyle
        return library.allBooks.filter { normalizedStyle($0.calligraphyStyle) == style }
    }

    /// 当前字帖在同书体集合中的位置；-1 表示自定义文本或书体已切换。
    private var currentGroupIndex: Int {
        guard currentBookIndex >= 0,
              library.allBooks.indices.contains(currentBookIndex) else { return -1 }
        let book = library.allBooks[currentBookIndex]
        guard normalizedStyle(book.calligraphyStyle) == currentStyle else { return -1 }
        return sameStyleBooks.firstIndex { $0.id == book.id } ?? -1
    }

    private var hasPreviousGroup: Bool {
        if currentGroupIndex >= 0 { return currentGroupIndex > 0 }
        return !sameStyleBooks.isEmpty
    }

    private var hasNextGroup: Bool {
        if currentGroupIndex >= 0 { return sameStyleBooks.indices.contains(currentGroupIndex + 1) }
        return !sameStyleBooks.isEmpty
    }

    private func normalizedStyle(_ style: CalligraphyStyle) -> CalligraphyStyle {
        style == .maobi ? .kai : style
    }

    private var traceCharacters: [String] {
        Array(activeTraceText.filter { !$0.isWhitespace }.prefix(30)).map { String($0) }
    }

    private var paperColor: UIColor { settings.chinesePaper.uiColor }

    private var signaturePosition: CGPoint {
        CGPoint(x: session.snapshot.signatureX * canvasSize.width,
                y: session.snapshot.signatureY * canvasSize.height)
    }

    private var sealPosition: CGPoint {
        CGPoint(x: session.snapshot.sealX * canvasSize.width,
                y: session.snapshot.sealY * canvasSize.height)
    }

    private var showsSignatureDelete: Bool {
        selectedOverlay == .signature && !session.snapshot.signature.isEmpty
    }

    private var showsSealDelete: Bool {
        selectedOverlay == .seal && session.snapshot.sealText.count >= 2
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                InkCanvasView(strokes: $strokes,
                              brushStyle: settings.instrument.brushStyle,
                              inkColor: session.snapshot.chineseInk,
                              baseWidth: settings.instrument.baseWidth,
                              sensitivity: CGFloat(settings.sensitivity),
                              paperColor: paperColor,
                              paperGrain: settings.chinesePaper.grain,
                              inkAbsorption: settings.chinesePaper.inkAbsorption)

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
                    settings.chinesePaper = traceTexture
                    // 定位当前字帖在库中的位置，让上一组/下一组立即可用。
                    if currentBookIndex < 0 { currentBookIndex = bookIndex(for: activeTraceText) }
                }
                // 兼容旧数据：毛笔不是书体，归位到楷书，避免 Picker 无选中项。
                if session.snapshot.traceStyle == .maobi { session.snapshot.traceStyle = .kai }
            }
            .onChange(of: geometry.size) { newSize in canvasSize = newSize }
            // 重新落笔即视为取消选中，删除按钮自动收起。
            .onChange(of: strokes.count) { _ in selectedOverlay = nil }
            .onChange(of: session.snapshot.signature) { newValue in
                if newValue.isEmpty && selectedOverlay == .signature { selectedOverlay = nil }
            }
            .onChange(of: session.snapshot.sealText) { newValue in
                if newValue.count < 2 && selectedOverlay == .seal { selectedOverlay = nil }
            }
            .onChange(of: session.snapshot.traceStyle) { _ in
                guard isTrace else { return }
                // 切换书体后，把当前文本重新定位到该书体的字帖；找不到则回到未定位状态。
                currentBookIndex = bookIndex(for: activeTraceText)
            }
        }
        .navigationTitle(isTrace ? L("trace.title") : L("create.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                InstrumentPickerMenu()
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 12) {
                    // 上一组 / 下一组：放在导航栏，避免挤占底部工具栏导致「评分」换行。
                    if isTrace {
                        HStack(spacing: 4) {
                            Button { switchGroup(by: -1) } label: {
                                Image(systemName: "chevron.left")
                            }
                            .disabled(!hasPreviousGroup)
                            .accessibilityLabel(L("trace.prevGroup"))
                            Button { switchGroup(by: 1) } label: {
                                Image(systemName: "chevron.right")
                            }
                            .disabled(!hasNextGroup)
                            .accessibilityLabel(L("trace.nextGroup"))
                        }
                    }
                    // 落款快捷入口：一键生成含日期的传统落款。
                    Button { showSignatureQuick = true } label: {
                        Image(systemName: "signature")
                    }
                    .accessibilityLabel(L("signature.button"))
                    Menu {
                        Picker(L("create.brush"), selection: $session.snapshot.chineseInk) {
                            ForEach(InkColor.allCases) { color in
                                Text(color.displayName).tag(color)
                            }
                        }
                        Picker(L("chinese.paper.title"), selection: $settings.chinesePaper) {
                            ForEach(ChinesePaper.allCases) { item in
                                Text(item.displayName).tag(item)
                            }
                        }
                        Text(settings.chinesePaper.paperDescription)
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Picker(L("create.frame"), selection: $session.snapshot.chineseFrame) {
                            ForEach(ChineseFrame.allCases) { item in
                                Text(item.displayName).tag(item)
                            }
                        }
                        Picker(L("mount.material"), selection: $session.snapshot.mountMaterial) {
                            ForEach(MountMaterial.allCases) { item in
                                Text(item.displayName).tag(item)
                            }
                        }
                        if isTrace {
                            Picker(L("style.title"), selection: $session.snapshot.traceStyle) {
                                ForEach(CalligraphyStyle.selectableCases) { item in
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
        }
        .safeAreaInset(edge: .bottom) {
            toolbar
        }
        .sheet(isPresented: $showingOverlaySheet) { overlayEditor }
        .sheet(isPresented: $showSignatureQuick) { signatureQuickSheet }
        .sheet(item: $shareItem) { item in ShareSheet(items: [item.url]) }
        .sheet(isPresented: $showTraceLibrary) {
            CopybookLibraryView { entry in
                applyBook(entry)
                currentBookIndex = library.allBooks.firstIndex { $0.id == entry.id } ?? -1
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
            HStack(spacing: 6) {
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
                        Label {
                            Text(L("trace.score"))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        } icon: {
                            Image(systemName: "star.fill")
                        }
                        .labelStyle(.titleAndIcon)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(strokes.isEmpty)
                }

                Button {
                    saveToGallery()
                    saveConfirmation = true
                } label: {
                    Label {
                        Text(L("common.save"))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    } icon: {
                        Image(systemName: "square.and.arrow.down")
                    }
                    .labelStyle(.titleAndIcon)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(uiColor: settings.themeColor.uiColor))

                Button { showExportOptions = true } label: {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.regularMaterial)
    }

    private var traceOverlay: some View {
        let columns = max(1, isTrace ? traceCols : 5)
        let rows = max(1, (traceCharacters.count + columns - 1) / columns)
        // 单列（尤其 1 行 1 列）时格子取可用宽高的较大正方格并居中，字自动放大。
        // 多列时沿用字帖列数，格子取能放进画布的最大正方形。
        let maxCellByWidth = canvasSize.width / CGFloat(columns)
        let maxCellByHeight = canvasSize.height / CGFloat(rows)
        let cell = max(44, min(maxCellByWidth, maxCellByHeight))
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
                                    .font(Font(session.snapshot.traceStyle.uiFont(size: cell * 0.92)))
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
            let mat = session.snapshot.mountMaterial
            // 关键：装裱只在画布外围的 padding 区域画材质，内容区保持完全透明，
            // 绝不能用半透明色层覆盖 InkCanvasView，否则已写笔迹会被盖住而变模糊。
            ZStack {
                // 外圈绫绢/织锦/木框：用带 padding 的描边填充，中心镂空。
                if frame == .mat || frame == .scroll {
                    RoundedRectangle(cornerRadius: frame == .scroll ? 10 : 2)
                        .stroke(Color(uiColor: mat.silkColor).opacity(settings.chinesePaper.isDark ? 0.65 : 0.95),
                                lineWidth: max(4, inset * 0.55))
                        .padding(inset * 0.28)
                    // 内层卡纸窄边（浅色），仅描边不填充。
                    RoundedRectangle(cornerRadius: 2)
                        .stroke(Color(uiColor: UIColor(red: 0.94, green: 0.92, blue: 0.86, alpha: 1)).opacity(0.9),
                                lineWidth: max(2, inset * 0.16))
                        .padding(inset * 0.62)
                }
                // 外框线。
                RoundedRectangle(cornerRadius: frame == .scroll ? 10 : 2)
                    .stroke(frameStrokeColor,
                            lineWidth: frame == .gallery ? 6 : (frame == .mat ? 3 : 2))
                    .padding(inset)
                // 内容窗内金线，模拟卡纸开窗口（不填充）。
                RoundedRectangle(cornerRadius: 1)
                    .stroke(Color(uiColor: mat.accentColor), lineWidth: 1)
                    .padding(inset + inset * 0.14)
            }
            .allowsHitTesting(false)
        }
    }

    private var frameStrokeColor: Color {
        settings.chinesePaper.isDark
            ? Color.white.opacity(0.55)
            : Color(uiColor: UIColor(red: 0.55, green: 0.42, blue: 0.30, alpha: 1))
    }

    /// 落款以「钤印」形式呈现：朱砂边框 + 朱砂文字，字体跟随当前书法体，不再是机打系统字。
    private var signatureOverlay: some View {
        let fontSize: CGFloat = max(14, canvasSize.width * 0.026)
        let font = Font(session.snapshot.traceStyle.uiFont(size: fontSize))
        let cinnabar = Color(uiColor: InkColor.cinnabar.uiColor).opacity(0.90)
        let border = RoundedRectangle(cornerRadius: 3)
            .stroke(cinnabar, lineWidth: max(1.5, fontSize * 0.12))
        let deleteSize = max(20, fontSize * 0.85)

        return ZStack(alignment: .topTrailing) {
            Group {
                if session.snapshot.signatureVertical {
                    VStack(spacing: fontSize * 0.16) {
                        ForEach(Array(session.snapshot.signature.indices), id: \.self) { idx in
                            Text(String(session.snapshot.signature[idx])).font(font).foregroundColor(cinnabar)
                        }
                    }
                    .padding(.horizontal, fontSize * 0.30)
                    .padding(.vertical, fontSize * 0.34)
                    .overlay(border)
                } else {
                    Text(session.snapshot.signature)
                        .font(font)
                        .foregroundColor(cinnabar)
                        .padding(.horizontal, fontSize * 0.40)
                        .padding(.vertical, fontSize * 0.30)
                        .overlay(border)
                }
            }
            .simultaneousGesture(TapGesture().onEnded { selectedOverlay = .signature })
            .gesture(DragGesture(coordinateSpace: .named("canvas"))
                .onChanged { value in
                    selectedOverlay = .signature
                    session.snapshot.signatureX = min(1, max(0, value.location.x / max(1, canvasSize.width)))
                    session.snapshot.signatureY = min(1, max(0, value.location.y / max(1, canvasSize.height)))
                })

            if showsSignatureDelete {
                Button {
                    session.snapshot.signature = ""
                    selectedOverlay = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: deleteSize))
                        .foregroundColor(.white)
                        .shadow(radius: 2)
                }
                .buttonStyle(.plain)
                .offset(x: deleteSize * 0.55, y: -deleteSize * 0.55)
                .accessibilityLabel(L("signature.delete"))
            }
        }
        .position(x: signaturePosition.x, y: signaturePosition.y)
    }

    private var sealOverlay: some View {
        let sealSize = max(44, canvasSize.width * 0.10)
        let deleteSize = max(18, sealSize * 0.42)

        return ZStack(alignment: .topTrailing) {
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
            .frame(width: sealSize, height: sealSize)
            .simultaneousGesture(TapGesture().onEnded { selectedOverlay = .seal })
            .gesture(DragGesture(coordinateSpace: .named("canvas"))
                .onChanged { value in
                    selectedOverlay = .seal
                    session.snapshot.sealX = min(1, max(0, value.location.x / max(1, canvasSize.width)))
                    session.snapshot.sealY = min(1, max(0, value.location.y / max(1, canvasSize.height)))
                })

            if showsSealDelete {
                Button {
                    session.snapshot.sealText = ""
                    selectedOverlay = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: deleteSize))
                        .foregroundColor(.white)
                        .shadow(radius: 2)
                }
                .buttonStyle(.plain)
                .offset(x: deleteSize * 0.55, y: -deleteSize * 0.55)
                .accessibilityLabel(L("seal.delete"))
            }
        }
        .position(x: sealPosition.x, y: sealPosition.y)
    }

    /// 落款快捷生成：署名 + 可选日期（公历 / 干支岁次），一键写入画布。
    private var signatureQuickSheet: some View {
        NavigationStack {
            Form {
                Section(L("signature.name.placeholder")) {
                    TextField(L("signature.name.placeholder"), text: $signatureName)
                }
                if !session.snapshot.signature.isEmpty {
                    Section {
                        Button(role: .destructive) { session.snapshot.signature = "" } label: {
                            Label(L("signature.delete"), systemImage: "trash")
                        }
                    }
                }
                Section(L("signature.button")) {
                    Button { applyQuickSignature(dateStyle: .none) } label: {
                        Label(L("signature.tpl.name"), systemImage: "person.textbox")
                    }
                    Button { applyQuickSignature(dateStyle: .solar) } label: {
                        Label(L("signature.date.solar"), systemImage: "calendar")
                    }
                    Button { applyQuickSignature(dateStyle: .ganzhi) } label: {
                        Label(L("signature.date.ganzhi"), systemImage: "calendar.badge.clock")
                    }
                }
                Section {
                    Text(L("signature.date.hint"))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle(L("signature.button"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("common.done")) { showSignatureQuick = false }
                }
            }
            .presentationDetents([.medium])
        }
    }

    private enum QuickDateStyle { case none, solar, ganzhi }

    private func applyQuickSignature(dateStyle: QuickDateStyle) {
        let name = signatureName.trimmingCharacters(in: .whitespacesAndNewlines)
        let n = name.isEmpty ? L("signature.name.placeholder") : name
        let text: String
        switch dateStyle {
        case .none:
            text = n
        case .solar:
            text = "\(n)书于\(solarDateLabel())"
        case .ganzhi:
            text = "\(chineseYearLabel())\(n)书"
        }
        session.snapshot.signature = text
        session.snapshot.signatureVertical = true
        showSignatureQuick = false
    }

    /// 公历日期中文写法，如「二〇二六年十一月三十日」。
    private func solarDateLabel() -> String {
        let now = Date()
        let cal = Calendar.current
        let y = cal.component(.year, from: now)
        let m = cal.component(.month, from: now)
        let d = cal.component(.day, from: now)
        let digits = ["〇", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
        let yearText = String(y).map { digits[Int(String($0)) ?? 0] }.joined()
        let monthText = chineseMonth(m)
        let dayText = chineseDay(d)
        return "\(yearText)年\(monthText)月\(dayText)日"
    }

    private func chineseMonth(_ m: Int) -> String {
        switch m {
        case 1: return "正"; case 2: return "二"; case 3: return "三"
        case 4: return "四"; case 5: return "五"; case 6: return "六"
        case 7: return "七"; case 8: return "八"; case 9: return "九"
        case 10: return "十"; case 11: return "十一"; default: return "十二"
        }
    }

    private func chineseDay(_ d: Int) -> String {
        let digits = ["〇", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
        if d < 10 { return digits[d] }
        if d == 10 { return "十" }
        if d < 20 { return "十\(digits[d - 10])" }
        if d == 20 { return "二十" }
        if d < 30 { return "二十\(digits[d - 20])" }
        if d == 30 { return "三十" }
        return "三十\(digits[d - 30])"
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
                    if !session.snapshot.signature.isEmpty {
                        Button(role: .destructive) { session.snapshot.signature = "" } label: {
                            Label(L("signature.delete"), systemImage: "trash")
                        }
                    }
                }
                Section {
                    Text(L("signature.tpl.hint"))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    TextField(L("signature.name.placeholder"), text: $signatureName)
                    Button { applySignatureTemplate(.name) } label: {
                        Label(L("signature.tpl.name"), systemImage: "person.textbox")
                    }
                    Button { applySignatureTemplate(.wrote) } label: {
                        Label(L("signature.tpl.wrote"), systemImage: "pencil.line")
                    }
                    Button { applySignatureTemplate(.record) } label: {
                        Label(L("signature.tpl.record"), systemImage: "book.closed")
                    }
                    Button { applySignatureTemplate(.year) } label: {
                        Label(L("signature.tpl.year"), systemImage: "calendar")
                    }
                } header: {
                    Text(L("signature.template"))
                }
                Section(L("create.seal")) {
                    TextField(L("create.seal.text"), text: $session.snapshot.sealText)
                    Picker("", selection: $session.snapshot.sealStyle) {
                        ForEach(SealStyle.allCases) { style in
                            Text(style.displayName).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
                    if !session.snapshot.sealText.isEmpty {
                        Button(role: .destructive) { session.snapshot.sealText = "" } label: {
                            Label(L("seal.delete"), systemImage: "trash")
                        }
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

    private func artwork() -> UIImage? {
        let size = canvasSize.width > 10 ? canvasSize : CGSize(width: 1000, height: 1200)
        let canvas = InkRenderer.image(strokes: strokes, size: size, background: paperColor,
                                       grain: settings.chinesePaper.grain,
                                       absorption: settings.chinesePaper.inkAbsorption)
        var options = ArtworkOptions.chinese(paper: paperColor,
                                             frame: session.snapshot.chineseFrame,
                                             material: session.snapshot.chineseFrame == .none
                                                ? nil : session.snapshot.mountMaterial)
        options.signature = session.snapshot.signature
        options.signatureVertical = session.snapshot.signatureVertical
        options.signatureStyle = session.snapshot.traceStyle
        options.signaturePosition = signaturePosition
        options.sealText = session.snapshot.sealText
        options.sealPosition = sealPosition
        options.sealStyle = session.snapshot.sealStyle
        return ExportCompositor.compose(canvas: canvas, options: options)
    }

    private func saveToGallery() {
        guard let image = artwork() else { return }
        let title = activeTraceText.isEmpty ? L("create.title") : String(activeTraceText.prefix(12))
        // 保存时自动带上当前书体，作品集可直接按书法分类检索。
        let style = session.snapshot.traceStyle.rawValue
        _ = GalleryStore.shared.save(image: image, line: .chinese, title: title,
                                     category: .mine, style: style)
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

    /// 用字帖条目文本定位它在库中的索引；优先匹配当前书体，再退回任意书体。
    /// 忽略空白，容忍换行/空格差异。
    private func bookIndex(for text: String) -> Int {
        let normalized = String(text.filter { !$0.isWhitespace })
        guard !normalized.isEmpty else { return -1 }
        let style = currentStyle
        if let sameStyle = library.allBooks.firstIndex(where: {
            normalizedStyle($0.calligraphyStyle) == style &&
            String($0.text.filter { !$0.isWhitespace }) == normalized
        }) { return sameStyle }
        return library.allBooks.firstIndex {
            String($0.text.filter { !$0.isWhitespace }) == normalized
        } ?? -1
    }

    /// 切换到「同一种书体」字帖中的上一组/下一组：只更新文本，不切换书体。
    private func switchGroup(by delta: Int) {
        let books = sameStyleBooks
        guard !books.isEmpty else { return }
        // 自定义文本不在库内（索引 -1）时，首次点下一组从该书体第一组开始、点上一组落到最后一组。
        let base = currentGroupIndex >= 0 ? currentGroupIndex : (delta > 0 ? -1 : books.count)
        let target = base + delta
        guard books.indices.contains(target) else { return }
        let book = books[target]
        applyBook(book, keepCurrentStyle: true)
        currentBookIndex = library.allBooks.firstIndex { $0.id == book.id } ?? -1
    }

    /// 应用某本字帖：更新描红文本、清空笔迹。
    /// - keepCurrentStyle: 上一组/下一组传 true，保持当前书体不变；从字帖库选书时传 false，采用该书体。
    private func applyBook(_ book: CopybookEntry, keepCurrentStyle: Bool = false) {
        traceText = book.text
        strokes = []
        redoStrokes = []
        if keepCurrentStyle {
            session.snapshot.traceStyle = currentStyle
        } else {
            session.snapshot.traceStyle = normalizedStyle(book.calligraphyStyle)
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

    private enum SignatureTemplate {
        case name, wrote, record, year
    }

    /// 根据姓名一键生成传统落款，竖排更适合条幅/中堂。
    private func applySignatureTemplate(_ template: SignatureTemplate) {
        let name = signatureName.trimmingCharacters(in: .whitespacesAndNewlines)
        let n = name.isEmpty ? L("signature.name.placeholder") : name
        let year = chineseYearLabel()
        let text: String
        switch template {
        case .name:
            text = n
        case .wrote:
            text = "\(n)书"
        case .record:
            text = "录古诗一首 \(n)书"
        case .year:
            text = "\(year) \(n)书于墨引"
        }
        session.snapshot.signature = text
        session.snapshot.signatureVertical = true
    }

    /// 用当前公历年份生成简化的干支/岁次文案，避免依赖网络或历法库。
    private func chineseYearLabel() -> String {
        let year = Calendar.current.component(.year, from: Date())
        let stems = ["甲", "乙", "丙", "丁", "戊", "己", "庚", "辛", "壬", "癸"]
        let branches = ["子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥"]
        // 1984 年为甲子年。
        let idx = ((year - 1984) % 60 + 60) % 60
        return "岁次\(stems[idx % 10])\(branches[idx % 12])年"
    }
}
