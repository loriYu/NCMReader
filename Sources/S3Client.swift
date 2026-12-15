import Foundation
import CryptoKit

/// 备份盘 S3（缤纷云，S3 兼容，路径风格）客户端。
///
/// 请求头签名（V4）：只把 host 纳入签名；Content-Type 不纳入签名（源站对已签名的
/// Content-Type 会判 SignatureDoesNotMatch）。下载靠后缀，类型头非必需。
struct S3Client: IndexClient {
    let endpoint: String
    let accessKey: String
    let secretKey: String
    let bucket: String
    let region: String
    let indexPath: String

    private let service = "s3"

    init(settings: AppSettings) {
        self.endpoint = settings.s3Endpoint.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        self.accessKey = settings.s3AccessKey
        self.secretKey = settings.s3SecretKey
        self.bucket = settings.s3Bucket
        self.region = settings.s3Region.isEmpty ? "cn-east-1" : settings.s3Region
        self.indexPath = settings.s3IndexPath
    }

    // MARK: 编码与 URL

    private var host: String {
        URL(string: endpoint)?.host ?? endpoint
    }

    private func encodedKey(_ remote: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_.~"))
        return remote
            .split(separator: "/", omittingEmptySubsequences: true)
            .map { segment in
                segment.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
            }
            .joined(separator: "/")
    }

    private func objectURL(_ remote: String) -> URL? {
        URL(string: "\(endpoint)/\(bucket)/\(encodedKey(remote))")
    }

    // MARK: V4 签名

    private static let shortFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd"
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    private static let amzFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    private func hmac(key: Data, data: String) -> Data {
        HMAC<SHA256>.authenticationCode(
            for: Data(data.utf8),
            using: SymmetricKey(data: key)
        ).withUnsafeBytes { Data($0) }
    }

    private func signingKey(secret: String, dateStamp: String) -> Data {
        let kDate = hmac(key: Data(("AWS4" + secret).utf8), data: dateStamp)
        let kRegion = hmac(key: kDate, data: region)
        let kService = hmac(key: kRegion, data: service)
        return hmac(key: kService, data: "aws4_request")
    }

    func request(for relativePath: String, method: String = "GET", timeout: TimeInterval = 60) -> URLRequest? {
        guard let url = objectURL(relativePath) else { return nil }

        let now = Date()
        let amzDate = Self.amzFormatter.string(from: now)
        let shortDate = Self.shortFormatter.string(from: now)

        let canonicalURI = "/\(bucket)/\(encodedKey(relativePath))"
        let canonicalHeaders = "host:\(host)\n"
        let signedHeaders = "host"
        let payloadHash = "UNSIGNED-PAYLOAD"

        let canonicalRequest = [
            method, canonicalURI, "", canonicalHeaders, signedHeaders, payloadHash
        ].joined(separator: "\n")

        let scope = "\(shortDate)/\(region)/\(service)/aws4_request"
        let stringToSign = [
            "AWS4-HMAC-SHA256", amzDate, scope, Self.sha256Hex(canonicalRequest)
        ].joined(separator: "\n")

        let kSigning = signingKey(secret: secretKey, dateStamp: shortDate)
        let mac = HMAC<SHA256>.authenticationCode(
            for: Data(stringToSign.utf8),
            using: SymmetricKey(data: kSigning)
        )
        let signature = Data(mac.withUnsafeBytes { $0 }).hexString

        let authorization = "AWS4-HMAC-SHA256 Credential=\(accessKey)/\(scope), SignedHeaders=\(signedHeaders), Signature=\(signature)"

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = method
        request.setValue(amzDate, forHTTPHeaderField: "x-amz-date")
        request.setValue(payloadHash, forHTTPHeaderField: "x-amz-content-sha256")
        request.setValue(authorization, forHTTPHeaderField: "Authorization")
        request.setValue("NCMReader/1.0", forHTTPHeaderField: "User-Agent")
        return request
    }

    private static func sha256Hex(_ string: String) -> String {
        SHA256.hash(data: Data(string.utf8)).hexString
    }

    // MARK: 取数

    func fetchIndexHTML() async throws -> String {
        guard let request = request(for: indexPath, method: "GET", timeout: 90) else {
            throw AppError("S3 索引路径无效，请检查设置")
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AppError("S3 没有返回有效响应")
        }

        switch http.statusCode {
        case 200..<300:
            break
        case 401, 403:
            throw AppError("S3 Access Key 或 Secret Key 无效，或桶为私有无权访问")
        case 404:
            throw AppError("找不到索引文件：\(indexPath)")
        default:
            throw AppError("拉取索引失败，HTTP \(http.statusCode)")
        }

        guard let html = String(data: data, encoding: .utf8), !html.isEmpty else {
            throw AppError("索引文件不是有效的 UTF-8 文本")
        }
        return html
    }

    func fileExists(at relativePath: String) async throws -> Bool? {
        guard let request = request(for: relativePath, method: "HEAD", timeout: 20) else {
            return nil
        }

        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            return nil
        }

        if (200..<300).contains(http.statusCode) {
            return true
        }
        if http.statusCode == 404 {
            return false
        }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw AppError("S3 凭证无效，或桶为私有无权访问")
        }
        return nil
    }
}

extension Digest {
    var hexString: String {
        Data(withUnsafeBytes { $0 }).hexString
    }
}

extension Data {
    var hexString: String {
        map { String(format: "%02x", $0) }.joined()
    }
}
