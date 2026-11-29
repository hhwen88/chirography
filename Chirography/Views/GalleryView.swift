import Foundation
import SwiftUI

struct GalleryView: View {
    @ObservedObject private var store: GalleryStore = .shared
    @State private var selectedWork: Work?
    @State private var shareItem: ShareItem?

    private let columns = [GridItem(.adaptive(minimum: 130), spacing: 12)]

    var body: some View {
        Group {
            if store.works.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "photo.stack")
                        .font(.system(size: 48))
                        .foregroundStyle(.secondary)
                    Text(L("gallery.empty"))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(store.works) { work in
                            Button {
                                selectedWork = work
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    if let image = store.image(for: work) {
                                        Image(uiImage: image)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 130, height: 130)
                                            .clipped()
                                            .cornerRadius(8)
                                    } else {
                                        Color.gray.opacity(0.2)
                                            .frame(width: 130, height: 130)
                                            .cornerRadius(8)
                                    }
                                    Text(work.title)
                                        .font(.caption)
                                        .lineLimit(1)
                                        .foregroundStyle(.primary)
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
                    .padding()
                }
            }
        }
        .navigationTitle(L("tab.gallery"))
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) { LineSwitchMenu() }
        }
        .sheet(item: $selectedWork) { work in
            WorkDetailView(work: work, shareItem: $shareItem)
        }
        .sheet(item: $shareItem) { item in ShareSheet(items: [item.url]) }
    }
}

struct WorkDetailView: View {
    let work: Work
    @Binding var shareItem: ShareItem?
    @ObservedObject private var store: GalleryStore = .shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack {
                if let image = store.image(for: work) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding()
                }
                Spacer()
                HStack(spacing: 20) {
                    Button(L("common.share")) {
                        guard let image = store.image(for: work),
                              let data = image.pngData(),
                              let url = try? FileSaver.temporaryFile(data: data,
                                                                     name: "chirography-work",
                                                                     fileExtension: "png") else { return }
                        shareItem = ShareItem(url: url)
                    }
                    .buttonStyle(.borderedProminent)

                    Button(role: .destructive) {
                        store.delete(work)
                        dismiss()
                    } label: {
                        Label(L("common.delete"), systemImage: "trash")
                    }
                    .buttonStyle(.bordered)
                }
                .padding()
            }
            .navigationTitle(work.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("common.done")) { dismiss() }
                }
            }
        }
    }
}
