import Foundation
import SwiftUI
import PhotosUI

struct GalleryView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @ObservedObject private var store: GalleryStore = .shared
    @State private var selectedWork: Work?
    @State private var category: WorkCategory = .mine
    @State private var searchText = ""
    @State private var styleFilter: String = ""
    @State private var tagFilter: String = ""
    @State private var showDeleteAllConfirm = false
    @State private var photoItem: PhotosPickerItem?
    @State private var showProfile = false

    /// iPad 宽屏用更大的卡片，充分利用横向空间；iPhone 保持紧凑网格。
    private var columns: [GridItem] {
        let minimum: CGFloat = sizeClass == .regular ? 200 : 130
        return [GridItem(.adaptive(minimum: minimum), spacing: 12)]
    }

    private var categoryWorks: [Work] { store.works.filter { $0.category == category } }

    /// 当前分类下的作品，再按书体、用户分类与关键词检索。
    private var filteredWorks: [Work] {
        var result = categoryWorks
        if !styleFilter.isEmpty {
            result = result.filter { $0.style == styleFilter }
        }
        if !tagFilter.isEmpty {
            result = result.filter { $0.tag == tagFilter }
        }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty {
            result = result.filter { work in
                work.title.localizedCaseInsensitiveContains(q)
                    || work.tag.localizedCaseInsensitiveContains(q)
                    || displayStyle(work.style).localizedCaseInsensitiveContains(q)
                    || work.line.localizedCaseInsensitiveContains(q)
                    || work.author.localizedCaseInsensitiveContains(q)
                    || work.content.localizedCaseInsensitiveContains(q)
            }
        }
        return result
    }

    /// 当前分类里出现过的书体，用于筛选菜单。
    private var availableStyles: [String] {
        Array(Set(categoryWorks.map { $0.style }.filter { !$0.isEmpty })).sorted()
    }

    /// 用户自定义分类 + 内置作品主题，统一作为可检索标签。
    private var availableTags: [String] {
        Array(Set(categoryWorks.map { $0.tag }.filter { !$0.isEmpty })).sorted()
    }

    private var chineseCount: Int {
        categoryWorks.filter { $0.line == ProductLine.chinese.rawValue }.count
    }
    private var westernCount: Int {
        categoryWorks.filter { $0.line == ProductLine.western.rawValue }.count
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                // 分类检索放在正文顶部，始终可见可点：iPad 的 NavigationSplitView
                // 工具栏会被侧栏开关与 principal 分段控件挤占，靠工具栏里的筛选菜单
                // 在 iPad 上很难点到，用户以为「书展没有分类检索」。正文内联控件
                // 在 iPhone / iPad 一致可用，且空列表状态下也能切换分类。
                filterBar

                if categoryWorks.isEmpty {
                    emptyView
                } else {
                    HStack(spacing: 20) {
                        Label("\(categoryWorks.count)", systemImage: "photo.stack")
                        Label("\(chineseCount) \(L("line.chinese"))", systemImage: "brush")
                        Label("\(westernCount) \(L("line.western"))", systemImage: "pencil")
                        if sizeClass == .regular {
                            Spacer()
                            Button { showProfile = true } label: {
                                Label(L("profile.title"), systemImage: "rosette")
                            }
                            .font(.caption)
                        }
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if filteredWorks.isEmpty {
                        Text(L("gallery.noResult"))
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                    }

                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(filteredWorks) { work in
                            workCard(work)
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: L("gallery.search"))
        .toolbar {
            // iPad 的 NavigationSplitView 会占用 navigationBarLeading 显示侧栏开关，
            // 因此荣誉勋章入口必须放在 trailing，否则在 iPad 上点不到。
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 12) {
                    Button { showProfile = true } label: {
                        Image(systemName: "rosette")
                    }
                    .accessibilityLabel(L("profile.title"))

                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Image(systemName: "plus")
                    }

                    Menu {
                        Picker(L("gallery.styleFilter"), selection: $styleFilter) {
                            Text(L("library.all")).tag("")
                            ForEach(availableStyles, id: \.self) { s in
                                Text(displayStyle(s)).tag(s)
                            }
                        }
                        Picker(L("gallery.tagFilter"), selection: $tagFilter) {
                            Text(L("gallery.tag.all")).tag("")
                            ForEach(availableTags, id: \.self) { tag in
                                Text(tag).tag(tag)
                            }
                        }
                        Divider()
                        Button { store.restoreHiddenFeatured() } label: {
                            Label(L("gallery.restore"), systemImage: "arrow.uturn.backward")
                        }
                        Button(role: .destructive) {
                            showDeleteAllConfirm = true
                        } label: {
                            Label(L("gallery.deleteAll"), systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
        .onChange(of: photoItem) { newItem in
            guard let newItem else { return }
            Task { @MainActor in
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    store.importImage(image, title: L("gallery.exhibition.new"))
                    // 导入即进入书展分类，让用户马上看到刚导入的作品。
                    category = .exhibition
                    searchText = ""
                    styleFilter = ""
                    tagFilter = ""
                }
                photoItem = nil
            }
        }
        .sheet(isPresented: $showProfile) {
            UserProfileView()
                .presentationDetents([.large])
        }
        // iPhone 保留原来的 sheet；iPad 上普通 sheet 是居中的小 form sheet，
        // 详情图片与文字显示不全，改用全屏覆盖，完整适配屏幕。
        .modifier(DetailPresentationModifier(isRegular: sizeClass == .regular,
                                             selectedWork: $selectedWork))
        .alert(L("gallery.deleteAll"), isPresented: $showDeleteAllConfirm) {
            Button(L("common.cancel"), role: .cancel) {}
            Button(L("common.delete"), role: .destructive) { store.deleteAll() }
        } message: {
            Text(L("gallery.deleteAll.confirm"))
        }
    }

    /// 正文内联的分类检索栏：产品线（我的/书展）+ 书体 + 分类标签 + 关键词。
    /// 放在正文而非工具栏，确保 iPad 上一定可见可点，空列表时也能切换分类。
    @ViewBuilder
    private var filterBar: some View {
        VStack(spacing: 10) {
            Picker(L("gallery.category"), selection: $category) {
                Text(L("gallery.mine")).tag(WorkCategory.mine)
                Text(L("gallery.exhibition")).tag(WorkCategory.exhibition)
            }
            .pickerStyle(.segmented)

            HStack(spacing: 10) {
                Menu {
                    Picker(L("gallery.styleFilter"), selection: $styleFilter) {
                        Text(L("library.all")).tag("")
                        ForEach(availableStyles, id: \.self) { s in
                            Text(displayStyle(s)).tag(s)
                        }
                    }
                } label: {
                    Label(styleFilter.isEmpty ? L("gallery.styleFilter") : displayStyle(styleFilter),
                          systemImage: "brush")
                        .font(.subheadline)
                        .lineLimit(1)
                }

                Menu {
                    Picker(L("gallery.tagFilter"), selection: $tagFilter) {
                        Text(L("gallery.tag.all")).tag("")
                        ForEach(availableTags, id: \.self) { tag in
                            Text(tag).tag(tag)
                        }
                    }
                } label: {
                    Label(tagFilter.isEmpty ? L("gallery.tagFilter") : tagFilter,
                          systemImage: "tag")
                        .font(.subheadline)
                        .lineLimit(1)
                }

                if !styleFilter.isEmpty || !tagFilter.isEmpty {
                    Button {
                        styleFilter = ""
                        tagFilter = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .accessibilityLabel(L("common.cancel"))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
    }

    private var emptyView: some View {
        VStack(spacing: 14) {
            Image(systemName: "photo.stack")
                .font(.system(size: 54))
                .foregroundColor(.secondary)
            Text(L("gallery.empty"))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            Text(L("gallery.empty.tip"))
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            if sizeClass == .regular {
                Button { showProfile = true } label: {
                    Label(L("profile.title"), systemImage: "rosette")
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func workCard(_ work: Work) -> some View {
        ZStack(alignment: .topTrailing) {
            Button {
                selectedWork = work
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    ZStack {
                        if let image = store.image(for: work) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                        } else {
                            Color.gray.opacity(0.2)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                    .clipped()
                    .cornerRadius(8)

                    Text(work.title)
                        .font(.caption)
                        .lineLimit(1)
                        .foregroundColor(.primary)

                    HStack(spacing: 4) {
                        if !work.style.isEmpty {
                            Text(displayStyle(work.style))
                                .font(.caption2)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.15))
                                .cornerRadius(4)
                        }
                        if !work.tag.isEmpty {
                            Text(work.tag)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                        if work.builtinID != nil {
                            Image(systemName: "book.closed")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .buttonStyle(.plain)

            // iPad 上 swipeActions 对鼠标/触控板不可靠，提供可见删除按钮。
            if sizeClass == .regular {
                Button {
                    store.delete(work)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(.white)
                        .background(Circle().fill(Color.black.opacity(0.55)))
                }
                .buttonStyle(.plain)
                .padding(6)
                .accessibilityLabel(work.builtinID == nil ? L("common.delete") : L("gallery.hide"))
            }
        }
        .contextMenu {
            Button(role: .destructive) {
                store.delete(work)
            } label: {
                Label(work.builtinID == nil ? L("common.delete") : L("gallery.hide"),
                      systemImage: "trash")
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                store.delete(work)
            } label: {
                Label(L("common.delete"), systemImage: "trash")
            }
        }
    }
}

/// 把 CalligraphyStyle.rawValue 转成可读的书体名；未知值原样显示，兼容旧数据。
private func displayStyle(_ raw: String) -> String {
    (CalligraphyStyle(rawValue: raw)?.displayName) ?? raw
}

/// 作品详情的呈现方式：iPhone 用普通 sheet（体验一致），iPad 上普通 sheet 是居中的
/// 小 form sheet，图片与文字都显示不全，改用全屏覆盖占满屏幕、完整适配。
private struct DetailPresentationModifier: ViewModifier {
    let isRegular: Bool
    @Binding var selectedWork: Work?

    func body(content: Content) -> some View {
        if isRegular {
            content.fullScreenCover(item: $selectedWork) { work in
                WorkDetailView(work: work)
            }
        } else {
            content.sheet(item: $selectedWork) { work in
                WorkDetailView(work: work)
            }
        }
    }
}

struct WorkDetailView: View {
    let work: Work
    // 分享状态内聚在详情视图里：iPad 用 fullScreenCover 呈现时，若仍由外层父视图
    // 弹 sheet 会被全屏覆盖挡住；自己持有即可在两种呈现方式下都正常弹出分享面板。
    @State private var shareItem: ShareItem?
    @ObservedObject private var store: GalleryStore = .shared
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var editTitle = ""
    @State private var editStyle = ""
    @State private var editCategory: WorkCategory = .mine
    @State private var editTag = ""

    private var isBuiltin: Bool { work.builtinID != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let image = store.image(for: work) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .cornerRadius(8)
                            .shadow(color: .black.opacity(0.1), radius: 8)
                            .padding()
                    }
                    VStack(spacing: 6) {
                        Text(work.title)
                            .font(.headline)
                        if !work.author.isEmpty {
                            Text(work.author)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        Text(work.createdAt, style: .date)
                            .font(.caption)
                            .foregroundColor(.secondary)
                        HStack(spacing: 8) {
                            Label(categoryName(work.category), systemImage: work.category == .mine ? "pencil.tip" : "camera")
                            if !work.style.isEmpty {
                                Text(displayStyle(work.style))
                                    .font(.caption2)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.accentColor.opacity(0.15))
                                    .cornerRadius(4)
                            }
                            if !work.tag.isEmpty {
                                Text(work.tag)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)

                        if !work.content.isEmpty {
                            Text(work.content)
                                .font(.subheadline)
                                .foregroundColor(.primary.opacity(0.85))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal)
                        }
                    }
                    HStack(spacing: 16) {
                        if !isBuiltin {
                            Button {
                                editTitle = work.title
                                editStyle = work.style
                                editCategory = work.category
                                editTag = work.tag
                                isEditing = true
                            } label: {
                                Label(L("gallery.edit"), systemImage: "pencil")
                            }
                        }
                        Button {
                            guard let image = store.image(for: work),
                                  let data = image.pngData(),
                                  let url = try? FileSaver.temporaryFile(data: data,
                                                                         name: "chirography-work",
                                                                         fileExtension: "png") else { return }
                            shareItem = ShareItem(url: url)
                        } label: {
                            Label(L("common.share"), systemImage: "square.and.arrow.up")
                        }
                        Button(role: .destructive) {
                            store.delete(work)
                            dismiss()
                        } label: {
                            Label(isBuiltin ? L("gallery.hide") : L("common.delete"),
                                  systemImage: "trash")
                        }
                    }
                    .buttonStyle(.bordered)
                    .padding()
                }
            }
            .navigationTitle(work.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("common.done")) { dismiss() }
                }
            }
            .sheet(isPresented: $isEditing) { editSheet }
            .sheet(item: $shareItem) { item in ShareSheet(items: [item.url]) }
        }
    }

    private var editSheet: some View {
        NavigationStack {
            Form {
                Section(L("gallery.edit")) {
                    TextField(L("gallery.rename"), text: $editTitle)
                    Picker(L("gallery.category"), selection: $editCategory) {
                        Text(L("gallery.mine")).tag(WorkCategory.mine)
                        Text(L("gallery.exhibition")).tag(WorkCategory.exhibition)
                    }
                    Picker(L("gallery.style"), selection: $editStyle) {
                        Text(L("gallery.style.none")).tag("")
                        ForEach(CalligraphyStyle.selectableCases) { s in
                            Text(s.displayName).tag(s.rawValue)
                        }
                    }
                    TextField(L("gallery.tag"), text: $editTag)
                    if !store.availableTags.isEmpty {
                       ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(store.availableTags, id: \.self) { tag in
                                    Button(tag) { editTag = tag }
                                        .font(.caption)
                                        .buttonStyle(.bordered)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(L("gallery.edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L("common.cancel")) { isEditing = false }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("common.save")) {
                        store.update(work, title: editTitle,
                                     category: editCategory, style: editStyle,
                                     tag: editTag)
                        isEditing = false
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }

    private func categoryName(_ c: WorkCategory) -> String {
        c == .mine ? L("gallery.mine") : L("gallery.exhibition")
    }
}
