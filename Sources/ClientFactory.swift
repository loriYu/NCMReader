import Foundation

/// 按设置里选中的盘源构造取数客户端。
enum ClientFactory {
    static func make(_ settings: AppSettings) -> IndexClient {
        if settings.source == .s3 {
            return S3Client(settings: settings)
        }
        return WebDAVClient(settings: settings)
    }
}
