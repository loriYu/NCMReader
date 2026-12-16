import Combine
import Foundation

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

final class DownloadManager: ObservableObject {
    @Published var isDownloading = false
    @Published var shareItem: ShareItem?
    @Published var errorMessage: String?

    @MainActor
    func download(path: String, disk: String, settings: AppSettings) async {
        guard !isDownloading else { return }

        let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPath.isEmpty, trimmedPath != "—" else {
            errorMessage = "这本书没有云端路径"
            return
        }
        let diskKind = disk == "s3" ? "s3" : "webdav"

        isDownloading = true
        errorMessage = nil
        defer { isDownloading = false }

        do {
            // 按条目盘标识取正文：已完结→缤纷云 S3，未完结/未知→小蓝 WebDAV。
            let client = ClientFactory.downloadClient(settings, disk: diskKind)

            if let exists = try? await client.fileExists(at: trimmedPath), exists == false {
                throw AppError("这本书还没有上传到云盘")
            }

            guard let request = client.request(for: trimmedPath, method: "GET", timeout: 180) else {
                throw AppError("云端路径无效")
            }

            let (temporaryURL, response) = try await URLSession.shared.download(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw AppError("下载失败，没有收到有效响应")
            }

            switch http.statusCode {
            case 200..<300:
                break
            case 401:
                throw AppError("WebDAV 用户名或密码错误")
            case 404:
                throw AppError("云端没有这个文件：\(trimmedPath)")
            default:
                throw AppError("下载失败，HTTP \(http.statusCode)")
            }

            let destination = try moveToDownloads(temporaryURL: temporaryURL, remotePath: trimmedPath)
            shareItem = ShareItem(url: destination)
        } catch {
            errorMessage = friendlyMessage(error)
        }
    }

    private func moveToDownloads(temporaryURL: URL, remotePath: String) throws -> URL {
        let fileManager = FileManager.default
        let downloads = fileManager
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Downloads", isDirectory: true)
        try fileManager.createDirectory(at: downloads, withIntermediateDirectories: true)

        let rawName = remotePath
            .split(separator: "/", omittingEmptySubsequences: true)
            .last
            .map { String($0) } ?? "download"
        let nsName = rawName as NSString
        let baseName = nsName.deletingPathExtension
        let pathExtension = nsName.pathExtension

        var destination = downloads.appendingPathComponent(rawName)
        var counter = 1
        while fileManager.fileExists(atPath: destination.path) {
            let name = pathExtension.isEmpty
                ? "\(baseName) (\(counter))"
                : "\(baseName) (\(counter)).\(pathExtension)"
            destination = downloads.appendingPathComponent(name)
            counter += 1
        }

        try fileManager.moveItem(at: temporaryURL, to: destination)
        return destination
    }

    private func friendlyMessage(_ error: Error) -> String {
        if let appError = error as? AppError {
            return appError.message
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet:
                return "当前没有网络"
            case .timedOut:
                return "下载超时，请重试"
            case .userAuthenticationRequired:
                return "WebDAV 用户名或密码错误"
            case .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateHasUnknownRoot:
                return "Cloudreve 证书不受信任"
            default:
                return urlError.localizedDescription
            }
        }
        return error.localizedDescription
    }
}
