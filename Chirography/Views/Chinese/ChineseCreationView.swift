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
    /// iPad 上描红页是详情根视图，返回时由 RootView 清掉临摹状态；iPhone 为 push，传 nil 用系统返回。
    var onExitTrace: (() -> Void)? = nil

    @EnvironmentObject private var settings: SettingsManager
    @EnvironmentObject private var session: SessionState
    /// iPad 上落款弹窗用 .large 全高显示，避免内容被挤在半屏里上下滚动；iPhone 保持原尺寸。
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    /// 描红页由字帖 push 出来，需要能主动返回；iPhone 由 tab 管理，iPad 详情列
    /// 的侧栏按钮有时会被创作页工具栏盖住，显式「返回」保证一定能回到字帖。
    @Environment(\.dismiss) private var dismiss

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
    /// 拖动叠加层时的起始归一化位置。拖动必须用「起点 + 位移」，不能用指尖绝对坐标，
    /// 否则手指一落下落款就跳到指尖，抓不住、也调不准。
    @State private var overlayDragOrigin: CGPoint?
    /// 捏合缩放叠加层时的起始倍率。与拖动同理，用「起点倍率 × 捏合比例」。
    @State private var overlayScaleOrigin: CGFloat = 1
    /// 是否正处于捏合中：在每轮手势首帧捕获当前倍率作为起点，
    /// 不依赖 onChange(selectedOverlay)——后者异步且重复选中不触发，会导致缩放跳变。
    @State private var isMagnifying = false
    /// 拖动右下角手柄缩放时，手势首帧捕获的起始倍率（nil 表示本轮尚未开始）。
    @State private var handleScaleOrigin: CGFloat?
    /// 当前正在用手柄缩放哪个叠加层，避免落款与印章共用起点时互相串扰。
    @State private var handleTarget: OverlayTarget?
    /// 拍照/相册导入的临摹照片底图（本地处理，不上传）。photoGuideRendered 是渲染缓存，
    /// 写字时每笔都会触发 body 重算，绝不能在计算属性里现算 CI 灰度，否则落笔卡顿。
    @State private var photoGuide: UIImage?
    @State private var photoGuideRendered: UIImage?
    @State private var photoSource: PhotoSourcePicker.Source?
    /// 导出时是否把照片底图一起合成；拍照临摹默认勾选，取消勾选才只保留墨迹。
    @State private var keepPhotoInExport = true
    /// 照片底图是否保留原色；默认关闭（灰度），勾选后画布与导出都使用原色照片。
    @State private var useOriginalPhotoColor = false
    /// 当前字帖库条目索引；-1 表示自定义文本或尚未定位。
    /// 用显式状态跟踪，避免每次靠文本匹配（自定义文本永远匹配不到，按钮会永久禁用）。
    @State private var currentBookIndex: Int = -1

    private enum OverlayTarget {
        case signature
        case seal
    }

    private let scorer = TracingScorer.shared
    private let library = CopybookLibrary.shared
    /// 用设备类型判断 iPad，避免分栏详情列在某些宽度下返回 compact 导致居中方案不生效。
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// 每次新拍照/重新选图都回到默认「保留底图 + 灰度」，避免沿用上一次的自定义状态。
    private var photoGuideBinding: Binding<UIImage?> {
        Binding(get: { photoGuide }, set: { newValue in
            photoGuide = newValue
            keepPhotoInExport = newValue != nil
            useOriginalPhotoColor = false
        })
    }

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

    /// 叠加层中心点的归一化范围。允许略微越出纸面（0...1 之外各留 6%），
    /// 这样落款可以真正贴到纸张四边、尤其是底部：中心到 y≈1.06 时整条落款仍压在纸的下缘，
    /// 而不是像原来 clamp 到 1 时还差半个身位、看起来"移不到底"。
    private let overlayLimit: CGFloat = 1.06
    private func clampOverlay(_ value: CGFloat) -> CGFloat {
        min(overlayLimit, max(1 - overlayLimit, value))
    }

    private var showsSignatureDelete: Bool {
        selectedOverlay == .signature && !session.snapshot.signature.isEmpty
    }

    private var showsSealDelete: Bool {
        selectedOverlay == .seal && session.snapshot.sealText.count >= 2
    }

    var body: some View {
        GeometryReader { geometry in
            // 画布铺满方式由「设置」里的 canvasFillMode 决定，默认 fill 铺满可用区。
            // fill: 铺满屏幕（旋转后笔迹比例随屏幕变化）；fit: 恒为 1:1.414 竖幅、旋转不变形；
            // adaptive: 横屏横幅 / 竖屏竖幅。导出统一取同一个 canvasSize，屏幕与成品一致。
            // 装裱只在内容区外围占一圈环带，故先从可用区扣掉环带宽度。
            let frame = session.snapshot.chineseFrame
            let ratio = frame.paddingRatio
            // 「无边框」原本 reserve=0，配合 fill 铺满会让纸色铺满整屏（红纸尤其明显）。
            // 无边框时也强制留一圈最小中性边距，让纸张是一张有边界的纸；
            // 有装裱时沿用各自环带留白，不再叠加，避免边距过大。
            let effectiveRatio = frame == .none
                ? max(ratio, CanvasGeometry.minPaperMarginRatio)
                : ratio
            let reserve = effectiveRatio * min(geometry.size.width, geometry.size.height)
            let contentAvailable = CGSize(width: max(1, geometry.size.width - reserve * 2),
                                          height: max(1, geometry.size.height - reserve * 2))
            let contentSize = CanvasGeometry.size(in: contentAvailable,
                                                  mode: settings.canvasFillMode)
            let mountInset = frame == .none
                ? 0
                : CanvasGeometry.mountInset(for: ratio,
                                            contentShortSide: min(contentSize.width, contentSize.height))
            let outerSize = CGSize(width: contentSize.width + mountInset * 2,
                                   height: contentSize.height + mountInset * 2)

            ZStack {
                if frame != .none {
                    MountMaterialView(material: session.snapshot.mountMaterial,
                                      frame: frame,
                                      inset: mountInset,
                                      darkPaper: settings.chinesePaper.isDark)
                        .frame(width: outerSize.width, height: outerSize.height)
                        .allowsHitTesting(false)
                }

                ZStack {
                    InkCanvasView(strokes: $strokes,
                                  brushStyle: settings.instrument.brushStyle,
                                  inkColor: session.snapshot.chineseInk,
                                  baseWidth: settings.instrument.baseWidth
                                            * CGFloat(settings.strokeWidthScale),
                                  sensitivity: CGFloat(settings.sensitivity),
                                  paperColor: paperColor,
                                  paperGrain: settings.chinesePaper.grain,
                                  inkAbsorption: settings.chinesePaper.inkAbsorption,
                                  guideImage: traceGuideImage)

                    // 范字/格线已作为画布底图绘制在笔迹之下，这里不再叠加 SwiftUI 图层，
                    // 否则描红字会盖住用户临摹的墨迹（ZStack 后添加的视图在上层）。
                    if !session.snapshot.signature.isEmpty {
                        signatureOverlay
                    }

                    if session.snapshot.sealText.count >= 2 {
                        sealOverlay
                    }
                }
                .frame(width: contentSize.width, height: contentSize.height)
                .background(Color(uiColor: paperColor))
                .coordinateSpace(name: "canvas")
            }
            // GeometryReader 默认把子视图贴到左上角。装裱环带预留空间后 contentSize
            // 比可用区小，若不显式居中，剩余空间会全部堆在右侧（和底部），
            // 表现为「卡纸留白」右白左不白、右侧留白过多。这里让整体填满可用区并居中。
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // 纸张之外的区域是中性 App 背景，纸色只作用于纸面，不再染满整屏。
            .background(Color(uiColor: .systemGroupedBackground))
            .onAppear {
                canvasSize = contentSize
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
            .onChange(of: geometry.size) { _ in canvasSize = contentSize }
            .onChange(of: session.snapshot.chineseFrame) { _ in canvasSize = contentSize }
            // 重新落笔即视为取消选中，删除按钮与选中框自动收起。
            .onChange(of: strokes.count) { _ in
                selectedOverlay = nil
                overlayDragOrigin = nil
            }
            .onChange(of: session.snapshot.signature) { newValue in
                if newValue.isEmpty && selectedOverlay == .signature {
                    selectedOverlay = nil
                    overlayDragOrigin = nil
                }
            }
            .onChange(of: session.snapshot.sealText) { newValue in
                if newValue.count < 2 && selectedOverlay == .seal {
                    selectedOverlay = nil
                    overlayDragOrigin = nil
                }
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
                HStack(spacing: 10) {
                    // iPad 描红页是详情根视图，没有系统返回；用文字按钮避免再出现一个「<」箭头。
                    // iPhone 仍由 push 提供系统返回，不显示此按钮。
                    if isTrace && isPad {
                        Button {
                            if let onExitTrace { onExitTrace() } else { dismiss() }
                        } label: {
                            Text(L("common.back"))
                        }
                    }
                    InstrumentPickerMenu()
                }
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
                    // 照片临摹独立入口：相机图标一眼可见，点开选拍照/相册/移除。
                    // 之前只藏在下方设置菜单底部，用户根本找不到，故提到导航栏。
                    Menu {
                        Button { photoSource = .camera } label: {
                            Label(L("photo.camera"), systemImage: "camera")
                        }
                        .disabled(!PhotoSourcePicker.Source.camera.available)
                        Button { photoSource = .photoLibrary } label: {
                            Label(L("photo.library"), systemImage: "photo.on.rectangle")
                        }
                        .disabled(!PhotoSourcePicker.Source.photoLibrary.available)
                        if photoGuide != nil {
                            Button(role: .destructive) { clearPhotoGuide() } label: {
                                Label(L("photo.clear"), systemImage: "photo.slash")
                            }
                        }
                    } label: {
                        Image(systemName: photoGuide != nil ? "camera.fill" : "camera")
                    }
                    .accessibilityLabel(L("photo.trace"))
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
                        // 拍照临摹：相机与相册二选一，照片只在本地处理成灰度底图。
                        Button { photoSource = .camera } label: {
                            Label(L("photo.camera"), systemImage: "camera")
                        }
                        // 模拟器 / 无相机设备上 present .camera 会直接崩溃，按可用性禁用。
                        .disabled(!PhotoSourcePicker.Source.camera.available)
                        Button { photoSource = .photoLibrary } label: {
                            Label(L("photo.library"), systemImage: "photo.on.rectangle")
                        }
                        .disabled(!PhotoSourcePicker.Source.photoLibrary.available)
                        if photoGuide != nil {
                            Button(role: .destructive) { clearPhotoGuide() } label: {
                                Label(L("photo.clear"), systemImage: "photo.slash")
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
        .sheet(item: $photoSource) { source in
            PhotoSourcePicker(source: source, image: photoGuideBinding)
        }
        .onChange(of: photoGuide) { _ in rebuildPhotoGuide() }
        .onChange(of: useOriginalPhotoColor) { _ in rebuildPhotoGuide() }
        .onChange(of: canvasSize) { _ in rebuildPhotoGuide() }
        .sheet(item: $shareItem) { item in ShareSheet(items: [item.url]) }
        .sheet(isPresented: $showTraceLibrary) {
            CopybookLibraryView { entry in
                applyBook(entry)
                currentBookIndex = library.allBooks.firstIndex { $0.id == entry.id } ?? -1
                showTraceLibrary = false
            }
        }
        // 用 item 绑定，避免结果与 isPresented 两个状态不同步导致空白页。
        // iPad 用全屏覆盖 + 居中卡片，彻底绕开 sheet 在分栏详情列里贴底的呈现方式。
        .modifier(ScorePresentationModifier(isRegular: isPad,
                                            evaluation: $evaluation))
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
                .keyboardShortcut("z", modifiers: .command)
                Button { redo() } label: {
                    Image(systemName: "arrow.uturn.forward")
                }
                .disabled(redoStrokes.isEmpty)
                .keyboardShortcut("z", modifiers: [.command, .shift])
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

                // 拍照临摹：勾选状态直接放在「保存」左边，「原色」在「底图」左侧；不拍照时不占位。
                if photoGuide != nil {
                    PhotoColorToggle(isOn: $useOriginalPhotoColor,
                                     tint: Color(uiColor: settings.themeColor.uiColor))
                    PhotoExportToggle(isOn: $keepPhotoInExport,
                                      tint: Color(uiColor: settings.themeColor.uiColor))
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
                .keyboardShortcut("s", modifiers: .command)

                Button { showExportOptions = true } label: {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.regularMaterial)
    }

    /// 描红范字底图：交给 InkCanvasView 在纸纹之后、笔迹之前合成，
    /// 保证用户临摹的墨迹压在范字之上，而不是被范字盖在最底层。
    /// 选中照片、切换原色或画布尺寸变化时重渲染底图（只在这里做 CI 处理，避免落笔卡顿）。
    private func rebuildPhotoGuide() {
        guard let photoGuide else {
            photoGuideRendered = nil
            return
        }
        let size = canvasSize.width > 10 ? canvasSize : CGSize(width: 1000, height: 1200)
        photoGuideRendered = PhotoGuideRenderer.image(from: photoGuide, size: size,
                                                     originalColor: useOriginalPhotoColor)
    }

    private func clearPhotoGuide() {
        photoGuide = nil
        photoGuideRendered = nil
        // 恢复默认：下次拍照时「保留底图」为勾选、「灰度」为默认。
        keepPhotoInExport = true
        useOriginalPhotoColor = false
    }

    /// 实际显示在画布底层的图：照片底图优先，其次才是范字格线。
    /// 两者互斥，避免照片和范字叠在一起看不清。
    private var traceGuideImage: UIImage? {
        if photoGuideRendered != nil { return photoGuideRendered }
        guard isTrace, !traceCharacters.isEmpty else { return nil }
        let size = canvasSize.width > 10 ? canvasSize : CGSize(width: 1000, height: 1200)
        return TraceGuideRenderer.image(characters: traceCharacters,
                                        columns: max(1, isTrace ? traceCols : 5),
                                        grid: session.snapshot.traceGrid,
                                        alpha: CGFloat(session.snapshot.traceAlpha),
                                        style: session.snapshot.traceStyle,
                                        size: size)
    }

    /// 落款以「钤印」形式呈现：朱砂边框 + 朱砂文字，字体跟随当前书法体，不再是机打系统字。
    private var signatureOverlay: some View {
        let scale = max(0.5, min(3, session.snapshot.signatureScale ?? 1.0))
        let fontSize: CGFloat = max(14, canvasSize.width * 0.026) * scale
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
            // 竖排落款整条只有二十来磅宽，直接拿文字当命中区手指几乎点不中。
            // 加透明内边距 + contentShape 把热区扩到 44pt 以上，视觉位置不变。
            .padding(20)
            .contentShape(Rectangle())
            // 点击「落下即选中」：用 TapGesture 而非 DragGesture 的位移判定——
            // 纯点击时 DragGesture 达不到识别阈值会直接失败，onChanged/onEnded 都不触发，
            // 这才是"点了不选中、要拖一下才选中"的根因。
            // 用 simultaneousGesture 明确与 drag 共存：轻点走 tap、拖动走 drag，互不吞掉。
            .simultaneousGesture(TapGesture().onEnded { selectedOverlay = .signature })
            // 拖动用「起点 + 位移」，不能用指尖绝对坐标，否则一按就跳到指尖。
            // 放宽到 1.06：中心可贴近纸面四边，落款能真正拖到纸张底部。
            .gesture(
                DragGesture()
                    .onChanged { value in
                        selectedOverlay = .signature
                        if overlayDragOrigin == nil {
                            overlayDragOrigin = CGPoint(x: session.snapshot.signatureX,
                                                        y: session.snapshot.signatureY)
                        }
                        let origin = overlayDragOrigin ?? .zero
                        session.snapshot.signatureX = clampOverlay(
                            origin.x + value.translation.width / max(1, canvasSize.width))
                        session.snapshot.signatureY = clampOverlay(
                            origin.y + value.translation.height / max(1, canvasSize.height))
                    }
                    .onEnded { _ in overlayDragOrigin = nil }
            )
            // 捏合缩放：与拖动同时进行，用「起始倍率 × 捏合比例」，不覆盖 drag 的位置计算。
            // 首帧捕获当前倍率作为起点，避免沿用上次倍率导致跳变。
            .simultaneousGesture(
                MagnificationGesture()
                    .onChanged { value in
                        selectedOverlay = .signature
                        if !isMagnifying {
                            isMagnifying = true
                            overlayScaleOrigin = session.snapshot.signatureScale ?? 1.0
                        }
                        session.snapshot.signatureScale = min(3, max(0.5,
                            overlayScaleOrigin * value))
                    }
                    .onEnded { _ in isMagnifying = false }
            )
            // 选中后的虚线框：纯装饰，禁用命中，避免遮住下面的点击热区。
            .overlay {
                if showsSignatureDelete {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.accentColor.opacity(0.9),
                                      style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                        .padding(2)
                        .allowsHitTesting(false)
                }
            }
            // 右下角缩放手柄：贴着虚线框右下角、作为子视图带自己的拖动手势。
            // 子视图手势优先于父视图——拖手柄走缩放，拖主体走移动，互不干扰。
            // 之前它被包在 allowsHitTesting(false) 的虚线框里，只是装饰，根本点不到。
            .overlay(alignment: .bottomTrailing) {
                if showsSignatureDelete {
                    resizeHandle
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    if handleTarget != .signature {
                                        handleTarget = .signature
                                        handleScaleOrigin = session.snapshot.signatureScale ?? 1.0
                                    }
                                    // 向右下拖放大、向左上拖缩小；距离按画布短边归一化。
                                    let travel = (value.translation.width + value.translation.height) / 2
                                    let factor = travel / max(40, canvasSize.width * 0.22)
                                    session.snapshot.signatureScale = min(3, max(0.5,
                                        (handleScaleOrigin ?? 1) * (1 + factor)))
                                }
                                .onEnded { _ in
                                    handleTarget = nil
                                    handleScaleOrigin = nil
                                }
                        )
                }
            }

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

    /// 右下角缩放控制点：现在是可真正拖动的控件（DragGesture 挂在它自己身上）。
    /// 视觉 22pt + 透明热区扩到约 40pt，手指在 iPad 上也能轻松点中并拖动。
    private var resizeHandle: some View {
        ZStack {
            Circle().fill(Color.accentColor)
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white)
        }
        .frame(width: 22, height: 22)
        .padding(9)
        .contentShape(Circle())
    }

    private var sealOverlay: some View {
        let scale = max(0.5, min(3, session.snapshot.sealScale ?? 1.0))
        let sealSize = max(44, canvasSize.width * 0.10) * scale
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
                    .font(.system(size: max(12, canvasSize.width * 0.022) * scale))
                    .foregroundColor(session.snapshot.sealStyle == .baiWen
                                     ? Color(uiColor: paperColor)
                                     : Color(uiColor: InkColor.cinnabar.uiColor))
            }
            .frame(width: sealSize, height: sealSize)
            // 印章热区同样放大，避免手指点在边框细线上落空。
            .padding(20)
            .contentShape(Rectangle())
            // 点击落下即选中（根因同落款：纯点击时 DragGesture 不触发）。
            .simultaneousGesture(TapGesture().onEnded { selectedOverlay = .seal })
            .gesture(
                DragGesture()
                    .onChanged { value in
                        selectedOverlay = .seal
                        if overlayDragOrigin == nil {
                            overlayDragOrigin = CGPoint(x: session.snapshot.sealX,
                                                        y: session.snapshot.sealY)
                        }
                        let origin = overlayDragOrigin ?? .zero
                        session.snapshot.sealX = clampOverlay(
                            origin.x + value.translation.width / max(1, canvasSize.width))
                        session.snapshot.sealY = clampOverlay(
                            origin.y + value.translation.height / max(1, canvasSize.height))
                    }
                    .onEnded { _ in overlayDragOrigin = nil }
            )
            .simultaneousGesture(
                MagnificationGesture()
                    .onChanged { value in
                        selectedOverlay = .seal
                        if !isMagnifying {
                            isMagnifying = true
                            overlayScaleOrigin = session.snapshot.sealScale ?? 1.0
                        }
                        session.snapshot.sealScale = min(3, max(0.5,
                            overlayScaleOrigin * value))
                    }
                    .onEnded { _ in isMagnifying = false }
            )
            // 选中后的虚线框禁用命中，不遮住点击热区。
            .overlay {
                if showsSealDelete {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Color.accentColor.opacity(0.9),
                                      style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                        .padding(2)
                        .allowsHitTesting(false)
                }
            }
            // 右下角缩放手柄：贴角、子视图手势优先，拖手柄缩放、拖主体移动。
            .overlay(alignment: .bottomTrailing) {
                if showsSealDelete {
                    resizeHandle
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    if handleTarget != .seal {
                                        handleTarget = .seal
                                        handleScaleOrigin = session.snapshot.sealScale ?? 1.0
                                    }
                                    let travel = (value.translation.width + value.translation.height) / 2
                                    let factor = travel / max(40, canvasSize.width * 0.22)
                                    session.snapshot.sealScale = min(3, max(0.5,
                                        (handleScaleOrigin ?? 1) * (1 + factor)))
                                }
                                .onEnded { _ in
                                    handleTarget = nil
                                    handleScaleOrigin = nil
                                }
                        )
                }
            }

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
            // iPad 宽度类为 regular，用整屏高度一次看全；iPhone 仍是半屏卡片。
            .presentationDetents(horizontalSizeClass == .regular ? [.large] : [.medium])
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
        // iPad 默认直接给整屏高度，落款/模板/印章三段一次看全；iPhone 允许在半屏与全屏间拖动。
        .presentationDetents(horizontalSizeClass == .regular ? [.large] : [.medium, .large])
    }

    private var exportOptionsSheet: some View {
        NavigationStack {
            Form {
                if photoGuide != nil {
                    Section(L("photo.export.section")) {
                        Toggle(L("photo.export.keep"), isOn: $keepPhotoInExport)
                        Toggle(L("photo.color.keep"), isOn: $useOriginalPhotoColor)
                    }
                }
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
                                       absorption: settings.chinesePaper.inkAbsorption,
                                       // 拍照临摹默认保留底图；只有用户取消勾选才不合成，
                                       // 且画在笔迹之下，保持屏幕与导出层次一致。
                                       guideImage: keepPhotoInExport ? photoGuideRendered : nil)
        var options = ArtworkOptions.chinese(paper: paperColor,
                                             frame: session.snapshot.chineseFrame,
                                             material: session.snapshot.chineseFrame == .none
                                                ? nil : session.snapshot.mountMaterial)
        options.signature = session.snapshot.signature
        options.signatureVertical = session.snapshot.signatureVertical
        options.signatureStyle = session.snapshot.traceStyle
        // 合成器按「相对内容区的归一化坐标」定位印章（position.x * rect.width），
        // 必须传 0...1 的 snapshot 值；传像素坐标会放大画布宽度倍，直接飞到裱外。
        options.signaturePosition = CGPoint(x: session.snapshot.signatureX,
                                            y: session.snapshot.signatureY)
        options.signatureScale = session.snapshot.signatureScale ?? 1.0
        options.sealText = session.snapshot.sealText
        options.sealPosition = CGPoint(x: session.snapshot.sealX,
                                       y: session.snapshot.sealY)
        options.sealScale = session.snapshot.sealScale ?? 1.0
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

/// 评分结果呈现：iPhone 用半屏抽屉；iPad 用系统默认居中 form sheet。
/// 两个坑必须同时避开：
/// 1) fullScreenCover 在 iPad 上是「全屏模态」，会把底层视图移出窗口层级，
///    于是半透明遮罩下面只剩系统空白背景 —— 表现为白屏，看不到创作界面。
/// 2) 一旦在 sheet 上设置 presentationDetents，iPad 也会变成贴底抽屉；更早的写法
///    在 sheet 内容里读 horizontalSizeClass，但居中 form sheet 的环境值是 .compact，
///    会被误判为 iPhone 又加上 detents，导致第一次修复失效。
/// 所以：判断用外层传入的设备类型（isRegular），iPad 分支不写任何 detents。
private struct ScorePresentationModifier: ViewModifier {
    let isRegular: Bool
    @Binding var evaluation: TraceEvaluation?

    func body(content: Content) -> some View {
        if isRegular {
            // iPad：系统默认 form sheet —— 屏幕居中、圆角卡片、背景变暗且底层可见。
            content.sheet(item: $evaluation) { result in
                TraceResultView(evaluation: result)
            }
        } else {
            // iPhone：维持原来的半屏抽屉交互。
            content.sheet(item: $evaluation) { result in
                TraceResultView(evaluation: result)
                    .presentationDetents([.medium, .large])
            }
        }
    }
}
