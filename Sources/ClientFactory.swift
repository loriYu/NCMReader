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

    /// 下载正本用：固定走主盘小蓝 WebDAV。缤纷云目前只托管索引，正文还没备份过去，
    /// 所以取正文不能跟随索引源，否则在缤纷云上 HEAD 不到正文会误报“还没上传到云盘”。
    static func downloadClient(_ settings: AppSettings) -> IndexClient {
        WebDAVClient(settings: settings)
    }
}
