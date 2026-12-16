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
    /// 拍照临摹照片底图；rendered 为渲染缓存，写字时不现算 CI，避免卡顿。
    @State private var photoGuide: UIImage?
    @State private var photoGuideRendered: UIImage?
    @State private var photoSource: PhotoSourcePicker.Source?
    /// 拍照临摹默认保留照片底图；取消勾选才只输出墨迹。
    @State private var keepPhotoInExport = true
    /// 底图是否使用照片原色；默认关闭（灰度），勾选后画布与导出都使用原色照片。
    @State private var useOriginalPhotoColor = false

    init(showGuide: Bool = false, guideConfig: GuideSheetConfiguration = .default) {
        self.guideConfig = guideConfig
        _forceShowGuides = State(initialValue: showGuide)
    }

    /// 每次新拍照/重新选图都回到默认「保留底图 + 灰度」，避免沿用上一次的自定义状态。
    private var photoGuideBinding: Binding<UIImage?> {
        Binding(get: { photoGuide }, set: { newValue in
            photoGuide = newValue
            keepPhotoInExport = newValue != nil
            useOriginalPhotoColor = false
        })
    }

    private var showGuide: Bool { session.snapshot.westernShowGuides }

    private var effectiveGuideConfig: GuideSheetConfiguration {
        var config = guideConfig
        config.script = session.snapshot.westernNib
        config.paperColor = session.snapshot.westernPaper.uiColor
        return config
    }

    /// 照片底图与引导线互斥：有照片时优先显示照片底图（灰度或原色）。
    private var guideImage: UIImage? {
        if photoGuideRendered != nil { return photoGuideRendered }
        guard showGuide else { return nil }
        return GuideSheetRenderer.canvasGuideImage(config: effectiveGuideConfig, size: canvasSize)
    }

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

    private var paperColor: UIColor { session.snapshot.westernPaper.uiColor }

    var body: some View {
        GeometryReader { geometry in
            // 画布铺满方式由「设置」里的 canvasFillMode 决定，默认 fill 铺满可用区；
            // fit 保持 1:1.414 竖幅（旋转不变形），adaptive 按方向选横/竖幅。
            // 导出统一取同一个 canvasSize，屏幕与成品一致。
            // 画布四周留一圈最小中性边距，让纸张是一张有边界的纸；
            // 纸色只作用于纸面，四周露出 App 背景，避免红纸/深色纸染满整屏。
            let reserve = CanvasGeometry.minPaperMarginRatio
                * min(geometry.size.width, geometry.size.height)
            let available = CGSize(width: max(1, geometry.size.width - reserve * 2),
                                   height: max(1, geometry.size.height - reserve * 2))
            let contentSize = CanvasGeometry.size(in: available,
                                                  mode: settings.canvasFillMode)
            ZStack {
                InkCanvasView(strokes: $strokes,
                              brushStyle: settings.westernInstrument.brushStyle,
                              inkColor: .black,
                              baseWidth: settings.westernInstrument.baseWidth
                                  * session.snapshot.westernNib.widthFactor
                                  * CGFloat(settings.strokeWidthScale),
                              sensitivity: CGFloat(settings.sensitivity),
                              paperColor: paperColor,
                              paperGrain: session.snapshot.westernPaper.grain,
                              inkAbsorption: session.snapshot.westernPaper.inkAbsorption,
                              guideImage: guideImage)

                frameOverlay
                    .allowsHitTesting(false)
            }
            .frame(width: contentSize.width, height: contentSize.height)
            .background(Color(uiColor: paperColor))
            .coordinateSpace(name: "canvas")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear {
                canvasSize = contentSize
                if forceShowGuides { session.snapshot.westernShowGuides = true }
            }
            .onChange(of: geometry.size) { _ in canvasSize = contentSize }
        }
        // 纸张之外是中性 App 背景，不再用纸色铺满整页。
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(L("western.create.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                WesternInstrumentPickerMenu()
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 12) {
                // 照片临摹独立入口：相机图标一眼可见，点开选拍照/相册/移除。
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
                    Divider()
                    // 拍照临摹：照片只在本地处理成灰度底图。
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
                    Toggle(L("guide.showLines"), isOn: $session.snapshot.westernShowGuides)
                } label: {
                    Image(systemName: "paintbrush")
                }
                } // HStack
            }
        }
        // 与中文创作页一致，改用自定义底栏：系统 bottomBar 在窄屏上会把 5 个带文字的
        // ToolbarItem 挤到屏幕外，导致右侧按钮文字不可见。
        .safeAreaInset(edge: .bottom) { bottomToolbar }
        .sheet(isPresented: $showingExportSheet) { exportSheet }
        .sheet(item: $photoSource) { source in
            PhotoSourcePicker(source: source, image: photoGuideBinding)
        }
        .onChange(of: photoGuide) { _ in rebuildPhotoGuide() }
        .onChange(of: useOriginalPhotoColor) { _ in rebuildPhotoGuide() }
        .onChange(of: canvasSize) { _ in rebuildPhotoGuide() }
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

    /// 五个操作等宽排布，图标在上文字在下；文字使用 caption2 + 缩放，
    /// 保证在 iPhone SE 等窄屏上也不会被挤出屏幕。
    private var bottomToolbar: some View {
        HStack(spacing: 4) {
            toolbarButton(title: L("common.undo"),
                          systemImage: "arrow.uturn.backward",
                          isDisabled: strokes.isEmpty,
                          shortcut: .init("z", modifiers: .command)) { undo() }
            toolbarButton(title: L("common.redo"),
                          systemImage: "arrow.uturn.forward",
                          isDisabled: redoStrokes.isEmpty,
                          shortcut: .init("z", modifiers: [.command, .shift])) { redo() }
            toolbarButton(title: L("common.clear"),
                          systemImage: "trash",
                          isDisabled: strokes.isEmpty) { clearCanvas() }
            // 拍照临摹：勾选状态直接放在「保存」左边，「原色」在「底图」左侧；不拍照时不占位。
            if photoGuide != nil {
                PhotoColorToggle(isOn: $useOriginalPhotoColor,
                                 tint: Color(uiColor: settings.themeColor.uiColor))
                PhotoExportToggle(isOn: $keepPhotoInExport,
                                  tint: Color(uiColor: settings.themeColor.uiColor))
            }
            toolbarButton(title: L("common.save"),
                          systemImage: "square.and.arrow.down",
                          isTinted: true,
                          shortcut: .init("s", modifiers: .command)) {
                saveToGallery()
                saveConfirmation = true
            }
            toolbarButton(title: L("common.share"),
                          systemImage: "square.and.arrow.up") { showingExportSheet = true }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(.regularMaterial)
    }

    private func toolbarButton(title: String, systemImage: String,
                               isDisabled: Bool = false, isTinted: Bool = false,
                               shortcut: KeyboardShortcut? = nil,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: systemImage)
                    .font(.system(size: 17))
                Text(title)
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, minHeight: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.4 : 1)
        .foregroundColor(isTinted
                         ? Color(uiColor: settings.themeColor.uiColor)
                         : Color.primary)
        .accessibilityLabel(title)
        // 外接键盘快捷键（iPadOS / macOS）：仅传给指定了 shortcut 的按钮。
        .modifier(OptionalKeyboardShortcut(shortcut: shortcut))
    }

    /// 让快捷键可选：SwiftUI 的 .keyboardShortcut 没有直接接受 nil 的重载。
    private struct OptionalKeyboardShortcut: ViewModifier {
        let shortcut: KeyboardShortcut?
        func body(content: Content) -> some View {
            if let shortcut = shortcut {
                content.keyboardShortcut(shortcut)
            } else {
                content
            }
        }
    }

    private var exportSheet: some View {
        NavigationStack {
            Form {
                if photoGuide != nil {
                    Section(L("photo.export.section")) {
                        Toggle(L("photo.export.keep"), isOn: $keepPhotoInExport)
                        Toggle(L("photo.color.keep"), isOn: $useOriginalPhotoColor)
                    }
                }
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
        let keepGuides = session.snapshot.westernKeepGuides && showGuide
        // 底图画在笔迹之下，和屏幕画布一致；不能再在合成阶段叠加。
        // 拍照临摹默认保留底图，取消勾选才不合成；否则沿用引导线逻辑。
        let exportGuide: UIImage?
        if photoGuide != nil {
            exportGuide = keepPhotoInExport ? photoGuideRendered : nil
        } else {
            exportGuide = keepGuides ? guideImage : nil
        }
        let canvas = InkRenderer.image(strokes: strokes, size: size, background: paperColor,
                                       grain: session.snapshot.westernPaper.grain,
                                       absorption: session.snapshot.westernPaper.inkAbsorption,
                                       guideImage: exportGuide)
        let options = ArtworkOptions.western(paper: paperColor,
                                             frame: session.snapshot.westernFrame,
                                             target: session.snapshot.westernExportSize.targetSize,
                                             guides: nil,
                                             keepGuides: false)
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
