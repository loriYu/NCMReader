import SwiftUI

struct LibraryScreen: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var downloader: DownloadManager
    @Binding var showSettings: Bool

    @State private var html: String?
    @State private var errorMessage: String?
    @State private var banner: String?
    @State private var isLoading = false
    @State private var isSyncing = false
    @State private var showToolbox = false
    @State private var showDownloads = false

    var body: some View {
        ZStack(alignment: .top) {
            if let html {
                LibraryWebView(
                    html: html,
                    baseURL: settings.source == .s3
                        ? URL(string: settings.s3Endpoint)
                        : URL(string: settings.baseURL),
                    onDownload: { path, disk in
                        Task { await downloader.download(path: path, disk: disk, settings: settings) }
                    }
                )
                .ignoresSafeArea(edges: .bottom)
            } else if isLoading {
                VStack(spacing: 14) {
                    ProgressView()
                    Text("正在拉取书库索引…")
                        .foregroundStyle(.secondary)
                }
            } else {
                EmptyStateView(
                    title: "书库没有加载",
                    systemImage: "books.vertical",
                    message: errorMessage ?? "点右上角刷新加载书库"
                ) {
                    Button("刷新") {
                        Task { await reload() }
                    }
                    Button("工具箱") {
                        showToolbox = true
                    }
                    Button("设置") {
                        showSettings = true
                    }
                }
            }

            if let banner, html != nil {
                Text(banner)
                    .font(.caption)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.thinMaterial, in: Capsule())
                    .padding(.top, 8)
                    .padding(.horizontal, 16)
            }

            if downloader.isDownloading {
                Color.black.opacity(0.18)
                    .ignoresSafeArea()
                VStack(spacing: 12) {
                    ProgressView()
                    Text("正在下载…")
                        .font(.subheadline)
                }
                .padding(24)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                .frame(maxHeight: .infinity, alignment: .center)
            }
        }
        .navigationTitle("书库")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                }
            }
            ToolbarItem(placement: .navigationBarLeading) {
                Button {
                    showDownloads = true
                } label: {
                    Image(systemName: "tray.and.arrow.down")
                }
                .accessibilityLabel("已下载的书")
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    showToolbox = true
                } label: {
                    Image(systemName: "square.grid.2x2")
                }
                .accessibilityLabel("工具箱")
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                if isSyncing {
                    ProgressView()
                } else {
                    Button {
                        Task { await reload() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
        }
        .task {
            await initialLoad()
        }
        .sheet(isPresented: $showSettings) {
            NavigationStack {
                SetupView(settings: settings, onSaved: {
                    if html == nil {
                        errorMessage = "设置已保存，点右上角刷新加载书库"
                    } else {
                        banner = "设置已保存，点右上角刷新同步"
                    }
                })
            }
        }
        .sheet(item: $downloader.shareItem) { item in
            ShareSheet(items: [item.url])
        }
        .sheet(isPresented: $showToolbox) {
            ToolboxScreen()
        }
        .sheet(isPresented: $showDownloads) {
            DownloadsScreen()
        }
        .alert("下载失败", isPresented: Binding(
            get: { downloader.errorMessage != nil },
            set: { if !$0 { downloader.errorMessage = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(downloader.errorMessage ?? "")
        }
    }

    @MainActor
    private func initialLoad() async {
        guard html == nil else { return }
        if let cached = IndexCache.load() {
            html = cached
            banner = "当前显示缓存索引，点右上角刷新同步"
        }
    }

    @MainActor
    private func reload() async {
        guard !isSyncing else { return }
        isSyncing = true
        if html == nil {
            isLoading = true
        }
        defer {
            isSyncing = false
            isLoading = false
        }

        do {
            let client = ClientFactory.make(settings)
            let fetched = try await client.fetchIndexHTML()
            html = fetched
            errorMessage = nil
            banner = nil
            Task.detached(priority: .utility) { try? IndexCache.save(fetched) }
        } catch {
            let message = (error as? AppError)?.message ?? error.localizedDescription
            if html == nil {
                errorMessage = message
            } else {
                banner = "同步失败：\(message)"
            }
        }
    }

}
