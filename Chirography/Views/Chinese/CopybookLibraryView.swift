import Foundation
import SwiftUI

/// 字帖库：按分类浏览内置字帖，选择后回到字帖/临摹界面。
/// 维护方式：替换 Resources/Copybooks/copybooks.json 后重新打包即可。
struct CopybookLibraryView: View {
    var onSelect: (CopybookEntry) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedCategory: String = ""
    @State private var searchText = ""

    private let library = CopybookLibrary.shared

    private var filteredBooks: [CopybookEntry] {
        let base = selectedCategory.isEmpty ? library.allBooks : library.books(in: selectedCategory)
        if searchText.isEmpty { return base }
        return base.filter { $0.title.contains(searchText) || $0.text.contains(searchText) || $0.desc.contains(searchText) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 分类横滑选择。
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        categoryChip(L("library.all"), value: "")
                        ForEach(library.categories, id: \.self) { cat in
                            categoryChip(cat, value: cat)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                }

                List {
                    ForEach(filteredBooks) { book in
                        Button {
                            onSelect(book)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(book.title)
                                        .font(.headline)
                                    Spacer()
                                    Text(book.calligraphyStyle.displayName)
                                        .font(.caption)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.accentColor.opacity(0.15))
                                        .cornerRadius(8)
                                }
                                Text(book.desc)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Text(String(book.text.prefix(24)) + (book.text.count > 24 ? "…" : ""))
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .listStyle(.plain)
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

    private func categoryChip(_ title: String, value: String) -> some View {
        Button {
            selectedCategory = value
        } label: {
            Text(title)
                .font(.subheadline)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(selectedCategory == value ? Color.accentColor : Color(uiColor: .secondarySystemBackground))
                .foregroundColor(selectedCategory == value ? .white : .primary)
                .cornerRadius(16)
        }
        .buttonStyle(.plain)
    }
}
