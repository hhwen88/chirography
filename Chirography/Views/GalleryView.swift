import Foundation
import SwiftUI

struct GalleryView: View {
    @ObservedObject private var store: GalleryStore = .shared
    @State private var selectedWork: Work?
    @State private var shareItem: ShareItem?
    @State private var filter: ProductLine? = nil
    @State private var showDeleteAllConfirm = false

    private let columns = [GridItem(.adaptive(minimum: 130), spacing: 12)]

    private var filteredWorks: [Work] {
        guard let filter = filter else { return store.works }
        return store.works.filter { $0.line == filter.rawValue }
    }

    private var chineseCount: Int { store.works.filter { $0.line == ProductLine.chinese.rawValue }.count }
    private var westernCount: Int { store.works.filter { $0.line == ProductLine.western.rawValue }.count }

    var body: some View {
        Group {
            if store.works.isEmpty {
                emptyView
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        HStack(spacing: 20) {
                            Label("\(store.works.count)", systemImage: "photo.stack")
                            Label("\(chineseCount) \(L("line.chinese"))", systemImage: "brush")
                            Label("\(westernCount) \(L("line.western"))", systemImage: "pencil")
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)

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
        .navigationTitle(L("tab.gallery"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                HStack {
                    LineSwitchMenu()
                    Menu {
                        Picker(L("gallery.filter"), selection: $filter) {
                            Text(L("library.all")).tag(nil as ProductLine?)
                            Text(L("line.chinese")).tag(ProductLine.chinese as ProductLine?)
                            Text(L("line.western")).tag(ProductLine.western as ProductLine?)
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
        }
        .sheet(item: $selectedWork) { work in
            WorkDetailView(work: work, shareItem: $shareItem)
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
                .frame(width: 130, height: 130)
                .clipped()
                .cornerRadius(8)

                Text(work.title)
                    .font(.caption)
                    .lineLimit(1)
                    .foregroundColor(.primary)
                Text(work.line == ProductLine.chinese.rawValue ? L("line.chinese") : L("line.western"))
                    .font(.caption2)
                    .foregroundColor(.secondary)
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

struct WorkDetailView: View {
    let work: Work
    @Binding var shareItem: ShareItem?
    @ObservedObject private var store: GalleryStore = .shared
    @Environment(\.dismiss) private var dismiss
    @State private var isRenaming = false
    @State private var newTitle = ""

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
                        Text("\(work.line == ProductLine.chinese.rawValue ? L("line.chinese") : L("line.western"))")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    HStack(spacing: 16) {
                        Button {
                            newTitle = work.title
                            isRenaming = true
                        } label: {
                            Label(L("gallery.rename"), systemImage: "pencil")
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
            .alert(L("gallery.rename"), isPresented: $isRenaming) {
                TextField(L("gallery.rename"), text: $newTitle)
                Button(L("common.cancel"), role: .cancel) {}
                Button(L("common.save")) { store.rename(work, to: newTitle) }
            }
        }
    }
}
