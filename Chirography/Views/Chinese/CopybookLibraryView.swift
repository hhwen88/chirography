import Foundation
import SwiftUI

/// 字帖库：按分类浏览内置字帖，选择后回到字帖/临摹界面。
/// 维护方式：替换 Resources/Copybooks/copybooks.json 后重新打包即可。
struct CopybookLibraryView: View {
    var onSelect: (CopybookEntry) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedCategory: String = ""
    /// 书体筛选：rawValue（kai/xing/li/cao/zhuan），空串表示全部书体。
    @State private var selectedStyle: String = ""
    @State private var searchText = ""
    @State private var selectedID: String?

    private let library = CopybookLibrary.shared

    private var filteredBooks: [CopybookEntry] {
        var base = selectedCategory.isEmpty ? library.allBooks : library.books(in: selectedCategory)
        if !selectedStyle.isEmpty {
            base = base.filter { $0.style == selectedStyle }
        }
        if searchText.isEmpty { return base }
        return base.filter { $0.title.contains(searchText) || $0.text.contains(searchText) || $0.desc.contains(searchText) }
    }

    /// 当前内容分类下每种书体的数量，用于书体 chip 计数。
    private func styleCount(_ raw: String) -> Int {
        let base = selectedCategory.isEmpty ? library.allBooks : library.books(in: selectedCategory)
        return base.filter { $0.style == raw }.count
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 分类横滑选择：chip 更大、选中态更明显。
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        categoryChip(L("library.all"), value: "", count: library.allBooks.count)
                        ForEach(library.categories, id: \.self) { cat in
                            categoryChip(cat, value: cat, count: library.books(in: cat).count)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                }
                Divider()
                // 书体筛选：楷书/行书/隶书/草书/篆书。
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        styleChip(L("library.allStyles"), value: "")
                        ForEach(CalligraphyStyle.selectableCases) { s in
                            styleChip(s.displayName, value: s.rawValue)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                }
                Divider()

                List {
                    Section {
                        ForEach(filteredBooks) { book in
                            bookRow(book)
                        }
                    } footer: {
                        Text("\(filteredBooks.count) " + L("library.title"))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .listStyle(.insetGrouped)
            }
            .navigationTitle(L("library.title"))
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: L("library.search"))
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("common.done")) { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func bookRow(_ book: CopybookEntry) -> some View {
        let selected = selectedID == book.id
        Button {
            selectedID = book.id
            // 轻微延迟让选中高亮先显示，随后返回并应用。
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                onSelect(book)
                dismiss()
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(book.title)
                        .font(.headline)
                        .foregroundColor(.primary)
                    Spacer()
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.accentColor)
                    }
                }
                HStack(spacing: 12) {
                    Label(book.calligraphyStyle.displayName, systemImage: "paintbrush.fill")
                    Text(String(format: L("library.count"), book.text.count))
                    HStack(spacing: 2) {
                        Text(L("library.level"))
                        ForEach(0..<5, id: \.self) { i in
                            Image(systemName: i < book.level ? "star.fill" : "star")
                                .foregroundColor(i < book.level ? .orange : .secondary.opacity(0.4))
                        }
                    }
                }
                .font(.caption)
                .foregroundColor(.secondary)

                Text(book.desc)
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                // 内容预览：显示更多字，换行展示，便于判断是否为想要的字帖。
                Text(book.text)
                    .font(.subheadline)
                    .foregroundColor(.primary.opacity(0.85))
                    .lineLimit(3)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(uiColor: .secondarySystemBackground))
                    .cornerRadius(8)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func categoryChip(_ title: String, value: String, count: Int) -> some View {
        Button {
            selectedCategory = value
        } label: {
            HStack(spacing: 5) {
                Text(title)
                Text("\(count)")
                    .font(.caption2)
                    .opacity(0.75)
            }
            .font(.subheadline)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(selectedCategory == value ? Color.accentColor : Color(uiColor: .secondarySystemBackground))
            .foregroundColor(selectedCategory == value ? .white : .primary)
            .cornerRadius(16)
        }
        .buttonStyle(.plain)
    }

    private func styleChip(_ title: String, value: String) -> some View {
        Button {
            selectedStyle = value
        } label: {
            HStack(spacing: 4) {
                Text(title)
                Text("\(value.isEmpty ? (selectedCategory.isEmpty ? library.allBooks.count : library.books(in: selectedCategory).count) : styleCount(value))")
                    .font(.caption2)
                    .opacity(0.75)
            }
            .font(.caption)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(selectedStyle == value ? Color.accentColor.opacity(0.85) : Color(uiColor: .tertiarySystemBackground))
            .foregroundColor(selectedStyle == value ? .white : .secondary)
            .cornerRadius(14)
        }
        .buttonStyle(.plain)
    }
}
