import Foundation
import SwiftUI
import PhotosUI

struct GalleryView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @ObservedObject private var store: GalleryStore = .shared
    @State private var selectedWork: Work?
    @State private var shareItem: ShareItem?
    @State private var category: WorkCategory = .mine
    @State private var searchText = ""
    @State private var styleFilter: String = ""
    @State private var showDeleteAllConfirm = false
    @State private var photoItem: PhotosPickerItem?
    @State private var showProfile = false

    /// iPad 宽屏用更大的卡片，充分利用横向空间；iPhone 保持紧凑网格。
    private var columns: [GridItem] {
        let minimum: CGFloat = sizeClass == .regular ? 200 : 130
        return [GridItem(.adaptive(minimum: minimum), spacing: 12)]
    }

    /// 当前分类下的作品，再按书体筛选与关键词检索。
    private var filteredWorks: [Work] {
        var result = store.works.filter { $0.category == category }
        if !styleFilter.isEmpty {
            result = result.filter { $0.style == styleFilter }
        }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty {
            result = result.filter { work in
                work.title.localizedCaseInsensitiveContains(q)
                    || displayStyle(work.style).localizedCaseInsensitiveContains(q)
                    || work.line.localizedCaseInsensitiveContains(q)
            }
        }
        return result
    }

    private var categoryWorks: [Work] { store.works.filter { $0.category == category } }

    /// 当前分类里出现过的书体，用于筛选菜单。
    private var availableStyles: [String] {
        Array(Set(categoryWorks.map { $0.style }.filter { !$0.isEmpty })).sorted()
    }

    private var chineseCount: Int {
        categoryWorks.filter { $0.line == ProductLine.chinese.rawValue }.count
    }
    private var westernCount: Int {
        categoryWorks.filter { $0.line == ProductLine.western.rawValue }.count
    }

    var body: some View {
        Group {
            if store.works.isEmpty {
                emptyView
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        HStack(spacing: 20) {
                            Label("\(categoryWorks.count)", systemImage: "photo.stack")
                            Label("\(chineseCount) \(L("line.chinese"))", systemImage: "brush")
                            Label("\(westernCount) \(L("line.western"))", systemImage: "pencil")
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                        if filteredWorks.isEmpty && !categoryWorks.isEmpty {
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
                    .padding()
                }
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: L("gallery.search"))
        .toolbar {
            // 荣誉勋章：本地临摹与创作画像入口。
            ToolbarItem(placement: .navigationBarLeading) {
                Button { showProfile = true } label: {
                    Image(systemName: "rosette")
                }
                .accessibilityLabel(L("profile.title"))
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack {
                    // 导入照片到「书展」。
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
                        Divider()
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
            ToolbarItem(placement: .principal) {
                Picker(L("gallery.category"), selection: $category) {
                    Text(L("gallery.mine")).tag(WorkCategory.mine)
                    Text(L("gallery.exhibition")).tag(WorkCategory.exhibition)
                }
                .pickerStyle(.segmented)
                .frame(width: 240)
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
                }
                photoItem = nil
            }
        }
        .sheet(isPresented: $showProfile) {
            UserProfileView()
                // iPad 上 large detent 会占满屏幕且无法调整，改用可缩放的 formSheet。
                .presentationDetents([.large])
                .modifier(AdaptiveSheetStyle())
        }
        .sheet(item: $selectedWork) { work in
            WorkDetailView(work: work, shareItem: $shareItem)
                .modifier(AdaptiveSheetStyle())
        }
        .sheet(item: $shareItem) { item in ShareSheet(items: [item.url]) }
        .alert(L("gallery.deleteAll"), isPresented: $showDeleteAllConfirm) {
            Button(L("common.cancel"), role: .cancel) {}
            Button(L("common.delete"), role: .destructive) { store.deleteAll() }
        } message: {
            Text(L("gallery.deleteAll.confirm"))
        }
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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func workCard(_ work: Work) -> some View {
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
                    Text(work.line == ProductLine.chinese.rawValue ? L("line.chinese") : L("line.western"))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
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

struct WorkDetailView: View {
    let work: Work
    @Binding var shareItem: ShareItem?
    @ObservedObject private var store: GalleryStore = .shared
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var editTitle = ""
    @State private var editStyle = ""
    @State private var editCategory: WorkCategory = .mine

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
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)
                    }
                    HStack(spacing: 16) {
                        Button {
                            editTitle = work.title
                            editStyle = work.style
                            editCategory = work.category
                            isEditing = true
                        } label: {
                            Label(L("gallery.edit"), systemImage: "pencil")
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
                            Label(L("common.delete"), systemImage: "trash")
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
                                     category: editCategory, style: editStyle)
                        isEditing = false
                    }
                }
            }
            .presentationDetents([.medium])
            .modifier(AdaptiveSheetStyle())
        }
    }

    private func categoryName(_ c: WorkCategory) -> String {
        c == .mine ? L("gallery.mine") : L("gallery.exhibition")
    }
}
