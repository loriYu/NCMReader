import Combine
import Foundation

/// 盘源：主盘 WebDAV（Cloudreve 小蓝）/ 备份盘 S3（缤纷云）。
enum BookSource: String {
    case webdav
    case s3
}

final class AppSettings: ObservableObject {
    // MARK: 选择的盘源
    @Published var activeSource: String

    // MARK: WebDAV（主盘）
    @Published var baseURL: String
    @Published var username: String
    @Published var indexPath: String
    @Published var password: String

    // MARK: S3（备份盘）
    @Published var s3Endpoint: String
    @Published var s3AccessKey: String
    @Published var s3Bucket: String
    @Published var s3Region: String
    @Published var s3IndexPath: String
    @Published var s3SecretKey: String

    private let defaults = UserDefaults.standard
    private let service = Bundle.main.bundleIdentifier ?? "io.github.ncmreader.app"
    private let webdavPasswordAccount = "webdav-password"
    private let s3SecretAccount = "s3-secret"

    // 备份盘默认值（缤纷云 ncm-archive）；可在设置页改。
    private let defaultS3Endpoint = "https://s3.bitiful.net"
    private let defaultS3Bucket = "ncm-archive"
    private let defaultS3Region = "cn-east-1"
    private let defaultS3IndexPath = "小说书库/书库索引.html"
    private let defaultS3AccessKey = "W03UfbBAlfeFpcNaXdwddt8U"
    private let defaultS3SecretKey = "96v3hLRhLn8cgKGBAaNkOwKo8SVG45Z"

    init() {
        activeSource = defaults.string(forKey: "source") ?? BookSource.webdav.rawValue

        baseURL = defaults.string(forKey: "webdav.baseURL") ?? "https://pan.lansod.cn/dav"
        username = defaults.string(forKey: "webdav.username") ?? ""
        indexPath = defaults.string(forKey: "webdav.indexPath") ?? "小说书库/书库索引.html"
        password = Keychain.read(service: service, account: webdavPasswordAccount)

        s3Endpoint = defaults.string(forKey: "s3.endpoint") ?? defaultS3Endpoint
        s3AccessKey = defaults.string(forKey: "s3.accessKey") ?? defaultS3AccessKey
        s3Bucket = defaults.string(forKey: "s3.bucket") ?? defaultS3Bucket
        s3Region = defaults.string(forKey: "s3.region") ?? defaultS3Region
        s3IndexPath = defaults.string(forKey: "s3.indexPath") ?? defaultS3IndexPath
        let storedSecret = Keychain.read(service: service, account: s3SecretAccount)
        s3SecretKey = storedSecret.isEmpty ? defaultS3SecretKey : storedSecret
    }

    var source: BookSource {
        BookSource(rawValue: activeSource) ?? .webdav
    }

    var isConfigured: Bool {
        switch source {
        case .s3:
            return s3EndpointIsValid
                && !s3AccessKey.trimmed.isEmpty
                && !s3SecretKey.trimmed.isEmpty
                && !s3Bucket.trimmed.isEmpty
                && !s3IndexPath.trimmed.isEmpty
        case .webdav:
            return webDAVURLIsValid
                && !username.trimmed.isEmpty
                && !password.isEmpty
                && !indexPath.trimmed.isEmpty
        }
    }

    private var webDAVURLIsValid: Bool {
        guard let url = URL(string: baseURL),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else {
            return false
        }
        return true
    }

    private var s3EndpointIsValid: Bool {
        guard let url = URL(string: s3Endpoint),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else {
            return false
        }
        return true
    }

    func save() throws {
        switch source {
        case .webdav:
            try saveWebDAV()
        case .s3:
            try saveS3()
        }
        defaults.set(activeSource, forKey: "source")
    }

    private func saveWebDAV() throws {
        let trimmedURL = baseURL.trimmed
        guard let url = URL(string: trimmedURL),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else {
            throw AppError("WebDAV 地址必须是完整的 http:// 或 https:// 地址")
        }
        let trimmedUser = username.trimmed
        guard !trimmedUser.isEmpty else {
            throw AppError("请填写 WebDAV 用户名")
        }
        guard !password.isEmpty else {
            throw AppError("请填写 WebDAV 密码")
        }
        let trimmedPath = indexPath.trimmed
        guard !trimmedPath.isEmpty else {
            throw AppError("请填写索引文件路径")
        }

        baseURL = trimmedURL
        username = trimmedUser
        indexPath = trimmedPath

        defaults.set(baseURL, forKey: "webdav.baseURL")
        defaults.set(username, forKey: "webdav.username")
        defaults.set(indexPath, forKey: "webdav.indexPath")
        try Keychain.save(password, service: service, account: webdavPasswordAccount)
    }

    private func saveS3() throws {
        let trimmedEndpoint = s3Endpoint.trimmed
        guard let url = URL(string: trimmedEndpoint),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else {
            throw AppError("S3 端点必须是完整的 http:// 或 https:// 地址")
        }
        guard !s3AccessKey.trimmed.isEmpty else {
            throw AppError("请填写 S3 Access Key")
        }
        guard !s3SecretKey.trimmed.isEmpty else {
            throw AppError("请填写 S3 Secret Key")
        }
        guard !s3Bucket.trimmed.isEmpty else {
            throw AppError("请填写存储桶名（Bucket）")
        }
        let trimmedPath = s3IndexPath.trimmed
        guard !trimmedPath.isEmpty else {
            throw AppError("请填写索引文件路径")
        }

        s3Endpoint = trimmedEndpoint
        s3AccessKey = s3AccessKey.trimmed
        s3Bucket = s3Bucket.trimmed
        s3Region = s3Region.trimmed.isEmpty ? defaultS3Region : s3Region.trimmed
        s3IndexPath = trimmedPath

        defaults.set(s3Endpoint, forKey: "s3.endpoint")
        defaults.set(s3AccessKey, forKey: "s3.accessKey")
        defaults.set(s3Bucket, forKey: "s3.bucket")
        defaults.set(s3Region, forKey: "s3.region")
        defaults.set(s3IndexPath, forKey: "s3.indexPath")
        try Keychain.save(s3SecretKey, service: service, account: s3SecretAccount)
    }
}

private extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
