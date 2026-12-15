import Foundation

/// 一条已下载到本机的正文文件。
struct DownloadItem: Identifiable {
    let id: String
    let name: String
    let url: URL
    let sizeBytes: Int64
    let date: Date
}

/// 扫描 App 沙盒里的下载目录（DownloadManager 落盘位置），提供列表、分享、删除。
final class DownloadsStore: ObservableObject {
    @Published var items: [DownloadItem] = []

    private var directory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Downloads", isDirectory: true)
    }

    /// 重新扫描目录，按时间倒序。
    func reload() {
        let fm = FileManager.default
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)

        guard let urls = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            items = []
            return
        }

        let loaded: [DownloadItem] = urls.compactMap { url in
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue else {
                return nil
            }
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            let size = Int64(values?.fileSize ?? 0)
            let date = values?.contentModificationDate ?? Date()
            return DownloadItem(
                id: url.path,
                name: url.lastPathComponent,
                url: url,
                sizeBytes: size,
                date: date
            )
        }

        items = loaded.sorted { $0.date > $1.date }
    }

    /// 删除本地文件，删完刷新列表。
    func delete(_ item: DownloadItem) {
        try? FileManager.default.removeItem(at: item.url)
        reload()
    }

    /// 总占用大小（用于页脚提示）。
    var totalBytes: Int64 {
        items.reduce(0) { $0 + $1.sizeBytes }
    }

    static func byteString(_ bytes: Int64) -> String {
        if bytes < 1024 { return "\(bytes) B" }
        let kb = Double(bytes) / 1024
        if kb < 1024 { return String(format: "%.1f KB", kb) }
        let mb = kb / 1024
        if mb < 1024 { return String(format: "%.1f MB", mb) }
        let gb = mb / 1024
        return String(format: "%.2f GB", gb)
    }
}
