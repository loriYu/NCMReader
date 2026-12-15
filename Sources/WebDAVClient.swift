import Foundation

struct WebDAVClient: IndexClient {
    /// 云端书库根目录（与桌面端 ROOT 一致）。compact 索引会去掉此前缀，
    /// 下载时这里统一补回，两种索引格式都能拼出正确的小蓝路径。
    private static let rootDir = "小说书库"

    let baseURLString: String
    let username: String
    let password: String
    let indexPath: String

    init(settings: AppSettings) {
        self.baseURLString = settings.baseURL
        self.username = settings.username
        self.password = settings.password
        self.indexPath = settings.indexPath
    }

    var authorizationHeader: String? {
        guard !username.isEmpty else { return nil }
        let token = Data("\(username):\(password)".utf8).base64EncodedString()
        return "Basic \(token)"
    }

    func url(for relativePath: String) -> URL? {
        guard var components = URLComponents(string: baseURLString) else {
            return nil
        }

        let basePath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))

        var relative = relativePath
        if !relative.hasPrefix(Self.rootDir + "/") {
            relative = Self.rootDir + "/" + relative
        }

        let segments = relative
            .split(separator: "/", omittingEmptySubsequences: true)
            .map { String($0) }

        // URLComponents.path expects a decoded path and will percent-encode it when
        // building the URL. Pre-encoding here would double-encode Chinese filenames.
        let fullPath = ([basePath] + segments)
            .filter { !$0.isEmpty }
            .joined(separator: "/")
        components.path = "/" + fullPath
        components.query = nil
        components.fragment = nil
        return components.url
    }

    func request(for relativePath: String, method: String = "GET", timeout: TimeInterval = 60) -> URLRequest? {
        guard let url = url(for: relativePath) else {
            return nil
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = method
        request.setValue(authorizationHeader, forHTTPHeaderField: "Authorization")
        request.setValue("NCMReader/1.0", forHTTPHeaderField: "User-Agent")
        return request
    }

    func fetchIndexHTML() async throws -> String {
        guard let request = request(for: indexPath, timeout: 90) else {
            throw AppError("索引路径无效，请检查设置")
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AppError("WebDAV 没有返回有效响应")
        }

        switch http.statusCode {
        case 200..<300:
            break
        case 401:
            throw AppError("WebDAV 用户名或密码错误")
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

    /// Returns true when the file exists, false when WebDAV says 404,
    /// and nil when the server does not support HEAD or gives an unclear response.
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
        if http.statusCode == 401 {
            throw AppError("WebDAV 用户名或密码错误")
        }
        return nil
    }
}
