import SwiftUI

/// 已下载正文列表：管理本机保存的书，可分享给 Reeden 或删除释放空间。
struct DownloadsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var store = DownloadsStore()
    @State private var shareItem: DownloadItem?

    var body: some View {
        NavigationStack {
            Group {
                if store.items.isEmpty {
                    emptyState
                } else {
                    fileList
                }
            }
            .navigationTitle("已下载")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("完成") { dismiss() }
                }
            }
            .sheet(item: $shareItem) { item in
                ShareSheet(items: [item.url])
            }
        }
        .onAppear { store.reload() }
    }

    private var emptyState: some View {
        EmptyStateView(
            title: "还没有下载的书",
            systemImage: "tray.and.arrow.down",
            message: "在书库里点“下载”，正文会保存到本机；之后可以在这里分享给 Reeden 或删掉。"
        )
    }

    private var fileList: some View {
        List {
            Section {
                ForEach(store.items) { item in
                    Button {
                        shareItem = item
                    } label: {
                        row(item)
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            store.delete(item)
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                    .contextMenu {
                        Button {
                            shareItem = item
                        } label: {
                            Label("分享", systemImage: "square.and.arrow.up")
                        }
                        Button(role: .destructive) {
                            store.delete(item)
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                }
            } footer: {
                Text("共 \(store.items.count) 本 · 占用 \(DownloadsStore.byteString(store.totalBytes))。左滑删除，长按可分享或删除。")
            }
        }
        .listStyle(.insetGrouped)
    }

    private func row(_ item: DownloadItem) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "book")
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(.tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text("\(DownloadsStore.byteString(item.sizeBytes)) · \(item.date.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "square.and.arrow.up")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
