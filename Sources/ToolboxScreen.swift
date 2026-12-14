import SwiftUI

/// 工具箱：收藏的 HTML 工具列表，点一下就在 App 里打开，不用每次翻“文件”。
struct ToolboxScreen: View {
    @Environment(\.dismiss) private var dismiss

    @StateObject private var store = ToolStore()
    @State private var showPicker = false
    @State private var opening: LocalHTMLDocument?
    @State private var errorMessage: String?
    @State private var renamingItem: ToolItem?
    @State private var renameText = ""

    var body: some View {
        NavigationStack {
            Group {
                if store.items.isEmpty {
                    emptyState
                } else {
                    toolList
                }
            }
            .navigationTitle("工具箱")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("完成") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showPicker = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("从文件导入 HTML 工具")
                }
            }
            .sheet(isPresented: $showPicker) {
                HTMLDocumentPicker(isPresented: $showPicker) { url in
                    importTool(url)
                }
            }
            .fullScreenCover(item: $opening) { document in
                LocalHTMLScreen(document: document)
            }
            .alert("打不开", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .alert("重命名", isPresented: Binding(
                get: { renamingItem != nil },
                set: { if !$0 { renamingItem = nil } }
            )) {
                TextField("工具名字", text: $renameText)
                Button("取消", role: .cancel) { renamingItem = nil }
                Button("保存") {
                    if let item = renamingItem {
                        store.rename(item, to: renameText)
                    }
                    renamingItem = nil
                }
            }
        }
    }

    private var emptyState: some View {
        EmptyStateView(
            title: "工具箱是空的",
            systemImage: "square.grid.2x2",
            message: "点右上角 +，从“文件”里挑一个 HTML 工具收藏进来；以后在这里点一下就能直接打开。"
        ) {
            Button("从“文件”导入") {
                showPicker = true
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var toolList: some View {
        List {
            Section {
                ForEach(store.items) { item in
                    Button {
                        open(item)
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
                            renameText = item.name
                            renamingItem = item
                        } label: {
                            Label("重命名", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            store.delete(item)
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                }
            } footer: {
                Text("HTML 已复制到 App 内，删掉原文件也能打开；左滑删除，长按可重命名。")
            }
        }
        .listStyle(.insetGrouped)
    }

    private func row(_ item: ToolItem) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "doc.text")
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(.tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(item.addedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func open(_ item: ToolItem) {
        do {
            let html = try store.html(for: item)
            let document = LocalHTMLDocument(name: item.name, html: html)
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 300_000_000)
                opening = document
            }
        } catch {
            errorMessage = (error as? AppError)?.message ?? error.localizedDescription
        }
    }

    private func importTool(_ url: URL) {
        do {
            let item = try store.importHTML(from: url)
            open(item)
        } catch {
            errorMessage = (error as? AppError)?.message ?? error.localizedDescription
        }
    }
}
