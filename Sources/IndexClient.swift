import Foundation

/// 书库取数客户端统一接口：主盘 WebDAV 与备份盘 S3 各实现一份。
protocol IndexClient {
    /// 拉取索引 HTML（UTF-8 文本）。
    func fetchIndexHTML() async throws -> String

    /// 构造取某本书的已签名/已鉴权请求。
    func request(for relativePath: String, method: String, timeout: TimeInterval) -> URLRequest?

    /// HEAD 预检：存在 true，404 false，其余 nil。
    func fileExists(at relativePath: String) async throws -> Bool?
}
