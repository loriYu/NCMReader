import Foundation

/// 按设置里选中的盘源构造取数客户端。
enum ClientFactory {
    /// 拉取索引用：跟随当前选中的盘源（小蓝 / 缤纷云）。
    static func make(_ settings: AppSettings) -> IndexClient {
        if settings.source == .s3 {
            return S3Client(settings: settings)
        }
        return WebDAVClient(settings: settings)
    }

    /// 下载正本用：按索引条目带的盘标识选客户端。
    /// - 已完结正本在缤纷云 S3（disk=="s3"）；
    /// - 未完结/未知在小蓝 WebDAV（其余）。
    /// 过渡期缤纷云还没批量备份正文，S3 条目暂时 HEAD 不到属正常，待迁完即生效。
    static func downloadClient(_ settings: AppSettings, disk: String) -> IndexClient {
        if disk == "s3" {
            return S3Client(settings: settings)
        }
        return WebDAVClient(settings: settings)
    }
}
