import Foundation
import SwiftUI

/// Latin 字帖库：按书体与分类浏览内置练习帖，选中后回到引导线纸开始临摹。
struct WesternCopybookLibraryView: View {
    var onSelect: (WesternCopybookEntry) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedCategory: String = ""
    @State private var selectedStyle: String = ""
    @State private var searchText = ""

    private let library = WesternCopybookLibrary.shared

    private var filteredBooks: [WesternCopybookEntry] {
        var base = selectedCategory.isEmpty ? library.allBooks : library.books(in: selectedCategory)
        if !selectedStyle.isEmpty {
            base = base.filter { $0.style == selectedStyle }
        }
        if searchText.isEmpty { return base }
        let needle = searchText.lowercased()
        return base.filter {
            $0.title.lowercased().contains(needle)
                || $0.text.lowercased().contains(needle)
                || $0.descriptionText.lowercased().contains(needle)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        categoryChip(L("wlib.all"), value: "", count: library.allBooks.count)
                        ForEach(library.categories, id: \.self) { key in
                            categoryChip(L(key), value: key, count: library.books(in: key).count)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                }
                Divider()

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        styleChip(L("wlib.allStyles"), value: "", count: library.allBooks.count)
                        ForEach(NibStyle.allCases) { style in
                            styleChip(style.shortDisplayName, value: style.rawValue,
                                      count: library.books(style: style).count)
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
                        Text("\(filteredBooks.count) " + L("wlib.unit"))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .listStyle(.insetGrouped)
            }
            .navigationTitle(L("wlib.title"))
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: L("wlib.search"))
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("common.done")) { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func bookRow(_ book: WesternCopybookEntry) -> some View {
        Button {
            onSelect(book)
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(book.title)
                        .font(.headline)
                        .foregroundColor(.primary)
                    Spacer()
                    Text(book.nibStyle.shortDisplayName)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                HStack(spacing: 12) {
                    Text(book.categoryName)
                    Text(String(format: L("wlib.count"), book.text.count))
                    HStack(spacing: 2) {
                        Text(L("wlib.level"))
                        ForEach(0..<5, id: \.self) { i in
                            Image(systemName: i < book.level ? "star.fill" : "star")
                                .foregroundColor(i < book.level ? .orange : .secondary.opacity(0.4))
                        }
                    }
                }
                .font(.caption)
                .foregroundColor(.secondary)

                Text(book.descriptionText)
                    .font(.subheadline)
                    .foregroundColor(.secondary)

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
        Button { selectedCategory = value } label: {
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

    private func styleChip(_ title: String, value: String, count: Int) -> some View {
        Button { selectedStyle = value } label: {
            HStack(spacing: 4) {
                Text(title)
                Text("\(count)")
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
